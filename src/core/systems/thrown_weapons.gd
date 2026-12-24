class_name ThrownWeapons
extends RefCounted
## Projectiles with a behaviour of their own (SPEC 11.7): EntityState.data has KEY_STYLE, the
## ItemDef.attack_style of the weapon; ProjectileSystem hands them to advance() every tick.
## def_id is the item that flies (bolts: the arrow). They belong to a player's side and never
## touch players, tamed animals or anything built, except that a bomb pushes everybody.
## Static; changes state.
##
## Extra data keys (besides those of ProjectileSystem):
## - bomb: KEY_FUSE ticks until it explodes, ProjectileSystem.KEY_BLAST_RADIUS, KEY_BLAST_TIER.
##   It flies over everything and lies still (velocity zero) once it has landed;
## - fireball: KEY_BLAST_RADIUS;
## - bolt, shards, star: KEY_PIERCE bodies it may still fly through, KEY_HIT_IDS already hit;
## - boomerang: KEY_BACK, KEY_TIME_LEFT, KEY_HIT_IDS (this way). It turns round at the end of
##   its range or at an obstacle, flies back to its thrower over everything, and is gone when
##   it is caught ("caught"), after BOOMERANG_TICKS ("lost") or without its thrower.
##
## Events: `projectile_spawned` (ProjectileSystem.spawned_event) with "style" and for a bomb
## "target" (where it lands) and "fuse" (ticks to the explosion); `boomerang_turned`
## {entity_id, position}; `projectile_removed` {entity_id, position, reason: "hit",
## "blocked", "range", "exploded", "caught", "lost"}; `explosion` (Blast).

const KEY_STYLE: String = "style"
const KEY_FUSE: String = "fuse"
const KEY_BLAST_TIER: String = "blast_tier"
const KEY_PIERCE: String = "pierce"
const KEY_HIT_IDS: String = "hit_ids"
const KEY_BACK: String = "back"
const KEY_TIME_LEFT: String = "time_left"

const BOMB_SPEED_PX: float = 180.0
const BOOMERANG_TICKS: int = 80
const BOOMERANG_CATCH_PX: float = 9.0
const PIERCE_ALL: int = 99
const _RADIUS_PX: float = 3.0


static func is_thrown(entity: EntityState) -> bool:
	return entity.data.has(KEY_STYLE)


static func style_of(entity: EntityState) -> StringName:
	return SerialUtil.to_string_name(entity.data.get(KEY_STYLE))


## The boomerang player `player_id` has in the air, or null. Pure.
static func boomerang_of(state: GameState, player_id: int) -> EntityState:
	for entity: EntityState in state.entities_of(EntityState.KIND_PROJECTILE):
		if style_of(entity) == ItemDef.STYLE_BOOMERANG \
				and ProjectileSystem.owner_of(entity) == player_id:
			return entity
	return null


static func spawned_event(entity: EntityState) -> GameEvent:
	var event: GameEvent = ProjectileSystem.spawned_event(entity)
	event.data["style"] = style_of(entity)
	if entity.data.has(KEY_FUSE):
		event.data["target"] = entity.position \
				+ entity.velocity.normalized() * ProjectileSystem.range_left_of(entity)
		event.data["fuse"] = SerialUtil.to_int(entity.data[KEY_FUSE], 0)
	return event


# --- Making them ------------------------------------------------------------------------

## A fireball or an ice shard of `weapon`.
static func shoot(state: GameState, player: PlayerState, weapon: Combat.Weapon, direction: Vector2) -> EntityState:
	var shot: EntityState = _make(state, player, weapon, direction, _speed_of(weapon), weapon.reach_px,
			float(Combat.attack_power(player, weapon)))
	if weapon.style() == ItemDef.STYLE_FIREBALL:
		shot.data[ProjectileSystem.KEY_BLAST_RADIUS] = weapon.def.blast_radius_px
	else:
		make_piercing(shot, weapon.style(), weapon.def.pierce)
	return shot


