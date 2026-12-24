class_name SpawnSystem
extends System
## Enemy spawning and despawning around the players (SPEC 4.2, 4.3, 4.9). Randomness
## only from the RNG stream RNG_STREAM (`spawn`). Runs after EnemyAISystem, so a new
## enemy acts from the next tick on.
##
## Every tick: the lair bosses check (LairBoss.check_spawn; independent of the switch
## below). When WorldState.enemy_spawning is on, every INTERVAL_TICKS ticks (first at
## tick INTERVAL_TICKS - 1, so a new game starts calm):
## 1. Despawn: every living enemy except the lair bosses whose feet are farther than
##    DESPAWN_DISTANCE_TILES from every player and that was not hit in the last
##    RECENT_HIT_TICKS ticks (EnemyAI.hit_tick_of) is removed: `enemy_despawned`
##    {entity_id, def_id, reason: "far"}.
## 2. For each valid player (not fainted) in ascending id: the budget is the living
##    enemies within CAP_RADIUS_TILES of its feet; below the cap (DAY_CAP, NIGHT_CAP at
##    night: ClockState.is_night) it makes one attempt: a random tile at
##    MIN..MAX_DISTANCE_TILES from its feet (off-screen: the view shows 30 x 17 tiles).
##    The attempt fails unless the tile passes is_spawn_tile() and some kind can spawn
##    there (pick_def(): weights EnemyDef.spawn_weights for the tile's difficulty ring,
##    only kinds whose biomes contain the tile's terrain, night-only kinds only at
##    night; a lair boss never). Then a pack of pack_min..pack_max (at most the room
##    left under the cap): the first on that tile, the others on tiles from
##    PACK_OFFSETS (from a random start) that pass the same rules. Each enemy stands
##    centred on its tile (LairBoss.feet_on_tile), gets its AI home there and, in a
##    pack of 2+, the pack id = the first member's entity id. `enemy_spawned`
##    {entity_id, def_id, position, pack} per enemy.
##
## is_spawn_tile(): in the map, the def's box free there (Collision.is_box_blocked:
## land, no blocking node or structure, no footprint), at least MIN_DISTANCE_TILES
## from every player's feet, not in a safe zone (in_safe_zone), and not inside a closed
## room (Enclosure.is_enclosed; cached for the attempt, as structures only change
## between steps).
##
## Safe zones (decision for a safe-ish start): no spawns within SPAWN_POINT_SAFE_TILES
## of the world spawn tile or of any player's spawn point (bed), within
## FIRST_DAY_SAFE_TILES of the world spawn tile during day 1 (until the first 05:00),
## or within DWELLING_CLEARANCE_TILES of an NPC dwelling, a lair or the dragon's arena (keeps NPCs safe
## and the boss arena clear). Enemies may still walk into them. During a blood moon spawn points
## are not safe.
##
## A new enemy may be an elite (Elites.roll).

const RNG_STREAM: StringName = &"spawn"

const INTERVAL_TICKS: int = 40
## Covers the spawn band, pack offsets and wandering (20 + 2 + 3 tiles), so everything
## spawned around a player counts toward its cap.
const CAP_RADIUS_TILES: float = 25.0
const DAY_CAP: int = 6
const NIGHT_CAP: int = 10
const MIN_DISTANCE_TILES: float = 14.0
const MAX_DISTANCE_TILES: float = 20.0
const DESPAWN_DISTANCE_TILES: float = 32.0
## 30 s.
const RECENT_HIT_TICKS: int = 600
const SPAWN_POINT_SAFE_TILES: float = 8.0
const FIRST_DAY_SAFE_TILES: float = 16.0
const DWELLING_CLEARANCE_TILES: float = 8.0
## Tiles around the first member where the rest of a pack may stand.
const PACK_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1),
	Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(0, -2),
]

const _TILE: float = float(WorldMap.TILE_SIZE)


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = LairBoss.check_spawn(state)
	if not state.world.enemy_spawning or state.world.map == null:
		return events
	if (state.tick + 1) % INTERVAL_TICKS != 0:
		return events
	events.append_array(despawn_far(state))
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		var player: PlayerState = state.players[player_id]
		if EnemyAI.is_valid_target(player):
			events.append_array(attempt(state, player, state.rng.stream(RNG_STREAM)))
	return events


