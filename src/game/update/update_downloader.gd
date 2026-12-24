class_name UpdateDownloader
extends Node
## Downloads the exe of a checked release to a file and proves that it is the right one
## (SPEC 11.2). Everything happens on a thread: the bytes go straight to the disk, then the
## size and the SHA-256 are read back from there, so the menu keeps moving. Every redirect is
## looked at before it is followed (UpdateSource.allows_redirect). The file only stays when
## everything is right: after a failure, cancel() or leaving the scene tree it is gone (or, if
## it cannot be deleted right now, removed at the next start).
##
## HTTPClient and not HTTPRequest: with a thread, that one waits inside a read, so Cancel
## would freeze the menu for as long as a server is silent. This thread never waits longer
## than PAUSE_USEC, so ending it takes a moment only.

signal succeeded
## `reason`: one of the constants below.
signal failed(reason: StringName)

## No connection.
const OFFLINE: StringName = &"offline"
## The connection ended or nothing came for STALL_SECONDS.
const STOPPED: StringName = &"stopped"
## The server does not have the file.
const SERVER: StringName = &"server"
## Sent on to a place that is not allowed, or too often.
const REDIRECT: StringName = &"redirect"
## Not the size or not the SHA-256 of the release, or not a Windows program.
const DAMAGED: StringName = &"damaged"
## The folder of the game cannot be written.
const FOLDER: StringName = &"folder"
const DISK_FULL: StringName = &"disk_full"

const HEADERS: PackedStringArray = ["User-Agent: PatWorld", "Accept: application/octet-stream"]
const MAX_REDIRECTS: int = 5
const STALL_SECONDS: float = 30.0
## Longest wait for a connection; Windows does not always say that nobody is there.
const CONNECT_SECONDS: float = 12.0
const HTTP_OK: int = 200
const HTTP_PORT: int = 80
const HTTPS_PORT: int = 443
const HTTPS: String = "https://"
const HTTP: String = "http://"
## Bytes per read, from the network and while checking the file.
const NET_CHUNK: int = 256 * 1024
const FILE_CHUNK: int = 1024 * 1024
## Rest of the thread when nothing has arrived.
const PAUSE_USEC: int = 2000
## Room to leave on the disk beside the download.
const SPARE_BYTES: int = 32 * 1024 * 1024
## The first bytes of every Windows program.
const PROGRAM_START: String = "MZ"
## What _fetch() answers when `_address` is the next one to ask (only inside this class).
const _GO_ON: StringName = &"go_on"

var release: ReleaseInfo = null
var path: String = ""
var stall_seconds: float = STALL_SECONDS

var _source: UpdateSource = null
var _thread: Thread = null
## Shared with the thread, behind _mutex.
var _mutex: Mutex = Mutex.new()
var _stop: bool = false
var _received: int = 0
var _checking_file: bool = false
## Used by the thread only, while it runs.
var _address: String = ""
var _reached: bool = false


func _init() -> void:
	name = "UpdateDownloader"


func is_running() -> bool:
	return _thread != null


## True while the finished file is being checked.
func is_checking_file() -> bool:
	_mutex.lock()
	var out: bool = _checking_file
	_mutex.unlock()
	return out and is_running()


## Bytes on disk so far.
func received() -> int:
	_mutex.lock()
	var out: int = _received
	_mutex.unlock()
	return out


## Starts downloading `p_release` to `p_path`; the answer comes as a signal in a later frame.
func start(p_release: ReleaseInfo, p_path: String, source: UpdateSource) -> void:
	cancel()
	release = p_release
	path = p_path
	_source = source
	_stop = false
	_received = 0
	_checking_file = false
	_address = release.url
	_reached = false
	_thread = Thread.new()
	_thread.start(_download.bind(path, release.size, release.digest))


## Stops at once and removes the unfinished file. Quiet: no signal.
func cancel() -> void:
	if _thread == null:
		return
	_mutex.lock()
	_stop = true
	_mutex.unlock()
	_thread.wait_to_finish()
	_thread = null
	_remove_file()


func _exit_tree() -> void:
	cancel()


func _process(_delta: float) -> void:
	if _thread == null or _thread.is_alive():
		return
	var problem: StringName = _thread.wait_to_finish()
	_thread = null
	if problem.is_empty():
		succeeded.emit()
	else:
		_remove_file()
		failed.emit(problem)


func _remove_file() -> void:
	if not path.is_empty() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


# --- on the thread ---------------------------------------------------------------------

## The whole download to `file_path`; the problem, or &"" when the right file is there.
func _download(file_path: String, size: int, digest: String) -> StringName:
	if FileAccess.file_exists(file_path) and DirAccess.remove_absolute(file_path) != OK:
		return FOLDER
	var file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	var folder: DirAccess = DirAccess.open(file_path.get_base_dir())
	if file == null or folder == null:
		return FOLDER
	if folder.get_space_left() < size + SPARE_BYTES:
		return DISK_FULL
	var problem: StringName = _GO_ON
	var redirects: int = 0
	while problem == _GO_ON:
		if redirects > MAX_REDIRECTS:
			return REDIRECT
		redirects += 1
		var client: HTTPClient = HTTPClient.new()
		problem = _fetch(client, file, size)
		client.close()
	file.close()
	if not problem.is_empty():
		return problem
	_mutex.lock()
	_checking_file = true
	_mutex.unlock()
	return &"" if _is_right_file(file_path, size, digest) else DAMAGED


