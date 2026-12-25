class_name SerialUtil
extends RefCounted
## Helpers shared by every state class's to_dict()/from_dict().
##
## Output of to_dict() must survive JSON.stringify -> JSON.parse_string unchanged:
## - Vector2 / Vector2i are stored as [x, y] arrays.
## - Dictionary keys that are Vector2i are stored as "x,y" strings.
## - StringName is stored as String.
## - JSON parses every number as float, so ints are converted back explicitly.
## - 64-bit values (seeds, RNG states) do not fit a double exactly, so they are stored
##   as 16-digit hex strings.
## - Floats: Godot's JSON number parser is not exactly rounded (about 1 in 8 doubles
##   written with full precision comes back 1 ulp off), so save text goes through
##   json_safe() / from_json_safe() (SaveFormat does): a float whose text does not
##   parse back exactly is stored as "#f" + its 16 IEEE-754 hex digits.
## The from_* readers never fail: a missing or malformed value gives the fallback.

const _TWO_32: int = 0x100000000
const _MASK_32: int = 0xFFFFFFFF
## Prefix of a float stored as hex bits by json_safe(); strings starting with "#" are
## escaped by doubling the "#".
const FLOAT_TAG: String = "#f"


## Reads an int from a JSON value (int, whole float or numeric string).
static func to_int(value: Variant, fallback: int = 0) -> int:
	if value is int:
		return value
	if value is float:
		var f: float = value
		if is_finite(f):
			return roundi(f)
		return fallback
	if value is String:
		var s: String = value
		if s.is_valid_int():
			return s.to_int()
	return fallback


static func to_float(value: Variant, fallback: float = 0.0) -> float:
	if value is float:
		var f: float = value
		return f
	if value is int:
		var i: int = value
		return float(i)
	return fallback


static func to_bool(value: Variant, fallback: bool = false) -> bool:
	if value is bool:
		return value
	return fallback


static func to_string_name(value: Variant, fallback: StringName = &"") -> StringName:
	if value is StringName:
		return value
	if value is String:
		return StringName(value)
	return fallback


static func to_dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value
	return {}


static func to_array(value: Variant) -> Array:
	if value is Array:
		return value
	return []


static func vec2_to(v: Vector2) -> Array:
	return [v.x, v.y]


static func vec2_from(value: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	var a: Array = to_array(value)
	if a.size() != 2 or not _is_number(a[0]) or not _is_number(a[1]):
		return fallback
	return Vector2(to_float(a[0]), to_float(a[1]))


static func vec2i_to(v: Vector2i) -> Array:
	return [v.x, v.y]


static func vec2i_from(value: Variant, fallback: Vector2i = Vector2i.ZERO) -> Vector2i:
	var a: Array = to_array(value)
	if a.size() != 2 or not _is_number(a[0]) or not _is_number(a[1]):
		return fallback
	return Vector2i(to_int(a[0]), to_int(a[1]))


## Vector2i -> "x,y" (for Dictionary keys).
static func vec2i_key(v: Vector2i) -> String:
	return "%d,%d" % [v.x, v.y]


## "x,y" -> Vector2i. Returns `fallback` when the key is malformed.
static func vec2i_from_key(key: Variant, fallback: Vector2i = Vector2i.ZERO) -> Vector2i:
	if not (key is String or key is StringName):
		return fallback
	var parts: PackedStringArray = str(key).split(",")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return fallback
	# Longer than any 32-bit number: to_int() would log an error.
	if parts[0].length() > 11 or parts[1].length() > 11:
		return fallback
	return Vector2i(parts[0].to_int(), parts[1].to_int())


## Any 64-bit int -> 16 lowercase hex digits (two's complement bits).
static func int64_to_hex(v: int) -> String:
	var hi: int = (v >> 32) & _MASK_32
	var lo: int = v & _MASK_32
	return "%08x%08x" % [hi, lo]


## 16 hex digits -> 64-bit int. Returns `fallback` when malformed.
static func int64_from_hex(value: Variant, fallback: int = 0) -> int:
	if not value is String:
		return fallback
	var s: String = value
	if s.length() != 16 or not s.is_valid_hex_number(false):
		return fallback
	return int64_from_halves(s.substr(0, 8).hex_to_int(), s.substr(8, 8).hex_to_int())


## Two unsigned 32-bit halves -> the signed 64-bit int with those bits, without
## relying on integer overflow.
static func int64_from_halves(hi: int, lo: int) -> int:
	if hi >= 0x80000000:
		return (hi - _TWO_32) * _TWO_32 + lo
	return hi * _TWO_32 + lo


static func _is_number(value: Variant) -> bool:
	return value is int or value is float


## A copy of the JSON-native `value` (Dictionary, Array, String, number, bool, null,
## nested) that survives JSON text exactly: each float whose JSON text would not parse
## back to the same float becomes FLOAT_TAG + 16 hex digits of its bits; each string
## (values and keys) starting with "#" gets one more "#". from_json_safe() undoes it.
static func json_safe(value: Variant) -> Variant:
	if value is Dictionary:
		var d: Dictionary = value
		var out: Dictionary = {}
		for key: Variant in d:
			out[json_safe(key)] = json_safe(d[key])
		return out
	if value is Array:
		var a: Array = value
		var out_array: Array = []
		out_array.resize(a.size())
		for i: int in a.size():
			out_array[i] = json_safe(a[i])
		return out_array
	if value is float:
		var f: float = value
		# JSON writes -0.0 as 0.0, and the two are equal; only 1 / f tells them apart.
		var minus_zero: bool = f == 0.0 and 1.0 / f < 0.0
		if is_finite(f) and not minus_zero and JSON.stringify(f, "", false, true).to_float() == f:
			return f
		var bytes: PackedByteArray = PackedByteArray()
		bytes.resize(8)
		bytes.encode_double(0, f)
		return FLOAT_TAG + bytes.hex_encode()
	if value is String or value is StringName:
		var text: String = str(value)
		return "#" + text if text.begins_with("#") else text
	return value


## Inverse of json_safe() on parsed JSON.
static func from_json_safe(value: Variant) -> Variant:
	if value is Dictionary:
		var d: Dictionary = value
		var out: Dictionary = {}
		for key: Variant in d:
			out[from_json_safe(key)] = from_json_safe(d[key])
		return out
	if value is Array:
		var a: Array = value
		var out_array: Array = []
		out_array.resize(a.size())
		for i: int in a.size():
			out_array[i] = from_json_safe(a[i])
		return out_array
	if value is String:
		var text: String = value
		if text.begins_with("##"):
			return text.substr(1)
		if text.length() == FLOAT_TAG.length() + 16 and text.begins_with(FLOAT_TAG):
			var digits: String = text.substr(FLOAT_TAG.length())
			if digits.is_valid_hex_number(false):
				return digits.hex_decode().decode_double(0)
	return value
