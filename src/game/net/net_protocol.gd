class_name NetProtocol
extends RefCounted
## The messages of a co-op world (SPEC 10.3) and how they look as bytes. Pure static code
## without sockets: NetHost and NetClient send and receive, tests call it directly.
##
## Every message starts with its type (u8). Client -> host: HELLO, READY, MOVE, COMMAND,
## RESYNC. Host -> client: WELCOME, SNAPSHOT, CHUNK, FRAME, FRAMES. A connection ends with a
## reason (REASONS), which NetLink carries and which is also the whole answer to a client that
## is not let in.
##
## Channels: CHANNEL_GAME, reliable and ordered, for everything but SNAPSHOT and its CHUNKs,
## which have CHANNEL_SNAPSHOT (the same) so frames never wait behind them. There is no
## order between channels: a SNAPSHOT can come before the WELCOME sent earlier. Frames are
## reliable because the client needs every single one, in order, before it may run the tick.
## But a lost packet then holds up all later ones until ENet sends it again (measured at 150
## ms ping: 0.2 to 0.5 s), so every tick also sends FRAMES, the last two frames once more, on
## CHANNEL_FAST, which is not reliable: the packet after a lost one repairs it 50 ms later.
## Over a friend code (SocketLink) everything comes in one order and nothing gets lost, so there
## are no FRAMES.
##
## Parsing (parse_*) returns null for anything that is not exactly a valid message.

const DEFAULT_PORT: int = 24565
## Counts up whenever a message or the meaning of one changes.
const PROTOCOL_VERSION: int = 2
## The first bytes of a greeting, "PWCO". They and the version after them never change
## place, so every version can tell any other that it does not fit.
const MAGIC: int = 0x4f435750

const CHANNEL_GAME: int = 0
const CHANNEL_SNAPSHOT: int = 1
const CHANNEL_FAST: int = 2
const CHANNELS: int = 3

const C_HELLO: int = 1
const C_READY: int = 2
const C_MOVE: int = 3
const C_COMMAND: int = 4
const C_RESYNC: int = 5
const H_WELCOME: int = 65
const H_SNAPSHOT: int = 66
const H_CHUNK: int = 67
const H_FRAME: int = 68
const H_FRAMES: int = 69

## Longest message a client may send, in bytes (the longest real one is a greeting).
const MAX_CLIENT_MESSAGE: int = 256
## Longest message a host may send.
const MAX_HOST_MESSAGE: int = 65536
const CHUNK_BYTES: int = 8192
const MAX_FRAME_COMMANDS: int = 400
const CONTENT_HASH_BYTES: int = 32
const MAX_VERSION_BYTES: int = 32

## Why a connection ended or never began. The number is what goes over the network.
const REASON_LOST: StringName = &"lost"
const REASON_VERSION: StringName = &"version_mismatch"
const REASON_CONTENT: StringName = &"content_mismatch"
const REASON_FULL: StringName = &"full"
const REASON_NAME: StringName = &"bad_name"
const REASON_ALREADY: StringName = &"already_connected"
const REASON_CLOSED: StringName = &"closed"
const REASON_TIMEOUT: StringName = &"timeout"
const REASON_KICKED: StringName = &"kicked"
const REASON_LEFT: StringName = &"left"
const REASON_BAD_DATA: StringName = &"bad_data"
## More waits for the other end than its connection takes (SocketLink).
const REASON_SLOW: StringName = &"too_slow"
## Only on the client, never sent.
const REASON_ADDRESS: StringName = &"bad_address"
const REASON_UNREACHABLE: StringName = &"unreachable"
const REASON_OFFLINE: StringName = &"no_internet"
const REASON_NO_CODE: StringName = &"code_not_found"
const REASONS: Array[StringName] = [REASON_LOST, REASON_VERSION, REASON_CONTENT, REASON_FULL, REASON_NAME,
		REASON_ALREADY, REASON_CLOSED, REASON_TIMEOUT, REASON_KICKED, REASON_LEFT, REASON_BAD_DATA,
		REASON_SLOW]


class Hello:
	extends RefCounted
	var protocol: int = PROTOCOL_VERSION
	var game_version: String = ""
	var content_hash: PackedByteArray = PackedByteArray()
	var name: String = ""
	var token: PackedByteArray = PackedByteArray()


class Move:
	extends RefCounted
	var seq: int = 0
	var motion: Vector2 = Vector2.ZERO
	var facing: Vector2i = Vector2i.DOWN
	var sprinting: bool = false


class SeqCommand:
	extends RefCounted
	var seq: int = 0
	var command: Command = null


class Welcome:
	extends RefCounted
	var player_id: int = 0


class SnapshotStart:
	extends RefCounted
	var id: int = 0
	var tick: int = 0
	var packed_size: int = 0
	var raw_size: int = 0


