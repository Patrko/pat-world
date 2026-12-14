class_name CooldownSystem
extends System
## Counts every player's action cooldown (PlayerState.action_cooldown_ticks) down by
## one per tick, to 0. A command that sets a cooldown of N in a tick can be repeated N
## ticks later. No events.


func tick(state: GameState) -> Array[GameEvent]:
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if player.action_cooldown_ticks > 0:
			player.action_cooldown_ticks -= 1
	return []
