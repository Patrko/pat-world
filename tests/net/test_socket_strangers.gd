extends TestCase
## What anybody who knows a friend code can do to the host (SocketLink's listener): half-open
## connections, garbage, floods, giant messages, web pages. The host stays quick, lets friends in
## and its world does not change. Also the framing itself, against Godot's own WebSocketPeer.

const REQUEST: String = "GET / HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" \
		+ "Sec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n"

## Most a poll() of the host may take while strangers do what they like: about three pictures.
const MAX_POLL_MS: float = 50.0

var _coop: CoopFixture
var _open: Array[StreamPeerTCP] = []
## Longest NetHost.poll() (ms) while strangers did something.
var _worst_ms: float = 0.0


func before_each() -> void:
	_coop = CoopFixture.new()
	_worst_ms = 0.0


func after_each() -> void:
	for tcp: StreamPeerTCP in _open:
		tcp.disconnect_from_host()
	_open.clear()
	_coop.close()
	_coop = null


func _side() -> NetHost:
	return _coop.host.call("net_host")


func _socket_link() -> SocketLink:
	return _side()._links[1] as SocketLink


func _connect(bytes: PackedByteArray = PackedByteArray()) -> StreamPeerTCP:
	var tcp: StreamPeerTCP = StreamPeerTCP.new()
	tcp.connect_to_host("127.0.0.1", _side().socket_port())
	var end: int = Time.get_ticks_msec() + 2000
	while tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < end:
		tcp.poll()
	if not bytes.is_empty():
		tcp.put_data(bytes)
	_open.append(tcp)
	return tcp


## Lets the host work for `seconds`, only its network, and measures it.
func _host_works(seconds: float) -> void:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		var before: int = Time.get_ticks_usec()
		_side().poll(0.016, CoopFixture.state_of(_coop.host))
		_worst_ms = maxf(_worst_ms, float(Time.get_ticks_usec() - before) / 1000.0)
		OS.delay_msec(4)


## No poll() of the host takes long while `work` does something to it. One can take long because
## something else on this computer is busy, so it is measured up to three times: what a stranger
## really could do would be there every time.
func _stays_quick(what: String, work: Callable) -> void:
	var tries: Array[float] = []
	while tries.is_empty() or (tries.min() >= MAX_POLL_MS and tries.size() < 3):
		_worst_ms = 0.0
		work.call()
		tries.append(_worst_ms)
	var message: String = "%s: longest poll() %s ms" % [what, tries]
	print("    " + message)
	if tries.size() > 1:
		_worst_ms = 0.0
		_host_works(0.7)
		message += ", and with nobody there %.1f ms" % _worst_ms
		print("    " + message)
	assert_true(tries.min() < MAX_POLL_MS, message)


## Everything `tcp` got, as text; "closed" at the end when the host closed it.
func _answer(tcp: StreamPeerTCP, seconds: float = 1.0) -> String:
	var out: PackedByteArray = PackedByteArray()
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		_host_works(0.005)
		tcp.poll()
		if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return out.get_string_from_ascii() + "closed"
		if tcp.get_available_bytes() > 0:
			out.append_array(tcp.get_data(tcp.get_available_bytes())[1])
	return out.get_string_from_ascii()


## A frame as a client sends it (masked with zeros).
static func _frame(op: int, data: PackedByteArray, last: bool = true) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray([(0x80 if last else 0) | op])
	if data.size() < 126:
		out.append(0x80 | data.size())
	else:
		out.append_array([0x80 | 126, data.size() >> 8, data.size() & 0xff])
	out.append_array([0, 0, 0, 0])
	out.append_array(data)
	return out


func test_only_the_games_own_handshake_is_answered() -> void:
	assert_true(_answer(_connect((REQUEST + "\r\n").to_ascii_buffer()), 0.3).contains("s3pPLMBiTxaQ9kYGzzhZRbK+xOo="), "RFC 6455's example")
	_stays_quick("other handshakes", func() -> void:
		for bad: String in [REQUEST + "Origin: https://example.org\r\n\r\n", "GET / HTTP/1.1\r\nHost: x\r\n\r\n",
				REQUEST.replace("GET", "POST") + "\r\n", REQUEST.replace("13", "8") + "\r\n", REQUEST.replace("==", "") + "\r\n",
				"\r\n\r\n", "nonsense\r\n\r\n"]:
			var answer: String = _answer(_connect(bad.to_ascii_buffer()))
			assert_true(answer.begins_with("HTTP/1.1 400") and answer.ends_with("closed"), "%s -> %s" % [bad.left(40).c_escape(), answer.left(30)])
		var endless: String = _answer(_connect((REQUEST + "X: " + "y".repeat(20000)).to_ascii_buffer()))
		assert_true(endless.ends_with("closed"), "an endless request"))
	assert_true(_side()._peers.size() <= 1, "only the first is a peer")


