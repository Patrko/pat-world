class_name QuestState
extends RefCounted
## One player's quests (SPEC 4.11): active quests with their objective progress, the
## quests done, the tracked quest and the dialogue flags. Kept in PlayerState.quests;
## changed only by commands and QuestSystem (rules in Quests).

## Quest id -> progress per objective (same order as QuestDef.objectives), each 0..count.
var active: Dictionary[StringName, PackedInt32Array] = {}
## Quests turned in.
var completed: Dictionary[StringName, bool] = {}
## Quest shown by the on-screen tracker; &"" = none.
var tracked: StringName = &""
## Flags set by dialogue actions (set_flag) and read by flag conditions.
var flags: Dictionary[StringName, bool] = {}


func to_dict() -> Dictionary:
	var active_out: Dictionary = {}
	for quest_id: StringName in active:
		var progress: Array = []
		for value: int in active[quest_id]:
			progress.append(value)
		active_out[String(quest_id)] = progress
	return {
		"active": active_out,
		"completed": _sorted_strings(completed.keys()),
		"tracked": String(tracked),
		"flags": _sorted_strings(flags.keys()),
	}


static func from_dict(d: Dictionary) -> QuestState:
	var q: QuestState = QuestState.new()
	var saved_active: Dictionary = SerialUtil.to_dict(d.get("active"))
	for key: Variant in saved_active:
		var quest_id: StringName = SerialUtil.to_string_name(key)
		if quest_id.is_empty():
			continue
		var progress: PackedInt32Array = PackedInt32Array()
		for value: Variant in SerialUtil.to_array(saved_active[key]):
			progress.append(maxi(SerialUtil.to_int(value, 0), 0))
		q.active[quest_id] = progress
	for value: Variant in SerialUtil.to_array(d.get("completed")):
		var quest_id: StringName = SerialUtil.to_string_name(value)
		if not quest_id.is_empty():
			q.completed[quest_id] = true
	q.tracked = SerialUtil.to_string_name(d.get("tracked"))
	for value: Variant in SerialUtil.to_array(d.get("flags")):
		var flag: StringName = SerialUtil.to_string_name(value)
		if not flag.is_empty():
			q.flags[flag] = true
	return q


static func _sorted_strings(keys: Array) -> Array:
	var out: Array = []
	for key: Variant in keys:
		out.append(str(key))
	out.sort()
	return out
