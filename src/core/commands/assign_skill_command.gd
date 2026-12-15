class_name AssignSkillCommand
extends Command
## Puts skill `skill_id` in skill slot `slot` (0 = Q, 1 = R); &"" empties the slot. A
## skill already in the other slot moves (that slot empties).
##
## Rejected when: the player is unknown; the slot is out of range; the skill is
## unknown; the player's level is below its unlock_level.
##
## Applied: emits `skill_assigned` {slot, skill_id, slots: [String, String]}.

const TYPE: StringName = &"assign_skill"

var slot: int = 0
var skill_id: StringName = &""


func _init(p_slot: int = 0, p_skill_id: StringName = &"") -> void:
	slot = p_slot
	skill_id = p_skill_id


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if slot < 0 or slot >= PlayerState.SKILL_SLOT_COUNT:
		return "slot out of range"
	if skill_id.is_empty():
		return ""
	var skill: SkillDef = ContentDB.skill(skill_id)
	if skill == null:
		return "unknown skill"
	if state.players[player_id].level < skill.unlock_level:
		return "skill locked"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	if not skill_id.is_empty():
		for i: int in PlayerState.SKILL_SLOT_COUNT:
			if i != slot and player.skill_slots[i] == skill_id:
				player.skill_slots[i] = &""
	player.skill_slots[slot] = skill_id
	var slots: Array = []
	for id: StringName in player.skill_slots:
		slots.append(String(id))
	return [GameEvent.new(&"skill_assigned", {"slot": slot, "skill_id": skill_id, "slots": slots}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"slot": slot, "skill_id": String(skill_id)}


func _args_from_dict(args: Dictionary) -> void:
	slot = SerialUtil.to_int(args.get("slot"), -1)
	skill_id = SerialUtil.to_string_name(args.get("skill_id"))