static func throw_bomb(state: GameState, player: PlayerState, weapon: Combat.Weapon, direction: Vector2,
		distance: float, fuse_ticks: int) -> EntityState:
	var bomb: EntityState = _make(state, player, weapon, direction, BOMB_SPEED_PX, distance,
			float(Combat.attack_power(player, weapon)))
	bomb.data[ProjectileSystem.KEY_BLAST_RADIUS] = weapon.def.blast_radius_px
	bomb.data[KEY_BLAST_TIER] = float(weapon.def.blast_tier)
	bomb.data[KEY_FUSE] = float(fuse_ticks)
	return bomb


static func throw_boomerang(state: GameState, player: PlayerState, weapon: Combat.Weapon,
		direction: Vector2) -> EntityState:
	var flyer: EntityState = _make(state, player, weapon, direction, _speed_of(weapon), weapon.reach_px,
			float(Combat.attack_power(player, weapon)))
	flyer.data[KEY_BACK] = false
	flyer.data[KEY_TIME_LEFT] = float(BOOMERANG_TICKS)
	flyer.data[KEY_HIT_IDS] = []
	return flyer


static func throw_star(state: GameState, player: PlayerState, weapon: Combat.Weapon, direction: Vector2,
		speed_px: float, range_px: float, power_factor: float) -> EntityState:
	var star: EntityState = _make(state, player, weapon, direction, speed_px, range_px,
			float(Combat.attack_power(player, weapon)) * power_factor)
	make_piercing(star, ItemDef.STYLE_STAR, PIERCE_ALL)
	return star


## Lets projectile `shot` fly on through `pierce` bodies (a crossbow bolt).
static func make_piercing(shot: EntityState, style: StringName, pierce: int) -> void:
	shot.data[KEY_STYLE] = String(style)
	shot.data[KEY_PIERCE] = float(pierce)
	shot.data[KEY_HIT_IDS] = []


static func _speed_of(weapon: Combat.Weapon) -> float:
	return weapon.def.projectile_speed_px if weapon.def.projectile_speed_px > 0.0 else Combat.PROJECTILE_SPEED_PX


static func _make(state: GameState, player: PlayerState, weapon: Combat.Weapon, direction: Vector2,
		speed_px: float, range_px: float, power: float) -> EntityState:
	var entity: EntityState = ProjectileSystem.spawn(state, ProjectileSystem.TEAM_PLAYER, player.id, weapon.item_id,
			Interaction.feet_center(player.position), direction, speed_px, range_px, roundi(power),
			Combat.player_crit_chance(player))
	entity.data[KEY_STYLE] = String(weapon.style())
	ProjectileSystem.set_effect(entity, weapon.effect, weapon.effect_chance, weapon.effect_ticks)
	return entity


# --- Whom they hit ----------------------------------------------------------------------

## Everything a player's weapon can hurt now: living enemies, then wild animals, none of them
## invulnerable, each kind in ascending id. Pure.
static func hittable(state: GameState) -> Array[EntityState]:
	var out: Array[EntityState] = []
	for enemy: EntityState in Enemies.living(state):
		if enemy.invulnerable_ticks <= 0:
			out.append(enemy)
	out.append_array(Animals.huntable(state))
	return out


## Hits an enemy or a wild animal: damage, then the effect. Changes state.
static func hit_body(state: GameState, attacker: int, body: EntityState, power: int, crit_chance: float, push: Vector2,
		factor: float = 1.0, effect: StringName = &"", effect_chance: float = 1.0, effect_ticks: int = 0) -> Array[GameEvent]:
	var by: int = attacker if state.players.has(attacker) else 0
	var events: Array[GameEvent] = []
	if body.kind == EntityState.KIND_ENEMY:
		events = Combat.hit_enemy(state, by, body, power, crit_chance, push, factor)
	else:
		events = Animals.hurt(state, by, body, roundi(float(power) * factor), crit_chance, push)
	events.append_array(StatusEffects.from_hit(state, body, events, effect, effect_chance, effect_ticks, by))
	return events


static func _hit_with(state: GameState, entity: EntityState, body: EntityState, push: Vector2) -> Array[GameEvent]:
	return hit_body(state, ProjectileSystem.owner_of(entity), body, ProjectileSystem.power_of(entity),
			ProjectileSystem.crit_chance_of(entity), push, 1.0,
			SerialUtil.to_string_name(entity.data.get(ProjectileSystem.KEY_EFFECT)),
			SerialUtil.to_float(entity.data.get(ProjectileSystem.KEY_EFFECT_CHANCE), 1.0),
			SerialUtil.to_int(entity.data.get(ProjectileSystem.KEY_EFFECT_TICKS), 0))


