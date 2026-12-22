class_name NetSnapshot
extends RefCounted
## A copy of the whole game state for a joining (or resynchronizing) client (SPEC 10.3):
## GameState.to_dict() as bytes (var_to_bytes, which never writes objects), compressed.
## Only the state: the save envelope with the friends' keys (SaveInfo) is not in it.
##
## Both directions do the slow part on a worker thread, so nobody's game stops:
## SnapshotPackJob (host) and SnapshotUnpackJob (client).
##
## Nothing received is trusted: the sizes are checked before memory is reserved, the raw bytes
## are read through once and only decoded when they hold nothing but plain values
## (is_plain_bytes: no objects, no typed containers, every length right), and the world must
## have a size and versions this game knows.

const MAX_PACKED_BYTES: int = 4 * 1024 * 1024
const MAX_RAW_BYTES: int = 32 * 1024 * 1024
const MAX_DEPTH: int = 16
const MIN_WORLD_SIZE: int = 16
const MAX_WORLD_SIZE: int = 512
const MAX_ENTITIES: int = 20000
const COMPRESSION: FileAccess.CompressionMode = FileAccess.COMPRESSION_ZSTD
## Flag in the header of a value for a number of 64 bits.
const ENCODE_64: int = 1 << 16


## True when a snapshot of these sizes may be received at all.
static func are_sizes_ok(packed_size: int, raw_size: int) -> bool:
	return packed_size > 0 and packed_size <= MAX_PACKED_BYTES and raw_size > 0 and raw_size <= MAX_RAW_BYTES


## Puts the state in `packed` into `out` and returns "", or returns what is wrong.
static func unpack(packed: PackedByteArray, raw_size: int, map: WorldMap, out: Array[GameState]) -> String:
	if not are_sizes_ok(packed.size(), raw_size):
		return "bad size"
	var raw: PackedByteArray = packed.decompress(raw_size, COMPRESSION)
	if raw.size() != raw_size:
		return "cannot be decompressed"
	if not is_plain_bytes(raw):
		return "not a plain dictionary"
	var d: Dictionary = bytes_to_var(raw)
	var problem: String = check(d)
	if not problem.is_empty():
		return problem
	var state: GameState = GameState.from_dict(d, map)
	if state == null:
		return "cannot be read"
	if not SaveSanitizer.drop_unknown_content(state).is_empty():
		return "unknown content"
	for player_id: int in state.players:
		if not state.players[player_id].position.is_finite():
			return "bad position"
	for entity_id: int in state.entities:
		if not state.entities[entity_id].position.is_finite():
			return "bad position"
	out.append(state)
	return ""


## What is wrong with the snapshot dictionary `d`, "" when it can be loaded.
static func check(d: Dictionary) -> String:
	if not d.get("version") is int or d["version"] != GameState.VERSION:
		return "wrong state version"
	if not d.get("world") is Dictionary or not d.get("players") is Dictionary or not d.get("entities") is Dictionary \
			or not d.get("away_players") is Dictionary:
		return "incomplete"
	var world: Dictionary = d["world"]
	if not world.get("gen_version") is int or not WorldGen.is_known_version(world["gen_version"]):
		return "unknown world generation"
	for key: String in ["width", "height"]:
		var size: Variant = world.get(key)
		if not size is int or size < MIN_WORLD_SIZE or size > MAX_WORLD_SIZE:
			return "bad world size"
	var players: Dictionary = d["players"]
	var entities: Dictionary = d["entities"]
	if players.size() > Presence.MAX_PLAYERS or entities.size() > MAX_ENTITIES:
		return "too much in it"
	return ""


## True when `raw` is a dictionary as var_to_bytes() writes it that holds only plain values
## (nothing, true/false, numbers, text, lists and dictionaries with text keys), at most
## MAX_DEPTH deep, and nothing is left over. Godot's own decoder also knows objects, scripts
## and typed containers, and logs an error for whatever is broken; it never sees such bytes.
static func is_plain_bytes(raw: PackedByteArray) -> bool:
	return raw.size() >= 8 and raw.decode_u32(0) == TYPE_DICTIONARY and _skip(raw, 0, 0) == raw.size()


## The offset after the value that starts at `at`, or -1 when it is not plain. A value is a u32
## header (type, and ENCODE_64 for a long number) and its content, in steps of 4 bytes.
static func _skip(raw: PackedByteArray, at: int, depth: int) -> int:
	if at + 4 > raw.size():
		return -1
	var header: int = raw.decode_u32(at)
	at += 4
	match header:
		TYPE_NIL:
			return at
		TYPE_BOOL, TYPE_INT, TYPE_FLOAT:
			return at + 4 if at + 4 <= raw.size() else -1
		TYPE_INT | ENCODE_64, TYPE_FLOAT | ENCODE_64:
			return at + 8 if at + 8 <= raw.size() else -1
		TYPE_STRING, TYPE_STRING_NAME:
			return _skip_text(raw, at)
		TYPE_ARRAY, TYPE_DICTIONARY:
			if depth >= MAX_DEPTH or at + 4 > raw.size():
				return -1
			var count: int = raw.decode_u32(at)
			at += 4
			# Every value takes at least 4 bytes, so a false count ends here or soon.
			if count > (raw.size() - at) / 4.0:
				return -1
			for i: int in count:
				if header == TYPE_DICTIONARY:
					if at + 8 > raw.size() or (raw.decode_u32(at) != TYPE_STRING and raw.decode_u32(at) != TYPE_STRING_NAME):
						return -1
					at = _skip_text(raw, at + 4)
					if at < 0:
						return -1
				at = _skip(raw, at, depth + 1)
				if at < 0:
					return -1
			return at
	return -1


## The same for the length and the bytes of a text.
static func _skip_text(raw: PackedByteArray, at: int) -> int:
	if at + 4 > raw.size():
		return -1
	var length: int = raw.decode_u32(at)
	at += 4
	var end: int = at + ((length + 3) & ~3)
	if end > raw.size() or not NetReader.is_utf8(raw.slice(at, at + length)):
		return -1
	return end
