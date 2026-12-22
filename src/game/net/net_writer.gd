class_name NetWriter
extends RefCounted
## Builds one network message, field by field (the counterpart of NetReader). Little
## endian, no padding. Pure: no sockets.

var bytes: PackedByteArray = PackedByteArray()


func u8(value: int) -> void:
	bytes.append(value & 0xff)


func u16(value: int) -> void:
	var at: int = _grow(2)
	bytes.encode_u16(at, value)


func u32(value: int) -> void:
	var at: int = _grow(4)
	bytes.encode_u32(at, value)


func i16(value: int) -> void:
	var at: int = _grow(2)
	bytes.encode_s16(at, value)


func i32(value: int) -> void:
	var at: int = _grow(4)
	bytes.encode_s32(at, value)


func i64(value: int) -> void:
	var at: int = _grow(8)
	bytes.encode_s64(at, value)


func vec2(value: Vector2) -> void:
	var at: int = _grow(8)
	bytes.encode_float(at, value.x)
	bytes.encode_float(at + 4, value.y)


func raw(value: PackedByteArray) -> void:
	bytes.append_array(value)


## A UTF-8 string of at most 255 bytes, with its length in front.
func text(value: String) -> void:
	var data: PackedByteArray = value.to_utf8_buffer().slice(0, 255)
	u8(data.size())
	bytes.append_array(data)


func _grow(count: int) -> int:
	var at: int = bytes.size()
	bytes.resize(at + count)
	return at
