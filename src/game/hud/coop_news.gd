class_name CoopNews
extends RefCounted
## What the HUD's co-op line says (task 27b): short news ("Ann joined", "Ann left") that
## each stay NEWS_SECONDS, at most MAX_NEWS at a time (the oldest goes first), and while
## somebody waits in bed the count, with a hint for a player who waits there too. Pure:
## time and state are passed in.

const NEWS_SECONDS: float = 3.0
const MAX_NEWS: int = 3
const CODE_SECONDS: float = 6.0

## The player on this screen: their own coming and going is no news.
var local_id: int = 1

## The open world had a friend code already; it was told that there is none.
var _had_code: bool = false
var _code_failed: bool = false
var _texts: Array[String] = []
var _left: Array[float] = []


func player_joined(player_id: int, player_name: String) -> void:
	if player_id != local_id:
		_add(CoopTexts.joined_line(player_name))


func player_left(player_id: int, player_name: String) -> void:
	if player_id != local_id:
		_add(CoopTexts.left_line(player_name))


## GameServer.friend_code_status() changed: tells when there is a code (never the code
## itself), another one, or none for the first time.
func friend_code_changed(status: Dictionary) -> void:
	match StringName(status["state"]):
		GameServer.CODE_READY:
			_add(CoopTexts.CODE_CHANGED_NEWS if _had_code else CoopTexts.CODE_READY_NEWS, CODE_SECONDS)
			_had_code = true
			_code_failed = false
		GameServer.CODE_FAILED:
			if not _code_failed and not _had_code:
				_add(CoopTexts.CODE_FAILED_NEWS, CODE_SECONDS)
			_code_failed = true
		GameServer.CODE_OFF:
			_had_code = false
			_code_failed = false


func advance(delta: float) -> void:
	for i: int in range(_texts.size() - 1, -1, -1):
		_left[i] -= delta
		if _left[i] <= 0.0:
			_texts.remove_at(i)
			_left.remove_at(i)


## The news shown now, oldest first.
func lines() -> Array[String]:
	return _texts.duplicate()


## "2/3 in bed" while someone in `state` waits for the others; "" else.
static func sleep_line(state: GameState) -> String:
	if state == null or state.players.size() < 2:
		return ""
	return CoopTexts.sleep_line(Sleep.sleeping_count(state), Sleep.needed_count(state))


## The hint for player `player_id` waiting in bed; "" else.
static func hint(state: GameState, player_id: int) -> String:
	var player: PlayerState = null if state == null else state.players.get(player_id, null)
	return CoopTexts.GET_UP_HINT if player != null and player.sleeping else ""


func _add(text: String, seconds: float = NEWS_SECONDS) -> void:
	_texts.append(text)
	_left.append(seconds)
	if _texts.size() > MAX_NEWS:
		_texts.remove_at(0)
		_left.remove_at(0)
