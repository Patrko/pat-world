extends TestCase
## Co-op over SocketLink (a friend code), with real sockets on 127.0.0.1 and no tunnel: joining, playing
## next to a friend on EnetLink, coming back, every refusal, a repaired difference, a slow and a
## dead line. What strangers may do to the listener is in test_socket_strangers.gd.

var _coop: CoopFixture
var _relay: TcpRelay = null
## [signal name, reason] of the friend watched last.
var _signals: Array[Array] = []


func after_each() -> void:
	if _relay != null:
		_relay.close()
		_relay = null
	if _coop != null:
		_coop.close()
		_coop = null


func _watch(server: Node) -> void:
	_signals.clear()
	for signal_name: String in ["join_failed", "connection_lost"]:
		server.connect(signal_name, func(reason: StringName) -> void: _signals.append([signal_name, reason]))
	server.connect("joined", func(_id: int) -> void: _signals.append(["joined", &""]))


## Joins with the code; the reason why not, or &"".
func _try(player_name: String, token_name: String = "") -> StringName:
	var friend: Node = _coop.make_server(player_name if token_name.is_empty() else token_name)
	_coop.friends.append(friend)
	_watch(friend)
	friend.call("join", CoopFixture.CODE, 0, player_name)
	_coop.pump_until(func() -> bool: return not _signals.is_empty())
	return &"no answer" if _signals.is_empty() else _signals[0][1]


func _host_side() -> NetHost:
	return _coop.host.call("net_host")


func _walk(server: Node, step: Vector2) -> void:
	server.call("submit", MoveCommand.new(Collision.move_and_slide(CoopFixture.state_of(server), server.call("predicted_position"),
			step, Collision.PLAYER_BOX), Vector2i.RIGHT, false))


func test_a_code_and_an_address_play_together() -> void:
	_coop = CoopFixture.new()
	var ann: Node = _coop.join("Ann", "", true)
	var ben: Node = _coop.join("Ben")
	assert_eq([ann.get("local_player_id"), ben.get("local_player_id")], [2, 3])
	assert_eq((_host_side()._peers.keys() as Array).map(func(p: NetLink.Peer) -> bool: return p.can_get_lost()), [false, true])
	ann.connect("pre_step", func() -> void: _walk(ann, Vector2(3, 0)))
	ben.connect("pre_step", func() -> void: _walk(ben, Vector2(0, 3)))
	var state: GameState = CoopFixture.state_of(_coop.host)
	var starts: Array[Vector2] = [state.players[2].position, state.players[3].position]
	_coop.pump(200)
	assert_true(state.players[2].position.distance_to(starts[0]) > 16.0, "Ann walks")
	assert_true(state.players[3].position.distance_to(starts[1]) > 16.0, "Ben walks")
	assert_eq(_coop.differences(), "")
	assert_eq((ann.call("client_world") as ClientWorld).corrections, 0)
	# She leaves and gets her character back.
	var was: Vector2 = CoopFixture.me(ann).position
	ann.call("leave")
	_coop.pump_until(func() -> bool: return not state.players.has(2))
	was = state.away_players[2].position
	ann.call("join", "Some Words for TESTS", 1, "Ann")
	_coop.pump_until(func() -> bool: return CoopFixture.state_of(ann) != null)
	assert_eq([ann.get("local_player_id"), state.players[2].position.distance_to(was) < 60.0], [2, true])
	assert_eq(_coop.differences(), "")


func test_refusals_removing_and_closing() -> void:
	_coop = CoopFixture.new()
	assert_eq(_try("Ann"), &"")
	var ann: Node = _coop.friends[0]
	assert_eq(_try("Again", "Ann"), &"already_connected")
	assert_eq(_try("  "), &"bad_name")
	assert_eq([_try("Ben"), _try("Cat")], [&"", &""])
	assert_eq(_try("Dan"), &"full")
	_watch(ann)
	assert_true(_coop.host.call("host_remove", 2))
	_coop.pump_until(func() -> bool: return not _signals.is_empty())
	assert_eq(_signals[0], ["connection_lost", &"kicked"])
	assert_eq(_try("Ann"), &"kicked")
	_watch(_coop.friends[3])
	_coop.host.call("host_close")
	_coop.pump_until(func() -> bool: return not _signals.is_empty())
	assert_eq(_signals[0], ["connection_lost", &"closed"])


