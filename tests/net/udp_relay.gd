class_name UdpRelay
extends RefCounted
## A bad network between a friend and the host for the co-op tests: takes UDP packets on
## one port of this computer and passes them on to another (and the answers back), each
## after a delay, some never. Below ENet, so ENet has to repair the loss.

class Link:
	extends RefCounted
	var address: String = ""
	var port: int = 0
	## Socket towards the host that stands for this sender.
	var up: PacketPeerUDP = PacketPeerUDP.new()


## One way, in milliseconds: delay + a random part up to `jitter` more or less.
var delay_ms: float = 0.0
var jitter_ms: float = 0.0
## Share of the packets that is lost, 0..1, in each direction.
var loss: float = 0.0
## Until this time (usec) nothing gets through; it comes afterwards.
var stalled_until: int = 0
var passed: int = 0
var lost: int = 0

var _down: PacketPeerUDP = PacketPeerUDP.new()
var _links: Dictionary[String, Link] = {}
var _target: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Waiting packets: [due usec, link, bytes, towards the host].
var _waiting: Array[Array] = []


func open(port: int, target_port: int) -> Error:
	_target = target_port
	_rng.seed = port
	return _down.bind(port, "127.0.0.1")


func poll() -> void:
	var now: int = Time.get_ticks_usec()
	while _down.get_available_packet_count() > 0:
		var bytes: PackedByteArray = _down.get_packet()
		var key: String = "%s:%d" % [_down.get_packet_ip(), _down.get_packet_port()]
		if not _links.has(key):
			var link: Link = Link.new()
			link.address = _down.get_packet_ip()
			link.port = _down.get_packet_port()
			link.up.bind(0, "127.0.0.1")
			link.up.set_dest_address("127.0.0.1", _target)
			_links[key] = link
		_take(_links[key], bytes, true, now)
	for link: Link in _links.values():
		while link.up.get_available_packet_count() > 0:
			var bytes: PackedByteArray = link.up.get_packet()
			if link.up.get_packet_error() == OK:
				_take(link, bytes, false, now)
	if now < stalled_until:
		return
	var later: Array[Array] = []
	for packet: Array in _waiting:
		if packet[0] > now:
			later.append(packet)
			continue
		var link: Link = packet[1]
		var bytes: PackedByteArray = packet[2]
		if packet[3]:
			link.up.put_packet(bytes)
		else:
			_down.set_dest_address(link.address, link.port)
			_down.put_packet(bytes)
		passed += 1
	_waiting = later


func _take(link: Link, bytes: PackedByteArray, to_host: bool, now: int) -> void:
	if _rng.randf() < loss:
		lost += 1
		return
	var wait: float = maxf(delay_ms + _rng.randf_range(-jitter_ms, jitter_ms), 0.0)
	_waiting.append([now + int(wait * 1000.0), link, bytes, to_host])
