class_name NetClient
extends RefCounted
## A friend's side of a co-op world (SPEC 10.3): connects to a host, gets a copy of its state
## and then the frame of every tick, and sends the own player's moves and commands.
## ClientWorld owns it, calls poll() every rendered frame, installs take_state() when there is
## one, runs next_frame() whenever its playback clock says so, and reads `stage` / `reason`.
##
## The host is not trusted either: message sizes, the number of waiting frames and the copy
## of the state are limited and checked (NetProtocol, NetSnapshot); anything that makes no
## sense ends the connection with NetProtocol.REASON_BAD_DATA.

enum Stage { RESOLVING, CONNECTING, GREETING, DOWNLOADING, LOADING, CATCHING_UP, ENTERING, PLAYING, ENDED }

const STAGE_NAMES: Dictionary[Stage, StringName] = {
	Stage.RESOLVING: &"connecting", Stage.CONNECTING: &"connecting", Stage.GREETING: &"connecting",
	Stage.DOWNLOADING: &"downloading", Stage.LOADING: &"loading", Stage.CATCHING_UP: &"loading",
	Stage.ENTERING: &"loading", Stage.PLAYING: &"playing", Stage.ENDED: &"ended",
}
## Seconds until an address that does not answer counts as unreachable, a greeting or an
## unfinished join as timed out.
const CONNECT_SECONDS: float = 8.0
const GREETING_SECONDS: float = 8.0
const LOADING_SECONDS: float = 60.0
const TIMEOUT_MIN_MS: int = 6000
const TIMEOUT_MAX_MS: int = 10000
## Frames that may wait (2 minutes), and applied ones that are kept for a resync (30 s).
const MAX_WAITING_FRAMES: int = 2400
const MAX_HISTORY: int = 600
const LEAVING_SECONDS: float = 1.0
## Ask for a new copy of the state again when none came in this time.
const RESYNC_SECONDS: float = 15.0

var stage: Stage = Stage.ENDED
## Why it ended (NetProtocol.REASON_*).
var reason: StringName = &""
## What was wrong with the host's data when `reason` is REASON_BAD_DATA, for the log.
var problem: String = ""
## The id of the own player, from the host's welcome.
var player_id: int = 0
## Received frames that did not run yet, in order.
var frames: Array[NetProtocol.Frame] = []
## The frames the last poll() added, for PlaybackClock.
var arrived: Array[NetProtocol.Frame] = []
## Tick of the copy that waits for take_state(), or that it returned last.
var state_tick: int = 0
var last_snapshot_bytes: Vector2i = Vector2i.ZERO

var _enet: ENetConnection = null
var _peer: ENetPacketPeer = null
var _address: String = ""
var _port: int = 0
var _resolving: int = -1
var _hello: NetProtocol.Hello = null
var _seconds: float = 0.0
var _leaving_seconds: float = -1.0
var _next_tick: int = -1
var _history: Array[NetProtocol.Frame] = []
var _seq: int = 0
## The snapshot being received, then the one being unpacked (and its tick), then the finished
## copy until take_state().
var _start: NetProtocol.SnapshotStart = null
var _packed: PackedByteArray = PackedByteArray()
var _job: SnapshotUnpackJob = null
var _job_tick: int = 0
var _state: GameState = null
var _resync_seconds: float = -1.0


## Splits "address" or "address:port" (also "[ipv6]:port"); [address, port], with `port`
## 0 when it is not a valid port.
static func split_address(text: String, default_port: int = NetProtocol.DEFAULT_PORT) -> Array:
	var address: String = text.strip_edges()
	var port_text: String = ""
	if address.begins_with("[") and address.contains("]"):
		port_text = address.get_slice("]", 1).trim_prefix(":")
		address = address.substr(1).get_slice("]", 0)
	elif address.count(":") == 1:
		port_text = address.get_slice(":", 1)
		address = address.get_slice(":", 0)
		if port_text.is_empty():
			port_text = "x"
	if port_text.is_empty():
		return [address, default_port]
	var port: int = port_text.to_int() if port_text.is_valid_int() else 0
	return [address, port if port > 0 and port < 65536 else 0]


## True for a text that can be an address: a name or an IP, no spaces or strange characters.
static func is_address(text: String) -> bool:
	if text.is_empty() or text.length() > 253:
		return false
	for i: int in text.length():
		var c: int = text.unicode_at(i)
		var letter: bool = (c >= 0x30 and c <= 0x39) or (c >= 0x41 and c <= 0x5a) or (c >= 0x61 and c <= 0x7a)
		if not letter and c != 0x2d and c != 0x2e and c != 0x3a and c != 0x5f and c != 0x25:
			return false
	return true


