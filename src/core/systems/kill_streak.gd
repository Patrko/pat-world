class_name KillStreak
extends System
## Kills in quick succession (SPEC 11.7): a kill within WINDOW_TICKS of the player's last one
## goes on with the streak, and the longer it is the more XP a kill gives (MULTIPLIERS).
## PlayerState.kill_streak and kill_streak_until; Combat.kill_enemy calls on_kill(). Fainting
## ends it.
##
## Events for the player: `kill_streak` {kills, multiplier, ticks (left for the next one)} with
## every kill from the second on, `kill_streak_ended` {kills} after a streak of 2 or more.

## 6 s.
const WINDOW_TICKS: int = 120
## From this many kills on (x) every kill gives y times the XP; ascending.
const MULTIPLIERS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(3, 2), Vector2i(6, 3), Vector2i(10, 4), Vector2i(15, 5)]


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if player.kill_streak > 0 and (state.tick >= player.kill_streak_until or player.fainted):
			if player.kill_streak > 1:
				events.append(GameEvent.new(&"kill_streak_ended", {"kills": player.kill_streak}, player_id))
			player.kill_streak = 0
			player.kill_streak_until = 0
	return events


## XP multiplier of a streak of `kills`. Pure.
static func multiplier(kills: int) -> int:
	var out: int = 1
	for step: Vector2i in MULTIPLIERS:
		if kills >= step.x:
			out = step.y
	return out


## Player `player_id` killed an enemy. Changes state.
static func on_kill(state: GameState, player_id: int) -> Array[GameEvent]:
	var player: PlayerState = state.players.get(player_id, null)
	if player == null or player.fainted:
		return [] as Array[GameEvent]
	player.kill_streak = player.kill_streak + 1 if state.tick < player.kill_streak_until else 1
	player.kill_streak_until = state.tick + WINDOW_TICKS
	if player.kill_streak < 2:
		return [] as Array[GameEvent]
	return [GameEvent.new(&"kill_streak", {"kills": player.kill_streak, "multiplier": multiplier(player.kill_streak),
			"ticks": WINDOW_TICKS}, player_id)]