func test_people_standing_in_the_door_do_not_block_it() -> void:
	# Connected and silent, with half a handshake, and with a whole one but no greeting.
	for round: int in 3:
		for text: String in ["", REQUEST, REQUEST + "\r\n"]:
			for i: int in 4:
				_connect(text.to_ascii_buffer())
	_host_works(0.5)
	assert_true(_socket_link()._peers.size() <= SocketLink.MAX_STRANGERS, "%d at once" % _socket_link()._peers.size())
	var since: int = Time.get_ticks_msec()
	var ann: Node = _coop.join("Ann", "", true)
	assert_true(CoopFixture.state_of(ann) != null)
	print("    36 strangers in front of the door: in after %.1f s" % (float(Time.get_ticks_msec() - since) / 1000.0))
	_coop.pump_until(func() -> bool: return _socket_link()._peers.size() == 1)
	assert_eq(_side()._peers.size(), 1, "they all had to go, Ann did not")


func test_a_world_full_of_friends_still_answers() -> void:
	for player_name: String in ["Ann", "Ben", "Cat"]:
		_coop.join(player_name, "", true)
	for i: int in 6:
		_connect((REQUEST + "\r\n").to_ascii_buffer())
	var dan: Node = _coop.start_join("Dan", "", true)
	var reasons: Array[StringName] = []
	dan.connect("join_failed", func(reason: StringName) -> void: reasons.append(reason))
	_coop.pump_until(func() -> bool: return not reasons.is_empty())
	assert_eq(reasons, [&"full"] as Array[StringName])
	assert_eq(_coop.differences(), "")


func _is_ended(tcp: StreamPeerTCP) -> bool:
	return _answer(tcp, 5.0).ends_with("closed")


func test_nonsense_ends_the_connection_and_nothing_else() -> void:
	var state: GameState = CoopFixture.state_of(_coop.host)
	var hello: String = REQUEST + "\r\n"
	var huge: PackedByteArray = PackedByteArray([0x82, 0xff, 0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0])
	var negative: PackedByteArray = PackedByteArray([0x82, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0])
	var big: PackedByteArray = PackedByteArray()
	big.resize(NetProtocol.MAX_CLIENT_MESSAGE + 1)
	var all: Array[Array] = [["a giant message", huge], ["a negative size", negative], ["over the limit", _frame(2, big)],
			["over the limit in pieces", _frame(2, big.slice(0, big.size() / 2 + 1), false) + _frame(0, big.slice(0, big.size() / 2 + 1))],
			["not masked", PackedByteArray([0x82, 0x01, 0x00])], ["reserved bits", PackedByteArray([0xf2, 0x81, 0, 0, 0, 0, 0])],
			["text", _frame(1, "hello".to_ascii_buffer())], ["an empty message", _frame(2, PackedByteArray())],
			["a piece of nothing", _frame(0, PackedByteArray([1]))], ["a long ping", _frame(9, big.slice(0, 200))],
			["an unknown control", _frame(11, PackedByteArray())], ["a goodbye", _frame(8, PackedByteArray())],
			["hello, but wrong", _frame(2, PackedByteArray([0, 1, 2, 3]))], ["pings without end", _many(_frame(9, PackedByteArray([1])), 5000)],
			["own pings without end", _many(_frame(2, PackedByteArray([255, 1, 0, 0, 0, 0])), 5000)],
			["nonsense for the link", _many(_frame(2, PackedByteArray([255, 9])), 60)],
			["an unknown channel", _many(_frame(2, PackedByteArray([7, 1])), 60)]]
	_stays_quick("nonsense", func() -> void:
		for bad: Array in all:
			assert_true(_is_ended(_connect(hello.to_ascii_buffer() + bad[1])), bad[0]))
	_host_works(0.1)
	assert_eq([_side()._peers.size(), state.players.size()], [0, 1])