class Chunk:
	extends RefCounted
	var id: int = 0
	var offset: int = 0
	var data: PackedByteArray = PackedByteArray()


## Everything the host applied in one tick.
class Frame:
	extends RefCounted
	var tick: int = 0
	## StateHash slot checked at the start of this tick (-1 = none) and its hash.
	var hash_slot: int = -1
	var slot_hash: int = 0
	## Player id -> number of the last move or command of that client in this frame or an
	## earlier one.
	var acks: Dictionary[int, int] = {}
	var commands: Array[Command] = []


class FramePair:
	extends RefCounted
	## Null when there was none.
	var earlier: Frame = null
	var later: Frame = null


static func reason_code(reason: StringName) -> int:
	return maxi(REASONS.find(reason), 0)


static func reason_of(code: int) -> StringName:
	return REASONS[code] if code > 0 and code < REASONS.size() else REASON_LOST


## The version that must be the same to play together: the game's (project setting
## application/config/version) and the formats of the state and the world generation.
static func game_version() -> String:
	return "%s/%d/%d" % [str(ProjectSettings.get_setting("application/config/version", "")).left(20),
			GameState.VERSION, WorldGen.CURRENT_VERSION]


# --- client -> host --------------------------------------------------------------------

static func hello(message: Hello) -> PackedByteArray:
	var out: NetWriter = NetWriter.new()
	out.u8(C_HELLO)
	out.u32(MAGIC)
	out.u16(message.protocol)
	out.text(message.game_version)
	out.raw(message.content_hash)
	out.text(message.name)
	out.raw(message.token)
	return out.bytes


## A greeting. One of another protocol version is returned with only `protocol` set.
static func parse_hello(bytes: PackedByteArray) -> Hello:
	var reader: NetReader = NetReader.new(bytes)
	if reader.u8() != C_HELLO or reader.u32() != MAGIC:
		return null
	var out: Hello = Hello.new()
	out.protocol = reader.u16()
	if reader.failed:
		return null
	if out.protocol != PROTOCOL_VERSION:
		return out
	out.game_version = reader.text(MAX_VERSION_BYTES)
	out.content_hash = reader.raw(CONTENT_HASH_BYTES)
	out.name = reader.text(255)
	out.token = reader.raw(NetIdentity.TOKEN_BYTES)
	return out if reader.is_complete() else null


static func ready() -> PackedByteArray:
	return PackedByteArray([C_READY])


static func move(seq: int, motion: Vector2, facing: Vector2i, sprinting: bool) -> PackedByteArray:
	var out: NetWriter = NetWriter.new()
	out.u8(C_MOVE)
	out.u32(seq)
	out.vec2(motion)
	out.u8(maxi(CommandCodec.FACINGS.find(facing), 0) | (4 if sprinting else 0))
	return out.bytes


static func parse_move(bytes: PackedByteArray) -> Move:
	var reader: NetReader = NetReader.new(bytes)
	if reader.u8() != C_MOVE:
		return null
	var out: Move = Move.new()
	out.seq = reader.u32()
	out.motion = reader.vec2(PeerInput.MAX_MOTION_PX)
	var flags: int = reader.u8()
	if flags > 7:
		reader.fail()
	out.facing = CommandCodec.FACINGS[flags & 3]
	out.sprinting = flags & 4 != 0
	return out if reader.is_complete() else null


## A client's command as bytes; empty when it cannot be sent (CommandCodec.encode).
static func command(seq: int, cmd: Command) -> PackedByteArray:
	var out: NetWriter = NetWriter.new()
	out.u8(C_COMMAND)
	out.u32(seq)
	if not CommandCodec.CLIENT_TYPES.has(cmd.type_name()) or not CommandCodec.encode(out, cmd, false):
		return PackedByteArray()
	return out.bytes


## A client's command; it gets `player_id`, whatever the client says.
static func parse_command(bytes: PackedByteArray, player_id: int) -> SeqCommand:
	var reader: NetReader = NetReader.new(bytes)
	if reader.u8() != C_COMMAND:
		return null
	var out: SeqCommand = SeqCommand.new()
	out.seq = reader.u32()
	out.command = CommandCodec.decode(reader, true, player_id)
	return out if reader.is_complete() and out.command != null else null


## The client's state differs from the host's in StateHash slot `slot`.
static func resync(slot: int) -> PackedByteArray:
	return PackedByteArray([C_RESYNC, clampi(slot, 0, 255)])


# --- host -> client --------------------------------------------------------------------

static func welcome(player_id: int) -> PackedByteArray:
	var out: NetWriter = NetWriter.new()
	out.u8(H_WELCOME)
	out.u16(player_id)
	return out.bytes