## The body of `bodies` that touches `p` and is not in `except` (nearest, then first), or null.
static func _touching(bodies: Array[EntityState], p: Vector2, except: Array) -> EntityState:
	var best: EntityState = null
	var best_distance: float = INF
	for body: EntityState in bodies:
		var distance: float = p.distance_to(Enemies.body_center(body))
		if distance <= body.radius + _RADIUS_PX and distance < best_distance and body.hp > 0 \
				and not except.has(float(body.id)):
			best = body
			best_distance = distance
	return best


# --- Flying -----------------------------------------------------------------------------

## One tick of `entity`. Changes state.
static func advance(state: GameState, entity: EntityState) -> Array[GameEvent]:
	match style_of(entity):
		ItemDef.STYLE_BOMB:
			return _advance_bomb(state, entity)
		ItemDef.STYLE_BOOMERANG:
			return _advance_boomerang(state, entity)
	return _advance_shot(state, entity)


static func _advance_bomb(state: GameState, entity: EntityState) -> Array[GameEvent]:
	var left: float = ProjectileSystem.range_left_of(entity)
	var speed: float = entity.velocity.length()
	if speed > 0.0:
		var way: float = clampf(left, 0.0, speed)
		entity.position += entity.velocity / speed * way
		left -= way
		entity.data[ProjectileSystem.KEY_RANGE_LEFT] = left
		if left <= 0.000001:
			entity.velocity = Vector2.ZERO
	var fuse: int = SerialUtil.to_int(entity.data.get(KEY_FUSE), 0) - 1
	entity.data[KEY_FUSE] = float(fuse)
	if fuse > 0:
		return [] as Array[GameEvent]
	var events: Array[GameEvent] = [remove(state, entity, "exploded")]
	events.append_array(Blast.bomb(state, ProjectileSystem.owner_of(entity), entity.position,
			_blast_radius(entity), ProjectileSystem.power_of(entity), SerialUtil.to_int(entity.data.get(KEY_BLAST_TIER), 0)))
	return events


