class_name LairBoss
extends RefCounted
## The bosses of the lairs (SPEC 4.9, 10.2). Each lair on the map (WorldMap.lairs) has the
## boss whose EnemyDef.lair is its id: the forest troll at "lair", the yeti at "ice_cave", the
## dragon at "dragon_nest" (its fight: DragonSystem).
## Static; SpawnSystem calls check_spawn() every tick, Combat.kill_enemy() calls
## on_killed().
##
## - Spawns when the lair's boss may be there (may_appear(): never defeated, or back),
##   none is alive, and a valid player (not fainted) has its feet within
##   SPAWN_RADIUS_TILES tiles of the lair centre (the dragon: of the middle of its arena,
##   where it appears). It stands at spawn_position() (the lair
##   entrance, else the nearest free spot around the lair), which is its AI home;
##   `enemy_spawned`. It is never despawned for distance, so it stays until killed.
## - Leashed: its AI gives up beyond EnemyAI.BOSS_LEASH_PX from home and walks back.
## - Two attack patterns each (EnemyDef.attacks, used in turn by the AI). The troll:
##   "smash": a slow overhead smash, melee arc 120 degrees in front, range 28 px,
##             24-tick wind-up (views: raise the club toward ai.aim; dodge sideways or
##             back);
##   "slam":   a ground slam hitting every player within 40 px all around it (arc
##             360), 36-tick wind-up, 1.5 x power (views: crouch and show the circle on
##             the ground; dodge out of the circle or through it with i-frames).
##   The yeti:
##   "slam":    the same kind of circle, 48 px, 32-tick wind-up, 1.4 x power;
##   "boulder": throws an ice_boulder projectile up to 144 px, 22-tick wind-up.
## - Death: its loot and XP (big) like any enemy (Combat.kill_enemy), then
##   its id goes into WorldState.defeated_bosses and `boss_defeated` {def_id, entity_id}.
## - Most never come back. One with EnemyDef.returns_after_days (the dragon) is back after
##   that many in-game days (WorldState.boss_returns), as soon as no player is within the
##   distance at which it would appear: `boss_returned` {def_id} (global). It is then met and
##   fought like the first time, with all its loot; it stays in defeated_bosses, so quests,
##   the map and what people say about the deed do not change.

const SPAWN_RADIUS_TILES: float = 12.0
## Rings of tiles around the lair searched for a free spawn spot.
const SEARCH_RINGS: int = 4

const _TILE: float = float(WorldMap.TILE_SIZE)


## The boss of lair `lair_id`, or null when it has none.
static func boss_def(lair_id: StringName) -> EnemyDef:
	for id: StringName in ContentDB.enemy_ids():
		var def: EnemyDef = ContentDB.enemy(id)
		if def != null and def.lair_boss and def.lair == lair_id:
			return def
	return null


static func is_boss(entity: EntityState) -> bool:
	var def: EnemyDef = Enemies.def_of(entity)
	return def != null and def.lair_boss


## The living boss of kind `def_id` on the map, or null.
static func living_boss(state: GameState, def_id: StringName) -> EntityState:
	if not state.enemy_kinds().has(def_id):
		return null
	for enemy: EntityState in Enemies.living(state):
		if enemy.def_id == def_id:
			return enemy
	return null


## True when the map has lair `lair_id`.
static func has_lair(state: GameState, lair_id: StringName) -> bool:
	var map: WorldMap = state.world.map
	return map != null and map.lair_rect(lair_id).has_area()


## Pixel centre of the footprint of lair `lair_id`.
static func lair_center(state: GameState, lair_id: StringName) -> Vector2:
	var lair: Rect2i = state.world.map.lair_rect(lair_id)
	return Vector2(lair.position) * _TILE + Vector2(lair.size) * _TILE * 0.5


## Middle of the ground its boss fights on: the open floor of the dragon's arena, else
## lair_center(). The boss appears when a player comes near it.
static func home_center(state: GameState, lair_id: StringName) -> Vector2:
	if lair_id != WorldGen.LAIR_DRAGON_NEST:
		return lair_center(state, lair_id)
	var ground: Rect2i = EmberWastes.arena_floor(state.world.map.lair_rect(lair_id))
	return (Vector2(ground.position) + Vector2(ground.size) * 0.5) * _TILE


## Feet position for a body of `box` standing centred on `tile`.
static func feet_on_tile(tile: Vector2i, box: Vector2) -> Vector2:
	return WorldMap.tile_to_world(tile) + Vector2(0.0, box.y * 0.5)


