class_name Grapple
extends RefCounted
## The grapple hook (SPEC 11.7). Static; plan() is pure, use() changes state.
##
## The rope goes from the player's feet centre along the aim, over water and lava, to the
## first thing within reach:
## - a light enemy (not a boss, not EnemyDef.heavy, body up to LIGHT_RADIUS_PX), a wild
##   animal or the player's own animal: it is pulled to the player (with collision), and an
##   enemy is stunned for PULLED_STUN_TICKS;
## - something that stops an arrow (ProjectileSystem.blocks_projectile: a tree, a rock, a
##   structure, a house): the player is pulled to it in a straight line, over water and lava
##   (Motion.PULL), up to a landing place: the free place nearest to it on the rope, else a
##   free neighbour tile in the player's sight. Without one the hook does not work.
##
## Event: `grapple_used` {from, to (where the hook holds), landing (feet position at the end;
## the player's own when it pulls something), entity_id (0 = it pulls the player), ticks}.

const PULL_PX_PER_TICK: float = 14.0
const MAX_PULL_TICKS: int = 10
const LIGHT_RADIUS_PX: float = 7.0
const PULLED_STUN_TICKS: int = 12
## How near a pulled body comes, centre to centre.
const PULLED_TO_PX: float = 16.0
## The shortest pull that counts.
const MIN_PULL_PX: float = 10.0
## How far before the hook the landing place may be.
const LANDING_GAP_PX: float = 26.0
const _STEP_PX: float = 2.0
## Free room asked for around the landing place, so rounding never touches the next tile.
const _ROOM: Vector2 = Vector2(12.0, 8.0)
const _NEIGHBOURS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0),
		Vector2i(-1, 1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1)]


## What the hook would do: `reason` "" when it works.
class Plan extends RefCounted:
	var reason: String = ""
	## The body it pulls, or null: it pulls the player to `landing`.
	var body: EntityState = null
	var hook: Vector2 = Vector2.ZERO
	var landing: Vector2 = Vector2.ZERO
	var motion: Vector2 = Vector2.ZERO
	var ticks: int = 0


## The plan for `player` with its feet at `feet`, aiming along `direction`. Pure.
static func plan(state: GameState, player: PlayerState, feet: Vector2, direction: Vector2, reach: float) -> Plan:
	var out: Plan = Plan.new()
	if player.mount != 0:
		out.reason = "you are riding"
		return out
	if player.forced_ticks_left > 0:
		out.reason = "already moving"
		return out
	var origin: Vector2 = Interaction.feet_center(feet)
	var bodies: Array[EntityState] = _bodies(state, player)
	var way: float = 0.0
	while way < reach:
		way += _STEP_PX
		var p: Vector2 = origin + direction * way
		for body: EntityState in bodies:
			if p.distance_to(Enemies.body_center(body)) <= body.radius + _STEP_PX:
				_plan_body(out, body, origin)
				return out
		var tile: Vector2i = WorldMap.world_to_tile(p)
		if state.world.map == null or not state.world.map.in_bounds(tile):
			break
		if ProjectileSystem.blocks_projectile(state, tile):
			out.hook = p
			_plan_landing(state, out, feet, origin, direction, way, tile)
			return out
	out.reason = "nothing to grab there"
	return out


## Shoots the hook (class comment). Call only when plan() has no reason. Changes state.
static func use(state: GameState, player: PlayerState, direction: Vector2, reach: float) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var p: Plan = plan(state, player, player.position, direction, reach)
	if not p.reason.is_empty():
		return events
	events.append(GameEvent.new(&"grapple_used", {"from": Interaction.feet_center(player.position), "to": p.hook,
			"landing": p.landing, "entity_id": 0 if p.body == null else p.body.id, "ticks": p.ticks}, player.id))
	if p.body == null:
		Motion.start(player, p.motion, p.ticks, Motion.PULL)
		return events
	Motion.start_entity(p.body, p.motion, p.ticks)
	if p.body.kind == EntityState.KIND_ENEMY:
		events.append_array(StatusEffects.apply(p.body, StatusEffects.STUNNED, PULLED_STUN_TICKS, player.id))
	return events


static func is_light(enemy: EntityState) -> bool:
	var def: EnemyDef = Enemies.def_of(enemy)
	return def != null and not def.heavy and def.lair.is_empty() and enemy.radius <= LIGHT_RADIUS_PX


## Bodies the hook stops at: living enemies, wild animals and `player`'s own ones nobody rides.
static func _bodies(state: GameState, player: PlayerState) -> Array[EntityState]:
	var out: Array[EntityState] = Enemies.living(state).duplicate()
	for animal: EntityState in Animals.all(state):
		if animal.hp > 0 and Animals.rider_of(animal) == 0 \
				and (not Animals.is_tamed(animal) or Animals.owner_of(animal) == player.id):
			out.append(animal)
	return out


static func _plan_body(out: Plan, body: EntityState, origin: Vector2) -> void:
	out.hook = Enemies.body_center(body)
	if body.kind == EntityState.KIND_ENEMY and not is_light(body):
		out.reason = "it is too heavy"
		return
	var delta: Vector2 = origin - out.hook
	var length: float = delta.length() - PULLED_TO_PX
	if length < MIN_PULL_PX * 0.5:
		out.reason = "it is too close"
		return
	out.body = body
	_set_motion(out, delta.normalized() * length)


static func _plan_landing(state: GameState, out: Plan, feet: Vector2, origin: Vector2, direction: Vector2, way: float,
		tile: Vector2i) -> void:
	var offset: Vector2 = feet - origin
	var found: bool = false
	var back: float = way
	while back >= 0.0 and way - back <= LANDING_GAP_PX and not found:
		out.landing = (origin + direction * back + offset).round()
		found = _has_room(state, out.landing)
		back -= _STEP_PX
	if not found:
		var best: float = INF
		for side: Vector2i in _NEIGHBOURS:
			var spot: Vector2 = WorldMap.tile_to_world(tile + side)
			var distance: float = spot.distance_to(feet)
			if distance < best and _has_room(state, spot) \
					and EnemyAI.has_line_of_sight(state, origin, Interaction.feet_center(spot)):
				best = distance
				out.landing = spot
				found = true
	if not found:
		out.reason = "no room to land there"
	elif out.landing.distance_to(feet) < MIN_PULL_PX:
		out.reason = "it is too close"
	else:
		_set_motion(out, out.landing - feet)


static func _set_motion(out: Plan, delta: Vector2) -> void:
	out.ticks = clampi(ceili(delta.length() / PULL_PX_PER_TICK), 2, MAX_PULL_TICKS)
	out.motion = delta / float(out.ticks)


static func _has_room(state: GameState, feet: Vector2) -> bool:
	return not Collision.is_box_blocked(state, feet + Vector2(0.0, 1.0), _ROOM)
