extends TestCase
## Simulation: new game setup, stepping and determinism.


func test_new_game_setup() -> void:
	var sim: Simulation = Simulation.new_game(31337)
	var state: GameState = sim.state
	assert_eq(state.tick, 0)
	assert_eq(state.world.seed, 31337)
	assert_eq(state.rng.world_seed, 31337)
	assert_eq(state.world.width, 256)
	assert_eq(state.world.height, 256)
	assert_true(state.entities.is_empty())
	if not assert_true(state.players.has(1), "player 1 exists"):
		return
	var p: PlayerState = state.players[1]
	assert_eq(p.id, 1)
	if not assert_not_null(state.world.map, "world map generated"):
		return
	var spawn: Vector2i = state.world.map.spawn_tile
	assert_eq(p.position, Vector2(spawn.x * 16 + 8, spawn.y * 16 + 8), "spawns at the centre of the spawn tile")
	assert_eq(p.spawn_point, p.position)
	assert_eq(p.hp, 100)
	assert_eq(p.max_hp, 100)
	assert_eq(p.hunger, 100.0)
	assert_eq(p.stamina, 100.0)
	assert_eq(p.level, 1)
	assert_eq(p.xp, 0)
	assert_eq(p.hotbar_index, 0)
	for key: StringName in PlayerState.STAT_KEYS:
		assert_eq(p.stats.get(key, -1), 5, "stat %s" % key)


func test_step_advances_tick() -> void:
	var sim: Simulation = Simulation.new_game(1)
	for i: int in 10:
		sim.step()
	assert_eq(sim.state.tick, 10)
	assert_eq(sim.state.clock.tick_in_day, ClockState.ticks_at(7) + 10)


## The same seed and the same command script give the same state.
func _run_script(world_seed: int) -> Array:
	var sim: Simulation = Simulation.new_game(world_seed)
	var events_log: Array = []
	for i: int in 1000:
		if i % 37 == 0:
			sim.submit(SelectHotbarCommand.new(i % 10)) # 8 and 9 are rejected
		if i % 53 == 0:
			sim.submit(SelectHotbarCommand.new(i % 8))
			sim.state.rng.stream(&"test").randi() # stands in for a system drawing randomness
		for e: GameEvent in sim.step():
			events_log.append([sim.state.tick, String(e.type), e.data.duplicate(true), e.player_id])
	return [sim.state.to_dict(), events_log]


func test_determinism() -> void:
	var a: Array = _run_script(2024)
	var b: Array = _run_script(2024)
	assert_eq(a[0], b[0], "identical state after 1000 steps")
	assert_eq(a[1], b[1], "identical event log")
	var state: Dictionary = a[0]
	assert_eq(state["tick"], 1000)
	var other: Array = _run_script(2025)
	assert_ne(other[0], a[0], "a different seed gives a different state")
