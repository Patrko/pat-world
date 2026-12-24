class_name NetHost
extends RefCounted
## The host's side of a co-op world (SPEC 10.3, 11.1): listens on a UDP port for the same network
## (EnetLink) and on 127.0.0.1 for the friends that come with a code (SocketLink), lets them
## in, turns what they send into commands for the simulation and sends everybody the frame
## of every tick. GameServer owns it and calls, every rendered frame, poll(); for every
## step collect(), send_frame(). It reads the state (never changes it): players enter and
## leave through JoinCommand / LeaveCommand.
##
## A connection goes through the stages of Stage. Until the greeting is accepted a peer
## gets nothing but, if it is refused, the reason. Then: WELCOME, a snapshot of the state
## between two steps (NetSnapshot, packed on a thread, one chunk per tick), and every frame
## from that tick on, so the client can go on without a gap. When it has loaded and caught
## up it says READY, and only then its player enters the world.
##
## Nothing a client sends is trusted: size and number of messages are limited, every message
## is parsed strictly (NetProtocol), commands come from an allow-list and get the peer's own
## player id, moves are motions the host walks itself (PeerInput). Bad messages are ignored
## and counted (strikes); too many end the connection. What a stranger can cost before that is limited
## by the link (SocketLink) and by GREETING_SECONDS.
##
## `tunnel`, when set, is the way in from the internet: it lives as long as this object.

enum Stage { GREETING, SNAPSHOT, LOADING, JOINING, PLAYING, LEAVING }

## Seconds a new connection has to send its greeting, and a friend to load the world.
const GREETING_SECONDS: float = 5.0
const LOADING_SECONDS: float = 60.0
## Connections beyond the players' that may wait for an answer (a full world has to say so).
const EXTRA_CONNECTIONS: int = 4
## Per client: messages and bytes per second, and how many may come at once (after a
## network hiccup everything arrives together).
const MESSAGES_PER_SECOND: float = 80.0
const MESSAGES_AT_ONCE: float = 240.0
const BYTES_PER_SECOND: float = 8192.0
const BYTES_AT_ONCE: float = 32768.0
## New copies of the state a client may ask for: one in this many seconds, a few at once.
const RESYNC_SECONDS: float = 10.0
const RESYNCS_AT_ONCE: float = 3.0
## Copies of the state made for all clients together, per second and at once: making one costs
## the host some milliseconds, so coming and going in a loop must not add up. Never two in
## one poll(); who has to wait, waits (the frames are sent meanwhile).
const COPIES_PER_SECOND: float = 1.0
const COPIES_AT_ONCE: float = 6.0
## A connection is ended at this many strikes; one is forgotten every STRIKE_SECONDS.
const MAX_STRIKES: float = 12.0
const STRIKE_SECONDS: float = 5.0
const STRIKE_TOO_MUCH: float = 0.25
const STRIKE_BAD_MESSAGE: float = 2.0
const STRIKE_TOO_BIG: float = 6.0
## Frames longer than this (both together) are not sent twice: they would not fit one packet.
const MAX_REPEATED_BYTES: int = 900
## Seconds close() waits for the clients to hear that the world closed.
const CLOSING_SECONDS: float = 1.0


class Peer:
	extends RefCounted
	var connection: NetLink.Peer
	var stage: Stage = Stage.GREETING
	var seconds: float = 0.0
	var player_id: int = 0
	var name: String = ""
	var key: String = ""
	## Its player is in the world (a JoinCommand was made for it).
	var entered: bool = false
	var input: PeerInput = PeerInput.new()
	var messages: RateLimit = RateLimit.new(MESSAGES_PER_SECOND, MESSAGES_AT_ONCE)
	var bytes: RateLimit = RateLimit.new(BYTES_PER_SECOND, BYTES_AT_ONCE)
	var resyncs: RateLimit = RateLimit.new(1.0 / RESYNC_SECONDS, RESYNCS_AT_ONCE)
	var strikes: float = 0.0
	## Waits for a snapshot to be started.
	var wants_copy: bool = false
	## A snapshot being packed, then sent up to byte `sent`.
	var job: SnapshotPackJob = null
	var packed: PackedByteArray = PackedByteArray()
	var snapshot_id: int = 0
	var sent: int = 0


## A line about a connection for the log: never holds a token or a key.
signal noted(text: String)
## Somebody was accepted, entered or left: the player list changed.
signal roster_changed

