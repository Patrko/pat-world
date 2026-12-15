class_name SlotRef
extends RefCounted
## One slot a panel shows (task 10): a slot of the player's inventory, of a chest or of
## the player's equipment. `container` follows ContainerMoveCommand: PLAYER (the
## player's inventory) or a chest's tile (Vector2i); EQUIPMENT is the equipment, with
## `index` into EQUIP_SLOTS. Data only; SlotActions decides what a slot action sends.

const PLAYER: StringName = ContainerMoveCommand.PLAYER
const EQUIPMENT: StringName = &"equipment"
## Equipment slots in panel order (ItemDef.EQUIP_SLOTS without "none").
const EQUIP_SLOTS: Array[StringName] = [&"weapon", &"shield", &"armor"]

## PLAYER, EQUIPMENT or a chest tile (Vector2i).
var container: Variant = PLAYER
var index: int = 0


func _init(p_container: Variant = PLAYER, p_index: int = 0) -> void:
	container = p_container
	index = p_index


static func player_slot(p_index: int) -> SlotRef:
	return SlotRef.new(PLAYER, p_index)


static func chest_slot(tile: Vector2i, p_index: int) -> SlotRef:
	return SlotRef.new(tile, p_index)


static func equipment_slot(p_index: int) -> SlotRef:
	return SlotRef.new(EQUIPMENT, p_index)


func is_player() -> bool:
	return container is StringName and container == PLAYER


func is_chest() -> bool:
	return container is Vector2i


func is_equipment() -> bool:
	return container is StringName and container == EQUIPMENT


## The chest tile (Vector2i.ZERO when this is not a chest slot).
func chest_tile() -> Vector2i:
	if container is Vector2i:
		return container
	return Vector2i.ZERO


## The equipment slot name (&"" when this is not an equipment slot or out of range).
func equip_slot() -> StringName:
	if not is_equipment() or index < 0 or index >= EQUIP_SLOTS.size():
		return &""
	return EQUIP_SLOTS[index]


func equals(other: SlotRef) -> bool:
	if other == null or other.index != index:
		return false
	if is_chest():
		return other.is_chest() and other.chest_tile() == chest_tile()
	return (is_player() and other.is_player()) or (is_equipment() and other.is_equipment())


## The stack this slot holds in `state` for `player_id` (the stored stack; an equipped
## item as a new 1-stack), or null when empty or unknown.
func stack_in(state: GameState, player_id: int) -> ItemStack:
	if state == null or not state.players.has(player_id):
		return null
	var player: PlayerState = state.players[player_id]
	if is_player():
		return player.inventory.get_slot(index)
	if is_chest():
		var inventory: Inventory = state.world.container_at(chest_tile())
		return null if inventory == null else inventory.get_slot(index)
	var item_id: StringName = player.equipment.get(equip_slot(), &"")
	return null if item_id.is_empty() else ItemStack.new(item_id, 1)


func _to_string() -> String:
	return "%s[%d]" % [str(container), index]
