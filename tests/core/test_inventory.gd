extends TestCase
## Inventory operations: add/remove/count/has, move (swap/merge), split, take.

var _inv: Inventory


func before_each() -> void:
	_inv = Inventory.new()


func _slot(i: int) -> Array:
	var s: ItemStack = _inv.get_slot(i)
	return [] if s == null else [String(s.item_id), s.count]


func _fill_all(item_id: StringName, count: int) -> void:
	for i: int in Inventory.SIZE:
		_inv.set_slot(i, ItemStack.new(item_id, count))


func test_add_fills_existing_stacks_then_empty_slots() -> void:
	assert_eq(_inv.add(&"wood", 150), 0)
	assert_eq(_slot(0), ["wood", 99])
	assert_eq(_slot(1), ["wood", 51])
	_inv.set_slot(1, null)
	_inv.set_slot(5, ItemStack.new(&"wood", 90))
	assert_eq(_inv.add(&"wood", 20), 0)
	assert_eq(_slot(5), ["wood", 99], "existing stack topped up first")
	assert_eq(_slot(1), ["wood", 11], "then the first empty slot")
	assert_eq(_inv.count_of(&"wood"), 209)


func test_add_respects_max_stack() -> void:
	assert_eq(_inv.add(&"berries", 45), 0)
	assert_eq([_slot(0), _slot(1), _slot(2)], [["berries", 20], ["berries", 20], ["berries", 5]])
	assert_eq(_inv.add(&"iron_axe", 2), 0)
	assert_eq([_slot(3), _slot(4)], [["iron_axe", 1], ["iron_axe", 1]], "tools never stack")


func test_add_overflow_and_odd_input() -> void:
	_fill_all(&"stone", 99)
	_inv.set_slot(7, ItemStack.new(&"wood", 95))
	assert_eq(_inv.add(&"wood", 10), 6, "4 fit, 6 left over")
	assert_eq(_slot(7), ["wood", 99])
	assert_eq(_inv.add(&"fiber", 3), 3, "full inventory")
	assert_eq(_inv.add(&"wood", 0), 0)
	assert_eq(_inv.add(&"wood", -5), 0)
	var empty: Inventory = Inventory.new()
	assert_eq(empty.add(&"no_such_item", 4), 4, "unknown items are refused")
	assert_eq(empty.first_empty_slot(), 0)


func test_remove_is_all_or_nothing() -> void:
	_inv.set_slot(0, ItemStack.new(&"wood", 10))
	_inv.set_slot(9, ItemStack.new(&"wood", 5))
	assert_false(_inv.remove(&"wood", 16))
	assert_eq(_inv.count_of(&"wood"), 15, "unchanged after a failed remove")
	assert_true(_inv.remove(&"wood", 7))
	assert_eq(_slot(9), [], "last slots are used first")
	assert_eq(_slot(0), ["wood", 8])
	assert_true(_inv.remove(&"wood", 8))
	assert_eq(_slot(0), [], "emptied stacks become null")
	assert_true(_inv.remove(&"wood", 0))
	assert_false(_inv.remove(&"wood", -1))


func test_count_and_has() -> void:
	_inv.add(&"stone", 120)
	assert_eq(_inv.count_of(&"stone"), 120)
	assert_true(_inv.has(&"stone", 120))
	assert_false(_inv.has(&"stone", 121))
	assert_true(_inv.has(&"stone"))
	assert_false(_inv.has(&"wood"))


func test_move_into_empty_and_swap() -> void:
	_inv.set_slot(0, ItemStack.new(&"wood", 10))
	_inv.set_slot(1, ItemStack.new(&"stone", 3))
	assert_true(_inv.move(0, 10))
	assert_eq([_slot(0), _slot(10)], [[], ["wood", 10]])
	assert_true(_inv.move(10, 1))
	assert_eq([_slot(1), _slot(10)], [["wood", 10], ["stone", 3]], "different items swap")


func test_move_merges_up_to_max_stack() -> void:
	_inv.set_slot(0, ItemStack.new(&"berries", 15))
	_inv.set_slot(1, ItemStack.new(&"berries", 12))
	assert_true(_inv.move(0, 1))
	assert_eq([_slot(0), _slot(1)], [["berries", 7], ["berries", 20]], "rest stays in the source")
	_inv.set_slot(2, ItemStack.new(&"berries", 3))
	assert_true(_inv.move(2, 0))
	assert_eq([_slot(0), _slot(2)], [["berries", 10], []], "fully merged")
	assert_true(_inv.move(0, 1))
	assert_eq([_slot(0), _slot(1)], [["berries", 20], ["berries", 10]], "onto a full stack: swap")


func test_move_rejects_bad_slots() -> void:
	_inv.set_slot(0, ItemStack.new(&"wood", 1))
	assert_false(_inv.move(0, 0))
	assert_false(_inv.move(0, 24))
	assert_false(_inv.move(-1, 2))
	assert_false(_inv.move(5, 6), "empty source")
	assert_eq(_slot(0), ["wood", 1])


