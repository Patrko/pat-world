class_name CommandCodec
extends RefCounted
## Commands as bytes, for the network (SPEC 10.3). Every command type has a fixed list of
## fields with a fixed kind (SCHEMAS); there is no way to write anything else, so a received
## command always has exactly the arguments its type expects, with values of the right type
## in a sane range. Pure: no sockets, no game state.
##
## A command: type (u8, index in TYPES), player id (u16, only in the host's frames), then
## its fields in the order of its schema.

enum Kind {
	## A whole number that fits 32 bits.
	INT,
	BOOL,
	## Two finite floats up to MAX_COORDINATE.
	VEC2,
	## A tile, two 16-bit numbers.
	TILE,
	## A content id (a-z, 0-9, _), may be empty.
	ID,
	## A player name (checked by JoinCommand / SetNameCommand).
	NAME,
	## Up, down, left or right.
	FACING,
	## The player's own inventory or the container on a tile (ContainerMoveCommand).
	CONTAINER,
}

const MAX_COORDINATE: float = 1000000.0
const MAX_ID_LENGTH: int = 48
const MAX_NAME_BYTES: int = 64
const FACINGS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

## The commands a client may send. Everything else is refused, so a new command is not
## allowed until it is listed here. `move` is not: clients send their moves as motions
## (NetProtocol.C_MOVE), and the host makes the MoveCommand itself (PeerInput).
const CLIENT_TYPES: Array[StringName] = [
	&"select_hotbar", &"gather", &"use_item", &"move_item", &"split_stack", &"drop_item", &"craft", &"till",
	&"plant", &"water", &"harvest", &"place_structure", &"remove_structure", &"interact", &"container_move",
	&"attack", &"dodge", &"set_block", &"use_skill", &"assign_skill", &"spend_stat_point", &"equip", &"unequip",
	&"talk", &"dialogue_choice", &"close_dialogue", &"track_quest", &"trade",
	&"build", &"repair_structure", &"dig_sand",
	&"close_shop", &"give_gift", &"knock",
	&"animal", &"dismount", &"fish", &"dig", &"plant_sapling",
	&"ping", &"drop_job",
	&"set_difficulty",
]

## The commands only the host puts into its frames.
const HOST_TYPES: Array[StringName] = [&"move", &"player_join", &"player_leave", &"set_name"]

## Command type -> its fields, [name in Command.to_dict().args, Kind].
const SCHEMAS: Dictionary[StringName, Array] = {
	&"select_hotbar": [["index", Kind.INT]],
	&"gather": [["tile", Kind.TILE]],
	&"use_item": [["slot", Kind.INT]],
	&"move_item": [["from", Kind.INT], ["to", Kind.INT]],
	&"split_stack": [["slot", Kind.INT], ["count", Kind.INT]],
	&"drop_item": [["slot", Kind.INT], ["count", Kind.INT]],
	&"craft": [["recipe_id", Kind.ID], ["times", Kind.INT]],
	&"till": [["tile", Kind.TILE]],
	&"plant": [["tile", Kind.TILE]],
	&"water": [["tile", Kind.TILE]],
	&"harvest": [["tile", Kind.TILE]],
	&"place_structure": [["tile", Kind.TILE]],
	&"remove_structure": [["tile", Kind.TILE]],
	&"interact": [["tile", Kind.TILE]],
	&"container_move": [["from_container", Kind.CONTAINER], ["from_slot", Kind.INT],
			["to_container", Kind.CONTAINER], ["to_slot", Kind.INT], ["count", Kind.INT]],
	&"attack": [["aim", Kind.VEC2], ["distance", Kind.INT]],
	&"dodge": [["direction", Kind.VEC2]],
	&"set_block": [["active", Kind.BOOL]],
	&"use_skill": [["slot", Kind.INT], ["aim", Kind.VEC2], ["distance", Kind.INT]],
	&"assign_skill": [["slot", Kind.INT], ["skill_id", Kind.ID]],
	&"spend_stat_point": [["stat", Kind.ID]],
	&"equip": [["inventory_slot", Kind.INT]],
	&"unequip": [["slot", Kind.ID]],
	&"talk": [["npc", Kind.INT]],
	&"dialogue_choice": [["npc", Kind.INT], ["node", Kind.ID], ["choice", Kind.INT]],
	&"close_dialogue": [],
	&"track_quest": [["quest", Kind.ID]],
	&"trade": [["npc", Kind.INT], ["entry", Kind.INT], ["count", Kind.INT], ["buy", Kind.BOOL]],
	&"build": [["structure_id", Kind.ID], ["tile", Kind.TILE]],
	&"repair_structure": [["tile", Kind.TILE]],
	&"dig_sand": [["tile", Kind.TILE]],
	&"move": [["target_position", Kind.VEC2], ["facing", Kind.FACING], ["sprinting", Kind.BOOL], ["ticks", Kind.INT]],
	&"player_join": [["name", Kind.NAME]],
	&"player_leave": [],
	&"set_name": [["name", Kind.NAME]],
	&"close_shop": [],
	&"give_gift": [["npc", Kind.INT], ["slot", Kind.INT]],
	&"knock": [["tile", Kind.TILE]],
	&"animal": [["entity", Kind.INT], ["action", Kind.ID]],
	&"dismount": [],
	&"fish": [["tile", Kind.TILE]],
	&"dig": [["tile", Kind.TILE]],
	&"plant_sapling": [["tile", Kind.TILE]],
	&"ping": [["tile", Kind.TILE]],
	&"drop_job": [["npc_id", Kind.ID]],
	&"set_difficulty": [["difficulty", Kind.ID]],
}


