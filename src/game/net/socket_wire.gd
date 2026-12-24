class_name SocketWire
extends RefCounted
## One WebSocket connection (RFC 6455) below SocketLink, read and written here byte by byte:
## whole binary messages in and out, nothing about what they mean. SocketServerWire is the
## host's end, SocketClientWire a client's; they differ in the handshake and in who masks.
##
## Written by hand instead of using Godot's WebSocketPeer because of two things that cannot
## be had there. As a server it answers pings for as long as they keep coming within one
## poll(), so a flood of them stops the game (measured: 2.2 s). As a client it looks up the name in
## the address, which must not happen for a friend code (SocketClientWire).
##
## Cheap whatever comes: at most `read_bytes` and MAX_FRAMES are looked at per poll(), the rest
## waits in the network. Nothing is logged about what the other end sent.

enum State { CONNECTING, OPEN, CLOSED }

const MAX_FRAMES: int = 256
## Pings and pongs of the WebSocket protocol itself, per second and at once. The game sends
## none (SocketLink has its own), a relay may.
const CONTROLS_PER_SECOND: float = 2.0
const CONTROLS_AT_ONCE: float = 20.0
const CLOSE_PROTOCOL: int = 1002
const CLOSE_POLICY: int = 1008
const CLOSE_TOO_BIG: int = 1009
const HANDSHAKE_GUID: String = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

const OP_CONTINUE: int = 0
const OP_BINARY: int = 2
const OP_CLOSE: int = 8
const OP_PING: int = 9
const OP_PONG: int = 10

var state: State = State.CONNECTING
## The code the other end closed with, 0 when it gave none.
var close_code: int = 0
## Longest message taken; a longer one ends the connection.
var max_message: int = 0
## Most bytes taken from the network per poll().
var read_bytes: int = 2048

var _tcp: StreamPeerTCP = null
## _tcp, or the TLS on top of it.
var _stream: StreamPeer = null
var _is_client: bool = false
var _in: PackedByteArray = PackedByteArray()
var _out: PackedByteArray = PackedByteArray()
var _messages: Array[PackedByteArray] = []
var _next: int = 0
## The pieces so far of a message that comes in several.
var _pieces: PackedByteArray = PackedByteArray()
var _in_pieces: bool = false
var _controls: RateLimit = RateLimit.new(CONTROLS_PER_SECOND, CONTROLS_AT_ONCE)
var _last_usec: int = Time.get_ticks_usec()
var _closing: bool = false
## Nothing more is read; closed when everything is sent.
var _finishing: bool = false


## Receives, and sends what waits.
func poll() -> void:
	if state == State.CLOSED or not _poll_stream():
		return
	var now: int = Time.get_ticks_usec()
	_controls.refill(float(now - _last_usec) / 1000000.0)
	_last_usec = now
	if not _finishing:
		_read()
		if state == State.CONNECTING:
			_shake_hands()
		if state == State.OPEN:
			_read_frames()
	flush()


## The next received message; empty when there is none (an empty message is never given).
func next_message() -> PackedByteArray:
	if _next >= _messages.size():
		_messages.clear()
		_next = 0
		return PackedByteArray()
	_next += 1
	return _messages[_next - 1]


func send(message: PackedByteArray) -> void:
	if state == State.OPEN and not _closing:
		_write(OP_BINARY, message)


## Bytes that wait here because the connection does not take them.
func waiting_bytes() -> int:
	return _out.size()


## Sends what waits, as much as the network takes.
func flush() -> void:
	if state == State.CLOSED:
		return
	if not _out.is_empty():
		var result: Array = _stream.put_partial_data(_out)
		if result[0] != OK:
			drop()
			return
		_out = _out.slice(result[1])
	if _finishing and _out.is_empty():
		drop()


## Closes with `code` after everything sent; `state` is CLOSED when the other end answered.
func close(code: int) -> void:
	if state != State.OPEN:
		drop()
	elif not _closing:
		_closing = true
		_write(OP_CLOSE, PackedByteArray([code >> 8, code & 0xff]))


## Ends the connection at once.
func drop() -> void:
	state = State.CLOSED
	if _tcp != null:
		_tcp.disconnect_from_host()
	_stream = null
	_in.clear()
	_out.clear()


## The network below. False while it is not ready, or when it is gone (then dropped).
func _poll_stream() -> bool:
	return false


## Reads the handshake out of `_in`; sets `state` or `_finishing` when it is complete.
func _shake_hands() -> void:
	pass


## What the handshake answers to `key`.
static func accept_of(key: String) -> String:
	return Marshalls.raw_to_base64((key + HANDSHAKE_GUID).sha1_buffer())


## The first line and the headers (names in small letters) in `bytes`, with the line as "".
static func read_headers(bytes: PackedByteArray) -> Dictionary[String, String]:
	for i: int in bytes.size():
		# Only the ASCII parts matter, and Godot logs what it cannot decode.
		if bytes[i] >= 0x7f or bytes[i] == 0:
			bytes[i] = 0x3f
	var out: Dictionary[String, String] = {"": ""}
	var lines: PackedStringArray = bytes.get_string_from_ascii().split("\r\n", false)
	for i: int in lines.size():
		var colon: int = lines[i].find(":")
		if i == 0:
			out[""] = lines[0]
		elif colon > 0:
			out[lines[i].left(colon).strip_edges().to_lower()] = lines[i].substr(colon + 1).strip_edges()
	return out


