extends TestCase
## The moment a client replaces its wrong world with a new copy (ClientWorld, NetClient). How
## old the copy is then depends on the network and on how fast both computers pack and unpack
## it: older than the tick being played, the same, or newer. Here the test decides that, not
## the speed of this computer. Each time every tick is played once and nothing jumps.

const STEP: float = CoopFixture.STEP
## The client is at least this many ticks behind when it asks for a copy.
const BEHIND: int = 10


## A client whose finished copy can be kept back.
class HeldClient:
	extends NetClient
	const AT_ONCE: int = -1000000
	## The copy counts as finished when the played world is this many ticks past it.
	var late: int = AT_ONCE
	var _played: int = 0

	func next_frame() -> NetProtocol.Frame:
		var frame: NetProtocol.Frame = super()
		if frame != null:
			_played = frame.tick + 1
		return frame

	func has_state() -> bool:
		return super() and _played >= state_tick + late

	func is_copy_here() -> bool:
		return super.has_state()


var _coop: CoopFixture = null
var _side: NetHost = null
var _on_host: GameState = null
var _net: HeldClient = null
var _world: ClientWorld = null
## What happened since the client was at the host's tick: events of both sides, the client's
## ticks, [tick of the world, arrival times the clock knows] at every resync, reasons of the
## end, requests for a copy.
var _sent: Array[String] = []
var _got: Array[String] = []
var _ticks: Array[int] = []
var _swaps: Array[Array] = []
var _ends: Array[StringName] = []
var _asked: Array[String] = []
## The longest way of the own player between two of its input ticks, and the most ticks in one frame.
var _longest_way: float = 0.0
var _most_ticks: int = 0
var _last_position: Vector2 = Vector2.INF
var _inputs: int = 0


func after_each() -> void:
	_close()


func _close() -> void:
	if _net != null:
		_net.destroy()
	_net = null
	_world = null
	_side = null
	_on_host = null
	if _coop != null:
		_coop.close()
	_coop = null
	_last_position = Vector2.INF
	_longest_way = 0.0
	_most_ticks = 0
	for list: Array in [_sent, _got, _ticks, _swaps, _ends, _asked]:
		list.clear()


## A host and one client that walks to and fro; both are at the same tick and noted from there on.
func _start() -> void:
	_coop = CoopFixture.new()
	_side = _coop.host.call("net_host")
	_on_host = CoopFixture.state_of(_coop.host)
	var hello: NetProtocol.Hello = NetProtocol.Hello.new()
	hello.game_version = NetProtocol.game_version()
	hello.content_hash = ContentHash.of_game()
	hello.name = "Ann"
	hello.token = Crypto.new().generate_random_bytes(NetIdentity.TOKEN_BYTES)
	_net = HeldClient.new()
	_world = ClientWorld.new()
	_world.net = _net
	_world.start("127.0.0.1", _coop.host.call("host_port"), hello)
	_coop.pump_until(func() -> bool:
		_world.process(STEP)
		return _world.is_in)
	_world.input_due.connect(_walk)
	for i: int in 30:
		_tick()
	_catch_up()
	_last_position = Vector2.INF
	_longest_way = 0.0
	_coop.host.connect("event", func(e: GameEvent) -> void: _sent.append(_line(e)))
	_side.noted.connect(func(text: String) -> void:
		if text.contains("differs"):
			_asked.append(text))
	_world.stepped.connect(func(events: Array[GameEvent]) -> void:
		_ticks.append(_world.sim.state.tick)
		for e: GameEvent in events:
			_got.append(_line(e)))
	_world.resynced.connect(func(_from: int, _part: StringName) -> void:
		_swaps.append([_world.sim.state.tick, _world.clock._arrivals.size()]))
	_world.ended.connect(func(reason: StringName) -> void: _ends.append(reason))


static func _line(e: GameEvent) -> String:
	return "%s %d %s" % [e.type, e.player_id, str(e.data)]


func _walk() -> void:
	if _last_position.is_finite():
		_longest_way = maxf(_longest_way, _world.prediction.position.distance_to(_last_position))
	_last_position = _world.prediction.position
	_inputs += 1
	var step: Vector2 = Vector2(3, 0) if _inputs % 40 < 20 else Vector2(-3, 0)
	_world.submit(MoveCommand.new(Collision.move_and_slide(_world.sim.state, _world.prediction.position, step,
			Collision.PLAYER_BOX), Vector2i.RIGHT if step.x > 0.0 else Vector2i.LEFT, false))