## Where boss `def` spawns: centred on the entrance tile of its lair when its box is free
## there, else on the first free tile of the rings around the lair (nearest ring first,
## row by row); Vector2.INF when nothing is free.
static func spawn_position(state: GameState, def: EnemyDef) -> Vector2:
	var lair: Rect2i = state.world.map.lair_rect(def.lair)
	var box: Vector2 = Enemies.box_for_radius(def.body_radius_px)
	if def.lair == WorldGen.LAIR_DRAGON_NEST:
		var floor_center: Vector2 = home_center(state, def.lair)
		if not Collision.is_box_blocked(state, floor_center, box):
			return floor_center
	var entrance: Vector2 = feet_on_tile(WorldMap.entrance_tile(lair), box)
	if not Collision.is_box_blocked(state, entrance, box):
		return entrance
	for ring: int in range(1, SEARCH_RINGS + 1):
		var rect: Rect2i = lair.grow(ring)
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				if x != rect.position.x and x != rect.end.x - 1 and y != rect.position.y and y != rect.end.y - 1:
					continue
				var pos: Vector2 = feet_on_tile(Vector2i(x, y), box)
				if not Collision.is_box_blocked(state, pos, box):
					return pos
	return Vector2.INF


## True when boss `def` was defeated and is at its lair again.
static func is_back(state: GameState, def: EnemyDef) -> bool:
	return def != null and def.returns_after_days > 0 and state.world.is_boss_defeated(def.id) \
			and not state.world.boss_returns.has(def.id)


## True when boss `def` waits at its lair: never defeated, or back.
static func may_appear(state: GameState, def: EnemyDef) -> bool:
	return not state.world.is_boss_defeated(def.id) or is_back(state, def)


## Lets the bosses whose days are over come back (class comment). Changes state.
static func _check_returns(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if state.world.boss_returns.is_empty():
		return events
	var now: int = state.clock.total_ticks()
	for lair_id: StringName in WorldGen.LAIR_IDS:
		var def: EnemyDef = boss_def(lair_id)
		if def == null or state.world.boss_returns.get(def.id, now + 1) > now:
			continue
		if has_lair(state, lair_id) and _player_near(state, home_center(state, lair_id)):
			continue
		state.world.boss_returns.erase(def.id)
		events.append(GameEvent.new(&"boss_returned", {"def_id": def.id}))
	return events


## Spawns every boss the rules of the class comment allow. Returns the events. Changes
## state.
static func check_spawn(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if state.world.map == null:
		return events
	events.append_array(_check_returns(state))
	for lair_id: StringName in WorldGen.LAIR_IDS:
		if not state.world.map.lairs.has(lair_id) or _is_far(state, state.world.map.lairs[lair_id]) \
				or not has_lair(state, lair_id) or not _player_near(state, home_center(state, lair_id)):
			continue
		var def: EnemyDef = boss_def(lair_id)
		if def == null or not may_appear(state, def) or living_boss(state, def.id) != null:
			continue
		var pos: Vector2 = spawn_position(state, def)
		if not pos.is_finite():
			continue
		var boss: EntityState = Enemies.spawn(state, def.id, pos)
		EnemyAI.init_ai(boss, pos, 0, state.rng.stream(SpawnSystem.RNG_STREAM), state.tick)
		events.append(SpawnSystem.spawned_event(boss))
	return events


## True when every player is far beyond the reach of _player_near() for the lair on `lair`,
## wherever around it its boss waits: the quick answer of nearly every tick.
static func _is_far(state: GameState, lair: Rect2i) -> bool:
	var corner: Vector2 = Vector2(lair.position) * _TILE
	for player_id: int in state.players:
		if state.players[player_id].position.distance_to(corner) <= SPAWN_RADIUS_TILES * _TILE * 5.0:
			return false
	return true


## True when a valid player's feet are within SPAWN_RADIUS_TILES tiles of `center`.
static func _player_near(state: GameState, center: Vector2) -> bool:
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if EnemyAI.is_valid_target(player) and player.position.distance_to(center) <= SPAWN_RADIUS_TILES * _TILE:
			return true
	return false


## Boss `def` is defeated now, and back after its days if it is one that returns. Changes state.
static func mark_defeated(state: GameState, def: EnemyDef) -> void:
	state.world.defeated_bosses[def.id] = true
	if def.returns_after_days > 0:
		state.world.boss_returns[def.id] = state.clock.total_ticks() + def.returns_after_days * ClockState.TICKS_PER_DAY


## Called by Combat.kill_enemy for every killed enemy: for a boss, marks it defeated and
## returns `boss_defeated` {def_id, entity_id} (global). Changes state.
static func on_killed(state: GameState, enemy: EntityState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not is_boss(enemy):
		return events
	mark_defeated(state, Enemies.def_of(enemy))
	events.append(GameEvent.new(&"boss_defeated", {"def_id": enemy.def_id, "entity_id": enemy.id}))
	return events
