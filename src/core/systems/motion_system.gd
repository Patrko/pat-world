class_name MotionSystem
extends System
## Moves every body with a forced motion (dodge, lunge, knockback; see Motion) one step
## per tick: players in ascending id, then enemies in ascending entity id. A player
## whose lunge ends this tick strikes now (Combat.skill_strike along the dash
## direction; `skill_struck` {skill_id, aim, position} then the hit events). Fainted
## players do not move (fainting stops the motion).


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player_ids: Array[int] = []
	player_ids.assign(state.players.keys())
	player_ids.sort()
	for player_id: int in player_ids:
		var player: PlayerState = state.players[player_id]
		if player.forced_ticks_left <= 0:
			continue
		if player.fainted or player.hp <= 0:
			Motion.stop(player)
			continue
		var direction: Vector2 = player.forced_motion.normalized()
		var skill_id: StringName = Motion.advance(state, player)
		if skill_id.is_empty():
			continue
		var skill: SkillDef = ContentDB.skill(skill_id)
		if skill == null:
			continue
		events.append(GameEvent.new(&"skill_struck",
				{"skill_id": skill_id, "aim": direction, "position": player.position}, player_id))
		events.append_array(Combat.skill_strike(state, player, skill, direction))
	var entity_ids: Array[int] = []
	entity_ids.assign(state.entities.keys())
	entity_ids.sort()
	for entity_id: int in entity_ids:
		var entity: EntityState = state.entities.get(entity_id)
		if entity != null and entity.forced_ticks_left > 0:
			Motion.advance_entity(state, entity)
	return events
