class_name EnetLink
extends NetLink
## NetLink over UDP with Godot's ENet, for an address: the same network, a VPN such as
## Tailscale, a forwarded port. ENet repairs lost packets, orders each channel for itself and
## carries the reason of the end in its own disconnect message.

## ENet gives a silent connection up after this long (ms).
const TIMEOUT_MIN_MS: int = 6000
const TIMEOUT_MAX_MS: int = 10000
## Seconds until an address that does not answer counts as unreachable.
const CONNECT_SECONDS: float = 8.0


class EnetPeer:
	extends NetLink.Peer
	var enet: ENetPacketPeer
	## Let go without an ENDED event: EnetLink forgets it.
	var gone: bool = false

	func _init(p_enet: ENetPacketPeer) -> void:
		enet = p_enet

	func send(channel: int, bytes: PackedByteArray, reliable: bool = true) -> void:
		enet.send(channel, bytes, ENetPacketPeer.FLAG_RELIABLE if reliable else 0)

	func end(reason: StringName) -> void:
		enet.peer_disconnect_later(NetProtocol.reason_code(reason))

	func refuse(reason: StringName) -> void:
		gone = true
		enet.peer_disconnect_now(NetProtocol.reason_code(reason))

	func reset() -> void:
		gone = true
		enet.reset()

	func ping_ms() -> int:
		return int(enet.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


var _enet: ENetConnection = null
var _peers: Dictionary[ENetPacketPeer, EnetPeer] = {}
## Client: where to, the running name lookup, and how long it has been trying.
var _is_client: bool = false
var _port: int = 0
var _resolving: int = -1
var _connected: bool = false
var _seconds: float = 0.0
## Client: the end that next_event() has to tell.
var _over: NetLink.Event = null


## A client's link that is on its way to `address` (checked before: NetClient.is_address).
static func to(address: String, port_number: int) -> EnetLink:
	var link: EnetLink = EnetLink.new()
	link._is_client = true
	link._port = port_number
	if address.is_valid_ip_address():
		link._connect_to(address)
	else:
		link._resolving = IP.resolve_hostname_queue_item(address)
		if link._resolving == IP.RESOLVER_INVALID_ID:
			link._end_client(NetProtocol.REASON_ADDRESS)
	return link


func listen(bind_address: String, port_number: int, max_peers: int) -> Error:
	# Tried with a plain socket first: ENet logs an error for a port that is in use.
	var probe: PacketPeerUDP = PacketPeerUDP.new()
	var free: Error = probe.bind(port_number, bind_address)
	probe.close()
	if free != OK:
		return free
	_enet = ENetConnection.new()
	var error: Error = _enet.create_host_bound(bind_address, port_number, max_peers, NetProtocol.CHANNELS)
	if error != OK:
		_enet = null
	return error


func port() -> int:
	return 0 if _enet == null else _enet.get_local_port()


func loses_packets() -> bool:
	return true


func poll(delta: float) -> void:
	for enet: ENetPacketPeer in _peers.keys():
		if _peers[enet].gone:
			_peers.erase(enet)
	if not _is_client or _over != null:
		return
	if _resolving >= 0:
		_poll_resolver()
	elif not _connected and _enet != null:
		_seconds += delta


func next_event() -> NetLink.Event:
	if _over != null or _enet == null:
		var over: NetLink.Event = _over
		_over = null
		return over
	while true:
		var event: Array = _enet.service()
		var type: ENetConnection.EventType = event[0]
		if type == ENetConnection.EVENT_ERROR and _is_client:
			return NetLink.Event.new(NetLink.EventType.ENDED, null, PackedByteArray(), NetProtocol.REASON_LOST)
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			if _is_client and not _connected and _seconds > CONNECT_SECONDS:
				_seconds = 0.0
				return NetLink.Event.new(NetLink.EventType.ENDED, null, PackedByteArray(), NetProtocol.REASON_UNREACHABLE)
			return null
		var made: NetLink.Event = _event(type, event)
		if made != null:
			return made
	return null


func flush() -> void:
	if _enet != null:
		_enet.flush()


func destroy() -> void:
	if _resolving >= 0:
		IP.erase_resolve_item(_resolving)
		_resolving = -1
	_peers.clear()
	if _enet != null:
		_enet.destroy()
		_enet = null


func pop_traffic() -> Vector2i:
	if _enet == null:
		return Vector2i.ZERO
	return Vector2i(int(_enet.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)),
			int(_enet.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)))


func _event(type: ENetConnection.EventType, event: Array) -> NetLink.Event:
	var enet: ENetPacketPeer = event[1]
	match type:
		ENetConnection.EVENT_CONNECT:
			if _is_client:
				_connected = true
			else:
				enet.set_timeout(32, TIMEOUT_MIN_MS, TIMEOUT_MAX_MS)
				# Never hold back the unreliable copies because the ping changes.
				enet.throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)
				_peers[enet] = EnetPeer.new(enet)
			return NetLink.Event.new(NetLink.EventType.CONNECTED, _peers[enet])
		ENetConnection.EVENT_DISCONNECT:
			var peer: EnetPeer = _peers.get(enet, null)
			_peers.erase(enet)
			var code: int = event[2]
			if _is_client and not _connected and code == 0:
				return NetLink.Event.new(NetLink.EventType.ENDED, peer, PackedByteArray(), NetProtocol.REASON_UNREACHABLE)
			if peer != null:
				return NetLink.Event.new(NetLink.EventType.ENDED, peer, PackedByteArray(), NetProtocol.reason_of(code))
		ENetConnection.EVENT_RECEIVE:
			var bytes: PackedByteArray = enet.get_packet()
			if _peers.has(enet):
				return NetLink.Event.new(NetLink.EventType.MESSAGE, _peers[enet], bytes)
	return null


func _poll_resolver() -> void:
	var status: IP.ResolverStatus = IP.get_resolve_item_status(_resolving)
	if status == IP.RESOLVER_STATUS_WAITING:
		return
	var ip: String = IP.get_resolve_item_address(_resolving) if status == IP.RESOLVER_STATUS_DONE else ""
	IP.erase_resolve_item(_resolving)
	_resolving = -1
	if ip.is_empty():
		_end_client(NetProtocol.REASON_ADDRESS)
	else:
		_connect_to(ip)


func _connect_to(ip: String) -> void:
	_enet = ENetConnection.new()
	# A game on this computer needs no socket that others can see.
	var local: bool = ip.begins_with("127.")
	var error: Error = _enet.create_host_bound("127.0.0.1" if local else "*", 0, 1, NetProtocol.CHANNELS)
	var peer: ENetPacketPeer = _enet.connect_to_host(ip, _port, NetProtocol.CHANNELS) if error == OK else null
	if peer == null:
		_end_client(NetProtocol.REASON_UNREACHABLE)
		return
	peer.set_timeout(32, TIMEOUT_MIN_MS, TIMEOUT_MAX_MS)
	_peers[peer] = EnetPeer.new(peer)


func _end_client(reason: StringName) -> void:
	_over = NetLink.Event.new(NetLink.EventType.ENDED, null, PackedByteArray(), reason)