## `enemy_spawned` {entity_id, def_id, position, pack, elite (Elites.IDS or &"")} (global).
static func spawned_event(entity: EntityState) -> GameEvent:
	return GameEvent.new(&"enemy_spawned", {"entity_id": entity.id, "def_id": entity.def_id,
			"position": entity.position, "pack": EnemyAI.pack_of(entity), "elite": Elites.power_of(entity)})


## Rule 1 of the class comment. Changes state.
static func despawn_far(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var radius: float = DESPAWN_DISTANCE_TILES * _TILE
	for enemy: EntityState in Enemies.living(state):
		if LairBoss.is_boss(enemy):
			continue
		var hit_tick: int = EnemyAI.hit_tick_of(enemy)
		if hit_tick >= 0 and state.tick - hit_tick < RECENT_HIT_TICKS:
			continue
		var near: bool = false
		for player_id: int in state.players:
			if state.players[player_id].position.distance_to(enemy.position) <= radius:
				near = true
				break
		if not near:
			events.append(Enemies.despawn(state, enemy, Enemies.DESPAWN_FAR))
	return events


## Living enemies with their feet within CAP_RADIUS_TILES of `pos`.
static func count_near(state: GameState, pos: Vector2) -> int:
	var radius: float = CAP_RADIUS_TILES * _TILE
	var count: int = 0
	for entity_id: int in state.entities:
		var e: EntityState = state.entities[entity_id]
		if e.kind == EntityState.KIND_ENEMY and e.hp > 0 and e.position.distance_to(pos) <= radius:
			count += 1
	return count


## The enemy cap around a player now: Difficulty.cap, twice as many during a blood moon.
static func cap(state: GameState) -> int:
	var normal: int = NIGHT_CAP if state.clock.is_night() else DAY_CAP
	if state.world.events.moon_active:
		normal *= BloodMoon.CAP_FACTOR
	return Difficulty.cap(state, normal)


## One spawn attempt around `player` (rule 2 of the class comment). Changes state.
static func attempt(state: GameState, player: PlayerState, rng: RandomNumberGenerator) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var room: int = cap(state) - count_near(state, player.position)
	if state.world.events.moon_active:
		room = mini(room, BloodMoon.max_living(state) - Enemies.living(state).size())
	if room <= 0:
		return events
	var angle: float = rng.randf() * TAU
	var distance: float = rng.randf_range(MIN_DISTANCE_TILES, MAX_DISTANCE_TILES) * _TILE
	var tile: Vector2i = WorldMap.world_to_tile(player.position + Vector2.from_angle(angle) * distance)
	if not state.world.map.in_bounds(tile):
		return events
	var def: EnemyDef = pick_def(state, tile, rng)
	if def == null:
		return events
	var enclosed: Dictionary[Vector2i, bool] = {}
	if not is_spawn_tile(state, def, tile, enclosed):
		return events
	var tiles: Array[Vector2i] = [tile]
	var size: int = mini(rng.randi_range(def.pack_min, def.pack_max), room)
	var start: int = rng.randi_range(0, PACK_OFFSETS.size() - 1)
	for k: int in PACK_OFFSETS.size():
		if tiles.size() >= size:
			break
		var other: Vector2i = tile + PACK_OFFSETS[(start + k) % PACK_OFFSETS.size()]
		if state.world.map.in_bounds(other) and is_spawn_tile(state, def, other, enclosed):
			tiles.append(other)
	var pack: int = state.next_entity_id if tiles.size() > 1 else 0
	var box: Vector2 = Enemies.box_for_radius(def.body_radius_px)
	for t: Vector2i in tiles:
		var pos: Vector2 = LairBoss.feet_on_tile(t, box)
		var enemy: EntityState = Enemies.spawn(state, def.id, pos)
		if enemy == null:
			continue
		EnemyAI.init_ai(enemy, pos, pack, rng, state.tick)
		Elites.roll(state, enemy)
		events.append(spawned_event(enemy))
	return events


## The kind to spawn on `tile`, picked by weight (see the class comment); null when no
## kind can spawn there. `farther` rings are added to the ring (a blood moon's waves). Draws one
## number from `rng` when there is a candidate.
static func pick_def(state: GameState, tile: Vector2i, rng: RandomNumberGenerator, farther: int = 0) -> EnemyDef:
	var terrain: int = state.world.terrain_at(tile)
	var ring: int = mini(state.world.map.ring_at(tile) + farther, EnemyDef.RING_COUNT - 1)
	var night: bool = state.clock.is_night()
	var candidates: Array[EnemyDef] = []
	var weights: Array[float] = []
	var total: float = 0.0
	for id: StringName in ContentDB.enemy_ids():
		var def: EnemyDef = ContentDB.enemy(id)
		if def == null or def.lair_boss or (def.night_only and not night) or not def.biome_ids.has(terrain):
			continue
		var weight: float = def.spawn_weight(ring)
		if weight <= 0.0:
			continue
		candidates.append(def)
		weights.append(weight)
		total += weight
	if candidates.is_empty():
		return null
	var roll: float = rng.randf() * total
	for i: int in candidates.size():
		roll -= weights[i]
		if roll < 0.0:
			return candidates[i]
	return candidates[candidates.size() - 1]


## True when an enemy of `def` may spawn on `tile` (see the class comment). `enclosed`
## caches Enclosure results for one attempt. Pure apart from the cache.
static func is_spawn_tile(state: GameState, def: EnemyDef, tile: Vector2i,
		enclosed: Dictionary[Vector2i, bool]) -> bool:
	var map: WorldMap = state.world.map
	if map == null or not map.in_bounds(tile) or not def.biome_ids.has(state.world.terrain_at(tile)):
		return false
	var box: Vector2 = Enemies.box_for_radius(def.body_radius_px)
	if Collision.is_box_blocked(state, LairBoss.feet_on_tile(tile, box), box):
		return false
	var center: Vector2 = WorldMap.tile_to_world(tile)
	var min_distance: float = MIN_DISTANCE_TILES * _TILE
	for player_id: int in state.players:
		if state.players[player_id].position.distance_to(center) < min_distance:
			return false
	if in_safe_zone(state, tile):
		return false
	if not enclosed.has(tile):
		enclosed[tile] = Enclosure.is_enclosed(state, tile)
	return not enclosed[tile]


## True when `tile` lies in a safe zone (see the class comment). Pure.
static func in_safe_zone(state: GameState, tile: Vector2i) -> bool:
	var map: WorldMap = state.world.map
	var center: Vector2 = WorldMap.tile_to_world(tile)
	var spawn: Vector2 = WorldMap.tile_to_world(map.spawn_tile)
	var spawn_safe: float = SPAWN_POINT_SAFE_TILES
	if state.clock.day == ClockState.START_DAY:
		spawn_safe = maxf(spawn_safe, FIRST_DAY_SAFE_TILES)
	var moon: bool = state.world.events.moon_active
	if not moon and center.distance_to(spawn) < spawn_safe * _TILE:
		return true
	for player_id: int in state.players:
		if not moon and state.players[player_id].spawn_point.distance_to(center) < SPAWN_POINT_SAFE_TILES * _TILE:
			return true
	var footprints: Array[Rect2i] = []
	footprints.assign(map.dwellings.values())
	footprints.append_array(map.lairs.values())
	if map.lairs.has(WorldGen.LAIR_DRAGON_NEST):
		footprints.append(EmberWastes.arena_rect(map.lairs[WorldGen.LAIR_DRAGON_NEST]))
	for rect: Rect2i in footprints:
		if _tile_distance_to_rect(tile, rect) < DWELLING_CLEARANCE_TILES:
			return true
	return false


## Distance in tiles from `tile` to the nearest tile of `rect` (0 inside).
static func _tile_distance_to_rect(tile: Vector2i, rect: Rect2i) -> float:
	var nearest: Vector2i = Vector2i(clampi(tile.x, rect.position.x, rect.end.x - 1),
			clampi(tile.y, rect.position.y, rect.end.y - 1))
	return Vector2(tile - nearest).length()
