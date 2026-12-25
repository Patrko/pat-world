extends TestCase
## What the host makes of a client's moves and commands (PeerInput), and that the client's
## prediction (MovePrediction) ends up in the same place. The network is a list of messages
## with made-up delays.

const WALK: float = MoveCommand.WALK_SPEED / float(ClockState.TICKS_PER_SECOND)

var _c: CombatFixture
var _ann: PlayerState
var _input: PeerInput
var _pull_ticks: int = 0


func before_each() -> void:
	_c = CombatFixture.new()
	_ann = MapFixture.add_player(_c.state, Vector2(200, 200), 2)
	_input = PeerInput.new(2)


## One host tick; the commands it used.
func _tick() -> Array[Command]:
	var commands: Array[Command] = _input.take(_c.state)
	for cmd: Command in commands:
		_c.sim.submit(cmd)
	for e: GameEvent in _c.sim.step():
		if e.type == &"command_rejected":
			fail("rejected: %s" % str(e.data))
	return commands


func test_one_move_command_per_tick() -> void:
	for seq: int in range(1, 11):
		_input.add_move(seq, Vector2(WALK, 0), Vector2i.RIGHT, false)
	var ticks: int = 0
	while _input.waiting_moves() > 0:
		var commands: Array[Command] = _tick()
		ticks += 1
		assert_eq(commands.size(), 1)
		assert_true((commands[0] as MoveCommand).ticks <= MoveCommand.MAX_TICKS)
	assert_almost_eq(_ann.position, Vector2(200 + 10 * WALK, 200), 0.01, "every motion counts once")
	assert_true(ticks >= 3 and ticks < 10, "a bunch is worked off faster: %d ticks" % ticks)
	assert_eq(_input.acked_seq, 10)


func test_too_fast_moves_are_cut() -> void:
	_input.add_move(1, Vector2(15, 0), Vector2i.RIGHT, false)
	_tick()
	assert_almost_eq(_ann.position.x, 200 + WALK, 0.1)
	assert_false(_input.add_move(2, Vector2(400, 0), Vector2i.RIGHT, false), "a teleport is not even taken")
	assert_false(_input.add_move(1, Vector2(1, 0), Vector2i.RIGHT, false), "an old number")
	assert_false(_input.add_move(3, Vector2(1, 0), Vector2i(1, 1), false), "no such facing")
	assert_false(_input.add_move(3, Vector2(NAN, 0), Vector2i.RIGHT, false))


func test_speed_over_a_long_time() -> void:
	# A cheater sends three moves per tick, for a minute.
	var seq: int = 0
	for tick: int in 1200:
		_ann.position = Vector2(200, 200) if tick == 0 else _ann.position
		for i: int in 3:
			seq += 1
			_input.add_move(seq, Vector2(WALK if tick % 60 < 30 else -WALK, 0), Vector2i.RIGHT, false)
		var before: Vector2 = _ann.position
		_tick()
		assert_true(before.distance_to(_ann.position) <= MoveCommand.MAX_TICKS * (WALK + 0.02), "one step")
	assert_true(_input.dropped_moves > 0)
	var used: int = seq - _input.dropped_moves - _input.waiting_moves()
	assert_true(used <= 1200 + PeerInput.MAX_CREDIT, "%d moves in 1200 ticks" % used)


func test_silence_cannot_be_saved_up() -> void:
	for i: int in 2000:
		_tick()
	for seq: int in range(1, 200):
		_input.add_move(seq, Vector2(WALK, 0), Vector2i.RIGHT, false)
	for i: int in 5:
		_tick()
	assert_true(_ann.position.x - 200.0 <= WALK * (PeerInput.MAX_CREDIT + 5) + 0.1, "moved %f" % (_ann.position.x - 200.0))


func test_walls_stop_moves() -> void:
	for dy: int in range(-3, 4):
		_c.place_wall(Vector2i(14, 12 + dy))
	for seq: int in range(1, 60):
		_input.add_move(seq, Vector2(WALK, 0.0), Vector2i.RIGHT, false)
		_tick()
	assert_true(_ann.position.x < 14 * 16, "in front of the wall")


func test_order_and_owner_of_commands() -> void:
	var select: SelectHotbarCommand = SelectHotbarCommand.new(4)
	select.player_id = 1
	_input.add_command(1, select)
	_input.add_move(2, Vector2(WALK, 0), Vector2i.RIGHT, false)
	_input.add_command(3, SelectHotbarCommand.new(5))
	_input.add_move(4, Vector2(WALK, 0), Vector2i.RIGHT, false)
	_input.add_command(5, SelectHotbarCommand.new(6))
	assert_false(_input.add_command(6, JoinCommand.new("Eve")), "never a host's command")
	var commands: Array[Command] = _tick()
	assert_eq(commands.map(func(c: Command) -> String: return c.type_name()), ["move", "select_hotbar", "select_hotbar"])
	assert_eq([_ann.hotbar_index, _c.player.hotbar_index, _input.acked_seq], [5, 0, 3])
	_tick()
	assert_eq(_ann.hotbar_index, 6)


