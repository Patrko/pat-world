class_name SocketClientWire
extends SocketWire
## A client's end of a WebSocket connection to the world of a friend code.
##
## It does not look up the name of the world. That name is new, and it takes the relay a while to make it
## known (usually minutes in December 2026); whoever asks a name server too early gets "no such
## name", which name servers then repeat for a minute. But every server of the relay
## knows every world: one of them is found under a name that always exists (EDGE) and asked, over
## TLS, for the world. The certificate is checked for the world's own name. The host uses the
## same way to find out when its code works (TunnelProcess).

## Why it did not open.
enum Failure { NONE, NO_INTERNET, NOT_FOUND }

const EDGE: String = "api." + FriendCode.DOMAIN
const PORT: int = 443
const SECONDS: float = 10.0
const MAX_ANSWER_BYTES: int = 16384
const FRIEND_READ_BYTES: int = 262144

var failure: Failure = Failure.NONE

var _name: String
var _port: int
var _with_tls: bool
var _started: int = Time.get_ticks_msec()
var _edge: String
var _resolving: int = -1
## The other kind of address was asked for as well.
var _asked_ipv6: bool = false
var _key: String = ""


## Connects to the world `host_name` (FriendCode.host_name). `edge`: which server is asked.
## Tests connect to this computer without TLS.
func _init(host_name: String, edge: String = EDGE, port: int = PORT, with_tls: bool = true) -> void:
	_name = host_name
	_port = port
	_with_tls = with_tls
	_edge = edge
	_is_client = true
	max_message = 1 + NetProtocol.MAX_HOST_MESSAGE
	read_bytes = FRIEND_READ_BYTES
	if edge.is_valid_ip_address():
		_connect_to(edge)
		return
	_resolve(IP.TYPE_IPV4)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _resolving >= 0:
		IP.erase_resolve_item(_resolving)


func _poll_stream() -> bool:
	if state == State.CONNECTING and Time.get_ticks_msec() - _started > int(SECONDS * 1000.0):
		return _end(Failure.NO_INTERNET if _key.is_empty() else Failure.NOT_FOUND)
	if _resolving >= 0:
		_poll_resolver()
		return false
	_tcp.poll()
	if _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING:
		return false
	if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return _end(Failure.NO_INTERNET if _key.is_empty() else Failure.NOT_FOUND)
	if _with_tls:
		if _stream == null:
			_tcp.set_no_delay(true)
			_stream = StreamPeerTLS.new()
			if (_stream as StreamPeerTLS).connect_to_stream(_tcp, _name) != OK:
				return _end(Failure.NO_INTERNET)
		var tls: StreamPeerTLS = _stream as StreamPeerTLS
		tls.poll()
		if tls.get_status() == StreamPeerTLS.STATUS_HANDSHAKING:
			return false
		if tls.get_status() != StreamPeerTLS.STATUS_CONNECTED:
			return _end(Failure.NO_INTERNET if _key.is_empty() else Failure.NOT_FOUND)
	elif _stream == null:
		_tcp.set_no_delay(true)
		_stream = _tcp
	if _key.is_empty():
		_ask()
	return true


func _shake_hands() -> void:
	var end: int = end_of_headers(_in)
	if end < 0:
		if _in.size() > MAX_ANSWER_BYTES:
			_end(Failure.NOT_FOUND)
		return
	# Whatever is not a world's own answer comes from the relay: it does not know the name, or
	# has nobody behind it.
	var headers: Dictionary[String, String] = read_headers(_in.slice(0, end))
	_in = _in.slice(end)
	if not headers[""].begins_with("HTTP/1.1 101") or headers.get("sec-websocket-accept", "") != accept_of(_key):
		_end(Failure.NOT_FOUND)
		return
	state = State.OPEN


func _poll_resolver() -> void:
	var status: IP.ResolverStatus = IP.get_resolve_item_status(_resolving)
	if status == IP.RESOLVER_STATUS_WAITING:
		return
	var ip: String = IP.get_resolve_item_address(_resolving) if status == IP.RESOLVER_STATUS_DONE else ""
	IP.erase_resolve_item(_resolving)
	_resolving = -1
	if not ip.is_empty():
		_connect_to(ip)
	elif _asked_ipv6:
		_end(Failure.NO_INTERNET)
	else:
		# Some mobile networks only have the new kind.
		_asked_ipv6 = true
		_resolve(IP.TYPE_IPV6)


func _resolve(type: IP.Type) -> void:
	_resolving = IP.resolve_hostname_queue_item(_edge, type)
	if _resolving == IP.RESOLVER_INVALID_ID:
		_end(Failure.NO_INTERNET)


func _connect_to(ip: String) -> void:
	_tcp = StreamPeerTCP.new()
	if _tcp.connect_to_host(ip, _port) != OK:
		_end(Failure.NO_INTERNET)


func _ask() -> void:
	_key = Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(16))
	_out.append_array(("GET / HTTP/1.1\r\nHost: %s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" % _name
			+ "Sec-WebSocket-Version: 13\r\nSec-WebSocket-Key: %s\r\n\r\n" % _key).to_ascii_buffer())


func _end(why: Failure) -> bool:
	if state == State.CONNECTING:
		failure = why
	drop()
	return false
