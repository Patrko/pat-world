class_name CooldownSystem
extends System
## Counts down by one per tick, to 0: every player's action cooldown
## (action_cooldown_ticks), dodge cooldown, invulnerability and skill cooldowns
## (skill_cooldowns; a skill's entry is removed at 0), and every entity's
## invulnerability. A command that sets a cooldown of N in a tick can be repeated N
## ticks later. Runs after the commands and the combat systems (see Combat). No events.


func tick(state: GameState) -> Array[GameEvent]:
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if player.action_cooldown_ticks > 0:
			player.action_cooldown_ticks -= 1
		if player.dodge_cooldown_ticks > 0:
			player.dodge_cooldown_ticks -= 1
		if player.invulnerable_ticks > 0:
			player.invulnerable_ticks -= 1
		if player.sure_crit_ticks > 0:
			player.sure_crit_ticks -= 1
		if player.teleport_cooldown_ticks > 0:
			player.teleport_cooldown_ticks -= 1
		if not player.skill_cooldowns.is_empty():
			for skill_id: StringName in player.skill_cooldowns.keys():
				var left: int = player.skill_cooldowns[skill_id] - 1
				if left > 0:
					player.skill_cooldowns[skill_id] = left
				else:
					player.skill_cooldowns.erase(skill_id)
	for entity_id: int in state.entities:
		var entity: EntityState = state.entities[entity_id]
		if entity.invulnerable_ticks > 0:
			entity.invulnerable_ticks -= 1
	return []
