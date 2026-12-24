class_name SocketLink
extends NetLink
## NetLink over WebSockets (TCP), for a friend code: the host listens on 127.0.0.1 only, and
## the tunnel program (TunnelProcess) brings the friends' connections there.
##
## A message is one binary WebSocket message: the channel (u8) and the bytes. TCP loses
## nothing and keeps the order, so reliable and unreliable are the same, and frames are not
## sent twice. Channel CONTROL is the link's own:
## - PING / PONG with a number (u32), every PING_SECONDS and after every big message: measures
##   the way, keeps relays from dropping a quiet connection, and shows how much of what was
##   sent has arrived. What waits sits somewhere in the relay, invisible from here; so big
##   messages (snapshots) only go out while less than WINDOW_BYTES are unseen (can_take()), and
##   the frames behind them are not held up for long.
## - END with the reason (u8). The same reason is in the close code (CLOSE_BASE + it), in case
##   only that gets through.
## Dead ends: nothing heard for SILENT_SECONDS is REASON_LOST; a ping that is not answered for
## SLOW_SECONDS although the other end talks, or MAX_WAITING_BYTES that the network does not
## take, is REASON_SLOW.
##
## Strangers (host): everybody who knows the code can connect, and all of them seem to come
## from this computer. Until NetHost accepted a connection it has HANDSHAKE_SECONDS for the
## WebSocket handshake (then NetHost's time for the greeting), is read slowly, and there are at
## most MAX_STRANGERS of them; one that says nothing makes room for a new one after
## STRANGER_SECONDS, so nobody can block the door by just standing in it. New connections are
## taken at a limited rate; the others wait in the network.
##
## Client: SocketClientWire connects; when it did not get through, the link tries again for a few
## seconds and then says why.

const CONTROL: int = 255
const PING: int = 1
const PONG: int = 2
const END: int = 3
const CLOSE_BASE: int = 4000

const PING_SECONDS: float = 2.0
const SILENT_SECONDS: float = 10.0
const SLOW_SECONDS: float = 15.0
const CLOSING_SECONDS: float = 3.0
const BIG_BYTES: int = 4096
const WINDOW_BYTES: int = 32768
const MAX_WAITING_BYTES: int = 262144
const MAX_OPEN_PINGS: int = 64

const HANDSHAKE_SECONDS: float = 5.0
const MAX_STRANGERS: int = 4
const STRANGER_SECONDS: float = 1.0
const ARRIVALS_PER_SECOND: float = 5.0
const ARRIVALS_AT_ONCE: float = 12.0
const FRIEND_READ_BYTES: int = 16384
## Control messages a friend may send per second and at once.
const CONTROLS_PER_SECOND: float = 40.0
const CONTROLS_AT_ONCE: float = 200.0

## Client: seconds until it gives up when nobody answers to the code, and when there is no
## way out to the internet; the rest between two tries.
const NOT_FOUND_SECONDS: float = 7.0
const OFFLINE_SECONDS: float = 4.0
const RETRY_SECONDS: float = 2.0


