class_name UseSkillCommand
extends Command
## Uses the skill in skill slot `slot` (0 = Q, 1 = R) along `aim` (normalized; zero =
## the facing; the player turns to its nearest cardinal direction). Shapes: see
## SkillDef; the strikes are Combat.skill_strike with Combat.melee_weapon (the held
## melee weapon, the equipped one, or the fists).
##
## `distance`: pixels to the aimed place, for a meteor (cut to the skill's range_px; 0 = as
## far as it goes).
##
## Rejected when: a shadow step finds no enemy or no room (ShadowStep.check); the player is unknown, fainted or at 0 HP; the slot is out of range
## or empty; the skill is unknown; the player's level is below its unlock_level; aim is
## not finite; the skill's cooldown is running (PlayerState.skill_cooldowns); a dash
## skill while a forced motion is running; stamina < the skill's stamina_cost.
##
## Applied: spends the stamina, starts the skill's cooldown, emits `skill_used`
## {skill_id, slot, shape, aim, healed (heal shape: HP restored)}, then:
## arc / circle: the strike's hit events now; dash: the dash starts (first step this
## tick; the strike lands when it ends, see MotionSystem); heal: HP restored; whirl and
## meteor: SkillSystem.start; shadow: ShadowStep.use. A skill that attacks ends the player's
## invisibility (Stealth.reveal).

const TYPE: StringName = &"use_skill"

var slot: int = 0
var aim: Vector2 = Vector2.ZERO
var distance: int = 0


func _init(p_slot: int = 0, p_aim: Vector2 = Vector2.ZERO, p_distance: int = 0) -> void:
	slot = p_slot
	aim = p_aim
	distance = p_distance


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if slot < 0 or slot >= PlayerState.SKILL_SLOT_COUNT:
		return "slot out of range"
	var skill_id: StringName = player.skill_slots[slot]
	if skill_id.is_empty():
		return "no skill in slot"
	var skill: SkillDef = ContentDB.skill(skill_id)
	if skill == null:
		return "unknown skill"
	if player.level < skill.unlock_level:
		return "skill locked"
	if not aim.is_finite():
		return "aim is not finite"
	if distance < 0:
		return "bad distance"
	if player.skill_cooldowns.get(skill_id, 0) > 0:
		return "skill on cooldown"
	if skill.shape == SkillDef.SHAPE_DASH and player.forced_ticks_left > 0:
		return "already dashing"
	if player.stamina < skill.stamina_cost:
		return "not enough stamina"
	if skill.shape == SkillDef.SHAPE_SHADOW:
		return ShadowStep.check(state, player, Combat.direction_or_facing(aim, player.facing), skill.range_px)
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	var skill: SkillDef = ContentDB.skill(player.skill_slots[slot])
	var direction: Vector2 = Combat.direction_or_facing(aim, player.facing)
	SurvivalSystem.spend_stamina(player, skill.stamina_cost)
	player.skill_cooldowns[skill.id] = skill.cooldown_ticks
	player.facing = Combat.cardinal(direction)
	var healed: int = 0
	if skill.shape == SkillDef.SHAPE_HEAL:
		var amount: int = ceili(float(player.max_hp) * skill.heal_fraction)
		healed = clampi(player.max_hp - player.hp, 0, amount)
		player.hp += healed
	events.append(GameEvent.new(&"skill_used", {"skill_id": skill.id, "slot": slot, "shape": skill.shape,
			"aim": direction, "healed": healed}, player_id))
	if skill.is_attack():
		events.append_array(Stealth.reveal(player))
	match skill.shape:
		SkillDef.SHAPE_WHIRL, SkillDef.SHAPE_METEOR:
			var way: float = skill.range_px if distance == 0 else minf(float(distance), skill.range_px)
			events.append_array(SkillSystem.start(player, skill, Interaction.feet_center(player.position) + direction * way))
		SkillDef.SHAPE_SHADOW:
			events.append_array(ShadowStep.use(state, player, direction, skill.range_px))
		SkillDef.SHAPE_ARC, SkillDef.SHAPE_CIRCLE:
			events.append_array(Combat.skill_strike(state, player, skill, direction))
		SkillDef.SHAPE_DASH:
			Motion.start(player, Motion.dash_motion(direction, skill.dash_px), Motion.DASH_TICKS, skill.id)
	return events


func _args_to_dict() -> Dictionary:
	return {"slot": slot, "aim": SerialUtil.vec2_to(aim), "distance": distance}


func _args_from_dict(args: Dictionary) -> void:
	slot = SerialUtil.to_int(args.get("slot"), -1)
	aim = SerialUtil.vec2_from(args.get("aim"), Vector2(NAN, NAN))
	distance = SerialUtil.to_int(args.get("distance"), 0)
