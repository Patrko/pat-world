class_name FishingSystem
extends System
## Counts down to the bite of every fishing player (rules in Fishing): `fish_bite` {tile,
## ticks}, `fish_escaped` {tile}, `fishing_ended`. Runs after everything that moves or hits
## players.


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if not player.fishing:
			continue
		if player.last_move_tick == state.tick or player.forced_ticks_left > 0:
			events.append_array(Fishing.stop(player, "moved"))
		elif player.fainted or player.hp <= 0 or player.sleeping or player.mount != 0 or not Fishing.holds_rod(player) \
				or not Fishing.tile_check(state, player, player.fishing_tile).is_empty():
			events.append_array(Fishing.stop(player, "stopped"))
		elif player.fishing_bite_ticks > 0:
			player.fishing_bite_ticks -= 1
			if player.fishing_bite_ticks <= 0:
				player.fishing_wait_ticks = Fishing.roll_wait(state)
				events.append(GameEvent.new(&"fish_escaped", {"tile": player.fishing_tile}, player_id))
		else:
			player.fishing_wait_ticks -= 1
			if player.fishing_wait_ticks <= 0:
				player.fishing_wait_ticks = 0
				player.fishing_bite_ticks = Fishing.BITE_TICKS + Fishing.GRACE_TICKS
				events.append(GameEvent.new(&"fish_bite",
						{"tile": player.fishing_tile, "ticks": Fishing.BITE_TICKS}, player_id))
	return events
