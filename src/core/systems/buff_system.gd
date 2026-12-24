class_name BuffSystem
extends System
## Counts the players' buffs down (PlayerState.buffs, Buffs) and heals for the ones that
## do (BuffDef.regen_interval_ticks: 1 HP every so many ticks, up to the maximum, not while
## fainted). `buff_ended` {buff} when one runs out. Buffs go on while a player is fainted
## and stop while it is away.


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if player.buffs.is_empty():
			continue
		for id: StringName in player.buffs.keys():
			var left: int = player.buffs[id] - 1
			var def: BuffDef = ContentDB.buff(id)
			if def != null and def.regen_interval_ticks > 0 and left % def.regen_interval_ticks == 0 \
					and player.hp > 0 and not player.fainted:
				player.hp = mini(player.hp + 1, player.max_hp)
			if left > 0:
				player.buffs[id] = left
			else:
				player.buffs.erase(id)
				events.append(GameEvent.new(&"buff_ended", {"buff": id}, player_id))
	return events