var max_players: int = Presence.MAX_PLAYERS
## Friend's key -> player id (SaveInfo.player_keys of the open world; extended here).
var player_keys: Dictionary[String, int] = {}
## For measurements: snapshots packed, their last size (packed, raw) and the longest time on
## the main thread (ms); malformed messages seen.
var snapshots: int = 0
var last_snapshot_bytes: Vector2i = Vector2i.ZERO
var max_snapshot_ms: float = 0.0
var bad_messages: int = 0
## Makes the friend code (GameServer starts it), or null.
var tunnel: TunnelProcess = null

## The open links: [EnetLink, SocketLink], the second only if there was a free port for it.
var _links: Array[NetLink] = []
var _socket: SocketLink = null
var _peers: Dictionary[NetLink.Peer, Peer] = {}
## Players whose connection ended and whose LeaveCommand is due.
var _gone: Array[int] = []
## Keys of the friends the host removed: refused as long as this object lives, never saved.
var _removed: Dictionary[String, bool] = {}
var _copies: RateLimit = RateLimit.new(COPIES_PER_SECOND, COPIES_AT_ONCE)
var _content_hash: PackedByteArray
var _game_version: String
var _next_snapshot_id: int = 1
## The frame of the last tick, sent again with the next one (NetProtocol.CHANNEL_FAST).
var _last_frame: PackedByteArray = PackedByteArray()
var _closing_seconds: float = -1.0


## Starts listening on UDP `port` of `bind_address` ("*" = every network of this computer), and
## for the tunnel. Returns OK or the error (the port is in use, usually).
func open(bind_address: String, port: int, p_max_players: int) -> Error:
	max_players = clampi(p_max_players, 2, Presence.MAX_PLAYERS)
	var most: int = max_players - 1 + EXTRA_CONNECTIONS
	var enet: EnetLink = EnetLink.new()
	var error: Error = enet.listen(bind_address, port, most)
	if error != OK:
		return error
	_content_hash = ContentHash.of_game()
	_game_version = NetProtocol.game_version()
	_links.append(enet)
	_socket = SocketLink.new()
	if _socket.listen("127.0.0.1", 0, most) == OK:
		_links.append(_socket)
	else:
		_socket = null
	return OK


func port() -> int:
	return 0 if _links.is_empty() else _links[0].port()


## The port on 127.0.0.1 where friends with a code come in, 0 when there is none.
func socket_port() -> int:
	return 0 if _socket == null else _socket.port()


## Tells every client that the world closed. Keep calling poll() until is_closed().
func close() -> void:
	if _links.is_empty() or _closing_seconds >= 0.0:
		return
	_closing_seconds = 0.0
	for peer: Peer in _peers.values():
		if peer.job != null:
			peer.job.finish()
			peer.job = null
		peer.stage = Stage.LEAVING
		peer.connection.end(NetProtocol.REASON_CLOSED)
	flush()


## close() that waits for the answers here (the game is quitting).
func close_and_wait() -> void:
	close()
	while not is_closed():
		poll(0.01, null)
		OS.delay_msec(10)


## Ends everything at once, without a word to the clients.
func destroy() -> void:
	for peer: Peer in _peers.values():
		if peer.job != null:
			peer.job.finish()
	_destroy_links()
	if tunnel != null:
		tunnel.stop_and_wait()


## Nobody is connected any more, nothing listens, and the tunnel is gone.
func is_closed() -> bool:
	return _links.is_empty() and (tunnel == null or tunnel.is_stopped())


## The friends, by id: entries of GameServer.player_list().
func roster() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for peer: Peer in _friends():
		out.append({"id": peer.player_id, "name": peer.name, "local": false,
				"stage": &"playing" if peer.stage == Stage.PLAYING else &"joining",
				"ping_ms": peer.connection.ping_ms()})
	return out


## Sends the friend `player_id` away, also one that is still joining: its connection ends with
## REASON_KICKED, its player leaves with the next step, and its key is refused from now on.
## False when nobody with that id is connected.
func remove(player_id: int) -> bool:
	for peer: Peer in _friends():
		if peer.player_id == player_id:
			_removed[peer.key] = true
			_end(peer, NetProtocol.REASON_KICKED)
			return true
	return false


