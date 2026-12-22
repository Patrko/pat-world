extends TestCase
## The world map on GameState: generated for a new game, not saved, regenerated
## identically when a state is restored.


func _json_round_trip(d: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(JSON.stringify(d, "", true, true))
	if not parsed is Dictionary:
		fail("JSON round trip did not give a Dictionary")
		return {}
	return parsed


func _assert_maps_equal(a: WorldMap, b: WorldMap, label: String) -> void:
	assert_eq(a.width, b.width, label + " width")
	assert_eq(a.height, b.height, label + " height")
	assert_eq(a.world_seed, b.world_seed, label + " seed")
	assert_true(a.terrain == b.terrain, label + " terrain bytes identical")
	assert_true(a.ring == b.ring, label + " rings identical")
	assert_true(a.nodes == b.nodes, label + " nodes identical")
	assert_true(a.dwellings == b.dwellings, label + " dwellings identical")
	assert_true(a.lairs == b.lairs, label + " lairs identical")
	assert_eq(a.gen_version, b.gen_version, label + " version")
	assert_eq(a.spawn_tile, b.spawn_tile, label + " spawn")


func test_new_game_has_map_and_spawn() -> void:
	var sim: Simulation = Simulation.new_game(42)
	var map: WorldMap = sim.state.world.map
	if not assert_not_null(map, "map generated"):
		return
	assert_eq(map.world_seed, 42)
	assert_eq(map.width, sim.state.world.width)
	assert_eq(map.height, sim.state.world.height)
	var player: PlayerState = sim.state.players[1]
	assert_eq(player.position, WorldMap.tile_to_world(map.spawn_tile), "player at spawn tile centre")
	assert_eq(WorldMap.world_to_tile(player.position), map.spawn_tile)
	assert_true(map.is_walkable(WorldMap.world_to_tile(player.spawn_point)), "spawn point walkable")


func test_map_is_not_saved() -> void:
	var state: GameState = GameState.create(5)
	var saved: Dictionary = state.to_dict()
	var world: Dictionary = saved["world"]
	assert_false(world.has("map"), "no map in the save")
	assert_false(JSON.stringify(saved).contains("terrain"), "no terrain data in the save")


func test_restored_state_regenerates_identical_map() -> void:
	var sim: Simulation = Simulation.new_game(2718)
	for i: int in 50:
		sim.state.rng.stream(&"spawning").randi() # the game's RNG moves on; the map must not care
		sim.step()
	var restored: GameState = GameState.from_dict(_json_round_trip(sim.state.to_dict()))
	if not assert_not_null(restored):
		return
	if not assert_not_null(restored.world.map, "map regenerated on restore"):
		return
	assert_ne(restored.world.map, sim.state.world.map, "a fresh map object")
	_assert_maps_equal(restored.world.map, sim.state.world.map, "restored")


func test_regenerate_map_follows_the_version() -> void:
	var world: WorldState = WorldState.new(11)
	assert_eq(world.gen_version, WorldGen.CURRENT_VERSION, "a new world uses the current rules")
	world.gen_version = WorldGen.VERSION_ORIGINAL
	world.regenerate_map()
	assert_eq(world.map.gen_version, WorldGen.VERSION_ORIGINAL)
	_assert_maps_equal(world.map, WorldGen.generate(11, 256, 256, WorldGen.VERSION_ORIGINAL), "version 1")
	var saved: Dictionary = _json_round_trip(world.to_dict())
	assert_eq(WorldState.from_dict(saved).gen_version, WorldGen.VERSION_ORIGINAL, "saved")
	saved.erase("gen_version")
	assert_eq(WorldState.from_dict(saved).gen_version, WorldGen.VERSION_ORIGINAL, "missing in a save = 1")


func test_regenerate_map_follows_seed() -> void:
	var world: WorldState = WorldState.new(11)
	assert_null(world.map, "no map before regenerate_map()")
	world.regenerate_map()
	if not assert_not_null(world.map):
		return
	var first: WorldMap = world.map
	world.regenerate_map()
	assert_ne(world.map, first, "regenerating builds a new map")
	_assert_maps_equal(world.map, first, "same seed")
	world.seed = 12
	world.regenerate_map()
	assert_eq(world.map.world_seed, 12)
	assert_false(world.map.terrain == first.terrain, "a new seed gives a new map")
	_assert_maps_equal(world.map, WorldGen.generate(12), "seed 12")