## Fireballs, bolts, shards and stars.
static func _advance_shot(state: GameState, entity: EntityState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var speed: float = entity.velocity.length()
	var left: float = ProjectileSystem.range_left_of(entity)
	if not is_finite(speed) or speed <= 0.0 or not is_finite(left) or left <= 0.0:
		_end_shot(state, entity, "range", events)
		return events
	var dir: Vector2 = entity.velocity / speed
	var travel: float = minf(speed, left)
	var steps: int = maxi(1, ceili(travel / ProjectileSystem.SUBSTEP_PX))
	var start: Vector2 = entity.position
	var bodies: Array[EntityState] = ProjectileSystem.in_reach(hittable(state), start, travel)
	var explodes: bool = _blast_radius(entity) > 0.0
	var hit_ids: Array = SerialUtil.to_array(entity.data.get(KEY_HIT_IDS))
	for i: int in steps + 1:
		var p: Vector2 = start + dir * (travel * float(i) / float(steps))
		if ProjectileSystem.blocks_projectile(state, WorldMap.world_to_tile(p)):
			# An explosion happens in front of the obstacle, not in it.
			entity.position = p if not explodes or i == 0 else start + dir * (travel * float(i - 1) / float(steps))
			_end_shot(state, entity, "blocked", events)
			return events
		var body: EntityState = _touching(bodies, p, hit_ids)
		if body == null:
			continue
		entity.position = p
		if explodes:
			_end_shot(state, entity, "hit", events)
			return events
		events.append_array(_hit_with(state, entity, body, dir))
		hit_ids.append(float(body.id))
		var pierce: int = SerialUtil.to_int(entity.data.get(KEY_PIERCE), 0) - 1
		if pierce < 0:
			_end_shot(state, entity, "hit", events)
			return events
		entity.data[KEY_PIERCE] = float(pierce)
		entity.data[KEY_HIT_IDS] = hit_ids
	entity.position = start + dir * travel
	entity.data[ProjectileSystem.KEY_RANGE_LEFT] = left - travel
	if left - travel <= 0.000001:
		_end_shot(state, entity, "range", events)
	return events


static func _end_shot(state: GameState, entity: EntityState, reason: String, events: Array[GameEvent]) -> void:
	events.append(remove(state, entity, reason))
	var radius: float = _blast_radius(entity)
	if radius > 0.0:
		events.append_array(Blast.burst(state, ProjectileSystem.owner_of(entity), entity.position, radius,
				ProjectileSystem.power_of(entity), ProjectileSystem.crit_chance_of(entity),
				SerialUtil.to_string_name(entity.data.get(ProjectileSystem.KEY_EFFECT)),
				SerialUtil.to_int(entity.data.get(ProjectileSystem.KEY_EFFECT_TICKS), 0), style_of(entity)))


static func _advance_boomerang(state: GameState, entity: EntityState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var time_left: int = SerialUtil.to_int(entity.data.get(KEY_TIME_LEFT), 0) - 1
	entity.data[KEY_TIME_LEFT] = float(time_left)
	var owner: PlayerState = state.players.get(ProjectileSystem.owner_of(entity), null)
	var speed: float = entity.velocity.length()
	if time_left <= 0 or owner == null or owner.fainted or not is_finite(speed) or speed <= 0.0:
		events.append(remove(state, entity, "lost"))
		return events
	var back: bool = SerialUtil.to_bool(entity.data.get(KEY_BACK), false)
	var hand: Vector2 = Interaction.feet_center(owner.position)
	var travel: float = speed
	if back:
		var to_hand: Vector2 = hand - entity.position
		travel = minf(speed, to_hand.length())
		if to_hand.length() > 0.001:
			entity.velocity = to_hand.normalized() * speed
			entity.facing = Combat.cardinal(to_hand)
	else:
		travel = minf(speed, ProjectileSystem.range_left_of(entity))
	var dir: Vector2 = entity.velocity / speed
	var steps: int = maxi(1, ceili(travel / ProjectileSystem.SUBSTEP_PX))
	var start: Vector2 = entity.position
	var bodies: Array[EntityState] = ProjectileSystem.in_reach(hittable(state), start, travel)
	var hit_ids: Array = SerialUtil.to_array(entity.data.get(KEY_HIT_IDS))
	var turns: bool = false
	for i: int in steps + 1:
		var p: Vector2 = start + dir * (travel * float(i) / float(steps))
		if not back and ProjectileSystem.blocks_projectile(state, WorldMap.world_to_tile(p)):
			turns = true
			break
		entity.position = p
		var body: EntityState = _touching(bodies, p, hit_ids)
		if body != null:
			events.append_array(_hit_with(state, entity, body, dir))
			hit_ids.append(float(body.id))
	entity.data[KEY_HIT_IDS] = hit_ids
	if back:
		if entity.position.distance_to(hand) <= BOOMERANG_CATCH_PX:
			events.append(remove(state, entity, "caught"))
		return events
	var left: float = ProjectileSystem.range_left_of(entity) - travel
	entity.data[ProjectileSystem.KEY_RANGE_LEFT] = maxf(left, 0.0)
	if turns or left <= 0.000001:
		entity.data[KEY_BACK] = true
		entity.data[KEY_HIT_IDS] = []
		events.append(GameEvent.new(&"boomerang_turned",
				{"entity_id": entity.id, "position": entity.position}, owner.id))
	return events


static func _blast_radius(entity: EntityState) -> float:
	var radius: float = SerialUtil.to_float(entity.data.get(ProjectileSystem.KEY_BLAST_RADIUS), 0.0)
	return radius if is_finite(radius) else 0.0


## Takes `entity` off the map: `projectile_removed`. Changes state.
static func remove(state: GameState, entity: EntityState, reason: String) -> GameEvent:
	state.entities.erase(entity.id)
	return GameEvent.new(&"projectile_removed", {"entity_id": entity.id, "position": entity.position,
			"reason": reason}, ProjectileSystem.owner_of(entity))