## Bytes sent and received since the last call.
func pop_traffic() -> Vector2i:
	var out: Vector2i = Vector2i.ZERO
	for link: NetLink in _links:
		out += link.pop_traffic()
	return out


## Receives and answers, `delta` seconds after the last call. Between steps only: a
## snapshot is taken of `state` here.
func poll(delta: float, state: GameState) -> void:
	if tunnel != null:
		tunnel.in_use = _peers.values().any(func(peer: Peer) -> bool: return peer.connection is SocketLink.SocketPeer and peer.connection.accepted)
		tunnel.poll()
	if _links.is_empty():
		return
	for link: NetLink in _links:
		link.poll(delta)
		var event: NetLink.Event = link.next_event()
		while event != null:
			_on_event(event, state)
			event = link.next_event()
	if _closing_seconds >= 0.0:
		_closing_seconds += delta
		if _peers.is_empty() or _closing_seconds > CLOSING_SECONDS:
			_destroy_links()
			# Only now: the goodbyes went through it.
			if tunnel != null:
				tunnel.stop()
		return
	_copies.refill(delta)
	for peer: Peer in _peers.values():
		_update(peer, delta)
	for peer: Peer in _peers.values():
		if peer.wants_copy and _copies.take():
			peer.wants_copy = false
			_start_snapshot(peer, state)
			break


## The commands of the friends for the next step of `state`, in order: who left, who
## enters, then every friend's own (by player id).
func collect(state: GameState) -> Array[Command]:
	var out: Array[Command] = []
	for player_id: int in _gone:
		var leave: LeaveCommand = LeaveCommand.new()
		leave.player_id = player_id
		out.append(leave)
	_gone.clear()
	for peer: Peer in _friends():
		if peer.stage == Stage.JOINING:
			peer.stage = Stage.PLAYING
			peer.entered = true
			player_keys[peer.key] = peer.player_id
			var join: JoinCommand = JoinCommand.new(peer.name)
			join.player_id = peer.player_id
			out.append(join)
			noted.emit("%s joined as player %d" % [peer.name, peer.player_id])
			roster_changed.emit()
		elif peer.stage == Stage.PLAYING:
			out.append_array(peer.input.take(state))
	return out


## Sends the frame with `commands` for the coming step of `state` to everybody who has (or is
## getting) a copy of the state. Returns its bytes: the host applies exactly what they
## hold (GameServer).
func send_frame(state: GameState, commands: Array[Command]) -> PackedByteArray:
	var frame: NetProtocol.Frame = NetProtocol.Frame.new()
	frame.tick = state.tick
	frame.commands = commands
	var receivers: Array[Peer] = []
	for peer: Peer in _friends():
		if peer.stage == Stage.PLAYING:
			frame.acks[peer.player_id] = peer.input.acked_seq
		receivers.append(peer)
	if not receivers.is_empty():
		frame.hash_slot = StateHash.slot_at(state.tick)
		if frame.hash_slot >= 0:
			frame.slot_hash = StateHash.of_slot(state, frame.hash_slot)
	var bytes: PackedByteArray = NetProtocol.frame(frame)
	var again: PackedByteArray = PackedByteArray()
	if bytes.size() + _last_frame.size() <= MAX_REPEATED_BYTES:
		again = NetProtocol.frames(_last_frame, bytes)
	for peer: Peer in receivers:
		peer.connection.send(NetProtocol.CHANNEL_GAME, bytes)
		if not again.is_empty() and peer.connection.can_get_lost():
			peer.connection.send(NetProtocol.CHANNEL_FAST, again, false)
		_send_chunk(peer)
	_last_frame = bytes
	return bytes


## Puts everything sent on the wire now (after the steps of a rendered frame).
func flush() -> void:
	for link: NetLink in _links:
		link.flush()


func _destroy_links() -> void:
	_peers.clear()
	for link: NetLink in _links:
		link.destroy()
	_links.clear()
	_socket = null


# --- events ----------------------------------------------------------------------------

func _on_event(event: NetLink.Event, state: GameState) -> void:
	var peer: Peer = _peers.get(event.peer, null)
	match event.type:
		NetLink.EventType.CONNECTED:
			if _closing_seconds >= 0.0:
				event.peer.refuse(NetProtocol.REASON_CLOSED)
				return
			peer = Peer.new()
			peer.connection = event.peer
			_peers[event.peer] = peer
		NetLink.EventType.ENDED:
			if peer != null:
				_forget(peer)
		NetLink.EventType.MESSAGE:
			if peer != null and peer.stage != Stage.LEAVING:
				_on_message(peer, event.bytes, state)


