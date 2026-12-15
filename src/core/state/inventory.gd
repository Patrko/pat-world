class_name Inventory
extends RefCounted
## A slot inventory: a player's has SIZE slots, the first HOTBAR_SIZE are the hotbar;
## containers (chests) use their own slot count (Inventory.new(count)).
## An empty slot is null; a stack never has a count below 1.
##
## The operations below are pure (no events, no RNG) and keep stacks within their
## item's max_stack (ItemDef via ContentDB). Unknown item ids have no max_stack, so
## add() refuses them. Stacks with non-empty ItemStack.data never merge: add() does not
## top them up and move() swaps instead of merging.

## Slots of a player inventory.
const SIZE: int = 24
const HOTBAR_SIZE: int = 8

## Always exactly slot_count() entries (SIZE for a player); null = empty slot.
var slots: Array[ItemStack] = []


func _init(p_slot_count: int = SIZE) -> void:
	slots.resize(maxi(p_slot_count, 0))


## Number of slots.
func slot_count() -> int:
	return slots.size()


## The stack in slot `index`, or null when the slot is empty or out of range.
func get_slot(index: int) -> ItemStack:
	if index < 0 or index >= slots.size():
		return null
	return slots[index]


## Puts `stack` (or null to empty it) into slot `index`. Out-of-range indices are ignored.
func set_slot(index: int, stack: ItemStack) -> void:
	if index < 0 or index >= slots.size():
		return
	slots[index] = stack


## Largest stack of `item_id`; 0 for an unknown item.
static func max_stack_of(item_id: StringName) -> int:
	var def: ItemDef = ContentDB.item(item_id)
	return def.max_stack if def != null else 0


## Adds `count` of `item_id` (without data): tops up existing stacks of it first
## (not those with data), then fills empty slots, both in slot order. Returns the
## leftover that did not fit (0 when all fit; `count` for an unknown item).
## Non-positive counts add nothing and return 0.
func add(item_id: StringName, count: int) -> int:
	if count <= 0:
		return 0
	var limit: int = max_stack_of(item_id)
	if limit <= 0:
		return count
	var left: int = count
	for stack: ItemStack in slots:
		if stack != null and stack.item_id == item_id and stack.can_merge() and stack.count < limit:
			var put: int = mini(limit - stack.count, left)
			stack.count += put
			left -= put
			if left == 0:
				return 0
	for i: int in slots.size():
		if slots[i] == null:
			var put: int = mini(limit, left)
			slots[i] = ItemStack.new(item_id, put)
			left -= put
			if left == 0:
				return 0
	return left


## Adds a copy of `stack`, keeping its data: a stack without data goes through add();
## one with data goes, unmerged, into the first empty slot (at most max_stack of it).
## Returns the leftover count that did not fit.
func add_stack(stack: ItemStack) -> int:
	if stack == null or stack.count <= 0:
		return 0
	if stack.can_merge():
		return add(stack.item_id, stack.count)
	var limit: int = max_stack_of(stack.item_id)
	var target: int = first_empty_slot()
	if limit <= 0 or target < 0:
		return stack.count
	var put: int = mini(limit, stack.count)
	slots[target] = ItemStack.new(stack.item_id, put, stack.data)
	return stack.count - put


## A deep copy (stacks and their data copied).
func copy() -> Inventory:
	var out: Inventory = Inventory.new(slots.size())
	for i: int in slots.size():
		if slots[i] != null:
			out.slots[i] = slots[i].copy()
	return out


## Removes `count` of `item_id`, all or nothing: returns false and changes nothing when
## there is less than `count` (or `count` is negative). Takes from the last slots first,
## so hotbar stacks are used last.
func remove(item_id: StringName, count: int) -> bool:
	if count < 0 or count_of(item_id) < count:
		return false
	var left: int = count
	for i: int in range(slots.size() - 1, -1, -1):
		if left == 0:
			break
		var stack: ItemStack = slots[i]
		if stack == null or stack.item_id != item_id:
			continue
		var taken: int = mini(stack.count, left)
		stack.count -= taken
		left -= taken
		if stack.count <= 0:
			slots[i] = null
	return true


## Total count of `item_id` over all slots.
func count_of(item_id: StringName) -> int:
	var total: int = 0
	for stack: ItemStack in slots:
		if stack != null and stack.item_id == item_id:
			total += stack.count
	return total


func has(item_id: StringName, count: int = 1) -> bool:
	return count_of(item_id) >= count


## Index of the first empty slot, or -1 when the inventory is full.
func first_empty_slot() -> int:
	for i: int in slots.size():
		if slots[i] == null:
			return i
	return -1


## Moves the stack in slot `from` onto slot `to`: into an empty slot it moves; onto a
## stack of the same item it merges up to max_stack (the rest stays in `from`); onto a
## full stack of the same item, a stack with data, or another item the two swap. Returns false (no change)
## for an out-of-range or equal slot pair or an empty `from`.
func move(from: int, to: int) -> bool:
	if not _in_range(from) or not _in_range(to) or from == to:
		return false
	var a: ItemStack = slots[from]
	if a == null:
		return false
	var b: ItemStack = slots[to]
	if b == null:
		slots[to] = a
		slots[from] = null
		return true
	if b.item_id == a.item_id and a.can_merge() and b.can_merge():
		var limit: int = max_stack_of(a.item_id)
		if b.count < limit:
			var put: int = mini(limit - b.count, a.count)
			b.count += put
			a.count -= put
			if a.count <= 0:
				slots[from] = null
			return true
	slots[from] = b
	slots[to] = a
	return true


## Moves `count` items from the stack in `slot` into a new stack (with a copy of its
## data) in the first empty slot. `count` must be at least 1 and less than the stack's count. Returns the new
## slot's index, or -1 (no change) when that is not possible or the inventory is full.
func split(slot: int, count: int) -> int:
	var stack: ItemStack = get_slot(slot)
	if stack == null or count < 1 or count >= stack.count:
		return -1
	var target: int = first_empty_slot()
	if target < 0:
		return -1
	stack.count -= count
	slots[target] = ItemStack.new(stack.item_id, count, stack.data)
	return target


## Removes up to `count` items from `slot` and returns them as a new stack with a copy
## of its data (null when the slot is empty or `count` < 1). Empties the slot when everything is taken.
func take(slot: int, count: int) -> ItemStack:
	var stack: ItemStack = get_slot(slot)
	if stack == null or count < 1:
		return null
	var taken: int = mini(count, stack.count)
	stack.count -= taken
	if stack.count <= 0:
		slots[slot] = null
	return ItemStack.new(stack.item_id, taken, stack.data)


func _in_range(index: int) -> bool:
	return index >= 0 and index < slots.size()


func to_dict() -> Dictionary:
	var out: Array = []
	for stack: ItemStack in slots:
		if stack == null:
			out.append(null)
		else:
			out.append(stack.to_dict())
	return {"slots": out}


## `p_slot_count` slots (extra saved slots are dropped, missing ones are empty).
static func from_dict(d: Dictionary, p_slot_count: int = SIZE) -> Inventory:
	var inventory: Inventory = Inventory.new(p_slot_count)
	var saved: Array = SerialUtil.to_array(d.get("slots"))
	for i: int in mini(saved.size(), inventory.slots.size()):
		var entry: Variant = saved[i]
		if entry is Dictionary:
			var entry_dict: Dictionary = entry
			inventory.slots[i] = ItemStack.from_dict(entry_dict)
	return inventory