## One tick of the host, which always has an event.
func _host_tick() -> void:
	_coop.host.call("submit", SelectHotbarCommand.new((_on_host.players[1].hotbar_index + 1) % 8))
	_coop.host.call("_process", STEP)


func _client_frame(delta: float = STEP) -> void:
	var before: int = _ticks.size()
	_world.process(delta)
	_most_ticks = maxi(_most_ticks, _ticks.size() - before)


func _tick() -> void:
	_host_tick()
	_client_frame()
	OS.delay_msec(1)


## The client plays everything the host has sent.
func _catch_up() -> void:
	var end: int = Time.get_ticks_msec() + 5000
	while _world.sim.state.tick < _on_host.tick and _ends.is_empty() and Time.get_ticks_msec() < end:
		_side.poll(0.0, _on_host)
		_client_frame(STEP / 4.0)
		OS.delay_msec(1)


## Changes the host's world behind the simulation's back and goes on until the client asks.
func _break_world() -> void:
	_on_host.world.structures[_on_host.world.map.spawn_tile + Vector2i(4, 4)] = WorldState.make_structure_entry(&"campfire")
	for i: int in 200:
		_host_tick()
		if _on_host.tick - _world.sim.state.tick >= BEHIND + 2:
			_client_frame()
			if _net.is_resyncing():
				return
		OS.delay_msec(1)
	fail("the client did not notice the difference")


## The client's playback stands still until the copy is unpacked. The host only goes on as
## long as it has pieces of it to send, so the number of ticks is the same on every computer.
func _fetch_copy() -> bool:
	var end: int = Time.get_ticks_msec() + 15000
	while not _net.is_copy_here() and Time.get_ticks_msec() < end:
		var peer: NetHost.Peer = _side._peers.values()[0]
		if peer.packed.is_empty():
			_side.poll(0.0, _on_host)
			_side.flush()
		else:
			_host_tick()
		_net.poll(0.0, _world.sim.state.world.map)
		OS.delay_msec(1)
	return assert_true(_net.is_copy_here(), "the copy came")


## Both worlds are equal, and the client played every tick of the host once and in order.
func _check_all_played(copies: int) -> void:
	_catch_up()
	assert_eq(_ends, [] as Array[StringName])
	assert_eq(_world.sim.state.tick, _on_host.tick)
	for slot: int in StateHash.slots():
		if StateHash.of_slot(_on_host, slot) != StateHash.of_slot(_world.sim.state, slot):
			fail("the worlds differ in %s" % StateHash.part_of(slot))
			break
	for i: int in range(1, _ticks.size()):
		if _ticks[i] != _ticks[i - 1] + 1:
			fail("after tick %d came %d" % [_ticks[i - 1], _ticks[i]])
	assert_true(_sent.size() >= _ticks.size(), "the host has an event in every tick")
	assert_eq(_got.size(), _sent.size())
	assert_true(_got == _sent, "every event once and in order")
	assert_eq([_asked.size(), _side.snapshots - 1], [copies, copies], "copies asked for and made")


## `late`: ticks the client is past the copy's when that is finished.
func _check_swap(late: int) -> void:
	_start()
	_break_world()
	_net.late = late
	if not _fetch_copy():
		return
	var old: Simulation = _world.sim
	var clock: PlaybackClock = _world.clock
	var stalls: int = clock.stalls
	var copy_tick: int = _net.state_tick
	assert_true(copy_tick - old.state.tick >= BEHIND, "%d ticks to go" % (copy_tick - old.state.tick))
	assert_true(_net.is_resyncing(), "a copy that waits is a resync that goes on")
	_most_ticks = 0
	for i: int in 200:
		_tick()
		if _world.sim != old:
			break
	assert_eq([_world.resyncs, _swaps.size()], [1, 1], "one swap")
	assert_eq(_swaps[0][0], copy_tick + maxi(late, 0), "at the right tick")
	assert_eq(old.state.tick, copy_tick + maxi(late, 0), "the old world played up to there")
	assert_false(_net.is_resyncing())
	assert_eq(_world.sim.state.world.structures.size(), _on_host.world.structures.size(), "repaired")
	assert_true(_swaps[0][1] > 30, "the clock goes on with what it has measured")
	for i: int in 120:
		_tick()
	assert_true(_most_ticks <= 2, "%d ticks in one frame" % _most_ticks)
	assert_eq(clock.stalls, stalls, "the playback never stood still")
	assert_eq([_world.corrections, _world.snaps], [0, 0], "nor did the own player")
	assert_true(_longest_way > 2.0 and _longest_way <= 3.01, "even steps: %.2f px" % _longest_way)
	_check_all_played(1)


