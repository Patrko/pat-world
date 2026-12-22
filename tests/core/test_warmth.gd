extends TestCase
## Warmth (SPEC 10.2): who is cold, and what it does to hunger and stamina.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
const FEET_TILE: Vector2i = Vector2i(10, 10)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(24, 24, 5)
	_state.world.map.terrain.fill(Terrain.SNOW)
	_player = MapFixture.add_player(_state, START)
	_sim = Simulation.new(_state)


func _cold() -> bool:
	return Warmth.is_cold(_state, 1)


func _campfire(tile: Vector2i, id: StringName = &"campfire") -> void:
	_state.world.structures[tile] = WorldState.make_structure_entry(id)


func test_cold_only_on_snow() -> void:
	assert_true(_cold(), "bare on snow")
	_state.world.map.terrain[_state.world.map.index_of(FEET_TILE)] = Terrain.GRASS
	assert_false(_cold(), "the tile under the feet counts")
	_state.world.map.terrain.fill(Terrain.ROCKY)
	assert_false(_cold(), "hills are not cold")
	assert_false(Warmth.is_cold(_state, 99), "unknown player")


func test_fainted_player_is_not_cold() -> void:
	_player.fainted = true
	assert_false(_cold())


func test_warm_clothing() -> void:
	_player.equipment[&"armor"] = &"iron_armor"
	assert_true(_cold(), "iron does not warm")
	_player.inventory.add(&"fur_armor", 1)
	assert_true(_cold(), "it must be worn")
	_player.equipment[&"armor"] = &"fur_armor"
	assert_eq(Warmth.warmth_of(_player), 1)
	assert_false(_cold(), "fur armor keeps warm")


func test_campfire_within_four_tiles() -> void:
	# The feet centre is 3 px below the middle of its tile (y 165 of 160..176: 168 is the
	# centre), so distances to tile centres are measured from there.
	_campfire(Vector2i(14, 10))
	assert_false(Warmth.is_near_campfire(_state, WorldState.tile_center(FEET_TILE) - Vector2(1, 0)), "65 px")
	assert_true(Warmth.is_near_campfire(_state, WorldState.tile_center(FEET_TILE)), "exactly 4 tiles")
	_player.position = START + Vector2(4, 0)
	assert_false(_cold(), "warm beside the fire")
	_player.position = START - Vector2(16, 0)
	assert_true(_cold(), "5 tiles away")
	_state.world.structures.clear()
	_campfire(Vector2i(13, 13))
	assert_true(_cold(), "3 + 3 tiles diagonally is farther than 4")
	_state.world.structures.clear()
	for id: StringName in [&"torch", &"lantern", &"furnace"]:
		_campfire(Vector2i(11, 10), id)
		assert_true(_cold(), "a %s does not warm" % id)


func test_campfire_at_the_map_edge() -> void:
	_player.position = Vector2(8, 12)
	assert_true(_cold(), "the search may leave the map")


func test_hunger_drains_twice_as_fast() -> void:
	_sim.step()
	assert_almost_eq(_player.hunger, 100.0 - SurvivalSystem.HUNGER_PER_TICK * 2.0, 0.0000001)
	_player.hunger = 100.0
	_player.is_sprinting = true
	_player.last_move_tick = _state.tick
	_sim.step()
	assert_almost_eq(_player.hunger, 100.0 - SurvivalSystem.HUNGER_PER_TICK * 4.0, 0.0000001, "on top of sprinting")
	_player.is_sprinting = false
	_player.hunger = 100.0
	_player.equipment[&"armor"] = &"fur_armor"
	_sim.step()
	assert_almost_eq(_player.hunger, 100.0 - SurvivalSystem.HUNGER_PER_TICK, 0.0000001, "warm: as usual")


func test_stamina_regenerates_at_75_percent() -> void:
	var rate: float = SurvivalSystem.STAMINA_REGEN_PER_SECOND / 20.0
	_player.stamina = 10.0
	_sim.step()
	assert_almost_eq(_player.stamina, 10.0 + rate * 0.75, 0.0000001)
	_player.stamina = 10.0
	_player.hunger = 10.0
	_sim.step()
	assert_almost_eq(_player.stamina, 10.0 + rate * 0.75 * 0.5, 0.0000001, "on top of low hunger")
	_player.stamina = 10.0
	_player.hunger = 100.0
	_campfire(Vector2i(11, 10))
	_sim.step()
	assert_almost_eq(_player.stamina, 10.0 + rate, 0.0000001, "warm: as usual")


func test_cheap_next_to_a_big_base() -> void:
	for y: int in 24:
		for x: int in 24:
			if Vector2i(x, y) != FEET_TILE:
				_campfire(Vector2i(x, y), &"fence")
	var start: int = Time.get_ticks_usec()
	for i: int in 1000:
		Warmth.is_cold(_state, 1)
	var usec: float = float(Time.get_ticks_usec() - start) / 1000.0
	print("    is_cold with 81 structures around: %.1f usec" % usec)
	assert_true(usec < 1000.0, "%.1f usec per call" % usec)
