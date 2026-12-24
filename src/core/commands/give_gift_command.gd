class_name GiveGiftCommand
extends Command
## Gives one item of inventory slot `slot` to NPC entity `npc_entity_id`, which the player
## is talking to (SPEC 11.8; rules, rejections and events in Friendship.gift_check() and
## give_gift()).

const TYPE: StringName = &"give_gift"

var npc_entity_id: int = 0
var slot: int = 0


func _init(p_npc_entity_id: int = 0, p_slot: int = 0) -> void:
	npc_entity_id = p_npc_entity_id
	slot = p_slot


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	return Friendship.gift_check(state, player_id, npc_entity_id, slot)


func apply(state: GameState) -> Array[GameEvent]:
	return Friendship.give_gift(state, player_id, npc_entity_id, slot)


func _args_to_dict() -> Dictionary:
	return {"npc": npc_entity_id, "slot": slot}


func _args_from_dict(args: Dictionary) -> void:
	npc_entity_id = SerialUtil.to_int(args.get("npc"), 0)
	slot = SerialUtil.to_int(args.get("slot"), -1)