func test_other_versions_are_told_so() -> void:
	_coop = CoopFixture.new()
	for change: Array in [["protocol", 1, &"version_mismatch"], ["game_version", "1.0.0", &"version_mismatch"],
			["content_hash", PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8]), &"content_mismatch"]]:
		var hello: NetProtocol.Hello = NetProtocol.Hello.new()
		hello.game_version = NetProtocol.game_version()
		hello.content_hash = ContentHash.of_game()
		hello.name = "Eve"
		hello.token = Crypto.new().generate_random_bytes(16)
		if change[0] == "content_hash":
			change[1].resize(hello.content_hash.size())
		hello.set(change[0], change[1])
		var client: NetClient = NetClient.new()
		client.start_link(_coop.link(), hello)
		_coop.pump_until(func() -> bool:
			client.poll(0.01, null)
			return client.stage == NetClient.Stage.ENDED)
		assert_eq(client.reason, change[2], str(change[0]))
		client.destroy()


func test_a_difference_is_repaired() -> void:
	_coop = CoopFixture.new()
	var ann: Node = _coop.join("Ann", "", true)
	_coop.pump(20)
	CoopFixture.state_of(ann).players[1].inventory.set_slot(9, ItemStack.new(&"coin", 3))
	var world: ClientWorld = ann.call("client_world")
	_coop.pump_until(func() -> bool: return world.resyncs == 1)
	_coop.pump(60)
	assert_eq([_coop.differences(), world.resyncs], ["", 1])


func _through_relay(delay_ms: float, jitter_ms: float) -> void:
	_coop = CoopFixture.new()
	_relay = TcpRelay.new()
	_relay.delay_ms = delay_ms
	_relay.jitter_ms = jitter_ms
	assert_eq(_relay.open(0, _host_side().socket_port()), OK)
	_coop.code_port = _relay.port()
	_coop.meanwhile = _relay.poll


func test_a_far_friend_with_a_line_that_stops_now_and_then() -> void:
	_through_relay(60.0, 20.0)
	var ann: Node = _coop.join("Ann", "", true)
	_relay.stall_every = 1.5
	_coop.pump(400)
	_relay.stall_every = 0.0
	assert_eq(_coop.differences(), "")
	assert_eq([(ann.call("client_world") as ClientWorld).resyncs, _host_side().bad_messages], [0, 0])
	# The way there and back takes at least 80 ms, and both ends know.
	assert_true((ann.call("client_world") as ClientWorld).net.ping_ms() >= 80, "client")
	assert_true((_host_side()._peers.keys()[0] as NetLink.Peer).ping_ms() >= 80, "host")


## Both ends ping every two seconds. What a friend may send of that fills up again: else everybody
## with a code was thrown out after 200 seconds.
func test_the_pings_of_a_long_evening() -> void:
	_coop = CoopFixture.new()
	var ann: Node = _coop.join("Ann", "", true)
	_watch(ann)
	var ends: Array[SocketLink.SocketPeer] = [_host_side()._peers.keys()[0], (ann.call("client_world") as ClientWorld).net._peer]
	for end: SocketLink.SocketPeer in ends:
		end.controls = RateLimit.new(SocketLink.CONTROLS_PER_SECOND, 6.0)
	for i: int in 15:
		for end: SocketLink.SocketPeer in ends:
			end.ping()
		# Two for each end, and time for four.
		var until: int = Time.get_ticks_msec() + 100
		_coop.pump_until(func() -> bool: return Time.get_ticks_msec() >= until)
	assert_eq(_signals, [] as Array[Array])
	assert_eq([_host_side().bad_messages, _coop.differences()], [0, ""])


func test_a_line_that_goes_dead_ends_for_both() -> void:
	_through_relay(5.0, 0.0)
	var ann: Node = _coop.join("Ann", "", true)
	_watch(ann)
	var state: GameState = CoopFixture.state_of(_coop.host)
	_relay.stalled_until = Time.get_ticks_usec() + 60000000
	var since: int = Time.get_ticks_msec()
	_coop.pump_until(func() -> bool: return not _signals.is_empty() and not state.players.has(2), 14.0)
	var seconds: float = float(Time.get_ticks_msec() - since) / 1000.0
	assert_eq(_signals, [["connection_lost", NetProtocol.REASON_LOST]] as Array[Array])
	assert_false(state.players.has(2), "the host lets go too")
	assert_true(seconds > 5.0 and seconds < 13.0, "after %.1f s" % seconds)