## Starts connecting; the greeting `hello` is sent once the host answers.
func start(address: String, port: int, hello: NetProtocol.Hello) -> void:
	_hello = hello
	_address = address
	_port = port
	_seconds = 0.0
	reason = &""
	if not is_address(address) or port <= 0 or port > 65535:
		_finish(NetProtocol.REASON_ADDRESS)
		return
	if address.is_valid_ip_address():
		_connect(address)
	else:
		stage = Stage.RESOLVING
		_resolving = IP.resolve_hostname_queue_item(address)
		if _resolving == IP.RESOLVER_INVALID_ID:
			_finish(NetProtocol.REASON_ADDRESS)


## Receives; `delta` seconds after the last call. `map` is the map of the running state (or
## null), reused when a new copy of the same world comes.
func poll(delta: float, map: WorldMap) -> void:
	arrived.clear()
	if stage == Stage.RESOLVING:
		_poll_resolver()
	if _enet == null:
		return
	while _enet != null:
		var event: Array = _enet.service()
		var type: ENetConnection.EventType = event[0]
		if type == ENetConnection.EVENT_NONE:
			break
		if type == ENetConnection.EVENT_ERROR:
			_finish(NetProtocol.REASON_LOST)
			return
		_on_event(type, event)
	if _leaving_seconds >= 0.0:
		_leaving_seconds += delta
		if _leaving_seconds > LEAVING_SECONDS:
			_close()
		return
	if stage == Stage.ENDED:
		return
	_seconds += delta
	if stage == Stage.CONNECTING and _seconds > CONNECT_SECONDS:
		_finish(NetProtocol.REASON_UNREACHABLE)
	elif stage == Stage.GREETING and _seconds > GREETING_SECONDS:
		_finish(NetProtocol.REASON_TIMEOUT)
	elif stage != Stage.PLAYING and _seconds > LOADING_SECONDS:
		_finish(NetProtocol.REASON_TIMEOUT)
	if stage == Stage.ENDED:
		return
	if _resync_seconds >= 0.0:
		_resync_seconds += delta
	_poll_snapshot(map)


## A finished copy of the state waits for take_state(); it is of tick `state_tick`. No frame
## is skipped for it: a client that already plays goes on until it reaches that tick.
func has_state() -> bool:
	return _state != null


## The finished copy, once. Take it when the running state is at `state_tick` (then frames[0]
## is the next frame of the copy too) or later (then first run replay_frames() on it). When
## joining there is no running state, and frames from before the copy are gone already.
func take_state() -> GameState:
	var out: GameState = _state
	_state = null
	_resync_seconds = -1.0
	return out


## True when the applied frames of the ticks `from` to `to` - 1 are all still known.
func has_history(from: int, to: int) -> bool:
	return not _history.is_empty() and _history[0].tick <= from and _history[-1].tick >= to - 1


## For a copy that is older than the state it replaces (tick `current_tick`): the frames
## to run on it at once to get back to that tick (ask has_history() first).
func replay_frames(current_tick: int) -> Array[NetProtocol.Frame]:
	var out: Array[NetProtocol.Frame] = []
	for frame: NetProtocol.Frame in _history:
		if frame.tick >= state_tick and frame.tick < current_tick:
			out.append(frame)
	return out


## The next frame to run, or null when none has come yet.
func next_frame() -> NetProtocol.Frame:
	if frames.is_empty():
		return null
	var frame: NetProtocol.Frame = frames.pop_front()
	_history.append(frame)
	if _history.size() > MAX_HISTORY:
		_history.pop_front()
	return frame


## The copy is loaded and the waiting frames ran: let the own player in.
func send_ready() -> void:
	stage = Stage.ENTERING
	_send(NetProtocol.ready())


## Sends one tick of walking; returns its number (MovePrediction waits for it).
func send_move(motion: Vector2, facing: Vector2i, sprinting: bool) -> int:
	_seq += 1
	_send(NetProtocol.move(_seq, motion, facing, sprinting))
	return _seq


## Sends a command. False when it is not one a client may send.
func send_command(cmd: Command) -> bool:
	var bytes: PackedByteArray = NetProtocol.command(_seq + 1, cmd)
	if bytes.is_empty():
		return false
	_seq += 1
	_send(bytes)
	return true


