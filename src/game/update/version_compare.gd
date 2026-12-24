class_name VersionCompare
extends RefCounted
## Compares version numbers part by part as numbers, so 1.10 is newer than 1.9 (SPEC 11.2).
## Static and pure. A version is 1 to 4 numbers of at most 4 digits with dots between them
## and nothing else (no "v", sign, space or leading zero); a missing part counts as 0. A
## text that is not a version is never newer than anything, and nothing is newer than it.

const MAX_PARTS: int = 4
const MAX_DIGITS: int = 4
## The parts a release has: "2.1.0".
const RELEASE_PARTS: int = 3


## The numbers of `version`; empty when it is not a version (class comment).
static func parts(version: String) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if version.length() > MAX_PARTS * (MAX_DIGITS + 1):
		return out
	var pieces: PackedStringArray = version.split(".")
	if pieces.size() > MAX_PARTS:
		return out
	for piece: String in pieces:
		if not _is_number(piece):
			return PackedInt32Array()
		out.append(piece.to_int())
	return out


static func is_version(version: String) -> bool:
	return not parts(version).is_empty()


## True for exactly three numbers, the format of a release ("2.1.0").
static func is_release_version(version: String) -> bool:
	return parts(version).size() == RELEASE_PARTS


## -1, 0 or 1 when `a` is older than, the same as or newer than `b`; 0 when one of them is
## not a version.
static func compare(a: String, b: String) -> int:
	var left: PackedInt32Array = parts(a)
	var right: PackedInt32Array = parts(b)
	if left.is_empty() or right.is_empty():
		return 0
	for i: int in MAX_PARTS:
		var x: int = left[i] if i < left.size() else 0
		var y: int = right[i] if i < right.size() else 0
		if x != y:
			return 1 if x > y else -1
	return 0


static func is_newer(candidate: String, current: String) -> bool:
	return compare(candidate, current) > 0


static func _is_number(text: String) -> bool:
	if text.is_empty() or text.length() > MAX_DIGITS or (text.length() > 1 and text[0] == "0"):
		return false
	for i: int in text.length():
		var code: int = text.unicode_at(i)
		if code < 0x30 or code > 0x39:
			return false
	return true