func test_what_a_friend_does_not_take_does_not_pile_up() -> void:
	var server: SocketLink = SocketLink.new()
	assert_eq(server.listen("127.0.0.1", 0, 3), OK)
	# A friend who says hello to the WebSocket and then never reads again.
	var lazy: SocketClientWire = SocketClientWire.new("localhost", "127.0.0.1", server.port(), false)
	var peer: NetLink.Peer = null
	var end: int = Time.get_ticks_msec() + 5000
	while peer == null and Time.get_ticks_msec() < end:
		lazy.poll()
		server.poll(0.0)
		var event: NetLink.Event = server.next_event()
		peer = null if event == null else event.peer
		OS.delay_msec(1)
	assert_true(peer != null)
	peer.accepted = true
	assert_true(peer.can_take(NetProtocol.CHUNK_BYTES))
	var piece: PackedByteArray = PackedByteArray()
	piece.resize(NetProtocol.CHUNK_BYTES)
	var sent: int = 0
	while peer.can_take(piece.size()):
		peer.send(NetProtocol.CHANNEL_SNAPSHOT, piece)
		sent += piece.size()
	assert_true(sent <= SocketLink.WINDOW_BYTES, "%d bytes under way" % sent)
	# Frames are not held back, but there is an end to it.
	piece.resize(60000)
	var reason: StringName = &""
	for i: int in 200:
		peer.send(NetProtocol.CHANNEL_GAME, piece)
		server.poll(0.0)
		var event: NetLink.Event = server.next_event()
		if event != null and event.type == NetLink.EventType.ENDED:
			reason = event.reason
			break
		if i > 100:
			OS.delay_msec(40)
	assert_eq(reason, NetProtocol.REASON_SLOW)
	assert_true((peer as SocketLink.SocketPeer).wire.waiting_bytes() <= SocketLink.MAX_WAITING_BYTES + 100)
	server.destroy()
	lazy.drop()


func test_messages_of_every_size_arrive() -> void:
	var server: SocketLink = SocketLink.new()
	assert_eq(server.listen("127.0.0.1", 0, 3), OK)
	var client: SocketLink = SocketLink.to(func(_number: int) -> SocketClientWire:
		return SocketClientWire.new("localhost", "127.0.0.1", server.port(), false))
	var sizes: Array[int] = [1, 124, 125, 126, 65534, 65535, NetProtocol.MAX_HOST_MESSAGE]
	var got: Array[int] = []
	var end: int = Time.get_ticks_msec() + 8000
	while got.size() < sizes.size() and Time.get_ticks_msec() < end:
		server.poll(0.0)
		client.poll(0.0)
		var event: NetLink.Event = server.next_event()
		if event != null and event.type == NetLink.EventType.CONNECTED:
			event.peer.accepted = true
			for size: int in sizes:
				var bytes: PackedByteArray = PackedByteArray()
				bytes.resize(size)
				bytes.fill(size & 0xff)
				event.peer.send(NetProtocol.CHANNEL_GAME, bytes)
				server.poll(0.0)
		event = client.next_event()
		while event != null:
			if event.type == NetLink.EventType.MESSAGE:
				got.append(event.bytes.size() if event.bytes.count(event.bytes.size() & 0xff) == event.bytes.size() else -1)
			event = client.next_event()
		OS.delay_msec(1)
	assert_eq(got, sizes)
	client.destroy()
	server.destroy()


func test_nobody_there() -> void:
	# A port nobody listens on, and one that answers like the relay when it does not know the code.
	var server: TCPServer = TCPServer.new()
	assert_eq(server.listen(0, "127.0.0.1"), OK)
	var answers: Array[int] = [0]
	var open: Array[StreamPeerTCP] = []
	for expected: StringName in [NetProtocol.REASON_NO_CODE, NetProtocol.REASON_OFFLINE] as Array[StringName]:
		var port: int = server.get_local_port()
		if expected == NetProtocol.REASON_OFFLINE:
			server.stop()
		var client: NetClient = NetClient.new()
		client.start_link(SocketLink.to(func(_number: int) -> SocketClientWire:
			return SocketClientWire.new("localhost", "127.0.0.1", port, false)), NetProtocol.Hello.new())
		var end: int = Time.get_ticks_msec() + 14000
		while client.stage != NetClient.Stage.ENDED and Time.get_ticks_msec() < end:
			client.poll(0.01, null)
			if server.is_listening() and server.is_connection_available():
				open.append(server.take_connection())
				open.back().put_data("HTTP/1.1 530 <none>\r\nContent-Length: 16\r\n\r\nerror code: 1016".to_ascii_buffer())
				answers[0] += 1
			OS.delay_msec(2)
		assert_eq(client.reason, expected)
		client.destroy()
	assert_true(answers[0] >= 3, "it was tried %d times" % answers[0])