## Asks `_address` and writes the body to `file`: &"" when `size` bytes came, _GO_ON after a
## redirect to `_address`, else the problem.
func _fetch(client: HTTPClient, file: FileAccess, size: int) -> StringName:
	var parts: Array = split_url(_address)
	if parts.is_empty():
		return REDIRECT
	client.read_chunk_size = NET_CHUNK
	var tls: TLSOptions = TLSOptions.client() if parts[0] else null
	if client.connect_to_host(str(parts[1]), int(parts[2]), tls) != OK:
		return _lost()
	if not _wait_while(client, [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING],
			minf(CONNECT_SECONDS, stall_seconds)) \
			or client.get_status() != HTTPClient.STATUS_CONNECTED:
		return _lost()
	if client.request(HTTPClient.METHOD_GET, str(parts[3]), HEADERS) != OK:
		return _lost()
	if not _wait_while(client, [HTTPClient.STATUS_REQUESTING], stall_seconds) or not client.has_response():
		return _lost()
	_reached = true
	var code: int = client.get_response_code()
	if code >= 300 and code < 400:
		_address = location_of(client.get_response_headers())
		return _GO_ON if _source.allows_redirect(_address) else REDIRECT
	if code != HTTP_OK:
		return SERVER
	var promised: int = client.get_response_body_length()
	if promised >= 0 and promised != size:
		return DAMAGED
	return _receive(client, file, size)


func _receive(client: HTTPClient, file: FileAccess, size: int) -> StringName:
	var total: int = 0
	var quiet_since: int = Time.get_ticks_msec()
	while client.get_status() == HTTPClient.STATUS_BODY:
		client.poll()
		if client.get_status() != HTTPClient.STATUS_BODY:
			break
		var bytes: PackedByteArray = client.read_response_body_chunk()
		if bytes.is_empty():
			if _is_stopped() or _is_too_quiet(quiet_since, stall_seconds):
				return STOPPED
			OS.delay_usec(PAUSE_USEC)
			continue
		quiet_since = Time.get_ticks_msec()
		total += bytes.size()
		if total > size:
			return DAMAGED
		if not file.store_buffer(bytes):
			return DISK_FULL
		_mutex.lock()
		_received = total
		var stop: bool = _stop
		_mutex.unlock()
		if stop:
			return STOPPED
	return &"" if total == size else STOPPED


## Lets the connection work while its status is one of `statuses`; false when it took longer
## than `seconds` or the download was stopped.
func _wait_while(client: HTTPClient, statuses: Array[int], seconds: float) -> bool:
	var since: int = Time.get_ticks_msec()
	while statuses.has(client.get_status()):
		client.poll()
		if _is_stopped() or _is_too_quiet(since, seconds):
			return false
		OS.delay_usec(PAUSE_USEC)
	return true


func _lost() -> StringName:
	return STOPPED if _reached else OFFLINE


func _is_stopped() -> bool:
	_mutex.lock()
	var out: bool = _stop
	_mutex.unlock()
	return out


func _is_too_quiet(since_msec: int, seconds: float) -> bool:
	return Time.get_ticks_msec() - since_msec > int(seconds * 1000.0)


## True when the file at `file_path` is a program of `size` bytes with the SHA-256 `digest`.
func _is_right_file(file_path: String, size: int, digest: String) -> bool:
	var file: FileAccess = FileAccess.open(file_path, FileAccess.READ)
	if file == null or file.get_length() != size:
		return false
	var sha: HashingContext = HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	var left: int = size
	while left > 0:
		if _is_stopped():
			return false
		var bytes: PackedByteArray = file.get_buffer(mini(left, FILE_CHUNK))
		if bytes.is_empty() or (left == size and not _is_program(bytes)):
			return false
		sha.update(bytes)
		left -= bytes.size()
	return sha.finish().hex_encode() == digest


static func _is_program(first_bytes: PackedByteArray) -> bool:
	return first_bytes.slice(0, PROGRAM_START.length()) == PROGRAM_START.to_ascii_buffer()


# --- addresses -------------------------------------------------------------------------

## [tls, host, port, path] of an address that UpdateSource allowed; empty for no address.
## Plain HTTP only ever comes from a test's own source.
static func split_url(url: String) -> Array:
	var tls: bool = url.to_lower().begins_with(HTTPS)
	if not tls and not url.begins_with(HTTP):
		return []
	var rest: String = url.substr(HTTPS.length() if tls else HTTP.length())
	var slash: int = rest.find("/")
	if slash <= 0:
		return []
	var host: String = rest.left(slash)
	var port: int = HTTPS_PORT if tls else HTTP_PORT
	var colon: int = host.rfind(":")
	if colon >= 0:
		port = host.substr(colon + 1).to_int()
		host = host.left(colon)
	return [tls, host, port, rest.substr(slash).get_slice("#", 0)]


## The address in a redirect; "" for none or more than one.
static func location_of(headers: PackedStringArray) -> String:
	var found: String = ""
	for header: String in headers:
		if header.to_lower().begins_with("location:"):
			if not found.is_empty():
				return ""
			found = header.substr("location:".length()).strip_edges()
	return found
