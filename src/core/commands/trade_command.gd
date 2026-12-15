class_name TradeCommand
extends Command
## Buys (`buy` true) or sells `count` of entry `entry_index` of the shop of NPC entity
## `npc_entity_id` (SPEC 4.11; rules, rejections and events in Trading).

const TYPE: StringName = &"trade"

var npc_entity_id: int = 0
var entry_index: int = 0
var count: int = 1
var buy: bool = true


func _init(p_npc_entity_id: int = 0, p_entry_index: int = 0, p_count: int = 1, p_buy: bool = true) -> void:
	npc_entity_id = p_npc_entity_id
	entry_index = p_entry_index
	count = p_count
	buy = p_buy


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	return Trading.check(state, player_id, npc_entity_id, entry_index, count, buy)


func apply(state: GameState) -> Array[GameEvent]:
	return Trading.apply(state, player_id, npc_entity_id, entry_index, count, buy)


func _args_to_dict() -> Dictionary:
	return {"npc": npc_entity_id, "entry": entry_index, "count": count, "buy": buy}


func _args_from_dict(args: Dictionary) -> void:
	npc_entity_id = SerialUtil.to_int(args.get("npc"), 0)
	entry_index = SerialUtil.to_int(args.get("entry"), -1)
	count = SerialUtil.to_int(args.get("count"), 0)
	buy = SerialUtil.to_bool(args.get("buy"), true)