## The offset after the empty line that ends the headers, -1 while it has not come.
static func end_of_headers(bytes: PackedByteArray) -> int:
	var at: int = bytes.find(13)
	while at >= 0 and at + 4 <= bytes.size():
		if bytes[at + 1] == 10 and bytes[at + 2] == 13 and bytes[at + 3] == 10:
			return at + 4
		at = bytes.find(13, at + 1)
	return -1


# --- frames ----------------------------------------------------------------------------

func _read() -> void:
	# What is not used up yet is at most one unfinished message, or a poll() with MAX_FRAMES.
	var room: int = read_bytes
	if state == State.OPEN and _in.size() > max_message + 14:
		room -= _in.size()
	while room > 0:
		var ready: int = mini(_stream.get_available_bytes(), room)
		if ready <= 0:
			return
		var result: Array = _stream.get_partial_data(ready)
		if result[0] != OK or (result[1] as PackedByteArray).is_empty():
			return
		_in.append_array(result[1])
		room -= ready
		# TLS shows one record after the other.
		if _stream != _tcp:
			(_stream as StreamPeerTLS).poll()
			if (_stream as StreamPeerTLS).get_status() != StreamPeerTLS.STATUS_CONNECTED:
				return


func _read_frames() -> void:
	var at: int = 0
	var count: int = 0
	while not _finishing and count < MAX_FRAMES and _messages.size() < MAX_FRAMES:
		var next: int = _read_frame(at)
		if next < 0:
			break
		at = next
		count += 1
	if at > 0:
		_in = _in.slice(at)


## Reads the frame that starts at `at` in the received bytes; the offset after it, or -1 when
## it is not complete yet (or ended the connection).
func _read_frame(at: int) -> int:
	if _in.size() - at < 2:
		return -1
	var op: int = _in[at] & 0x0f
	var last: bool = _in[at] & 0x80 != 0
	var masked: bool = _in[at + 1] & 0x80 != 0
	var length: int = _in[at + 1] & 0x7f
	# No extension was agreed on (bits 0x70); a client has to mask, a server must not.
	if _in[at] & 0x70 != 0 or masked == _is_client:
		return _fail(CLOSE_PROTOCOL)
	var head: int = 2
	if length == 126:
		if _in.size() - at < 4:
			return -1
		length = (_in[at + 2] << 8) | _in[at + 3]
		head = 4
	elif length == 127:
		if _in.size() - at < 10:
			return -1
		length = 0
		for i: int in 8:
			# Never negative and never too long to compare, whatever comes.
			length = mini((length << 8) | _in[at + 2 + i], 0xffffffff)
		head = 10
	if op >= OP_CLOSE and (length > 125 or not last):
		return _fail(CLOSE_PROTOCOL)
	if length + _pieces.size() > max_message:
		return _fail(CLOSE_TOO_BIG)
	head += 4 if masked else 0
	if _in.size() - at < head + length:
		return -1
	var data: PackedByteArray = _in.slice(at + head, at + head + length)
	if masked:
		_mask(data, _in.decode_u32(at + head - 4))
	if op >= OP_CLOSE:
		return at + head + length if _on_control(op, data) else -1
	if (op == OP_CONTINUE) != _in_pieces or (op != OP_CONTINUE and op != OP_BINARY) or data.is_empty():
		return _fail(CLOSE_PROTOCOL)
	_pieces.append_array(data)
	_in_pieces = not last
	if last:
		_messages.append(_pieces)
		_pieces = PackedByteArray()
	return at + head + length


## A control frame. False when it ended the connection.
func _on_control(op: int, data: PackedByteArray) -> bool:
	if not _controls.take():
		_fail(CLOSE_POLICY)
	elif op == OP_CLOSE:
		close_code = (data[0] << 8) | data[1] if data.size() >= 2 else 0
		if not _closing:
			_closing = true
			_write(OP_CLOSE, data.slice(0, 2))
		_finishing = true
	elif op > OP_PONG:
		_fail(CLOSE_PROTOCOL)
	elif op == OP_PING and not _closing:
		_write(OP_PONG, data)
	return not _finishing


## Breaks the connection off because of what came; what was received before still counts.
func _fail(code: int) -> int:
	if not _closing:
		_closing = true
		_write(OP_CLOSE, PackedByteArray([code >> 8, code & 0xff]))
	_finishing = true
	return -1


static func _mask(data: PackedByteArray, key: int) -> void:
	var whole: int = data.size() & ~3
	for i: int in range(0, whole, 4):
		data.encode_u32(i, data.decode_u32(i) ^ key)
	for i: int in range(whole, data.size()):
		data[i] ^= (key >> ((i & 3) * 8)) & 0xff


func _write(op: int, data: PackedByteArray) -> void:
	var mask_bit: int = 0x80 if _is_client else 0
	_out.append(0x80 | op)
	if data.size() < 126:
		_out.append(mask_bit | data.size())
	elif data.size() > 0xffff:
		_out.append_array(PackedByteArray([mask_bit | 127, 0, 0, 0, 0, (data.size() >> 24) & 0xff,
				(data.size() >> 16) & 0xff, (data.size() >> 8) & 0xff, data.size() & 0xff]))
	else:
		_out.append_array(PackedByteArray([mask_bit | 126, (data.size() >> 8) & 0xff, data.size() & 0xff]))
	if _is_client:
		# Against confused proxies, not a secret: any changing number does.
		var key: int = randi()
		var masked: PackedByteArray = data.duplicate()
		_mask(masked, key)
		_out.resize(_out.size() + 4)
		_out.encode_u32(_out.size() - 4, key)
		_out.append_array(masked)
	else:
		_out.append_array(data)