## Asks for a new copy of the state, because StateHash slot `slot` differs; not again while
## one is on its way.
func request_resync(slot: int) -> void:
	if is_resyncing():
		return
	_resync_seconds = 0.0
	_send(NetProtocol.resync(slot))


## A new copy was asked for and may still come, is on its way, or waits for take_state().
func is_resyncing() -> bool:
	return _state != null or _job != null or _start != null \
			or (_resync_seconds >= 0.0 and _resync_seconds < RESYNC_SECONDS)


## 0..1 of the current stage: the download, else 0 or 1.
func progress() -> float:
	if stage == Stage.DOWNLOADING:
		return 0.0 if _start == null else float(_packed.size()) / float(_start.packed_size)
	return 1.0 if stage == Stage.PLAYING else 0.0


func ping_ms() -> int:
	return 0 if _peer == null else int(_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


## Ends everything at once, without a goodbye.
func destroy() -> void:
	_drop_job()
	stage = Stage.ENDED
	_close()


## Says goodbye. Keep calling poll() until is_closed().
func leave() -> void:
	_drop_job()
	stage = Stage.ENDED
	if reason.is_empty():
		reason = NetProtocol.REASON_LEFT
	if _peer == null or _enet == null:
		_close()
	elif _leaving_seconds < 0.0:
		_leaving_seconds = 0.0
		_peer.peer_disconnect_later(NetProtocol.reason_code(NetProtocol.REASON_LEFT))
		_enet.flush()


## leave() that waits here until the host knows (the game is quitting).
func leave_and_wait() -> void:
	leave()
	while not is_closed():
		poll(0.01, null)
		OS.delay_msec(10)


func is_closed() -> bool:
	return _enet == null


func flush() -> void:
	if _enet != null:
		_enet.flush()


func pop_traffic() -> Vector2i:
	if _enet == null:
		return Vector2i.ZERO
	return Vector2i(int(_enet.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)),
			int(_enet.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)))


# --- connection ------------------------------------------------------------------------

func _poll_resolver() -> void:
	var status: IP.ResolverStatus = IP.get_resolve_item_status(_resolving)
	if status == IP.RESOLVER_STATUS_WAITING:
		return
	var ip: String = IP.get_resolve_item_address(_resolving) if status == IP.RESOLVER_STATUS_DONE else ""
	IP.erase_resolve_item(_resolving)
	_resolving = -1
	if ip.is_empty():
		_finish(NetProtocol.REASON_ADDRESS)
	else:
		_connect(ip)


func _connect(ip: String) -> void:
	stage = Stage.CONNECTING
	_seconds = 0.0
	_enet = ENetConnection.new()
	# A game on this computer needs no socket that others can see.
	var local: bool = ip.begins_with("127.")
	var error: Error = _enet.create_host_bound("127.0.0.1" if local else "*", 0, 1, NetProtocol.CHANNELS)
	if error == OK:
		_peer = _enet.connect_to_host(ip, _port, NetProtocol.CHANNELS)
	if error != OK or _peer == null:
		_finish(NetProtocol.REASON_UNREACHABLE)
		return
	_peer.set_timeout(32, TIMEOUT_MIN_MS, TIMEOUT_MAX_MS)


func _on_event(type: ENetConnection.EventType, event: Array) -> void:
	match type:
		ENetConnection.EVENT_CONNECT:
			if stage == Stage.CONNECTING:
				stage = Stage.GREETING
				_seconds = 0.0
				_send(NetProtocol.hello(_hello))
		ENetConnection.EVENT_DISCONNECT:
			if _leaving_seconds >= 0.0:
				_close()
				return
			var code: int = event[2]
			if code == 0 and stage == Stage.CONNECTING:
				_finish(NetProtocol.REASON_UNREACHABLE)
			else:
				_finish(NetProtocol.reason_of(code))
		ENetConnection.EVENT_RECEIVE:
			var bytes: PackedByteArray = _peer.get_packet()
			if stage != Stage.ENDED and not _on_message(bytes):
				give_up("message of type %d, %d bytes, in stage %d" % [bytes[0] if bytes.size() > 0 else -1, bytes.size(), stage])


