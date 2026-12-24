extends TestCase
## SpawnSystem (task 15b): distance band, biomes, closed rooms, dwellings, safe zones,
## night-only kinds, caps, despawning, determinism with spawning and AI on.

const SIZE: int = 64
const PLAYER_TILE: Vector2i = Vector2i(32, 32)

var _state: GameState
var _player: PlayerState
var _rng: RandomNumberGenerator


func before_each() -> void:
	_state = MapFixture.grass_state(SIZE, SIZE, 5)
	_state.world.enemy_spawning = true
	_state.world.map.spawn_tile = Vector2i(2, 2)
	_state.clock.day = 2
	_player = MapFixture.add_player(_state, WorldMap.tile_to_world(PLAYER_TILE))
	_rng = _state.rng.stream(SpawnSystem.RNG_STREAM)


## Runs `n` attempts; returns the spawned enemies (removed again when `remove`, so the
## cap never stops the attempts).
func _attempts(n: int, remove: bool = true) -> Array[EntityState]:
	var out: Array[EntityState] = []
	for i: int in n:
		for e: GameEvent in SpawnSystem.attempt(_state, _player, _rng):
			assert_eq(e.type, &"enemy_spawned")
			var enemy: EntityState = _state.entities[e.data["entity_id"]]
			out.append(enemy)
			if remove:
				_state.entities.erase(enemy.id)
	return out


func _tile_of(e: EntityState) -> Vector2i:
	return WorldMap.world_to_tile(e.position)


func _tile_distance(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a - b).length()


func test_spawns_off_screen_in_the_distance_band() -> void:
	var spawned: Array[EntityState] = _attempts(150)
	assert_true(spawned.size() > 30, "spawns: %d" % spawned.size())
	for e: EntityState in spawned:
		var d: float = WorldMap.tile_to_world(_tile_of(e)).distance_to(_player.position) / 16.0
		assert_true(d >= SpawnSystem.MIN_DISTANCE_TILES and d <= SpawnSystem.MAX_DISTANCE_TILES + 2.9,
				"distance %s tiles" % d)
		assert_eq(e.def_id, &"slime", "ring 0 grass by day: slimes")
		# A giant (Elites) has grown where it stood.
		var box: Vector2 = Enemies.box_for_radius(ContentDB.enemy(e.def_id).body_radius_px)
		assert_eq(e.position, LairBoss.feet_on_tile(_tile_of(e), box), "centred on its tile")
		assert_true(EnemyAI.has_ai(e), "AI memory from the start")
		assert_eq(EnemyAI.home_of(e), e.position, "home where it spawned")


func test_packs_share_a_pack_id() -> void:
	_state.world.map.ring.fill(2)
	var packs: Dictionary[int, int] = {}
	var wolves: int = 0
	var lone_wolves: int = 0
	for e: EntityState in _attempts(200):
		var pack: int = EnemyAI.pack_of(e)
		if e.def_id == &"wolf":
			wolves += 1
			if pack == 0:
				lone_wolves += 1
		if pack != 0:
			packs[pack] = packs.get(pack, 0) + 1
	assert_false(packs.is_empty(), "packs spawned")
	for pack: int in packs:
		assert_true(packs[pack] >= 2 and packs[pack] <= 3, "pack size %d" % packs[pack])
	# A member whose tile fails the rules is left out, so a wolf can come alone.
	assert_true(wolves > 0 and lone_wolves * 4 < wolves, "wolves mostly in packs: %d of %d alone" % [lone_wolves, wolves])


func test_only_on_the_kinds_biomes() -> void:
	for y: int in SIZE:
		for x: int in range(0, 32):
			_state.world.map.terrain[_state.world.map.index_of(Vector2i(x, y))] = Terrain.SAND
	var spawned: Array[EntityState] = _attempts(150)
	assert_true(spawned.size() > 10)
	for e: EntityState in spawned:
		for tile: Vector2i in Collision.tiles_under(e.position, Enemies.box_of(e)):
			assert_eq(_state.world.terrain_at(tile), Terrain.GRASS, "never on sand")
	var slime: EnemyDef = ContentDB.enemy(&"slime")
	assert_false(SpawnSystem.is_spawn_tile(_state, slime, Vector2i(16, 32), {}), "sand")
	assert_true(SpawnSystem.is_spawn_tile(_state, slime, Vector2i(48, 32), {}), "grass")
	MapFixture.set_water(_state, Vector2i(48, 32))
	assert_false(SpawnSystem.is_spawn_tile(_state, slime, Vector2i(48, 32), {}), "water")
	MapFixture.set_node(_state, Vector2i(32, 48), &"oak_tree")
	assert_false(SpawnSystem.is_spawn_tile(_state, slime, Vector2i(32, 48), {}), "blocking node")