static func parse_welcome(bytes: PackedByteArray) -> Welcome:
	var reader: NetReader = NetReader.new(bytes)
	if reader.u8() != H_WELCOME:
		return null
	var out: Welcome = Welcome.new()
	out.player_id = reader.u16()
	return out if reader.is_complete() and out.player_id > GameState.OWNER_ID else null


static func snapshot_start(message: SnapshotStart) -> PackedByteArray:
	var out: NetWriter = NetWriter.new()
	out.u8(H_SNAPSHOT)
	out.u16(message.id)
	out.u32(message.tick)
	out.u32(message.packed_size)
	out.u32(message.raw_size)
	return out.bytes


static func parse_snapshot_start(bytes: PackedByteArray) -> SnapshotStart:
	var reader: NetReader = NetReader.new(bytes)
	if reader.u8() != H_SNAPSHOT:
		return null
	var out: SnapshotStart = SnapshotStart.new()
	out.id = reader.u16()
	out.tick = reader.u32()
	out.packed_size = reader.u32()
	out.raw_size = reader.u32()
	return out if reader.is_complete() and NetSnapshot.are_sizes_ok(out.packed_size, out.raw_size) else null


static func chunk(id: int, offset: int, packed: PackedByteArray) -> PackedByteArray:
	var out: NetWriter = NetWriter.new()
	out.u8(H_CHUNK)
	out.u16(id)
	out.u32(offset)
	out.raw(packed.slice(offset, offset + CHUNK_BYTES))
	return out.bytes


static func parse_chunk(bytes: PackedByteArray) -> Chunk:
	var reader: NetReader = NetReader.new(bytes)
	if reader.u8() != H_CHUNK:
		return null
	var out: Chunk = Chunk.new()
	out.id = reader.u16()
	out.offset = reader.u32()
	if reader.bytes_left() < 1 or reader.bytes_left() > CHUNK_BYTES:
		return null
	out.data = reader.raw(reader.bytes_left())
	return out if reader.is_complete() else null


## The bytes of a frame. Commands that cannot be sent are left out (`frame.commands` keeps
## only the others): what is not in the bytes must not be applied by the host either.
static func frame(message: Frame) -> PackedByteArray:
	var out: NetWriter = NetWriter.new()
	out.u8(H_FRAME)
	out.u32(message.tick)
	out.u8(message.hash_slot + 1)
	if message.hash_slot >= 0:
		out.i64(message.slot_hash)
	out.u8(message.acks.size())
	for player_id: int in message.acks:
		out.u16(player_id)
		out.u32(message.acks[player_id])
	var count_at: int = out.bytes.size()
	out.u16(0)
	var sent: Array[Command] = []
	for cmd: Command in message.commands:
		if sent.size() < MAX_FRAME_COMMANDS and CommandCodec.encode(out, cmd, true):
			sent.append(cmd)
	out.bytes.encode_u16(count_at, sent.size())
	message.commands = sent
	return out.bytes


## FRAMES: the bytes of `earlier` (frame(), may be empty) and `later`, the next one.
static func frames(earlier: PackedByteArray, later: PackedByteArray) -> PackedByteArray:
	var out: NetWriter = NetWriter.new()
	out.u8(H_FRAMES)
	out.u16(earlier.size())
	out.raw(earlier)
	out.raw(later)
	return out.bytes


## The frames in a FRAMES message, in order; null when something is wrong.
static func parse_frames(bytes: PackedByteArray) -> FramePair:
	var reader: NetReader = NetReader.new(bytes)
	if reader.u8() != H_FRAMES:
		return null
	var out: FramePair = FramePair.new()
	var earlier: PackedByteArray = reader.raw(reader.u16())
	out.later = parse_frame(reader.raw(reader.bytes_left()))
	if not earlier.is_empty():
		out.earlier = parse_frame(earlier)
		if out.earlier == null:
			return null
	return out if reader.is_complete() and out.later != null else null


static func parse_frame(bytes: PackedByteArray) -> Frame:
	var reader: NetReader = NetReader.new(bytes)
	if reader.u8() != H_FRAME:
		return null
	var out: Frame = Frame.new()
	out.tick = reader.u32()
	out.hash_slot = reader.u8() - 1
	if out.hash_slot >= StateHash.slots():
		reader.fail()
	if out.hash_slot >= 0:
		out.slot_hash = reader.i64()
	var ack_count: int = reader.u8()
	if ack_count > Presence.MAX_PLAYERS:
		reader.fail()
	for i: int in ack_count:
		if reader.failed:
			break
		var player_id: int = reader.u16()
		out.acks[player_id] = reader.u32()
	var count: int = reader.u16()
	if count > MAX_FRAME_COMMANDS:
		reader.fail()
	for i: int in count:
		if reader.failed:
			break
		var cmd: Command = CommandCodec.decode(reader, false)
		if cmd != null:
			out.commands.append(cmd)
	return out if reader.is_complete() else null
