class_name EquipCommand
extends Command
## Equips the item in inventory slot `inventory_slot` (SPEC 4.10): an item whose
## ItemDef.equip_slot is weapon / shield / armor goes into that equipment slot; the
## item equipped there before (if any) goes back into `inventory_slot` (a swap).
##
## Rejected when: the player is unknown, fainted or at 0 HP; the slot is out of range
## (0..Inventory.SIZE - 1) or empty; the item is unknown or has no equip_slot; the
## stack is not a single item without data (equipment holds item ids only).
##
## Applied: emits `equipment_changed` {slot, item_id} and `inventory_changed`.

const TYPE: StringName = &"equip"

var inventory_slot: int = 0


func _init(p_inventory_slot: int = 0) -> void:
	inventory_slot = p_inventory_slot


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if inventory_slot < 0 or inventory_slot >= Inventory.SIZE:
		return "slot out of range"
	var stack: ItemStack = player.inventory.get_slot(inventory_slot)
	if stack == null:
		return "slot empty"
	var def: ItemDef = ContentDB.item(stack.item_id)
	if def == null or def.equip_slot.is_empty():
		return "not equippable"
	if stack.count != 1 or not stack.data.is_empty():
		return "cannot equip this stack"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var item_id: StringName = player.inventory.get_slot(inventory_slot).item_id
	var slot: StringName = ContentDB.item(item_id).equip_slot
	var previous: StringName = player.equipment.get(slot, &"")
	player.equipment[slot] = item_id
	player.inventory.set_slot(inventory_slot, null if previous.is_empty() else ItemStack.new(previous, 1))
	return [
		GameEvent.new(&"equipment_changed", {"slot": slot, "item_id": item_id}, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]


func _args_to_dict() -> Dictionary:
	return {"inventory_slot": inventory_slot}


func _args_from_dict(args: Dictionary) -> void:
	inventory_slot = SerialUtil.to_int(args.get("inventory_slot"), -1)
