class_name NetReader
extends RefCounted
## Reads one received message, field by field. Nothing in it is trusted: every read checks
## the bytes left and the value; the first problem sets `failed`, after which every read
## gives a zero value and does nothing. Read a whole message, then ask is_complete().
## Never makes objects, never logs. Pure: no sockets.

var failed: bool = false
var _bytes: PackedByteArray
var _at: int = 0


func _init(bytes: PackedByteArray) -> void:
	_bytes = bytes


## True when every read worked and nothing is left over.
func is_complete() -> bool:
	return not failed and _at == _bytes.size()


func bytes_left() -> int:
	return _bytes.size() - _at


## Marks the message as bad (a value that can be read but makes no sense).
func fail() -> void:
	failed = true


func u8() -> int:
	return _bytes[_at - 1] if _take(1) else 0


func u16() -> int:
	return _bytes.decode_u16(_at - 2) if _take(2) else 0


func u32() -> int:
	return _bytes.decode_u32(_at - 4) if _take(4) else 0


func i16() -> int:
	return _bytes.decode_s16(_at - 2) if _take(2) else 0


func i32() -> int:
	return _bytes.decode_s32(_at - 4) if _take(4) else 0


func i64() -> int:
	return _bytes.decode_s64(_at - 8) if _take(8) else 0


## Exactly 0 or 1.
func boolean() -> bool:
	var value: int = u8()
	if value > 1:
		failed = true
	return value == 1 and not failed


## Two finite floats, each at most `limit` in size.
func vec2(limit: float) -> Vector2:
	if not _take(8):
		return Vector2.ZERO
	var value: Vector2 = Vector2(_bytes.decode_float(_at - 8), _bytes.decode_float(_at - 4))
	if not value.is_finite() or absf(value.x) > limit or absf(value.y) > limit:
		failed = true
		return Vector2.ZERO
	return value


func raw(count: int) -> PackedByteArray:
	if count < 0 or not _take(count):
		failed = true
		return PackedByteArray()
	return _bytes.slice(_at - count, _at)


## A content id (NetWriter.text): at most `max_length` of a-z, 0-9 and _; may be empty.
func id(max_length: int) -> StringName:
	var data: PackedByteArray = raw(u8())
	if data.size() > max_length:
		failed = true
	for b: int in data:
		if not ((b >= 0x61 and b <= 0x7a) or (b >= 0x30 and b <= 0x39) or b == 0x5f):
			failed = true
			break
	return &"" if failed else StringName(data.get_string_from_ascii())


## A UTF-8 string (NetWriter.text) of at most `max_bytes` bytes. Text that is not valid
## UTF-8 fails (checked here: Godot's own decoder would log an error).
func text(max_bytes: int) -> String:
	var data: PackedByteArray = raw(u8())
	if data.size() > max_bytes or not is_utf8(data):
		failed = true
	return "" if failed else data.get_string_from_utf8()


## True when `data` is well-formed UTF-8 without NUL characters.
static func is_utf8(data: PackedByteArray) -> bool:
	var i: int = 0
	while i < data.size():
		var b: int = data[i]
		var extra: int = 0
		var code: int = b
		if b == 0 or (b >= 0x80 and b < 0xc2) or b > 0xf4:
			return false
		if b >= 0xf0:
			extra = 3
			code = b & 0x07
		elif b >= 0xe0:
			extra = 2
			code = b & 0x0f
		elif b >= 0xc2:
			extra = 1
			code = b & 0x1f
		if i + extra >= data.size():
			return false
		for k: int in range(1, extra + 1):
			if data[i + k] & 0xc0 != 0x80:
				return false
			code = (code << 6) | (data[i + k] & 0x3f)
		if (extra == 2 and code < 0x800) or (extra == 3 and code < 0x10000) or code > 0x10ffff \
				or (code >= 0xd800 and code <= 0xdfff):
			return false
		i += extra + 1
	return true


func _take(count: int) -> bool:
	if failed or _bytes.size() - _at < count:
		failed = true
		return false
	_at += count
	return true
