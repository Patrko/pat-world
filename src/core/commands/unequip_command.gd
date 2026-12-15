class_name UnequipCommand
extends Command
## Takes the item off equipment slot `slot` (weapon / shield / armor) into the first
## empty inventory slot (SPEC 4.10).
##
## Rejected when: the player is unknown, fainted or at 0 HP; `slot` is not one of
## ItemDef.EQUIP_SLOTS; nothing is equipped there; the inventory has no empty slot.
##
## Applied: emits `equipment_changed` {slot, item_id: &""} and `inventory_changed`.

const TYPE: StringName = &"unequip"

var slot: StringName = &""


func _init(p_slot: StringName = &"") -> void:
	slot = p_slot


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if slot.is_empty() or not ItemDef.EQUIP_SLOTS.has(slot):
		return "unknown slot"
	if StringName(player.equipment.get(slot, &"")).is_empty():
		return "nothing equipped"
	if player.inventory.first_empty_slot() < 0:
		return "inventory full"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var item_id: StringName = player.equipment[slot]
	player.equipment.erase(slot)
	player.inventory.set_slot(player.inventory.first_empty_slot(), ItemStack.new(item_id, 1))
	return [
		GameEvent.new(&"equipment_changed", {"slot": slot, "item_id": &""}, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]


func _args_to_dict() -> Dictionary:
	return {"slot": String(slot)}


func _args_from_dict(args: Dictionary) -> void:
	slot = SerialUtil.to_string_name(args.get("slot"))
