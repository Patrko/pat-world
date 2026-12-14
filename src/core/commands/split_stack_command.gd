class_name SplitStackCommand
extends Command
## Splits `count` items off the stack in inventory slot `slot` into the first empty
## slot (Inventory.split()).
##
## Rejected when: the player is unknown or fainted; the slot is out of range or empty;
## `count` is not 1..stack count - 1; there is no empty slot. Emits
## `inventory_changed`.

const TYPE: StringName = &"split_stack"

var slot: int = 0
var count: int = 0


func _init(p_slot: int = 0, p_count: int = 0) -> void:
	slot = p_slot
	count = p_count


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted:
		return "player fainted"
	if slot < 0 or slot >= Inventory.SIZE:
		return "slot out of range"
	var stack: ItemStack = player.inventory.get_slot(slot)
	if stack == null:
		return "slot empty"
	if count < 1 or count >= stack.count:
		return "bad count"
	if player.inventory.first_empty_slot() < 0:
		return "inventory full"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	state.players[player_id].inventory.split(slot, count)
	return [GameEvent.new(&"inventory_changed", {}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"slot": slot, "count": count}


func _args_from_dict(args: Dictionary) -> void:
	slot = SerialUtil.to_int(args.get("slot"), -1)
	count = SerialUtil.to_int(args.get("count"), 0)