func test_a_copy_of_a_later_tick_waits_until_the_playback_is_there() -> void:
	_check_swap(HeldClient.AT_ONCE)


func test_a_copy_of_the_same_tick_is_used_at_once() -> void:
	_check_swap(0)


func test_a_copy_of_an_earlier_tick_is_brought_up_to_date() -> void:
	_check_swap(1)
	_close()
	_check_swap(7)


func test_a_copy_that_comes_too_late_is_asked_for_again() -> void:
	_start()
	_break_world()
	_net.late = NetClient.MAX_HISTORY + 5
	if not _fetch_copy():
		return
	for i: int in NetClient.MAX_HISTORY + 200:
		_tick()
		if not _net.is_copy_here():
			break
	assert_eq(_world.resyncs, 0, "the frames since then are not known any more")
	assert_true(_net.is_resyncing(), "a new one is on its way")
	_net.late = HeldClient.AT_ONCE
	var end: int = Time.get_ticks_msec() + 15000
	while _world.resyncs == 0 and Time.get_ticks_msec() < end:
		_tick()
	_check_all_played(2)


func test_a_second_difference_does_not_ask_while_a_copy_waits() -> void:
	_start()
	_on_host.world.structures[_on_host.world.map.spawn_tile + Vector2i(4, 4)] = WorldState.make_structure_entry(&"campfire")
	# The client is far behind (its window was dragged): the copy will be of a much later tick.
	for i: int in 300:
		_host_tick()
		_net.poll(0.0, _world.sim.state.world.map)
	for i: int in 20:
		if _net.is_resyncing():
			break
		_client_frame()
	if not _fetch_copy():
		return
	var ahead: int = _net.state_tick - _world.sim.state.tick
	assert_true(ahead > StateHash.PERIOD_TICKS, "%d ticks to go: every part is compared again" % ahead)
	# However long it takes.
	_net._resync_seconds = NetClient.RESYNC_SECONDS + 1.0
	_net.request_resync(3)
	for i: int in 100:
		_tick()
	assert_eq(_swaps.size(), 1)
	_check_all_played(1)


func test_the_connection_ends_while_a_copy_waits() -> void:
	var ways: Dictionary[StringName, Callable] = {
		&"closed": func() -> void: _coop.host.call("host_close"),
		&"lost": func() -> void: (_side._peers.values()[0] as NetHost.Peer).connection.refuse(NetProtocol.REASON_LOST),
		&"kicked": func() -> void: _coop.host.call("host_remove", 2),
	}
	for reason: StringName in ways:
		_start()
		_break_world()
		_net.late = 1000
		if not _fetch_copy():
			return
		ways[reason].call()
		_coop.pump_until(func() -> bool:
			_client_frame()
			return not _ends.is_empty(), 5.0)
		_net.late = HeldClient.AT_ONCE
		for i: int in 5:
			_client_frame()
		assert_eq(_ends, [reason] as Array[StringName], "told once")
		assert_eq([_net.is_copy_here(), _net.is_resyncing(), _world.resyncs], [false, false, 0], "%s: the copy is gone" % reason)
		_close()


func test_leaving_in_the_step_before_the_swap() -> void:
	_start()
	_break_world()
	if not _fetch_copy():
		return
	var last: int = _net.state_tick
	_world.stepped.connect(func(_events: Array[GameEvent]) -> void:
		if _world.sim.state.tick == last:
			_world.stop()
			_net.leave())
	_coop.pump_until(func() -> bool:
		_client_frame()
		return _net.is_closed(), 5.0)
	assert_eq(_ticks.back(), last, "the copy was due right then")
	assert_eq([_swaps.size(), _ends.size(), _net.reason, _net.is_copy_here()], [0, 0, NetProtocol.REASON_LEFT, false])
	_coop.pump(5)
	assert_eq(_on_host.players.keys(), [1])
