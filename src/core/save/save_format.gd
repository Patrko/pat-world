class_name SaveFormat
extends RefCounted
## Pure (de)serialization of a world save file (SPEC 4.12; file IO is SaveStore's, on
## the game side). The file is one JSON object: GameState.to_dict() (the source of
## truth: version, tick, world diff, clock, RNG streams, players with their quests,
## entities incl. ground items and enemies, NPC bookkeeping) plus the envelope:
##   "seed": String         world seed, 16 hex digits (= world.seed; for the menu)
##   "world_name": String, "created": int, "saved": int (unix s), "played_ticks": int
##   "player_keys": co-op friends' characters (SaveInfo.player_keys)
## The generated world map is never saved: it is regenerated from the seed and the world's
## generation version on load.
##
## The text is written through SerialUtil.json_safe() (floats exact: Godot's JSON
## number parser is not exactly rounded) and WITHOUT sorting keys, so every value and
## every Dictionary's iteration order come back as saved (a loaded game then runs
## exactly like the original: tests/core/test_save_load.gd).
##
## Loading never crashes: an empty or malformed text, a JSON value that is not an
## object, a save without a world or from a newer format version gives an error; older
## versions are migrated (SaveMigrations); missing optional keys keep their defaults;
## unknown content ids are dropped with warning events (SaveSanitizer).

const ERROR_EMPTY: String = "the save file is empty"
const ERROR_NOT_OBJECT: String = "the save file is corrupt (not a JSON object)"
const ERROR_NO_WORLD: String = "the save file is corrupt (no world data)"
const ERROR_GEN_VERSION: String = "the world was made by a newer version of the game"


## Outcome of a load: `state` and `info` on success, else `error` (a reason for the
## player). `warnings` are SaveSanitizer's `save_content_dropped` events.
class LoadResult:
	extends RefCounted
	var state: GameState = null
	var info: SaveInfo = SaveInfo.new()
	var error: String = ""
	var warnings: Array[GameEvent] = []

	func ok() -> bool:
		return error.is_empty() and state != null


## The save file contents for `state` with envelope `info` (its played_ticks is
## replaced by state.tick).
static func to_dict(state: GameState, info: SaveInfo) -> Dictionary:
	var d: Dictionary = state.to_dict()
	d["seed"] = SerialUtil.int64_to_hex(state.world.seed)
	var envelope: Dictionary = info.to_dict()
	envelope["played_ticks"] = state.tick
	d.merge(envelope, true)
	return d


## The save file text for `state`: exact floats, keys in insertion order.
static func encode(state: GameState, info: SaveInfo) -> String:
	return JSON.stringify(SerialUtil.json_safe(to_dict(state, info)), "", false, true)


## Parses save text (encode()'s format) into a Dictionary; on failure returns {} and
## puts the reason into `error` (cleared first).
static func parse(text: String, error: Array[String]) -> Dictionary:
	error.clear()
	if text.strip_edges().is_empty():
		error.append(ERROR_EMPTY)
		return {}
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		error.append("the save file is corrupt (%s at line %d)" % [json.get_error_message(), json.get_error_line()])
		return {}
	var data: Variant = json.data
	if not data is Dictionary:
		error.append(ERROR_NOT_OBJECT)
		return {}
	return SerialUtil.from_json_safe(data)


## Loads save text (see the class comment).
static func decode(text: String) -> LoadResult:
	var error: Array[String] = []
	var d: Dictionary = parse(text, error)
	if not error.is_empty():
		var failed: LoadResult = LoadResult.new()
		failed.error = error[0]
		return failed
	return from_dict(d)


## "" when save `d` can be loaded by this version of the game, else the reason.
static func check_version(d: Dictionary) -> String:
	var version: int = SaveMigrations.version_of(d)
	if version > GameState.VERSION:
		return "the save is from a newer version of the game (save format %d, this game reads up to %d)" \
				% [version, GameState.VERSION]
	if version < SaveMigrations.OLDEST_VERSION:
		return "unknown save format version %d" % version
	return ""


## Loads a parsed save (see the class comment). A save without players gets player 1
## as a new character at the world spawn; one without NPC bookkeeping gets the NPCs of
## a new game. A Frozen North world whose map has a home for an NPC it lacks (saved before
## the Ranger existed) gets that NPC; original worlds are left as they are. Friends who
## were in the world when it was saved are away now (Presence.send_friends_away).
static func from_dict(d: Dictionary) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	result.error = check_version(d)
	if not result.error.is_empty():
		return result
	var current: Dictionary = SaveMigrations.migrate(d)
	if not current.get("world") is Dictionary:
		result.error = ERROR_NO_WORLD
		return result
	var world: Dictionary = current["world"]
	if not WorldGen.is_known_version(SerialUtil.to_int(world.get("gen_version"), WorldGen.VERSION_ORIGINAL)):
		result.error = ERROR_GEN_VERSION
		return result
	var state: GameState = GameState.from_dict(current)
	if state == null:
		result.error = check_version(current)
		return result
	if state.players.is_empty():
		var player: PlayerState = PlayerState.new(1)
		player.spawn_point = WorldMap.tile_to_world(state.world.map.spawn_tile)
		player.position = player.spawn_point
		state.players[player.id] = player
	if not current.get("npcs") is Dictionary:
		Npcs.create_all(state)
	result.warnings = SaveSanitizer.drop_unknown_content(state)
	if state.world.gen_version >= WorldGen.VERSION_FROZEN_NORTH:
		Npcs.place_missing(state)
	Presence.send_friends_away(state)
	result.info = SaveInfo.from_dict(current)
	result.state = state
	return result


## What the world menu lists for a parsed save, without building the game state:
## {world_name, seed (int), day, played_ticks, created, saved, version, error} where
## error is "" or why the save cannot be loaded (newer format, no world).
static func summary(d: Dictionary) -> Dictionary:
	var error: String = check_version(d)
	var current: Dictionary = d if not error.is_empty() else SaveMigrations.migrate(d)
	if error.is_empty() and not current.get("world") is Dictionary:
		error = ERROR_NO_WORLD
	var info: SaveInfo = SaveInfo.from_dict(current)
	var world: Dictionary = SerialUtil.to_dict(current.get("world"))
	var clock: Dictionary = SerialUtil.to_dict(current.get("clock"))
	return {
		"world_name": info.world_name,
		"seed": SerialUtil.int64_from_hex(current.get("seed", world.get("seed")), 0),
		"day": maxi(SerialUtil.to_int(clock.get("day"), ClockState.START_DAY), ClockState.START_DAY),
		"played_ticks": info.played_ticks,
		"created": info.created_unix,
		"saved": info.saved_unix,
		"version": SaveMigrations.version_of(d),
		"error": error,
	}