func test_a_flood_of_commands_is_cut() -> void:
	var taken: int = 0
	for seq: int in range(1, 500):
		taken += int(_input.add_command(seq, SelectHotbarCommand.new(seq % 8)))
	assert_eq(taken, PeerInput.MAX_WAITING_ACTIONS)
	assert_eq(_tick().size(), PeerInput.MAX_ACTIONS_PER_TICK)


func test_building_a_long_line() -> void:
	_ann.inventory.add(&"stone", 99)
	for i: int in 20:
		_input.add_command(i + 1, BuildCommand.new(&"gravel_path", Vector2i(9 + i % 7, 9 + floori(i / 7.0))))
	assert_eq(_tick().size(), BuildCommand.MAX_PER_TICK)
	assert_eq(_tick().size(), BuildCommand.MAX_PER_TICK)
	assert_eq(_tick().size(), 4, "none is lost")
	assert_eq(_c.state.world.floors.size(), 20)


func test_a_slightly_early_swing_waits() -> void:
	_ann.action_cooldown_ticks = 3
	_input.add_command(1, AttackCommand.new(Vector2.RIGHT))
	assert_true(_tick().is_empty())
	assert_true(_tick().is_empty())
	assert_true(_tick().is_empty())
	assert_eq(_tick().size(), 1, "as soon as the cooldown is over")


func test_nothing_happens_for_a_player_who_is_not_there() -> void:
	_c.state.players.erase(2)
	_input.add_move(1, Vector2(WALK, 0), Vector2i.RIGHT, false)
	assert_true(_tick().is_empty())


# --- prediction ------------------------------------------------------------------------

## Walks `ticks` ticks through a field of walls with `delay` ticks each way and up to
## `jitter` more, dodging every `dodge_every` ticks (0 = never). Returns [corrections, biggest].
func _predict(ticks: int, delay: int, jitter: int, rng_seed: int, dodge_every: int = 0,
		always_sprint: bool = false, dash: Command = null, block_every: int = 0) -> Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i: int in 60:
		var tile: Vector2i = Vector2i(rng.randi_range(2, 27), rng.randi_range(2, 27))
		if tile.distance_to(Vector2i(12, 12)) > 2.0:
			_c.place_wall(tile)
	# The client's own copy of the world, `delay` ticks behind (with the same hand-made map).
	_c.state.world.map.world_seed = _c.state.world.seed
	_c.state.world.map.gen_version = _c.state.world.gen_version
	var mirror: Simulation = Simulation.new(GameState.from_dict(_c.state.to_dict(), _c.state.world.map))
	var prediction: MovePrediction = MovePrediction.new()
	prediction.reset(_ann.position)
	var to_host: Array[Array] = []
	var to_client: Array[Array] = []
	var dir: Vector2 = Vector2.ZERO
	var corrections: int = 0
	var biggest: float = 0.0
	var seq: int = 0
	for tick: int in ticks:
		while not to_host.is_empty() and to_host[0][0] <= tick:
			var sent: Array = to_host.pop_front()
			if sent[4]:
				if block_every > 0:
					_input.add_command(sent[1], SetBlockCommand.new(sent[3]))
				else:
					_input.add_command(sent[1], DodgeCommand.new(Vector2.RIGHT) if dash == null
							else CommandRegistry.from_dict(dash.to_dict()))
			else:
				_input.add_move(sent[1], sent[2], Vector2i.RIGHT, sent[3])
		var commands: Array[Command] = _input.take(_c.state)
		for cmd: Command in commands:
			_c.sim.submit(cmd)
		_c.sim.step()
		_pull_ticks += int(_ann.forced_skill == Motion.PULL)
		to_client.append([tick + delay, commands, _input.acked_seq])
		while not to_client.is_empty() and to_client[0][0] <= tick:
			var frame: Array = to_client.pop_front()
			for cmd: Command in frame[1]:
				mirror.submit(CommandRegistry.from_dict((cmd as Command).to_dict()))
			mirror.step()
			prediction.reconcile(mirror.state, mirror.state.players[2], frame[2])
			if prediction.last_error != Vector2.ZERO and not prediction.last_was_forced:
				corrections += 1
				biggest = maxf(biggest, prediction.last_error.length())
		if tick % 15 == 0:
			dir = Vector2(rng.randi_range(-1, 1), rng.randi_range(-1, 1)).normalized()
		# Like PlayerController: no sprint once the state says there is no stamina.
		var sprint: bool = (tick % 90 > 60 or always_sprint) and mirror.state.players[2].stamina > 0.0
		seq += 1
		var motion: Vector2 = dir * MoveCommand.speed(sprint) / float(ClockState.TICKS_PER_SECOND)
		prediction.add(mirror.state, mirror.state.players[2], seq, motion, sprint)
		var due: int = tick + delay + rng.randi_range(0, jitter)
		if not to_host.is_empty():
			due = maxi(due, to_host[-1][0])
		to_host.append([due, seq, motion, sprint, false])
		if dodge_every > 0 and tick % dodge_every == 0:
			seq += 1
			to_host.append([due, seq, Vector2.ZERO, false, true])
		# A tap on the shield key: up, and down again two ticks later.
		if block_every > 0 and tick % block_every in [0, 2]:
			seq += 1
			to_host.append([due, seq, Vector2.ZERO, tick % block_every == 0, true])
			prediction.shield(seq, tick % block_every == 0)
	return [corrections, biggest]