func test_never_inside_a_closed_room() -> void:
	var room: Rect2i = Rect2i(44, 24, 10, 17)
	for y: int in range(room.position.y, room.end.y):
		for x: int in range(room.position.x, room.end.x):
			if x == room.position.x or y == room.position.y or x == room.end.x - 1 or y == room.end.y - 1:
				_state.world.structures[Vector2i(x, y)] = WorldState.make_structure_entry(&"wall")
	var slime: EnemyDef = ContentDB.enemy(&"slime")
	assert_false(SpawnSystem.is_spawn_tile(_state, slime, Vector2i(48, 32), {}), "inside the room")
	var cache: Dictionary[Vector2i, bool] = {}
	SpawnSystem.is_spawn_tile(_state, slime, Vector2i(48, 32), cache)
	assert_eq(cache.size(), 8 * 15, "one fill answers for the whole room")
	assert_true(cache.values().all(func(closed: bool) -> bool: return closed))
	var spawned: Array[EntityState] = _attempts(300)
	assert_true(spawned.size() > 30)
	for e: EntityState in spawned:
		assert_false(room.has_point(_tile_of(e)), "spawned in the room at %s" % _tile_of(e))
	# A gap in the wall opens the room.
	_state.world.structures.erase(Vector2i(44, 32))
	assert_true(SpawnSystem.is_spawn_tile(_state, slime, Vector2i(48, 32), {}), "a gap opens the room")


func test_not_near_dwellings_or_the_lair() -> void:
	var hut: Rect2i = Rect2i(48, 31, 3, 3)
	_state.world.map.dwellings[&"hermit"] = hut
	_state.world.map.lairs[WorldGen.LAIR_ICE_CAVE] = Rect2i(20, 48, 2, 2)
	assert_true(SpawnSystem.in_safe_zone(_state, Vector2i(44, 32)), "4 tiles from the hut")
	assert_true(SpawnSystem.in_safe_zone(_state, Vector2i(24, 48)), "near the lair")
	assert_false(SpawnSystem.in_safe_zone(_state, Vector2i(32, 50)))
	for e: EntityState in _attempts(300):
		assert_true(SpawnSystem._tile_distance_to_rect(_tile_of(e), hut) >= SpawnSystem.DWELLING_CLEARANCE_TILES,
				"near the hut at %s" % _tile_of(e))


func test_safe_zones_around_spawn_points() -> void:
	_state.world.map.spawn_tile = Vector2i(48, 32)
	assert_true(SpawnSystem.in_safe_zone(_state, Vector2i(54, 32)), "6 tiles from the spawn tile")
	assert_false(SpawnSystem.in_safe_zone(_state, Vector2i(48, 44)), "12 tiles: open after day 1")
	_state.clock.day = 1
	assert_true(SpawnSystem.in_safe_zone(_state, Vector2i(48, 44)), "day 1: 16 tiles around the spawn tile")
	_state.clock.day = 2
	_player.spawn_point = WorldMap.tile_to_world(Vector2i(32, 50)) # a bed
	assert_true(SpawnSystem.in_safe_zone(_state, Vector2i(36, 52)), "near the bed")


func test_night_only_kinds_only_at_night() -> void:
	var tile: Vector2i = Vector2i(48, 32)
	var kinds: Dictionary[StringName, int] = {}
	for i: int in 300:
		var def: EnemyDef = SpawnSystem.pick_def(_state, tile, _rng)
		kinds[def.id] = kinds.get(def.id, 0) + 1
	assert_eq(kinds.keys(), [&"slime"], "by day")
	_state.clock.tick_in_day = ClockState.ticks_at(23)
	kinds.clear()
	for i: int in 300:
		var def: EnemyDef = SpawnSystem.pick_def(_state, tile, _rng)
		kinds[def.id] = kinds.get(def.id, 0) + 1
	assert_true(kinds.has(&"skeleton") and kinds.has(&"slime"), "night: %s" % [kinds])
	assert_true(kinds[&"slime"] > kinds[&"skeleton"], "ring 0: slimes mostly")


func test_outer_rings_bring_tougher_kinds() -> void:
	_state.world.map.ring.fill(3)
	var tile: Vector2i = Vector2i(48, 32)
	var kinds: Dictionary[StringName, int] = {}
	for i: int in 300:
		kinds[SpawnSystem.pick_def(_state, tile, _rng).id] = 1
	assert_true(kinds.has(&"wolf"), "wolves in ring 3 grass: %s" % [kinds])
	for id: StringName in kinds:
		assert_false(ContentDB.enemy(id).lair_boss, "the boss is never picked")
	_state.world.map.terrain[_state.world.map.index_of(tile)] = Terrain.ROCKY
	assert_eq(SpawnSystem.pick_def(_state, tile, _rng).id, &"cave_bat", "rocky by day: bats")
	_state.world.map.terrain[_state.world.map.index_of(tile)] = Terrain.SAND
	assert_null(SpawnSystem.pick_def(_state, tile, _rng), "nothing spawns on sand")


