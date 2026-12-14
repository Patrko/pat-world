class_name Inventory
extends RefCounted
## A player's inventory: SIZE slots, the first HOTBAR_SIZE are the hotbar.
## An empty slot is null. Data and serialization only; stack rules come with the
## item system.

const SIZE: int = 24
const HOTBAR_SIZE: int = 8

## Always exactly SIZE entries; null = empty slot.
var slots: Array[ItemStack] = []


func _init() -> void:
	slots.resize(SIZE)


## The stack in slot `index`, or null when the slot is empty or out of range.
func get_slot(index: int) -> ItemStack:
	if index < 0 or index >= SIZE:
		return null
	return slots[index]


## Puts `stack` (or null to empty it) into slot `index`. Out-of-range indices are ignored.
func set_slot(index: int, stack: ItemStack) -> void:
	if index < 0 or index >= SIZE:
		return
	slots[index] = stack


func to_dict() -> Dictionary:
	var out: Array = []
	for stack: ItemStack in slots:
		if stack == null:
			out.append(null)
		else:
			out.append(stack.to_dict())
	return {"slots": out}


static func from_dict(d: Dictionary) -> Inventory:
	var inventory: Inventory = Inventory.new()
	var saved: Array = SerialUtil.to_array(d.get("slots"))
	for i: int in mini(saved.size(), SIZE):
		var entry: Variant = saved[i]
		if entry is Dictionary:
			var entry_dict: Dictionary = entry
			inventory.slots[i] = ItemStack.from_dict(entry_dict)
	return inventory