static func _many(bytes: PackedByteArray, count: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	for i: int in count:
		out.append_array(bytes)
	return out


func test_a_flood_does_not_stop_the_game() -> void:
	# As much as this computer can send: tiny messages, pings, and big ones, before any greeting.
	var big: PackedByteArray = PackedByteArray()
	big.resize(NetProtocol.MAX_CLIENT_MESSAGE)
	for flood: Array in [["tiny messages", _many(_frame(2, PackedByteArray([0, 9])), 20000)],
			["pings", _many(_frame(9, PackedByteArray([1])), 20000)], ["big messages", _many(_frame(2, big), 40)]]:
		var bytes: PackedByteArray = flood[1]
		_stays_quick(flood[0], func() -> void:
			var tcp: StreamPeerTCP = _connect((REQUEST + "\r\n").to_ascii_buffer())
			var end: int = Time.get_ticks_msec() + 700
			while Time.get_ticks_msec() < end and tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				tcp.poll()
				tcp.put_partial_data(bytes)
				_host_works(0.004))
	_host_works(SocketLink.CLOSING_SECONDS + 0.2)
	assert_eq(_socket_link()._peers.size(), 0)


## Why a flood cannot take long, without a clock: one poll() only looks at so much, however much waits.
func test_one_poll_only_takes_so_much() -> void:
	var server: TCPServer = TCPServer.new()
	assert_eq(server.listen(0, "127.0.0.1"), OK)
	for flood: Array in [["tiny messages", _many(_frame(2, PackedByteArray([0])), 20000), 1],
			["empty requests", "\r".repeat(100000).to_ascii_buffer(), 0]]:
		var tcp: StreamPeerTCP = StreamPeerTCP.new()
		assert_eq(tcp.connect_to_host("127.0.0.1", server.get_local_port()), OK)
		var end: int = Time.get_ticks_msec() + 5000
		while not server.is_connection_available() and Time.get_ticks_msec() < end:
			tcp.poll()
		var wire: SocketServerWire = SocketServerWire.new(server.take_connection())
		if flood[2] == 1:
			wire.state = SocketWire.State.OPEN
		var bytes: PackedByteArray = flood[1]
		var messages: int = 0
		for i: int in 40:
			tcp.poll()
			if tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				bytes = bytes.slice(tcp.put_partial_data(bytes)[1])
			OS.delay_msec(1)
			var before: int = wire._in.size()
			wire.poll()
			var now: int = 0
			while not wire.next_message().is_empty():
				now += 1
			messages += now
			if not assert_true(now <= SocketWire.MAX_FRAMES and wire._in.size() <= before + wire.read_bytes, "%s: %d messages, %d bytes" % [
					flood[0], now, wire._in.size() - before]):
				break
		assert_true(messages > SocketWire.MAX_FRAMES or flood[2] == 0, "%s: %d messages came" % [flood[0], messages])
		tcp.disconnect_from_host()


func test_godots_own_websocket_understands_the_host() -> void:
	var peer: WebSocketPeer = WebSocketPeer.new()
	assert_eq(peer.connect_to_url("ws://127.0.0.1:%d/" % _side().socket_port()), OK)
	var hello: NetProtocol.Hello = NetProtocol.Hello.new()
	hello.game_version = "0.0.1"
	hello.content_hash = ContentHash.of_game()
	hello.name = "Eve"
	hello.token = Crypto.new().generate_random_bytes(16)
	var sent: bool = false
	var end: int = Time.get_ticks_msec() + 5000
	while peer.get_ready_state() != WebSocketPeer.STATE_CLOSED and Time.get_ticks_msec() < end:
		peer.poll()
		_host_works(0.004)
		if peer.get_ready_state() == WebSocketPeer.STATE_OPEN and not sent:
			sent = true
			peer.send(PackedByteArray([0]) + NetProtocol.hello(hello))
	assert_eq(peer.get_close_code(), SocketLink.CLOSE_BASE + NetProtocol.reason_code(NetProtocol.REASON_VERSION))


func test_the_client_understands_godots_own_websocket() -> void:
	var server: TCPServer = TCPServer.new()
	assert_eq(server.listen(0, "127.0.0.1"), OK)
	var wire: SocketClientWire = SocketClientWire.new("localhost", "127.0.0.1", server.get_local_port(), false)
	var other: WebSocketPeer = WebSocketPeer.new()
	other.inbound_buffer_size = 100000
	var big: PackedByteArray = PackedByteArray()
	big.resize(40000)
	for i: int in big.size():
		big[i] = i * 7 & 0xff
	var got: Array[PackedByteArray] = []
	var back: PackedByteArray = PackedByteArray()
	var step: int = 0
	var end: int = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < end and wire.state != SocketWire.State.CLOSED:
		if server.is_connection_available():
			assert_eq(other.accept_stream(server.take_connection()), OK)
		other.poll()
		wire.poll()
		if step == 0 and other.get_ready_state() == WebSocketPeer.STATE_OPEN:
			step = 1
			other.send(big)
			other.send(PackedByteArray([5]))
		var message: PackedByteArray = wire.next_message()
		if not message.is_empty():
			got.append(message)
			if got.size() == 1:
				wire.send(message)
		if other.get_available_packet_count() > 0:
			back = other.get_packet()
			other.close(4003, "x")
		OS.delay_msec(1)
	assert_true(got == ([big, PackedByteArray([5])] as Array[PackedByteArray]), "%d messages" % got.size())
	assert_true(back == big, "the echo")
	assert_eq([wire.state, wire.close_code], [SocketWire.State.CLOSED, 4003])
