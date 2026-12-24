class_name SaveMigrations
extends RefCounted
## Upgrades a parsed save Dictionary from an older format version to GameState.VERSION,
## one version step at a time (SPEC 4.12: the save format is versioned).
##
## Format history:
##   1  GameState.to_dict() only (tasks 3..18).
##   2  adds the save envelope (SaveFormat): "seed" (hex, = world.seed), "world_name",
##      "created" / "saved" (unix seconds, 0 = unknown) and "played_ticks".
##   3  world: "gen_version" (all older worlds are version 1 of the world generation) and
##      "defeated_bosses" (a list of EnemyDef ids) instead of the bool "boss_defeated".
##   4  co-op: "away_players" (friends who are not in the world, like "players"),
##      "player_keys" in the envelope (SaveInfo), and per player "name", "sleeping" and
##      "bed_tile".
##   5  version 2.0. Animals: per player "buffs", "mount", "fishing", "fishing_tile",
##      "fishing_wait_ticks" and "fishing_bite_ticks"; world: "planted", "eggs",
##      "animal_day" and "stump_hits" in node_state entries. Everything new has a default,
##      so an older save only needs the new number.
##
## To change the format: bump GameState.VERSION, write `_vN_to_vN+1()` below and call it
## from migrate(), and add a test that a v(N)-shaped dict still loads
## (tests/core/test_save_load.gd).

## Oldest version migrate() can read. A save without a "version" key is treated as this.
const OLDEST_VERSION: int = 1
## The only boss there was up to format 2.
const V2_BOSS: String = "forest_troll"


## Format version of a parsed save (OLDEST_VERSION when missing or malformed).
static func version_of(d: Dictionary) -> int:
	return SerialUtil.to_int(d.get("version"), OLDEST_VERSION)


## The save `d` in the current format. A save already at GameState.VERSION is returned
## as is; an older one is copied and upgraded step by step (the input is not changed).
## A save newer than GameState.VERSION, or older than OLDEST_VERSION, is returned
## unchanged: callers refuse those first (SaveFormat.from_dict).
static func migrate(d: Dictionary) -> Dictionary:
	var version: int = version_of(d)
	if version == GameState.VERSION or version > GameState.VERSION or version < OLDEST_VERSION:
		return d
	var out: Dictionary = d.duplicate(true)
	if version < 2:
		out = _v1_to_v2(out)
	if version < 3:
		out = _v2_to_v3(out)
	if version < 4:
		out = _v3_to_v4(out)
	if version < 5:
		out = _v4_to_v5(out)
	out["version"] = GameState.VERSION
	return out


## v1 -> v2: the envelope did not exist. The seed comes from the world, the play time
## from the tick counter, the name and timestamps are unknown.
static func _v1_to_v2(d: Dictionary) -> Dictionary:
	var world: Dictionary = SerialUtil.to_dict(d.get("world"))
	if not d.has("seed"):
		d["seed"] = world.get("seed", SerialUtil.int64_to_hex(0))
	if not d.has("world_name"):
		d["world_name"] = ""
	if not d.has("created"):
		d["created"] = 0
	if not d.has("saved"):
		d["saved"] = 0
	if not d.has("played_ticks"):
		d["played_ticks"] = SerialUtil.to_int(d.get("tick"), 0)
	d["version"] = 2
	return d


## v2 -> v3: worlds had one kind of map and one boss, the forest troll.
static func _v2_to_v3(d: Dictionary) -> Dictionary:
	if d.get("world") is Dictionary:
		var world: Dictionary = d["world"]
		world["gen_version"] = WorldGen.VERSION_ORIGINAL
		world["defeated_bosses"] = [V2_BOSS] if SerialUtil.to_bool(world.get("boss_defeated"), false) else []
		world.erase("boss_defeated")
	d["version"] = 3
	return d


## v3 -> v4: worlds had one player, awake and without a name.
static func _v3_to_v4(d: Dictionary) -> Dictionary:
	var players: Dictionary = SerialUtil.to_dict(d.get("players"))
	for key: Variant in players:
		if players[key] is Dictionary:
			var player: Dictionary = players[key]
			player["name"] = ""
			player["sleeping"] = false
			player["bed_tile"] = [0, 0]
	d["away_players"] = {}
	d["player_keys"] = {}
	d["version"] = 4
	return d


## v4 -> v5: only new fields, which load with their defaults when they are missing.
static func _v4_to_v5(d: Dictionary) -> Dictionary:
	d["version"] = 5
	return d
