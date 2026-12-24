class_name CommandRegistry
extends RefCounted
## Maps command type names to their scripts so commands can be rebuilt from
## dictionaries (save files, network). Add every new Command subclass to _SCRIPTS.

const _SCRIPTS: Array[GDScript] = [
	preload("res://src/core/commands/select_hotbar_command.gd"),
	preload("res://src/core/commands/move_command.gd"),
	preload("res://src/core/commands/gather_command.gd"),
	preload("res://src/core/commands/use_item_command.gd"),
	preload("res://src/core/commands/move_item_command.gd"),
	preload("res://src/core/commands/split_stack_command.gd"),
	preload("res://src/core/commands/drop_item_command.gd"),
	preload("res://src/core/commands/craft_command.gd"),
	preload("res://src/core/commands/till_command.gd"),
	preload("res://src/core/commands/plant_command.gd"),
	preload("res://src/core/commands/water_command.gd"),
	preload("res://src/core/commands/harvest_command.gd"),
	preload("res://src/core/commands/place_structure_command.gd"),
	preload("res://src/core/commands/remove_structure_command.gd"),
	preload("res://src/core/commands/interact_command.gd"),
	preload("res://src/core/commands/container_move_command.gd"),
	preload("res://src/core/commands/attack_command.gd"),
	preload("res://src/core/commands/dodge_command.gd"),
	preload("res://src/core/commands/set_block_command.gd"),
	preload("res://src/core/commands/use_skill_command.gd"),
	preload("res://src/core/commands/assign_skill_command.gd"),
	preload("res://src/core/commands/spend_stat_point_command.gd"),
	preload("res://src/core/commands/equip_command.gd"),
	preload("res://src/core/commands/unequip_command.gd"),
	preload("res://src/core/commands/talk_command.gd"),
	preload("res://src/core/commands/dialogue_choice_command.gd"),
	preload("res://src/core/commands/close_dialogue_command.gd"),
	preload("res://src/core/commands/track_quest_command.gd"),
	preload("res://src/core/commands/trade_command.gd"),
	preload("res://src/core/commands/join_command.gd"),
	preload("res://src/core/commands/leave_command.gd"),
	preload("res://src/core/commands/set_name_command.gd"),
	preload("res://src/core/commands/build_command.gd"),
	preload("res://src/core/commands/repair_structure_command.gd"),
	preload("res://src/core/commands/dig_sand_command.gd"),
	preload("res://src/core/commands/close_shop_command.gd"),
	preload("res://src/core/commands/give_gift_command.gd"),
	preload("res://src/core/commands/knock_command.gd"),
	preload("res://src/core/commands/animal_command.gd"),
	preload("res://src/core/commands/dismount_command.gd"),
	preload("res://src/core/commands/fish_command.gd"),
	preload("res://src/core/commands/dig_command.gd"),
	preload("res://src/core/commands/plant_sapling_command.gd"),
	preload("res://src/core/commands/ping_command.gd"),
	preload("res://src/core/commands/drop_job_command.gd"),
	preload("res://src/core/commands/set_difficulty_command.gd"),
]

static var _by_type: Dictionary[StringName, GDScript] = {}


## Script of the command type `type`, or null when unknown.
static func script_for(type: StringName) -> GDScript:
	_ensure_built()
	return _by_type.get(type, null)


## All registered type names.
static func type_names() -> Array[StringName]:
	_ensure_built()
	var names: Array[StringName] = []
	names.assign(_by_type.keys())
	return names


## Builds a command from Command.to_dict() output. Returns null for an unknown type or
## a malformed dictionary.
static func from_dict(d: Dictionary) -> Command:
	var type_value: Variant = d.get("type")
	if not (type_value is String or type_value is StringName):
		return null
	var script: GDScript = script_for(StringName(str(type_value)))
	if script == null:
		return null
	var cmd: Command = script.new()
	cmd.player_id = SerialUtil.to_int(d.get("player_id"), 0)
	cmd._args_from_dict(SerialUtil.to_dict(d.get("args")))
	return cmd


static func _ensure_built() -> void:
	if not _by_type.is_empty():
		return
	for script: GDScript in _SCRIPTS:
		var cmd: Command = script.new()
		_by_type[cmd.type_name()] = script
