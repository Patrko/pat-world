class_name ItemStack
extends RefCounted
## A stack of one item kind in an inventory slot. Data only; stack rules (max stack,
## merging, splitting) are Inventory's operations.
##
## `data` holds per-item extra state (e.g. a watering can's uses, see Farming). Stacks
## with non-empty data never merge with other stacks. Values must be JSON-native
## (String, float, bool, Array, Dictionary with String keys): numbers are stored as
## floats (whole values), as they come back from a JSON save; read them with SerialUtil.

var item_id: StringName = &""
var count: int = 0
var data: Dictionary = {}


func _init(p_item_id: StringName = &"", p_count: int = 0, p_data: Dictionary = {}) -> void:
	item_id = p_item_id
	count = p_count
	data = p_data.duplicate(true)


## True when this stack may merge with another stack of the same item (both need empty
## data).
func can_merge() -> bool:
	return data.is_empty()


## A deep copy.
func copy() -> ItemStack:
	return ItemStack.new(item_id, count, data)


func to_dict() -> Dictionary:
	var out: Dictionary = {
		"item_id": String(item_id),
		"count": count,
	}
	if not data.is_empty():
		out["data"] = data.duplicate(true)
	return out


static func from_dict(d: Dictionary) -> ItemStack:
	return ItemStack.new(SerialUtil.to_string_name(d.get("item_id")), SerialUtil.to_int(d.get("count"), 0),
			SerialUtil.to_dict(d.get("data")))