class SocketPeer:
	extends NetLink.Peer
	var wire: SocketWire
	var controls: RateLimit = RateLimit.new(CONTROLS_PER_SECOND, CONTROLS_AT_ONCE)
	var since: int = Time.get_ticks_msec()
	## CONNECTED was told, ENDED was told (or nobody wants to hear it).
	var known: bool = false
	var over: bool = false
	var reason: StringName = NetProtocol.REASON_LOST
	var heard: int = since
	var ending_since: int = -1
	var sent: int = 0
	var seen: int = 0
	var sent_total: Vector2i = Vector2i.ZERO
	var _ping_number: int = 0
	var _next_ping: int = 0
	## Pings under way: [number, usec, bytes sent before it].
	var _pings: Array[PackedInt64Array] = []
	var _ping_ms: float = 0.0

	func _init(p_wire: SocketWire) -> void:
		wire = p_wire

	func send(channel: int, bytes: PackedByteArray, _reliable: bool = true) -> void:
		if ending_since >= 0 or wire.state != SocketWire.State.OPEN:
			return
		if wire.waiting_bytes() + bytes.size() > MAX_WAITING_BYTES:
			end(NetProtocol.REASON_SLOW)
			return
		_put(channel, bytes)
		if bytes.size() >= BIG_BYTES:
			ping()

	func can_take(bytes: int) -> bool:
		return sent - seen + bytes <= WINDOW_BYTES

	func end(p_reason: StringName) -> void:
		if ending_since >= 0:
			return
		reason = p_reason
		var code: int = NetProtocol.reason_code(p_reason)
		_put(CONTROL, PackedByteArray([END, code]))
		ending_since = Time.get_ticks_msec()
		wire.close(CLOSE_BASE + code)

	func refuse(p_reason: StringName) -> void:
		end(p_reason)
		over = true

	func reset() -> void:
		over = true
		wire.drop()

	func ping_ms() -> int:
		return roundi(_ping_ms)

	func ping() -> void:
		if _pings.size() >= MAX_OPEN_PINGS:
			return
		_ping_number = (_ping_number + 1) & 0x7fffffff
		_next_ping = Time.get_ticks_msec() + int(PING_SECONDS * 1000.0)
		var bytes: PackedByteArray = PackedByteArray([PING, 0, 0, 0, 0])
		bytes.encode_u32(1, _ping_number)
		_put(CONTROL, bytes)
		_pings.append(PackedInt64Array([_ping_number, Time.get_ticks_usec(), sent]))

	## Time passes; pings when it is time. The reason to end the connection now, or &"".
	func watch(now: int) -> StringName:
		if now - heard > int(SILENT_SECONDS * 1000.0):
			return NetProtocol.REASON_LOST
		if not _pings.is_empty() and Time.get_ticks_usec() - _pings[0][1] > int(SLOW_SECONDS * 1000000.0):
			return NetProtocol.REASON_SLOW
		if now >= _next_ping:
			ping()
		return &""

	## A control message. False when it makes no sense.
	func on_control(bytes: PackedByteArray) -> bool:
		if bytes.size() == 6 and bytes[1] == PING:
			bytes[1] = PONG
			_put(CONTROL, bytes.slice(1))
			return true
		if bytes.size() == 6 and bytes[1] == PONG:
			_on_pong(bytes.decode_u32(2))
			return true
		if bytes.size() == 3 and bytes[1] == END:
			reason = NetProtocol.reason_of(bytes[2])
			ending_since = Time.get_ticks_msec()
			wire.close(CLOSE_BASE + bytes[2])
			return true
		return false

	func _on_pong(number: int) -> void:
		for i: int in _pings.size():
			if _pings[i][0] == number:
				var ms: float = float(Time.get_ticks_usec() - _pings[i][1]) / 1000.0
				_ping_ms = ms if _ping_ms == 0.0 else lerpf(_ping_ms, ms, 0.2)
				seen = _pings[i][2]
				_pings = _pings.slice(i + 1)
				return

	func _put(channel: int, bytes: PackedByteArray) -> void:
		var message: PackedByteArray = PackedByteArray([channel])
		message.append_array(bytes)
		sent += message.size()
		sent_total.x += message.size() + (2 if message.size() < 126 else 4)
		wire.send(message)


var _server: TCPServer = null
var _max_peers: int = 0
var _peers: Array[SocketPeer] = []
var _events: Array[NetLink.Event] = []
var _arrivals: RateLimit = RateLimit.new(ARRIVALS_PER_SECOND, ARRIVALS_AT_ONCE)
var _last_ms: int = Time.get_ticks_msec()
## Sent and received by connections that are gone.
var _traffic: Vector2i = Vector2i.ZERO

## Client: makes the wire for try number n; null when there is nothing to try any more.
var _make: Callable = Callable()
var _tries: int = 0
var _started: int = 0
var _rest_until: int = 0


## A client's link that is on its way through the wires that `make` gives: (try: int) ->
## SocketClientWire.
static func to(make: Callable) -> SocketLink:
	var link: SocketLink = SocketLink.new()
	link._make = make
	link._started = Time.get_ticks_msec()
	link._try()
	return link


## The way to the world behind the friend code `code` (FriendCode.parse). Every second try asks the
## name servers for the world itself, in case the usual way in is blocked or gone.
static func to_code(code: String) -> SocketLink:
	var world: String = FriendCode.host_name(code)
	return to(func(number: int) -> SocketClientWire:
		return SocketClientWire.new(world, SocketClientWire.EDGE if number % 2 == 0 else world))


func listen(bind_address: String, port_number: int, max_peers: int) -> Error:
	_max_peers = max_peers
	_server = TCPServer.new()
	var error: Error = _server.listen(port_number, bind_address)
	if error != OK:
		_server = null
	return error


func port() -> int:
	return 0 if _server == null else _server.get_local_port()


func poll(_delta: float) -> void:
	# Real time, also in tests that let game time fly: this is about the network.
	var now: int = Time.get_ticks_msec()
	if _server != null:
		_arrivals.refill(float(now - _last_ms) / 1000.0)
		_accept(now)
	elif not _make.is_null():
		_poll_client(now)
	for i: int in range(_peers.size() - 1 if _make.is_null() else -1, -1, -1):
		_poll_peer(_peers[i], now)
		if _peers[i].wire.state == SocketWire.State.CLOSED:
			_traffic += _peers[i].sent_total
			_peers.remove_at(i)
	# Last: the peers' limits fill up by the time since then too.
	_last_ms = now


func next_event() -> NetLink.Event:
	return null if _events.is_empty() else _events.pop_front()


func flush() -> void:
	for peer: SocketPeer in _peers:
		if peer.wire.state == SocketWire.State.OPEN:
			peer.wire.flush()


