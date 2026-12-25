class_name Strikes
extends System
## Things that land in a marked circle a moment after the mark: lightning, meteors and the
## blast of an explosive elite (SPEC 11.7). mark() announces one, tick() lets those that are
## due land. The marks are WorldEvents.strikes.
##
## Events: `danger_area` when it is marked (the same event as for the dragon's attacks:
## entity_id 0, attack_id = the kind, shape circle, position, radius, ticks until it lands),
## `strike_landed` {kind, position, radius} when it lands (a meteor and a blast also `explosion`
## {position, radius, source: shower / elite}), then what it does:
## - it hits every player, enemy and wild animal whose body touches the circle; never what was
##   built, NPCs or anybody's pets;
## - lightning: x StatusEffects.damage_factor (wet = double), stuns for STUN_TICKS, spares who
##   is under shelter, and splits a tree it hits (split_tree());
## - meteor: pushes far, and leaves a `meteor_rock` (Meteors.leave_rock());
## - blast: enemies killed by it count for player `by`.
## In a peaceful world (Difficulty) none of them hurts anybody.

const LIGHTNING: StringName = &"lightning"
const METEOR: StringName = &"meteor"
const BLAST: StringName = &"blast"
const KINDS: Array[StringName] = [LIGHTNING, METEOR, BLAST]

## `explosion` (the event of Blast) comes with these too, with this source.
const EXPLOSION_SOURCES: Dictionary[StringName, StringName] = {METEOR: &"shower", BLAST: &"elite"}

const LIGHTNING_RADIUS_PX: float = 24.0
const LIGHTNING_TICKS: int = 20
const LIGHTNING_POWER: int = 18
## A strike hits enemies and animals with its power x this.
const BEAST_FACTOR: float = 2.0
## 1 s.
const STUN_TICKS: int = 20
## A meteor pushes this many times as hard and as long as a normal hit.
const METEOR_PUSH: int = 3


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var marks: Array[Dictionary] = state.world.events.strikes
	if marks.is_empty():
		return events
	var due: Array[Dictionary] = []
	var waiting: Array[Dictionary] = []
	for strike: Dictionary in marks:
		if state.tick >= int(strike["tick"]):
			due.append(strike)
		else:
			waiting.append(strike)
	if due.is_empty():
		return events
	# Set before they land: a blast can kill another explosive one, which marks the next.
	state.world.events.strikes = waiting
	for strike: Dictionary in due:
		_land(state, strike, events)
	return events


## Marks the circle `radius` px around `position` in which something of `kind` lands in
## `ticks` ticks with attack power `power`, for player `by` (0 = nobody). Changes state.
static func mark(state: GameState, kind: StringName, position: Vector2, radius: float, ticks: int, power: int,
		by: int = 0) -> GameEvent:
	state.world.events.strikes.append(WorldEvents.make_strike(kind, position, radius, state.tick + ticks, power, by))
	return GameEvent.new(&"danger_area", {
		"entity_id": 0, "attack_id": kind, "shape": &"circle", "position": position, "radius": radius,
		"direction": Vector2.ZERO, "arc_degrees": 360.0, "ticks": ticks, "anchored": false,
	})


## Splits the living tree on `tile`: its wood lies around the stump. `node_depleted` {tile,
## node_id, depleted_to} (global) and `tree_split` {tile, node_id}; nothing when there is no
## tree. Changes state.
static func split_tree(state: GameState, tile: Vector2i, rng: RandomNumberGenerator) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var node_id: StringName = state.world.live_node_at(tile)
	if not is_tree(node_id):
		return events
	var node: NodeDef = ContentDB.node(node_id)
	state.world.set_node_entry(tile, WorldState.make_node_entry(node.base_hits, true,
			state.clock.total_ticks() + roundi(node.regrow_days * ClockState.TICKS_PER_DAY)))
	for drop: Array in Gathering.roll_drop_list(node.drops, rng):
		var item_id: StringName = drop[0]
		var count: int = drop[1]
		GroundItems.spawn(state, item_id, count, WorldMap.tile_to_world(tile))
	events.append(GameEvent.new(&"node_depleted", {"tile": tile, "node_id": node_id, "depleted_to": node.depleted_to}))
	events.append(GameEvent.new(&"tree_split", {"tile": tile, "node_id": node_id}))
	return events