func test_split() -> void:
	_inv.set_slot(0, ItemStack.new(&"wood", 10))
	_inv.set_slot(1, ItemStack.new(&"stone", 1))
	assert_eq(_inv.split(0, 4), 2, "into the first empty slot")
	assert_eq([_slot(0), _slot(2)], [["wood", 6], ["wood", 4]])
	assert_eq(_inv.split(0, 6), -1, "the whole stack is not a split")
	assert_eq(_inv.split(0, 0), -1)
	assert_eq(_inv.split(1, 1), -1)
	assert_eq(_inv.split(7, 1), -1, "empty slot")
	assert_eq(_slot(0), ["wood", 6])


func test_split_into_full_inventory() -> void:
	_fill_all(&"stone", 50)
	assert_eq(_inv.split(3, 10), -1)
	assert_eq(_slot(3), ["stone", 50], "unchanged")


func test_take() -> void:
	_inv.set_slot(4, ItemStack.new(&"fiber", 5))
	var taken: ItemStack = _inv.take(4, 2)
	assert_eq([String(taken.item_id), taken.count], ["fiber", 2])
	assert_eq(_slot(4), ["fiber", 3])
	taken = _inv.take(4, 10)
	assert_eq(taken.count, 3, "clamped to what is there")
	assert_eq(_slot(4), [])
	assert_null(_inv.take(4, 1), "empty slot")
	_inv.set_slot(5, ItemStack.new(&"fiber", 1))
	assert_null(_inv.take(5, 0))


# --- Stacks with data (ItemStack.data) -----------------------------------------------


func test_stacks_with_data_never_merge() -> void:
	_inv.set_slot(0, ItemStack.new(&"wood", 5, {"mark": "a"}))
	assert_eq(_inv.add(&"wood", 3), 0)
	assert_eq(_slot(0), ["wood", 5], "add() does not top up a stack with data")
	assert_eq(_slot(1), ["wood", 3])
	assert_eq(_inv.count_of(&"wood"), 8, "count_of counts every stack")
	assert_true(_inv.move(1, 0), "moving onto a stack with data swaps")
	assert_eq([_slot(0), _slot(1)], [["wood", 3], ["wood", 5]])
	assert_eq(_inv.get_slot(1).data, {"mark": "a"})
	assert_true(_inv.move(1, 0), "moving a stack with data onto a plain one swaps")
	assert_eq(_inv.get_slot(0).data, {"mark": "a"})
	_inv.set_slot(2, ItemStack.new(&"wood", 4, {"mark": "a"}))
	assert_true(_inv.move(2, 0), "equal data does not merge either")
	assert_eq([_slot(0), _slot(2)], [["wood", 4], ["wood", 5]])
	_inv.set_slot(3, ItemStack.new(&"wood", 2))
	assert_true(_inv.move(3, 1))
	assert_eq([_slot(1), _slot(3)], [["wood", 5], []], "plain stacks still merge")


func test_add_stack_keeps_data() -> void:
	_inv.set_slot(0, ItemStack.new(&"wood", 5))
	var with_data: ItemStack = ItemStack.new(&"wood", 2, {"mark": "b"})
	assert_eq(_inv.add_stack(with_data), 0)
	assert_eq(_slot(0), ["wood", 5], "not merged")
	assert_eq(_slot(1), ["wood", 2])
	assert_eq(_inv.get_slot(1).data, {"mark": "b"})
	with_data.data["mark"] = "changed"
	assert_eq(_inv.get_slot(1).data, {"mark": "b"}, "a copy was stored")
	assert_eq(_inv.add_stack(ItemStack.new(&"wood", 3)), 0)
	assert_eq(_slot(0), ["wood", 8], "a plain stack merges")
	assert_eq(_inv.add_stack(null), 0)
	assert_eq(_inv.add_stack(ItemStack.new(&"no_such_item", 1, {"x": 1.0})), 1, "unknown item")
	_fill_all(&"stone", 99)
	assert_eq(_inv.add_stack(ItemStack.new(&"watering_can_full", 1, {"uses": 2.0})), 1, "no empty slot")


func test_take_split_and_copy_keep_data() -> void:
	_inv.set_slot(0, ItemStack.new(&"wood", 6, {"mark": "c", "list": [1.0]}))
	var taken: ItemStack = _inv.take(0, 2)
	assert_eq(taken.data, {"mark": "c", "list": [1.0]})
	taken.data["list"].append(2.0)
	assert_eq(_inv.get_slot(0).data["list"], [1.0], "deep copy")
	var target: int = _inv.split(0, 1)
	assert_eq(_inv.get_slot(target).data, {"mark": "c", "list": [1.0]})
	var copy: Inventory = _inv.copy()
	assert_eq(copy.to_dict(), _inv.to_dict())
	copy.get_slot(0).count = 1
	copy.get_slot(0).data["mark"] = "z"
	assert_eq(_slot(0), ["wood", 3], "the copy is independent")
	assert_eq(_inv.get_slot(0).data["mark"], "c")
