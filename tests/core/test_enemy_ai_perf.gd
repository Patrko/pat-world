extends TestCase
## Performance (task 15b): 40 AI enemies and 2 players on a generated world, spawning
## on, 2000 ticks of the whole simulation step. Prints the average; must stay well
## under 1 ms per tick.

const TICKS: int = 2000
const ENEMIES: int = 40
const MAX_AVERAGE_USEC: float = 1000.0
const KINDS: Array[StringName] = [&"slime", &"wolf", &"goblin", &"cave_bat", &"skeleton"]


func test_forty_enemies_two_players() -> void:
	var sim: Simulation = Simulation.new_game(4242)
	var state: GameState = sim.state
	state.clock.day = 2
	state.clock.tick_in_day = ClockState.ticks_at(22) # night: skeletons stay, night cap
	var first: PlayerState = state.players[1]
	var second: PlayerState = PlayerState.new(2)
	second.position = first.position + Vector2(96, 0)
	if Collision.is_box_blocked(state, second.position, Collision.PLAYER_BOX):
		second.position = first.position
	second.spawn_point = second.position
	state.players[2] = second
	# 40 enemies on free tiles 4..16 tiles around the players.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new() # test setup only, not the simulation
	rng.seed = 1
	var placed: int = 0
	var tries: int = 0
	while placed < ENEMIES and tries < 5000:
		tries += 1
		var around: PlayerState = first if placed % 2 == 0 else second
		var offset: Vector2 = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(4.0, 16.0) * 16.0
		var tile: Vector2i = WorldMap.world_to_tile(around.position + offset)
		var def: EnemyDef = ContentDB.enemy(KINDS[placed % KINDS.size()])
		var box: Vector2 = Enemies.box_for_radius(def.body_radius_px)
		var pos: Vector2 = LairBoss.feet_on_tile(tile, box)
		if Collision.is_box_blocked(state, pos, box):
			continue
		var enemy: EntityState = Enemies.spawn(state, def.id, pos)
		EnemyAI.init_ai(enemy, pos, 0, state.rng.stream(EnemyAI.RNG_STREAM), state.tick)
		placed += 1
	assert_eq(placed, ENEMIES, "placed every enemy")
	var events: int = 0
	var worst: int = 0
	var start: int = Time.get_ticks_usec()
	for i: int in TICKS:
		var t0: int = Time.get_ticks_usec()
		events += sim.step().size()
		worst = maxi(worst, Time.get_ticks_usec() - t0)
	var average: float = float(Time.get_ticks_usec() - start) / float(TICKS)
	var alive: int = Enemies.living(state).size()
	print("    AI bench: %d enemies, 2 players, %d ticks: %.1f us/tick average, worst %d us, %d events, %d enemies left"
			% [ENEMIES, TICKS, average, worst, events, alive])
	assert_true(average < MAX_AVERAGE_USEC, "average %.1f us per tick" % average)
