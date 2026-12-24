class_name NetLink
extends RefCounted
## How the messages of a co-op world travel (SPEC 11.1). NetHost and NetClient only know this
## class; EnetLink (UDP: the same network, a VPN) and SocketLink (WebSocket: through the relay
## of a friend code, TunnelProcess) do the work.
##
## A link is either the host's end (listen()) with any number of peers, or a client's end
## (made by EnetLink.to() / SocketLink.to()) with one peer, the host. Its user calls poll()
## once per rendered frame, then next_event() until that gives null, and flush() after sending.
## Every peer that got a CONNECTED event ends with exactly one ENDED event, except one that was
## let go with refuse() or reset(). A client whose connection never came only gets ENDED.

enum EventType { CONNECTED, MESSAGE, ENDED }


## The other end of one connection.
class Peer:
	extends RefCounted
	## Set by NetHost when it let this connection in; the others are limited more strictly.
	var accepted: bool = false

	## Sends a message on one of NetProtocol's channels. Ignored when the connection is over.
	func send(_channel: int, _bytes: PackedByteArray, _reliable: bool = true) -> void:
		pass

	## False while so much is on its way already that more would only delay the frames behind
	## it: a snapshot waits then (NetHost).
	func can_take(_bytes: int) -> bool:
		return true

	## Ends the connection with NetProtocol.REASON_* once everything sent so far is out.
	func end(_reason: StringName) -> void:
		pass

	## Sends a connection away that nobody has dealt with yet.
	func refuse(_reason: StringName) -> void:
		pass

	## Forgets the connection at once, without a word.
	func reset() -> void:
		pass

	## Round trip time in ms, 0 when not measured yet.
	func ping_ms() -> int:
		return 0


class Event:
	extends RefCounted
	var type: EventType
	var peer: Peer
	## MESSAGE.
	var bytes: PackedByteArray = PackedByteArray()
	## ENDED: NetProtocol.REASON_*.
	var reason: StringName = &""

	func _init(p_type: EventType, p_peer: Peer, p_bytes: PackedByteArray = PackedByteArray(), p_reason: StringName = &"") -> void:
		type = p_type
		peer = p_peer
		bytes = p_bytes
		reason = p_reason


## Host: starts listening for at most `max_peers` connections at a time.
func listen(_bind_address: String, _port: int, _max_peers: int) -> Error:
	return ERR_UNAVAILABLE


## Host: the port it listens on, 0 when it does not.
func port() -> int:
	return 0


## True when unreliable messages can get lost and reliable ones are held up by a lost one, so
## sending a frame twice helps (NetProtocol.CHANNEL_FAST).
func loses_packets() -> bool:
	return false


## Receives, and lets `delta` seconds pass.
func poll(_delta: float) -> void:
	pass


## What happened, in order; null when that was all.
func next_event() -> Event:
	return null


## Puts everything sent on the wire now.
func flush() -> void:
	pass


## Ends everything at once, without a word to anybody.
func destroy() -> void:
	pass


## Bytes sent and received since the last call.
func pop_traffic() -> Vector2i:
	return Vector2i.ZERO