## False for a message that makes no sense.
func _on_message(bytes: PackedByteArray) -> bool:
	if bytes.is_empty() or bytes.size() > NetProtocol.MAX_HOST_MESSAGE:
		return false
	match bytes[0]:
		NetProtocol.H_WELCOME:
			var welcome: NetProtocol.Welcome = NetProtocol.parse_welcome(bytes)
			if welcome == null or stage != Stage.GREETING:
				return false
			player_id = welcome.player_id
			stage = Stage.DOWNLOADING
			_seconds = 0.0
			return true
		NetProtocol.H_SNAPSHOT:
			var start_message: NetProtocol.SnapshotStart = NetProtocol.parse_snapshot_start(bytes)
			# May come before the welcome: another channel, so a lost packet there does not wait here.
			if start_message == null or stage < Stage.GREETING or _start != null:
				return false
			_start = start_message
			_packed = PackedByteArray()
			return true
		NetProtocol.H_CHUNK:
			var chunk: NetProtocol.Chunk = NetProtocol.parse_chunk(bytes)
			if chunk == null or _start == null or chunk.id != _start.id or chunk.offset != _packed.size() \
					or _packed.size() + chunk.data.size() > _start.packed_size:
				return false
			_packed.append_array(chunk.data)
			return true
		NetProtocol.H_FRAME:
			var frame: NetProtocol.Frame = NetProtocol.parse_frame(bytes)
			if frame == null or stage < Stage.DOWNLOADING or frames.size() >= MAX_WAITING_FRAMES:
				return false
			if _next_tick < 0:
				_next_tick = frame.tick
			if frame.tick > _next_tick:
				return false
			_take(frame)
			return true
		NetProtocol.H_FRAMES:
			var pair: NetProtocol.FramePair = NetProtocol.parse_frames(bytes)
			if pair == null:
				return false
			# Only a shortcut for frames that also come the reliable way (which starts the count).
			if _next_tick >= 0 and frames.size() < MAX_WAITING_FRAMES:
				_take(pair.earlier)
				_take(pair.later)
			return true
	return false


## Adds `frame` when it is the next one; others are here already or come again.
func _take(frame: NetProtocol.Frame) -> void:
	if frame != null and frame.tick == _next_tick:
		_next_tick += 1
		frames.append(frame)
		arrived.append(frame)


func _poll_snapshot(map: WorldMap) -> void:
	if _start != null and _job == null and stage >= Stage.DOWNLOADING and _packed.size() == _start.packed_size:
		_job = SnapshotUnpackJob.new(_packed, _start.raw_size, map)
		_job_tick = _start.tick
		_packed = PackedByteArray()
		last_snapshot_bytes = Vector2i(_start.packed_size, _start.raw_size)
		_start = null
		if stage == Stage.DOWNLOADING:
			stage = Stage.LOADING
	if _job == null or not _job.is_done():
		return
	var job: SnapshotUnpackJob = _job
	_job = null
	if job.state == null or job.state.tick != _job_tick:
		give_up("copy of the world: %s" % ("not of tick %d" % _job_tick if job.problem.is_empty() else job.problem))
		return
	if _next_tick >= 0 and _job_tick > _next_tick + MAX_WAITING_FRAMES:
		give_up("copy of the world: of tick %d, but the next frame is of tick %d" % [_job_tick, _next_tick])
		return
	_state = job.state
	state_tick = _job_tick
	if stage == Stage.LOADING:
		# Joining: there is no world yet that could run the frames from before the copy.
		while not frames.is_empty() and frames[0].tick < state_tick:
			frames.pop_front()
		stage = Stage.CATCHING_UP


func _send(bytes: PackedByteArray) -> void:
	if _peer != null and _leaving_seconds < 0.0:
		_peer.send(NetProtocol.CHANNEL_GAME, bytes, ENetPacketPeer.FLAG_RELIABLE)


## Ends because the host sent something impossible (`what`).
func give_up(what: String) -> void:
	reason = NetProtocol.REASON_BAD_DATA
	problem = what
	push_warning("Co-op: left because the host sent bad data: %s." % what)
	leave()


func _finish(p_reason: StringName) -> void:
	_drop_job()
	stage = Stage.ENDED
	reason = p_reason
	_close()


func _close() -> void:
	_leaving_seconds = -1.0
	if _resolving >= 0:
		IP.erase_resolve_item(_resolving)
		_resolving = -1
	if _enet != null:
		_enet.destroy()
		_enet = null
	_peer = null


## Drops the copy of the state in whatever stage it is.
func _drop_job() -> void:
	if _job != null:
		_job.finish()
		_job = null
	_start = null
	_packed = PackedByteArray()
	_state = null
	_resync_seconds = -1.0