func test_caps_by_day_and_night() -> void:
	for i: int in SpawnSystem.DAY_CAP:
		Enemies.spawn(_state, &"slime", _player.position + Vector2(40.0 + 10.0 * i, 0))
	assert_true(_attempts(50).is_empty(), "day cap reached: no spawns")
	_state.clock.tick_in_day = ClockState.ticks_at(23)
	var spawned: Array[EntityState] = _attempts(200, false)
	assert_true(spawned.size() > 0, "night: room for more")
	assert_eq(SpawnSystem.count_near(_state, _player.position), SpawnSystem.NIGHT_CAP, "never above the night cap")


func test_despawns_far_enemies_not_recently_hit() -> void:
	var far: EntityState = Enemies.spawn(_state, &"slime", WorldMap.tile_to_world(Vector2i(2, 60)))
	var near: EntityState = Enemies.spawn(_state, &"slime", WorldMap.tile_to_world(Vector2i(32, 42)))
	var hit: EntityState = Enemies.spawn(_state, &"slime", WorldMap.tile_to_world(Vector2i(60, 2)))
	EnemyAI.init_ai(hit, hit.position, 0, _rng, _state.tick)
	_state.tick = 5000
	hit.ai[EnemyAI.KEY_HIT_TICK] = float(_state.tick - 10)
	var boss: EntityState = Enemies.spawn(_state, &"forest_troll", WorldMap.tile_to_world(Vector2i(60, 60)))
	var events: Array[GameEvent] = SpawnSystem.despawn_far(_state)
	assert_eq(events.size(), 1)
	assert_eq(events[0].data, {"entity_id": far.id, "def_id": &"slime", "reason": "far"})
	assert_false(_state.entities.has(far.id))
	for kept: EntityState in [near, hit, boss]:
		assert_true(_state.entities.has(kept.id), "%s kept" % kept.def_id)
	_state.tick += SpawnSystem.RECENT_HIT_TICKS
	SpawnSystem.despawn_far(_state)
	assert_false(_state.entities.has(hit.id), "hit long ago: despawned")


func test_system_runs_on_its_interval_and_respects_the_switch() -> void:
	var sim: Simulation = Simulation.new(_state)
	var first_spawn: int = -1
	for i: int in 400:
		var tick: int = _state.tick
		for e: GameEvent in sim.step():
			if e.type == &"enemy_spawned" and first_spawn < 0:
				first_spawn = tick
		assert_true(SpawnSystem.count_near(_state, _player.position) <= SpawnSystem.DAY_CAP, "cap")
	assert_true(first_spawn >= SpawnSystem.INTERVAL_TICKS - 1, "calm start: first at %d" % first_spawn)
	assert_eq((first_spawn + 1) % SpawnSystem.INTERVAL_TICKS, 0, "on the interval")
	var off: GameState = MapFixture.grass_state(SIZE, SIZE, 5)
	MapFixture.add_player(off, WorldMap.tile_to_world(PLAYER_TILE))
	var off_sim: Simulation = Simulation.new(off)
	for i: int in 200:
		off_sim.step()
	assert_true(off.entities.is_empty(), "spawning off: nothing spawns")


## A generated world, two players, spawning and AI on, a scripted walk.
func _run_world(world_seed: int) -> Array:
	var sim: Simulation = Simulation.new_game(world_seed)
	var state: GameState = sim.state
	state.clock.day = 2
	state.clock.tick_in_day = ClockState.ticks_at(20, 30)
	var second: PlayerState = PlayerState.new(2)
	second.position = state.players[1].position + Vector2(48, 0)
	second.spawn_point = second.position
	state.players[2] = second
	var log: Array = []
	for i: int in 1500:
		for e: GameEvent in sim.step():
			log.append([state.tick, String(e.type), str(e.data), e.player_id])
	return [JSON.stringify(state.to_dict(), "", true), log]


func test_determinism_with_spawning_and_ai() -> void:
	var a: Array = _run_world(99)
	var b: Array = _run_world(99)
	assert_eq(a[0], b[0], "same state")
	assert_eq(a[1], b[1], "same events")
	var types: Dictionary[String, int] = {}
	for entry: Array in a[1]:
		types[entry[1]] = types.get(entry[1], 0) + 1
	print("    world run: %s" % [types])
	assert_true(types.has("enemy_spawned"), "enemies spawned")
	assert_true(types.has("enemy_state_changed"), "the AI ran")
