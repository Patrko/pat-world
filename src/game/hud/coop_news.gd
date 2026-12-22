class_name CoopNews
extends RefCounted
## What the HUD's co-op line says (task 27b): short news ("Ann joined", "Ann left") that
## each stay NEWS_SECONDS, at most MAX_NEWS at a time (the oldest goes first), and while
## somebody waits in bed the count, with a hint for a player who waits there too. Pure:
## time and state are passed in.

const NEWS_SECONDS: float = 3.0
const MAX_NEWS: int = 3

## The player on this screen: their own coming and going is no news.
var local_id: int = 1

var _texts: Array[String] = []
var _left: Array[float] = []


func player_joined(player_id: int, player_name: String) -> void:
	if player_id != local_id:
		_add(CoopTexts.joined_line(player_name))


func player_left(player_id: int, player_name: String) -> void:
	if player_id != local_id:
		_add(CoopTexts.left_line(player_name))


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


func _add(text: String) -> void:
	_texts.append(text)
	_left.append(NEWS_SECONDS)
	if _texts.size() > MAX_NEWS:
		_texts.remove_at(0)
		_left.remove_at(0)
