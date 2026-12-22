class_name SaveInfo
extends RefCounted
## The save-file envelope next to the GameState (SPEC 4.12): what the world menu lists.
## Not game state: the simulation never reads it. Timestamps are passed in by the game
## side (SaveStore / GameServer), so core code never reads the system clock.

## Length of a player key: a SHA-256 in hex.
const KEY_LENGTH: int = 64

## Name the player gave the world ("" = unknown, e.g. a v1 save).
var world_name: String = ""
## Unix time (seconds) the world was created / last saved; 0 = unknown.
var created_unix: int = 0
var saved_unix: int = 0
## Simulation ticks played (GameState.tick when saved).
var played_ticks: int = 0
## Co-op (SPEC 10.3): which character belongs to which friend's computer. SHA-256 (hex) of
## the friend's private player token -> player id. Only the host's save has it: it is not
## part of GameState, so it never goes to a client.
var player_keys: Dictionary[String, int] = {}


func to_dict() -> Dictionary:
	return {
		"world_name": world_name,
		"created": created_unix,
		"saved": saved_unix,
		"played_ticks": played_ticks,
		"player_keys": player_keys.duplicate(),
	}


## Missing or malformed fields keep the defaults.
static func from_dict(d: Dictionary) -> SaveInfo:
	var info: SaveInfo = SaveInfo.new()
	var saved_name: Variant = d.get("world_name")
	if saved_name is String:
		info.world_name = saved_name
	info.created_unix = maxi(SerialUtil.to_int(d.get("created"), 0), 0)
	info.saved_unix = maxi(SerialUtil.to_int(d.get("saved"), 0), 0)
	info.played_ticks = maxi(SerialUtil.to_int(d.get("played_ticks"), 0), 0)
	var saved_keys: Dictionary = SerialUtil.to_dict(d.get("player_keys"))
	for key: Variant in saved_keys:
		var player_id: int = SerialUtil.to_int(saved_keys[key], 0)
		if str(key).length() == KEY_LENGTH and str(key).is_valid_hex_number() and player_id > GameState.OWNER_ID:
			info.player_keys[str(key)] = player_id
	return info