## Index of command type `type` in the byte format (client types first), or -1.
static func index_of(type: StringName) -> int:
	var at: int = CLIENT_TYPES.find(type)
	if at >= 0:
		return at
	at = HOST_TYPES.find(type)
	return CLIENT_TYPES.size() + at if at >= 0 else -1


## Appends `cmd` to `out`. False (nothing written) when it cannot be sent: an unknown type,
## or an argument out of range (such a command would be rejected anyway).
static func encode(out: NetWriter, cmd: Command, with_player: bool) -> bool:
	var index: int = index_of(cmd.type_name())
	if index < 0:
		return false
	var before: int = out.bytes.size()
	out.u8(index)
	if with_player:
		if cmd.player_id < 0 or cmd.player_id > 0xffff:
			out.bytes.resize(before)
			return false
		out.u16(cmd.player_id)
	var args: Dictionary = cmd.to_dict()["args"]
	for field: Array in SCHEMAS[cmd.type_name()]:
		var kind: Kind = field[1]
		if not _write(out, kind, args.get(field[0])):
			out.bytes.resize(before)
			return false
	return true


## Reads one command. `from_client`: only CLIENT_TYPES are accepted and there is no player
## id in the message (the command gets `player_id`). Null when the bytes are bad; `reader`
## has then failed.
static func decode(reader: NetReader, from_client: bool, player_id: int = 0) -> Command:
	var index: int = reader.u8()
	var type: StringName = &""
	if index < CLIENT_TYPES.size():
		type = CLIENT_TYPES[index]
	elif not from_client and index < CLIENT_TYPES.size() + HOST_TYPES.size():
		type = HOST_TYPES[index - CLIENT_TYPES.size()]
	else:
		reader.fail()
	if not from_client:
		player_id = reader.u16()
	if reader.failed:
		return null
	var args: Dictionary = {}
	for field: Array in SCHEMAS[type]:
		var kind: Kind = field[1]
		args[field[0]] = _read(reader, kind)
	if reader.failed:
		return null
	return CommandRegistry.from_dict({"type": type, "player_id": player_id, "args": args})


static func _write(out: NetWriter, kind: Kind, value: Variant) -> bool:
	match kind:
		Kind.INT:
			if not value is int or absi(value) > 0x7fffffff:
				return false
			out.i32(value)
		Kind.BOOL:
			if not value is bool:
				return false
			out.u8(1 if value else 0)
		Kind.VEC2:
			var v: Vector2 = SerialUtil.vec2_from(value, Vector2(NAN, NAN))
			if not v.is_finite() or absf(v.x) > MAX_COORDINATE or absf(v.y) > MAX_COORDINATE:
				return false
			out.vec2(v)
		Kind.TILE:
			var tile: Vector2i = SerialUtil.vec2i_from(value, Vector2i(-1000000, -1000000))
			if absi(tile.x) > 0x7fff or absi(tile.y) > 0x7fff:
				return false
			out.i16(tile.x)
			out.i16(tile.y)
		Kind.ID:
			if not value is String:
				return false
			var id_text: String = value
			if id_text.length() > MAX_ID_LENGTH:
				return false
			var check: NetReader = NetReader.new(_text_bytes(id_text))
			check.id(MAX_ID_LENGTH)
			if not check.is_complete():
				return false
			out.text(id_text)
		Kind.NAME:
			if not value is String:
				return false
			var name_text: String = value
			if name_text.to_utf8_buffer().size() > MAX_NAME_BYTES:
				return false
			out.text(name_text)
		Kind.FACING:
			var facing: int = FACINGS.find(SerialUtil.vec2i_from(value, Vector2i.ZERO))
			if facing < 0:
				return false
			out.u8(facing)
		Kind.CONTAINER:
			if str(value) == String(ContainerMoveCommand.PLAYER):
				out.u8(0)
				return true
			var at: Vector2i = SerialUtil.vec2i_from_key(value, Vector2i(-1000000, -1000000))
			if absi(at.x) > 0x7fff or absi(at.y) > 0x7fff:
				return false
			out.u8(1)
			out.i16(at.x)
			out.i16(at.y)
	return true


static func _read(reader: NetReader, kind: Kind) -> Variant:
	match kind:
		Kind.INT:
			return reader.i32()
		Kind.BOOL:
			return reader.boolean()
		Kind.VEC2:
			return SerialUtil.vec2_to(reader.vec2(MAX_COORDINATE))
		Kind.TILE:
			return [reader.i16(), reader.i16()]
		Kind.ID:
			return String(reader.id(MAX_ID_LENGTH))
		Kind.NAME:
			return reader.text(MAX_NAME_BYTES)
		Kind.FACING:
			var facing: int = reader.u8()
			if facing >= FACINGS.size():
				reader.fail()
				return [0, 0]
			return SerialUtil.vec2i_to(FACINGS[facing])
		Kind.CONTAINER:
			var tag: int = reader.u8()
			if tag == 0:
				return String(ContainerMoveCommand.PLAYER)
			if tag != 1:
				reader.fail()
				return ""
			return SerialUtil.vec2i_key(Vector2i(reader.i16(), reader.i16()))
	return null


static func _text_bytes(value: String) -> PackedByteArray:
	var writer: NetWriter = NetWriter.new()
	writer.text(value)
	return writer.bytes