func _on_message(peer: Peer, bytes: PackedByteArray, state: GameState) -> void:
	if bytes.size() > NetProtocol.MAX_CLIENT_MESSAGE or bytes.is_empty():
		_strike(peer, STRIKE_TOO_BIG)
		return
	if peer.stage == Stage.GREETING:
		_greet(peer, bytes, state)
		return
	if not peer.messages.take() or not peer.bytes.take(float(bytes.size())):
		_strike(peer, STRIKE_TOO_MUCH)
		return
	match bytes[0]:
		NetProtocol.C_MOVE:
			var move: NetProtocol.Move = NetProtocol.parse_move(bytes)
			if move == null or peer.stage != Stage.PLAYING \
					or not peer.input.add_move(move.seq, move.motion, move.facing, move.sprinting):
				_strike(peer, STRIKE_BAD_MESSAGE)
		NetProtocol.C_COMMAND:
			var parsed: NetProtocol.SeqCommand = NetProtocol.parse_command(bytes, peer.player_id)
			if parsed == null or peer.stage != Stage.PLAYING \
					or not peer.input.add_command(parsed.seq, parsed.command):
				_strike(peer, STRIKE_BAD_MESSAGE)
		NetProtocol.C_READY:
			if bytes.size() != 1 or peer.stage != Stage.LOADING:
				_strike(peer, STRIKE_BAD_MESSAGE)
				return
			peer.stage = Stage.JOINING
		NetProtocol.C_RESYNC:
			if bytes.size() != 2 or peer.stage != Stage.PLAYING:
				_strike(peer, STRIKE_BAD_MESSAGE)
				return
			noted.emit("player %d differs from the host in %s" % [peer.player_id, StateHash.part_of(bytes[1])])
			if peer.wants_copy or peer.job != null or not peer.packed.is_empty():
				return
			if peer.resyncs.take():
				peer.wants_copy = true
			else:
				_strike(peer, STRIKE_BAD_MESSAGE)
		_:
			_strike(peer, STRIKE_BAD_MESSAGE)


## The greeting of a new connection: accepts it or ends it with the reason.
func _greet(peer: Peer, bytes: PackedByteArray, state: GameState) -> void:
	var hello: NetProtocol.Hello = NetProtocol.parse_hello(bytes)
	if hello == null:
		bad_messages += 1
		_end(peer, NetProtocol.REASON_BAD_DATA)
		return
	if hello.protocol != NetProtocol.PROTOCOL_VERSION or hello.game_version != _game_version:
		_end(peer, NetProtocol.REASON_VERSION)
		return
	if hello.content_hash != _content_hash:
		_end(peer, NetProtocol.REASON_CONTENT)
		return
	var player_name: String = Presence.clean_name(hello.name)
	if not Presence.is_valid_name(player_name):
		_end(peer, NetProtocol.REASON_NAME)
		return
	if not NetIdentity.is_valid(hello.token):
		_end(peer, NetProtocol.REASON_BAD_DATA)
		return
	var key: String = NetIdentity.key_of(hello.token)
	if _removed.has(key):
		_end(peer, NetProtocol.REASON_KICKED)
		return
	var highest: int = Presence.next_player_id(state) - 1
	for player_id: int in player_keys.values():
		highest = maxi(highest, player_id)
	for other: Peer in _friends():
		if other.key == key:
			_end(peer, NetProtocol.REASON_ALREADY)
			return
		highest = maxi(highest, other.player_id)
	if _friends().size() + 1 >= max_players:
		_end(peer, NetProtocol.REASON_FULL)
		return
	peer.name = player_name
	peer.key = key
	peer.player_id = player_keys.get(key, highest + 1)
	peer.input = PeerInput.new(peer.player_id)
	peer.stage = Stage.SNAPSHOT
	peer.seconds = 0.0
	peer.connection.accepted = true
	peer.connection.send(NetProtocol.CHANNEL_GAME, NetProtocol.welcome(peer.player_id))
	peer.wants_copy = true
	roster_changed.emit()


