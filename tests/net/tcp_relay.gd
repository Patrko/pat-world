class_name TcpRelay
extends RefCounted
## A bad network between a friend and the host's SocketLink for the co-op tests: takes TCP
## connections on one port of this computer and passes the bytes on to another (and the answers
## back), each piece after a delay but always in order: what comes late holds up all that follows,
## and then everything arrives in one burst, as over TCP with loss, and through the friend code's relay.

class Way:
	extends RefCounted
	var from: StreamPeerTCP
	var to: StreamPeerTCP
	var last_due: int = 0
	## Waiting pieces: [due usec, bytes].
	var waiting: Array[Array] = []


## One way, in milliseconds: delay + a random part up to `jitter` more or less.
var delay_ms: float = 0.0
var jitter_ms: float = 0.0
## Every so many seconds nothing gets through for `stall_ms`.
var stall_every: float = 0.0
var stall_ms: float = 300.0
## Until this time (usec) nothing gets through; it comes afterwards.
var stalled_until: int = 0
## Bytes that were passed on.
var passed: int = 0

var _server: TCPServer = TCPServer.new()
var _ways: Array[Way] = []
var _target: int = 0
var _next_stall: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func open(port: int, target_port: int) -> Error:
	_target = target_port
	_rng.seed = port
	return _server.listen(port, "127.0.0.1")


func port() -> int:
	return _server.get_local_port()


func connections() -> int:
	return _ways.size() / 2


func close() -> void:
	_server.stop()
	for way: Way in _ways:
		way.from.disconnect_from_host()
	_ways.clear()


func poll() -> void:
	var now: int = Time.get_ticks_usec()
	if stall_every > 0.0 and now >= _next_stall:
		if _next_stall > 0:
			stalled_until = now + int(stall_ms * 1000.0)
		_next_stall = now + int(stall_every * 1000000.0 * _rng.randf_range(0.7, 1.3))
	while _server.is_connection_available():
		var down: StreamPeerTCP = _server.take_connection()
		var up: StreamPeerTCP = StreamPeerTCP.new()
		up.connect_to_host("127.0.0.1", _target)
		for ends: Array in [[down, up], [up, down]]:
			var way: Way = Way.new()
			way.from = ends[0]
			way.to = ends[1]
			_ways.append(way)
	for i: int in range(_ways.size() - 1, -1, -1):
		if not _poll_way(_ways[i], now):
			_ways.remove_at(i)


## False when the connection is over.
func _poll_way(way: Way, now: int) -> bool:
	way.from.poll()
	way.to.poll()
	if way.from.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		way.from.set_no_delay(true)
		var ready: int = way.from.get_available_bytes()
		if ready > 0:
			var wait: float = maxf(delay_ms + _rng.randf_range(-jitter_ms, jitter_ms), 0.0)
			way.last_due = maxi(way.last_due, now + int(wait * 1000.0))
			way.waiting.append([way.last_due, way.from.get_data(ready)[1]])
	if way.to.get_status() == StreamPeerTCP.STATUS_CONNECTED and now >= stalled_until:
		while not way.waiting.is_empty() and way.waiting[0][0] <= now:
			var bytes: PackedByteArray = way.waiting[0][1]
			var result: Array = way.to.put_partial_data(bytes)
			if result[0] != OK:
				return false
			passed += result[1]
			if result[1] < bytes.size():
				way.waiting[0][1] = bytes.slice(result[1])
				break
			way.waiting.pop_front()
	var ended: bool = way.from.get_status() == StreamPeerTCP.STATUS_NONE or way.from.get_status() == StreamPeerTCP.STATUS_ERROR
	if ended and way.waiting.is_empty():
		way.to.disconnect_from_host()
	return not (ended and way.waiting.is_empty())