func destroy() -> void:
	_make = Callable()
	for peer: SocketPeer in _peers:
		peer.reset()
	_peers.clear()
	_events.clear()
	if _server != null:
		_server.stop()
		_server = null


func pop_traffic() -> Vector2i:
	var out: Vector2i = _traffic
	_traffic = Vector2i.ZERO
	for peer: SocketPeer in _peers:
		out += peer.sent_total
		peer.sent_total = Vector2i.ZERO
	return out


# --- peers -----------------------------------------------------------------------------

func _poll_peer(peer: SocketPeer, now: int) -> void:
	var wire: SocketWire = peer.wire
	if peer.accepted and wire is SocketServerWire:
		(wire as SocketServerWire).read_bytes = FRIEND_READ_BYTES
	wire.poll()
	if wire.state == SocketWire.State.CONNECTING:
		if _server != null and now - peer.since > int(HANDSHAKE_SECONDS * 1000.0):
			wire.drop()
		return
	if not peer.known and wire.state == SocketWire.State.OPEN:
		peer.known = true
		peer.heard = now
		_events.append(NetLink.Event.new(NetLink.EventType.CONNECTED, peer))
	peer.controls.refill(float(now - _last_ms) / 1000.0)
	while true:
		var message: PackedByteArray = wire.next_message()
		if message.is_empty():
			break
		peer.heard = now
		peer.sent_total.y += message.size() + 6
		if not peer.over:
			_on_message(peer, message)
	if peer.ending_since >= 0:
		if now - peer.ending_since > int(CLOSING_SECONDS * 1000.0):
			wire.drop()
	elif wire.state == SocketWire.State.OPEN:
		var reason: StringName = peer.watch(now)
		if not reason.is_empty():
			peer.end(reason)
		if reason == NetProtocol.REASON_LOST:
			wire.drop()
	if wire.state == SocketWire.State.CLOSED:
		if peer.ending_since < 0 and wire.close_code > CLOSE_BASE:
			peer.reason = NetProtocol.reason_of(wire.close_code - CLOSE_BASE)
		_tell_end(peer)


func _on_message(peer: SocketPeer, message: PackedByteArray) -> void:
	if message[0] != CONTROL:
		# An unknown channel is an empty message: NetHost and NetClient do not like those.
		_events.append(NetLink.Event.new(NetLink.EventType.MESSAGE, peer,
				message.slice(1) if message[0] < NetProtocol.CHANNELS else PackedByteArray()))
	elif peer.ending_since < 0 and (not peer.controls.take() or not peer.on_control(message)):
		_events.append(NetLink.Event.new(NetLink.EventType.MESSAGE, peer))
	elif peer.ending_since >= 0:
		# It says goodbye; the connection itself may take a moment more.
		_tell_end(peer)


func _tell_end(peer: SocketPeer) -> void:
	if peer.known and not peer.over:
		_events.append(NetLink.Event.new(NetLink.EventType.ENDED, peer, PackedByteArray(), peer.reason))
	peer.over = true


# --- host ------------------------------------------------------------------------------

func _accept(now: int) -> void:
	while _server.is_connection_available():
		var strangers: Array[SocketPeer] = _peers.filter(func(p: SocketPeer) -> bool: return not p.accepted)
		if strangers.size() >= MAX_STRANGERS or _peers.size() >= _max_peers:
			# The one that has been standing there longest makes room.
			if strangers.is_empty() or now - strangers[0].since < int(STRANGER_SECONDS * 1000.0):
				return
			strangers[0].wire.drop()
			_tell_end(strangers[0])
			_peers.erase(strangers[0])
		if not _arrivals.take():
			return
		_peers.append(SocketPeer.new(SocketServerWire.new(_server.take_connection())))


# --- client ----------------------------------------------------------------------------

func _try() -> void:
	_rest_until = 0
	_peers.assign([SocketPeer.new(_make.call(_tries))])
	_tries += 1


func _poll_client(now: int) -> void:
	if _peers.is_empty():
		if now >= _rest_until:
			_try()
		return
	var wire: SocketClientWire = _peers[0].wire as SocketClientWire
	if wire.state == SocketWire.State.CONNECTING:
		wire.poll()
	if wire.state == SocketWire.State.OPEN:
		_make = Callable()
	if wire.state != SocketWire.State.CLOSED:
		return
	_peers.clear()
	_rest_until = now + int(RETRY_SECONDS * 1000.0)
	var offline: bool = wire.failure == SocketClientWire.Failure.NO_INTERNET
	if float(now - _started) / 1000.0 > (OFFLINE_SECONDS if offline else NOT_FOUND_SECONDS):
		_make = Callable()
		_events.append(NetLink.Event.new(NetLink.EventType.ENDED, null, PackedByteArray(),
				NetProtocol.REASON_OFFLINE if offline else NetProtocol.REASON_NO_CODE))
