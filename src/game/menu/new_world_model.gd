class_name NewWorldModel
extends RefCounted
## Pure helpers behind the New World panel (task 21, SPEC 4.13: name + optional seed).
## Static and node-free.
##
## Name: default_name() is "World N" with the smallest N >= 1 that no listed world uses
## (names compared trimmed and case-insensitively), so the default is always unique.
## name_error(): "" when the name can be used, else why Create is off: empty after
## trimming, or already used by a listed world (one name per world, so the Load list and
## the delete question stay unambiguous). At most MAX_NAME_LENGTH characters (the field
## enforces it).
##
## Seed: parse_seed(text, random_seed): empty or blank text -> `random_seed` (the panel
## rolls one from the clock when it opens, random_seed_from(), and shows it); an
## integer (optional sign, at most MAX_SEED_DIGITS digits) -> that number; any other
## text -> a stable number from the trimmed text (text_seed(), so "island" is always
## the same world). seed_text() is the line under the field: "Seed 123" plus
## " (random)" for a rolled one.

const DEFAULT_PREFIX: String = "World "
const MAX_NAME_LENGTH: int = 24
## Longer digit strings could overflow 64 bits: they count as text.
const MAX_SEED_DIGITS: int = 18
## Rolled seeds are 1..RANDOM_SEED_MAX (short enough to note down).
const RANDOM_SEED_MAX: int = 999999999
const ERROR_EMPTY: String = "Name the world"
const ERROR_TAKEN: String = "Name already used"


## "World N" not used by any entry of `worlds` (SaveStore.list_worlds() entries).
static func default_name(worlds: Array[Dictionary]) -> String:
	var used: Dictionary[String, bool] = _used_names(worlds)
	var n: int = 1
	while used.has((DEFAULT_PREFIX + str(n)).to_lower()):
		n += 1
	return DEFAULT_PREFIX + str(n)


## True when a world in `worlds` already has `world_name` (trimmed, any case).
static func name_taken(world_name: String, worlds: Array[Dictionary]) -> bool:
	return _used_names(worlds).has(world_name.strip_edges().to_lower())


## "" when `world_name` can name a new world, else the reason (class comment).
static func name_error(world_name: String, worlds: Array[Dictionary]) -> String:
	if world_name.strip_edges().is_empty():
		return ERROR_EMPTY
	if name_taken(world_name, worlds):
		return ERROR_TAKEN
	return ""


## The world seed for the seed field's `text` (class comment).
static func parse_seed(text: String, random_seed: int) -> int:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		return random_seed
	if is_number_seed(trimmed):
		var value: int = _digits(trimmed).to_int()
		return -value if trimmed.begins_with("-") else value
	return text_seed(trimmed)


## True when `text` (trimmed) is read as a number: an optional sign and 1 to
## MAX_SEED_DIGITS digits.
static func is_number_seed(text: String) -> bool:
	var digits: String = _digits(text.strip_edges())
	if digits.is_empty() or digits.length() > MAX_SEED_DIGITS:
		return false
	for c: String in digits:
		if c < "0" or c > "9":
			return false
	return true


## `text` without one leading sign.
static func _digits(text: String) -> String:
	return text.substr(1) if text.begins_with("-") or text.begins_with("+") else text


## Stable seed for a text seed (String.hash(): 32 bits, the same on every run).
static func text_seed(text: String) -> int:
	return text.strip_edges().hash()


## A seed in 1..RANDOM_SEED_MAX rolled from `time_value` (e.g. the clock in
## microseconds; the same value gives the same seed).
static func random_seed_from(time_value: int) -> int:
	return posmod(hash(time_value), RANDOM_SEED_MAX) + 1


## A random seed from the system clock (random_seed_from()).
static func roll_seed() -> int:
	return random_seed_from(Time.get_ticks_usec() ^ int(Time.get_unix_time_from_system() * 1000.0))


## "Seed 123", plus " (random)" when the field is empty.
static func seed_text(world_seed: int, random: bool) -> String:
	return "Seed %d%s" % [world_seed, " (random)" if random else ""]


static func _used_names(worlds: Array[Dictionary]) -> Dictionary[String, bool]:
	var out: Dictionary[String, bool] = {}
	for entry: Dictionary in worlds:
		var world_name: String = str(entry.get("world_name", "")).strip_edges().to_lower()
		if not world_name.is_empty():
			out[world_name] = true
	return out
