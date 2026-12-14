extends TestCase
## ClockState helpers and ClockSystem transitions (SPEC 4.3).


func _clock_at(hour: int, minute: int = 0) -> ClockState:
	var clock: ClockState = ClockState.new()
	clock.tick_in_day = ClockState.ticks_at(hour, minute)
	return clock


func test_constants() -> void:
	assert_eq(ClockState.TICKS_PER_SECOND, 20)
	assert_eq(ClockState.TICKS_PER_HOUR, 600)
	assert_eq(ClockState.TICKS_PER_DAY, 14400)
	assert_eq(ClockState.TICKS_PER_SECOND * 720, ClockState.TICKS_PER_DAY, "a day is 12 real minutes")


func test_new_game_starts_day_1_at_7() -> void:
	var clock: ClockState = ClockState.new()
	assert_eq(clock.day, 1)
	assert_eq(clock.hour(), 7)
	assert_eq(clock.minute(), 0)
	assert_eq(clock.phase(), ClockState.PHASE_DAY)
	var sim: Simulation = Simulation.new_game(99)
	assert_eq(sim.state.clock.day, 1)
	assert_eq(sim.state.clock.hour(), 7)


func test_hour_and_minute() -> void:
	for time: Vector2i in [Vector2i(0, 0), Vector2i(4, 59), Vector2i(5, 0), Vector2i(12, 30), Vector2i(23, 59)]:
		var clock: ClockState = _clock_at(time.x, time.y)
		assert_eq(clock.hour(), time.x, "hour of %02d:%02d" % [time.x, time.y])
		assert_eq(clock.minute(), time.y, "minute of %02d:%02d" % [time.x, time.y])
	assert_eq(ClockState.ticks_at(5, 0), 0, "the day starts at 05:00")
	assert_eq(ClockState.ticks_at(4, 59), ClockState.TICKS_PER_DAY - 10)


func test_phase_boundaries() -> void:
	var expected: Array = [
		[4, 59, ClockState.PHASE_NIGHT], [5, 0, ClockState.PHASE_DAWN], [5, 59, ClockState.PHASE_DAWN],
		[6, 0, ClockState.PHASE_DAY], [19, 59, ClockState.PHASE_DAY], [20, 0, ClockState.PHASE_DUSK],
		[20, 59, ClockState.PHASE_DUSK], [21, 0, ClockState.PHASE_NIGHT], [0, 0, ClockState.PHASE_NIGHT],
	]
	for row: Array in expected:
		var hour: int = row[0]
		var minute: int = row[1]
		var phase: StringName = row[2]
		assert_eq(_clock_at(hour, minute).phase(), phase, "phase at %02d:%02d" % [hour, minute])


func test_is_night() -> void:
	assert_true(_clock_at(23).is_night())
	assert_true(_clock_at(2).is_night())
	assert_false(_clock_at(20, 30).is_night(), "dusk is not night")
	assert_false(_clock_at(5, 30).is_night(), "dawn is not night")
	assert_false(_clock_at(12).is_night())


func test_daylight_curve() -> void:
	assert_eq(_clock_at(12).daylight(), 1.0, "full light at noon")
	assert_true(_clock_at(0).daylight() < 0.1, "low at midnight")
	assert_eq(_clock_at(5).daylight(), 0.0, "dawn starts dark")
	assert_eq(_clock_at(6).daylight(), 1.0, "dawn ends full")
	assert_eq(_clock_at(20).daylight(), 1.0, "dusk starts full")
	assert_eq(_clock_at(21).daylight(), 0.0, "dusk ends dark")
	var previous: float = -1.0
	# 04:50 .. 06:10, across the day wrap at 05:00.
	for t: int in range(ClockState.ticks_at(4, 50), ClockState.ticks_at(6, 10) + ClockState.TICKS_PER_DAY):
		var clock: ClockState = ClockState.new()
		clock.tick_in_day = t % ClockState.TICKS_PER_DAY
		var light: float = clock.daylight()
		if not assert_true(light >= previous, "daylight never decreases through dawn (tick %d)" % t):
			return
		previous = light
	assert_true(_clock_at(5, 30).daylight() > 0.0 and _clock_at(5, 30).daylight() < 1.0, "partial light mid-dawn")
	previous = 2.0
	for t: int in range(ClockState.ticks_at(19, 50), ClockState.ticks_at(21, 10)):
		var clock: ClockState = ClockState.new()
		clock.tick_in_day = t
		var light: float = clock.daylight()
		if not assert_true(light <= previous, "daylight never increases through dusk (tick %d)" % t):
			return
		previous = light


func test_full_day_transitions() -> void:
	var state: GameState = GameState.create(1)
	var system: ClockSystem = ClockSystem.new()
	var phases: Array[StringName] = []
	var phase_times: Array[String] = []
	var days: Array[int] = []
	var day_times: Array[String] = []
	for i: int in ClockState.TICKS_PER_DAY:
		for e: GameEvent in system.tick(state):
			var time: String = "%02d:%02d" % [state.clock.hour(), state.clock.minute()]
			assert_eq(e.player_id, 0, "clock events are global")
			if e.type == &"phase_changed":
				phases.append(e.data["phase"])
				phase_times.append(time)
			elif e.type == &"day_started":
				days.append(e.data["day"])
				day_times.append(time)
			else:
				fail("unexpected event %s" % e.type)
	assert_eq(phases, [ClockState.PHASE_DUSK, ClockState.PHASE_NIGHT, ClockState.PHASE_DAWN, ClockState.PHASE_DAY] as Array[StringName])
	assert_eq(phase_times, ["20:00", "21:00", "05:00", "06:00"] as Array[String])
	assert_eq(days, [2] as Array[int], "day counter increments exactly once")
	assert_eq(day_times, ["05:00"] as Array[String], "day counter increments at 05:00")
	assert_eq(state.clock.day, 2)
	assert_eq(state.clock.hour(), 7, "back at 07:00 after a full day")
	assert_eq(state.clock.minute(), 0)


func test_simulation_runs_the_clock() -> void:
	var sim: Simulation = Simulation.new_game(1)
	var phase_events: int = 0
	var day_events: int = 0
	for i: int in ClockState.TICKS_PER_DAY:
		for e: GameEvent in sim.step():
			if e.type == &"phase_changed":
				phase_events += 1
			elif e.type == &"day_started":
				day_events += 1
	assert_eq(phase_events, 4)
	assert_eq(day_events, 1)
	assert_eq(sim.state.tick, ClockState.TICKS_PER_DAY)
	assert_eq(sim.state.clock.day, 2)