static func is_tree(node_id: StringName) -> bool:
	var node: NodeDef = null if node_id.is_empty() else ContentDB.node(node_id)
	return node != null and node.depleted_to == NodeDef.DEPLETED_STUMP


## True when `tile` is within `tiles` tiles of a house of an NPC, or of a lair with `lairs`.
static func is_near_building(state: GameState, tile: Vector2i, tiles: int, lairs: bool = false) -> bool:
	var map: WorldMap = state.world.map
	var rects: Array[Rect2i] = []
	rects.assign(map.dwellings.values())
	if lairs:
		rects.append_array(map.lairs.values())
	for rect: Rect2i in rects:
		if rect.grow(tiles).has_point(tile):
			return true
	return false


func _land(state: GameState, strike: Dictionary, events: Array[GameEvent]) -> void:
	var kind: StringName = strike["kind"]
	var position: Vector2 = strike["position"]
	var radius: float = strike["radius"]
	events.append(GameEvent.new(&"strike_landed", {"kind": kind, "position": position, "radius": radius}))
	if EXPLOSION_SOURCES.has(kind):
		events.append(GameEvent.new(&"explosion", {"position": position, "radius": radius, "source": EXPLOSION_SOURCES[kind]}))
	if not Difficulty.is_peaceful(state):
		_hurt(state, kind, position, radius, strike["power"], strike["by"], events)
	if kind == LIGHTNING:
		events.append_array(split_tree(state, WorldMap.world_to_tile(position), state.rng.stream(WeatherSystem.RNG_STREAM)))
	elif kind == METEOR:
		events.append_array(Meteors.leave_rock(state, WorldMap.world_to_tile(position)))


func _hurt(state: GameState, kind: StringName, position: Vector2, radius: float, power: int, by: int,
		events: Array[GameEvent]) -> void:
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		var player: PlayerState = state.players[player_id]
		var center: Vector2 = EnemyAI.player_center(player)
		if not EnemyAI.is_valid_target(player) or center.distance_to(position) > radius + Combat.PLAYER_BODY_RADIUS_PX \
				or _is_spared(state, kind, center):
			continue
		var defense: int = Combat.defense_of(player)
		var raw: int = power
		if kind == LIGHTNING:
			raw = defense + roundi(float(maxi(power - defense, 1)) \
					* StatusEffects.damage_factor(player, StatusEffects.DAMAGE_LIGHTNING))
		var hit: Array[GameEvent] = Combat.damage_player(state, player_id, raw, position)
		events.append_array(hit)
		if hit.is_empty() or not EnemyAI.is_valid_target(player):
			continue
		if kind == LIGHTNING:
			events.append_array(StatusEffects.apply(player, StatusEffects.STUNNED, STUN_TICKS))
		elif kind == METEOR and player.forced_ticks_left > 0:
			Motion.start(player, player.forced_motion * float(METEOR_PUSH), Motion.KNOCKBACK_TICKS * METEOR_PUSH)
	var beast_power: int = roundi(float(power) * BEAST_FACTOR)
	for enemy: EntityState in Enemies.living(state):
		var center: Vector2 = Enemies.body_center(enemy)
		if center.distance_to(position) > radius + enemy.radius or _is_spared(state, kind, center):
			continue
		var factor: float = StatusEffects.damage_factor(enemy, StatusEffects.DAMAGE_LIGHTNING) if kind == LIGHTNING else 1.0
		var hit: Array[GameEvent] = Combat.hit_enemy(state, by, enemy, beast_power, 0.0, center - position, factor)
		events.append_array(hit)
		if kind == LIGHTNING and not hit.is_empty() and enemy.hp > 0:
			events.append_array(StatusEffects.apply(enemy, StatusEffects.STUNNED, STUN_TICKS))
	for animal: EntityState in Animals.huntable(state):
		var center: Vector2 = Enemies.body_center(animal)
		if animal.hp > 0 and center.distance_to(position) <= radius + animal.radius and not _is_spared(state, kind, center):
			var factor: float = StatusEffects.damage_factor(animal, StatusEffects.DAMAGE_LIGHTNING) if kind == LIGHTNING else 1.0
			events.append_array(Animals.hurt(state, by, animal, roundi(float(beast_power) * factor), 0.0, center - position))


## Lightning does nothing to who is under a roof or in a room.
static func _is_spared(state: GameState, kind: StringName, center: Vector2) -> bool:
	return kind == LIGHTNING and Weather.is_sheltered(state, WorldMap.world_to_tile(center))