func _update(peer: Peer, delta: float) -> void:
	peer.seconds += delta
	peer.messages.refill(delta)
	peer.bytes.refill(delta)
	peer.resyncs.refill(delta)
	peer.strikes = maxf(peer.strikes - delta / STRIKE_SECONDS, 0.0)
	if peer.stage == Stage.GREETING and peer.seconds > GREETING_SECONDS:
		_end(peer, NetProtocol.REASON_TIMEOUT)
	elif (peer.stage == Stage.SNAPSHOT or peer.stage == Stage.LOADING) and peer.seconds > LOADING_SECONDS:
		_end(peer, NetProtocol.REASON_TIMEOUT)
	elif peer.stage == Stage.LEAVING and peer.seconds > GREETING_SECONDS:
		# It never confirmed the end.
		peer.connection.reset()
		_forget(peer)
	if peer.job != null and peer.job.is_done():
		var start: NetProtocol.SnapshotStart = NetProtocol.SnapshotStart.new()
		start.id = peer.snapshot_id
		start.tick = peer.job.tick
		start.packed_size = peer.job.packed.size()
		start.raw_size = peer.job.raw_size
		peer.packed = peer.job.packed
		peer.sent = 0
		peer.job = null
		last_snapshot_bytes = Vector2i(start.packed_size, start.raw_size)
		if not NetSnapshot.are_sizes_ok(start.packed_size, start.raw_size):
			noted.emit("the world is too big to send")
			_end(peer, NetProtocol.REASON_CLOSED)
			return
		peer.connection.send(NetProtocol.CHANNEL_SNAPSHOT, NetProtocol.snapshot_start(start))


# --- helpers ---------------------------------------------------------------------------

## The accepted connections, by player id.
func _friends() -> Array[Peer]:
	var out: Array[Peer] = []
	for peer: Peer in _peers.values():
		if peer.stage != Stage.GREETING and peer.stage != Stage.LEAVING:
			out.append(peer)
	out.sort_custom(func(a: Peer, b: Peer) -> bool: return a.player_id < b.player_id)
	return out


func _start_snapshot(peer: Peer, state: GameState) -> void:
	var started: int = Time.get_ticks_usec()
	peer.job = SnapshotPackJob.new(state)
	peer.snapshot_id = _next_snapshot_id
	_next_snapshot_id = _next_snapshot_id % 0xffff + 1
	snapshots += 1
	max_snapshot_ms = maxf(max_snapshot_ms, float(Time.get_ticks_usec() - started) / 1000.0)


## The next piece of the peer's snapshot, one per tick at most, so it does not crowd the line.
func _send_chunk(peer: Peer) -> void:
	if peer.packed.is_empty() or not peer.connection.can_take(NetProtocol.CHUNK_BYTES):
		return
	peer.connection.send(NetProtocol.CHANNEL_SNAPSHOT, NetProtocol.chunk(peer.snapshot_id, peer.sent, peer.packed))
	peer.sent += NetProtocol.CHUNK_BYTES
	if peer.sent >= peer.packed.size():
		peer.packed = PackedByteArray()
		if peer.stage == Stage.SNAPSHOT:
			peer.stage = Stage.LOADING


func _strike(peer: Peer, weight: float) -> void:
	bad_messages += 1
	peer.strikes += weight
	if peer.strikes >= MAX_STRIKES:
		noted.emit("player %d sent too many bad messages" % peer.player_id)
		_end(peer, NetProtocol.REASON_KICKED)


## Ends the connection with `reason`; the player (if it was in the world) leaves with the
## next step.
func _end(peer: Peer, reason: StringName) -> void:
	noted.emit("connection of player %d ended: %s" % [peer.player_id, reason])
	_take_out(peer)
	peer.stage = Stage.LEAVING
	peer.seconds = 0.0
	peer.connection.end(reason)
	roster_changed.emit()


## The connection is over.
func _forget(peer: Peer) -> void:
	if peer.stage != Stage.LEAVING:
		noted.emit("player %d disconnected" % peer.player_id)
	_take_out(peer)
	_peers.erase(peer.connection)
	roster_changed.emit()


func _take_out(peer: Peer) -> void:
	if peer.job != null:
		peer.job.finish()
		peer.job = null
	peer.packed = PackedByteArray()
	peer.wants_copy = false
	if peer.entered:
		peer.entered = false
		_gone.append(peer.player_id)
