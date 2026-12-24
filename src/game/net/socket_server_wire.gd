class_name SocketServerWire
extends SocketWire
## The host's end of a WebSocket connection. Everybody who knows the friend code can open one:
## the handshake is at most MAX_REQUEST_BYTES long, and one with an Origin header is refused.
## Web pages always send that header and the game never does, so no page the host visits can
## talk to the game through its port on this computer.

const MAX_REQUEST_BYTES: int = 8192


func _init(tcp: StreamPeerTCP) -> void:
	_tcp = tcp
	_stream = tcp
	_tcp.set_no_delay(true)
	# The channel and the message.
	max_message = 1 + NetProtocol.MAX_CLIENT_MESSAGE


func _poll_stream() -> bool:
	_tcp.poll()
	if _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		return true
	drop()
	return false


func _shake_hands() -> void:
	var end: int = end_of_headers(_in)
	if end < 0:
		if _in.size() > MAX_REQUEST_BYTES:
			_refuse("431 Request Header Fields Too Large")
		return
	var key: String = key_of_request(_in.slice(0, end))
	_in = _in.slice(end)
	if key.is_empty():
		_refuse("400 Bad Request")
		return
	_out.append_array(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
			+ "Sec-WebSocket-Accept: %s\r\n\r\n" % accept_of(key)).to_ascii_buffer())
	state = State.OPEN


## The Sec-WebSocket-Key of a request the game's own client could have sent, else "".
static func key_of_request(request: PackedByteArray) -> String:
	if request.size() > MAX_REQUEST_BYTES:
		return ""
	var headers: Dictionary[String, String] = read_headers(request)
	var key: String = headers.get("sec-websocket-key", "")
	if not headers[""].begins_with("GET ") or not headers[""].ends_with(" HTTP/1.1") or headers.has("origin") \
			or headers.get("upgrade", "").to_lower() != "websocket" \
			or not headers.get("connection", "").to_lower().contains("upgrade") \
			or headers.get("sec-websocket-version", "") != "13" or key.length() != 24:
		return ""
	return key


func _refuse(status: String) -> void:
	_out = ("HTTP/1.1 %s\r\nConnection: close\r\nContent-Length: 0\r\n\r\n" % status).to_ascii_buffer()
	_finishing = true
