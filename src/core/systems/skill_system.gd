class_name SkillSystem
extends System
## Runs the skills that take time (PlayerState.skill_ticks, started by UseSkillCommand with
## start()): players in ascending id, skills by id. Runs after MotionSystem and before
## CooldownSystem.
##
## - whirl: every SkillDef.interval_ticks, first in the tick it starts, a hit all around with
##   the melee weapon at hand (Combat.skill_strike); the player walks on meanwhile.
## - meteor: SkillDef.delay_ticks after the mark everything within reach_px of the aimed place
##   is hit (Blast.burst: enemies and wild animals) and gets the skill's effect.
## A fainted player's skills end, those of one who leaves too (Presence); a stunned one's whirl does.
##
## Events: `skill_marked` {skill_id, position, radius, ticks} (a meteor will fall there);
## `skill_struck` {skill_id, aim, position} at every whirl hit and when the meteor lands (after
## it `explosion` {position, radius, source: "meteor"}); `skill_ended` {skill_id}.


## Starts `skill`, aimed at `target` (pixels; meteor). Changes state.
static func start(player: PlayerState, skill: SkillDef, target: Vector2) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if skill.shape == SkillDef.SHAPE_WHIRL:
		player.skill_ticks[skill.id] = skill.duration_ticks
		# The spin is the attack: no swings on top of it.
		player.action_cooldown_ticks = maxi(player.action_cooldown_ticks, skill.duration_ticks)
	elif skill.shape == SkillDef.SHAPE_METEOR:
		player.skill_ticks[skill.id] = skill.delay_ticks
		player.skill_targets[skill.id] = target
		events.append(GameEvent.new(&"skill_marked", {"skill_id": skill.id, "position": target,
				"radius": skill.reach_px, "ticks": skill.delay_ticks}, player.id))
	return events


## True while `player` spins. Pure.
static func is_whirling(player: PlayerState) -> bool:
	for skill_id: StringName in player.skill_ticks:
		var skill: SkillDef = ContentDB.skill(skill_id)
		if skill != null and skill.shape == SkillDef.SHAPE_WHIRL:
			return true
	return false


## Ends everything that runs, without the last hit: the player leaves. Changes state.
static func stop_all(player: PlayerState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for skill_id: StringName in ContentDB.skill_ids():
		if player.skill_ticks.has(skill_id):
			_end(player, ContentDB.skill(skill_id), events)
	return events


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player_ids: Array[int] = []
	player_ids.assign(state.players.keys())
	player_ids.sort()
	for player_id: int in player_ids:
		var player: PlayerState = state.players[player_id]
		if player.skill_ticks.is_empty():
			continue
		for skill_id: StringName in ContentDB.skill_ids():
			if player.skill_ticks.has(skill_id):
				_run(state, player, ContentDB.skill(skill_id), events)
	return events


func _run(state: GameState, player: PlayerState, skill: SkillDef, events: Array[GameEvent]) -> void:
	var left: int = player.skill_ticks[skill.id]
	var whirls: bool = skill.shape == SkillDef.SHAPE_WHIRL
	if player.fainted or player.hp <= 0 or (whirls and StatusEffects.has(player, StatusEffects.STUNNED)):
		_end(player, skill, events)
		return
	if whirls and (skill.duration_ticks - left) % skill.interval_ticks == 0:
		events.append(_struck(player, skill, player.position))
		events.append_array(Combat.skill_strike(state, player, skill, Vector2(player.facing)))
	left -= 1
	player.skill_ticks[skill.id] = left
	if left > 0:
		return
	if skill.shape == SkillDef.SHAPE_METEOR:
		var target: Vector2 = player.skill_targets.get(skill.id, player.position)
		events.append(_struck(player, skill, target))
		var power: int = roundi(float(Combat.attack_power(player, Combat.skill_weapon(player))) * skill.power)
		events.append_array(Blast.burst(state, player.id, target, skill.reach_px, power,
				Combat.player_crit_chance(player), skill.effect, skill.effect_ticks, &"meteor"))
		player.sure_crit_ticks = 0
	_end(player, skill, events)


static func _struck(player: PlayerState, skill: SkillDef, position: Vector2) -> GameEvent:
	return GameEvent.new(&"skill_struck",
			{"skill_id": skill.id, "aim": Vector2(player.facing), "position": position}, player.id)


static func _end(player: PlayerState, skill: SkillDef, events: Array[GameEvent]) -> void:
	player.skill_ticks.erase(skill.id)
	player.skill_targets.erase(skill.id)
	events.append(GameEvent.new(&"skill_ended", {"skill_id": skill.id}, player.id))