func test_prediction_is_exact_while_nothing_interferes() -> void:
	for jitter: int in [0, 2]:
		before_each()
		var result: Array = _predict(1500, 3, jitter, 4 + jitter)
		assert_eq(result, [0, 0.0], "corrections with %d ticks of jitter" % jitter)


func test_prediction_knows_when_the_breath_runs_out() -> void:
	# Holding sprint until nothing is left: the host stops the sprint in the right tick.
	_ann.stamina = 6.0
	var result: Array = _predict(300, 3, 0, 21, 0, true)
	assert_true(_ann.stamina < 6.0)
	assert_eq(result, [0, 0.0])


func test_prediction_with_dashes() -> void:
	var result: Array = _predict(600, 3, 0, 9, 100)
	assert_eq(result, [0, 0.0], "a dash is not an error, and walking after it is right again")


func test_prediction_with_a_tap_on_the_shield() -> void:
	for delay: int in [1, 3, 5]:
		before_each()
		_ann.equipment[&"shield"] = &"iron_shield"
		var result: Array = _predict(600, delay, 0, 9, 0, false, null, 25)
		assert_eq(result, [0, 0.0], "%d ticks away: not pulled back and forth" % delay)


func test_prediction_when_the_shield_is_refused() -> void:
	# No shield: the host says no, and the player walks on at full speed.
	assert_eq(_predict(300, 3, 0, 9, 0, false, null, 25), [0, 0.0])


func test_prediction_with_a_grapple_hook() -> void:
	_ann.inventory.set_slot(0, ItemStack.new(&"grapple_hook", 1))
	_ann.stamina = 100.0
	var pull: AttackCommand = AttackCommand.new(Vector2.RIGHT)
	pull.player_id = 2
	var result: Array = _predict(900, 3, 0, 9, 25, false, pull)
	assert_true(_pull_ticks >= 10, "pulled for %d ticks" % _pull_ticks)
	assert_eq(result, [0, 0.0], "a pull is not an error, and walking after it is right again")


# --- playback clock --------------------------------------------------------------------

## Frames every 50 ms with `delay` + up to `jitter` seconds, in order; a pause from
## `stall_at` for `stall` seconds. Returns [longest time without a tick after the
## first seconds, biggest number of waiting frames at the end, fastest speed, stalls].
func _play(jitter: float, stall_at: float, stall: float, seconds: float = 30.0) -> Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 8
	var clock: PlaybackClock = PlaybackClock.new()
	var arrivals: Array[float] = []
	var last: float = 0.0
	for tick: int in int(seconds * 20.0):
		var at: float = tick * 0.05 + 0.1 + rng.randf() * jitter
		if at > stall_at and at < stall_at + stall:
			at = stall_at + stall
		last = maxf(last, at)
		arrivals.append(last)
	var now: float = 0.0
	var got: int = 0
	var played: int = 0
	var longest: float = 0.0
	var last_step: float = 0.0
	var fastest: float = 0.0
	var stalls_before: int = 0
	while got < arrivals.size():
		now += 1.0 / 60.0
		while got < arrivals.size() and arrivals[got] <= now:
			clock.frame_arrived(got, now)
			got += 1
		var steps: int = clock.advance(1.0 / 60.0, got - played)
		played += steps
		if steps > 0:
			if now > 8.0:
				longest = maxf(longest, now - last_step)
			last_step = now
		if now < 8.0:
			stalls_before = clock.stalls
		if now > 8.0:
			fastest = maxf(fastest, clock.speed)
	return [longest, got - played, fastest, clock.stalls - stalls_before]


func test_playback_is_smooth_with_jitter() -> void:
	for jitter: float in [0.0, 0.03, 0.06]:
		var result: Array = _play(jitter, 1000.0, 0.0)
		assert_eq(result[3], 0, "no standing still with %d ms of jitter" % int(jitter * 1000.0))
		assert_true(result[0] <= 0.085, "ticks come evenly: longest gap %.3f s" % result[0])
		assert_true(result[1] <= 5, "%d frames waiting" % result[1])


func test_playback_catches_up_after_a_stall() -> void:
	var result: Array = _play(0.03, 15.0, 1.0)
	assert_eq(result[3], 1, "one stop")
	assert_true(result[2] <= PlaybackClock.CATCH_UP_SPEED, "gently: speed %.2f" % result[2])
	assert_true(result[1] <= 6, "and it did catch up: %d waiting" % result[1])
	assert_true(result[0] < 1.3)
