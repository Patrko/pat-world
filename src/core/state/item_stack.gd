class_name ItemStack
extends RefCounted
## A stack of one item kind in an inventory slot. Data only; stack rules (max stack,
## merging, splitting) are Inventory's operations.

var item_id: StringName = &""
var count: int = 0


func _init(p_item_id: StringName = &"", p_count: int = 0) -> void:
	item_id = p_item_id
	count = p_count


func to_dict() -> Dictionary:
	return {
		"item_id": String(item_id),
		"count": count,
	}


static func from_dict(d: Dictionary) -> ItemStack:
	return ItemStack.new(SerialUtil.to_string_name(d.get("item_id")), SerialUtil.to_int(d.get("count"), 0))
