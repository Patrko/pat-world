class_name ReleaseServer
extends RefCounted
## Test only: a web server on 127.0.0.1 that plays GitHub for the updater. GET /latest gives
## `answer`; the file's address sends on to /file, which gives `file`, or misbehaves as
## `mode` says. Runs on its own thread; one request per connection.

const GOOD: StringName = &"good"
## One byte in the middle is different.
const DAMAGED: StringName = &"damaged"
## The connection ends halfway.
const CUT: StringName = &"cut"
## A shorter / longer file than promised, sent completely.
const SHORT: StringName = &"short"
const LONG: StringName = &"long"
## Stops sending halfway, without closing.
const HANG: StringName = &"hang"
## Takes about 3 seconds.
const SLOW: StringName = &"slow"
const NOT_FOUND: StringName = &"not_found"
const AWAY: StringName = &"away"
const CIRCLE: StringName = &"circle"
## Status for /latest: refused, as when asked too often.
const LIMITED: StringName = &"limited"
## Takes the request for /latest and never answers.
const SILENT: StringName = &"silent"
const SEND_CHUNK: int = 64 * 1024

var port: int = 0

var _mutex: Mutex = Mutex.new()
var _mode: StringName = GOOD
var _file: PackedByteArray = PackedByteArray()
var _answer: String = ""
var _log: Array[String] = []
var _server: TCPServer = TCPServer.new()
var _thread: Thread = Thread.new()
var _stop: bool = false


func start() -> bool:
	if _server.listen(0, "127.0.0.1") != OK:
		return false
	port = _server.get_local_port()
	_thread.start(_serve)
	return true


func stop() -> void:
	_stop = true
	_thread.wait_to_finish()
	_server.stop()


## Offers `file` as release `version`.
func offer(version: String, file: PackedByteArray, notes: String = "## New\n- **Something**") -> void:
	var sha: HashingContext = HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(file)
	_mutex.lock()
	_file = file
	_answer = JSON.stringify({
		"tag_name": "v" + version, "draft": false, "prerelease": false, "body": notes,
		"assets": [{
			"name": UpdateSource.ASSET_NAME, "state": "uploaded", "size": file.size(),
			"digest": "sha256:" + sha.finish().hex_encode(),
			"browser_download_url": LocalUpdateSource.new(port).asset_url("v" + version),
		}],
	})
	_mutex.unlock()


func set_mode(mode: StringName) -> void:
	_mutex.lock()
	_mode = mode
	_mutex.unlock()


## The paths asked for since the last call, each with the User-Agent: "/latest PatWorld".
func take_log() -> Array[String]:
	_mutex.lock()
	var out: Array[String] = _log.duplicate()
	_log.clear()
	_mutex.unlock()
	return out


func _serve() -> void:
	while not _stop:
		if not _server.is_connection_available():
			OS.delay_msec(2)
			continue
		var peer: StreamPeerTCP = _server.take_connection()
		_answer_peer(peer)
		peer.disconnect_from_host()


func _answer_peer(peer: StreamPeerTCP) -> void:
	var request: String = _read_request(peer)
	var path: String = request.get_slice(" ", 1)
	var agent: String = ""
	for line: String in request.split("\r\n"):
		if line.to_lower().begins_with("user-agent:"):
			agent = line.get_slice(":", 1).strip_edges()
	_mutex.lock()
	_log.append("%s %s" % [path, agent])
	var mode: StringName = _mode
	var file: PackedByteArray = _file
	var answer: String = _answer
	_mutex.unlock()
	if path == "/latest":
		if mode == SILENT:
			while not _stop and peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				OS.delay_msec(5)
				peer.poll()
			return
		if mode == LIMITED:
			_send_head(peer, "403 Forbidden", ["Content-Length: 2"])
			peer.put_data("{}".to_utf8_buffer())
		else:
			var body: PackedByteArray = answer.to_utf8_buffer()
			_send_head(peer, "200 OK", ["Content-Type: application/json", "Content-Length: %d" % body.size()])
			peer.put_data(body)
	elif path.begins_with("/download/"):
		var target: String = "http://127.0.0.1:%d/file?sig=a%%2Fb" % port
		if mode == AWAY:
			target = "http://127.0.0.2:%d/file" % port
		elif mode == CIRCLE:
			target = "http://127.0.0.1:%d%s" % [port, path]
		_send_head(peer, "302 Found", ["Location: " + target, "Content-Length: 0"])
	elif path.begins_with("/file") and mode != NOT_FOUND:
		_send_file(peer, file, mode)
	else:
		_send_head(peer, "404 Not Found", ["Content-Length: 9"])
		peer.put_data("Not Found".to_utf8_buffer())
	_wait_for_the_end(peer)


func _send_file(peer: StreamPeerTCP, file: PackedByteArray, mode: StringName) -> void:
	var body: PackedByteArray = file
	match mode:
		DAMAGED:
			body = file.duplicate()
			@warning_ignore("integer_division")
			var middle: int = body.size() / 2
			body[middle] = body[middle] ^ 1
		SHORT:
			body = file.slice(0, file.size() - 10)
		LONG:
			body = file.duplicate()
			body.append(0)
	_send_head(peer, "200 OK", ["Content-Type: application/octet-stream", "Content-Length: %d" % body.size()])
	@warning_ignore("integer_division")
	var end: int = body.size() / 2 if mode == CUT or mode == HANG else body.size()
	@warning_ignore("integer_division")
	var chunk: int = maxi(body.size() / 60, 1) if mode == SLOW else SEND_CHUNK
	var sent: int = 0
	while sent < end and not _stop:
		if peer.put_data(body.slice(sent, mini(sent + chunk, end))) != OK:
			return
		sent += chunk
		if mode == SLOW:
			OS.delay_msec(50)
	while mode == HANG and not _stop:
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return
		OS.delay_msec(10)


func _send_head(peer: StreamPeerTCP, status: String, headers: Array[String]) -> void:
	var head: String = "HTTP/1.1 %s\r\nConnection: close\r\n" % status
	for header: String in headers:
		head += header + "\r\n"
	peer.put_data((head + "\r\n").to_ascii_buffer())


func _read_request(peer: StreamPeerTCP) -> String:
	var text: String = ""
	# Patient: the first frame of a Godot on a busy computer takes seconds.
	var until: int = Time.get_ticks_msec() + 15000
	while not text.contains("\r\n\r\n") and Time.get_ticks_msec() < until and not _stop:
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return text
		var count: int = peer.get_available_bytes()
		if count > 0:
			text += (peer.get_data(count)[1] as PackedByteArray).get_string_from_utf8()
		else:
			OS.delay_msec(1)
	return text


## Closing with unsent bytes would drop them: gives the other side a moment to read and close.
func _wait_for_the_end(peer: StreamPeerTCP) -> void:
	var until: int = Time.get_ticks_msec() + 300
	while Time.get_ticks_msec() < until and not _stop:
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return
		OS.delay_msec(2)
