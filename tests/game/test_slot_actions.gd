extends TestCase
## SlotActions (tasks 10, 17b): which command a panel drag, drop, click, right-click or
## hotbar key produces for each source/target pair (incl. equip / unequip), and that
## those commands validate on the server (Command.validate() == "").

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
## Tile centre (184, 168): 16.3 px from the feet centre (in chest range).
const CHEST_TILE: Vector2i = Vector2i(11, 10)
const OTHER_CHEST: Vector2i = Vector2i(9, 10)

var _state: GameState
var _player: PlayerState
var _chest: Inventory


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 3)
	_player = MapFixture.add_player(_state, START)
	_state.world.structures[CHEST_TILE] = WorldState.make_structure_entry(&"chest")
	_state.world.structures[OTHER_CHEST] = WorldState.make_structure_entry(&"chest")
	_chest = _state.world.container_at(CHEST_TILE)
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 10))
	_player.inventory.set_slot(3, ItemStack.new(&"stone", 1))
	_player.inventory.set_slot(12, ItemStack.new(&"berries", 7))
	_chest.set_slot(0, ItemStack.new(&"coal", 6))
	_chest.set_slot(5, ItemStack.new(&"stone", 4))
	_player.equipment[&"weapon"] = &"iron_sword"


func _p(index: int) -> SlotRef:
	return SlotRef.player_slot(index)


func _c(index: int, tile: Vector2i = CHEST_TILE) -> SlotRef:
	return SlotRef.chest_slot(tile, index)


func _e(index: int) -> SlotRef:
	return SlotRef.equipment_slot(index)


## Asserts `cmd` is a ContainerMoveCommand with these fields that validates.
func _assert_container_move(cmd: Command, from_container: Variant, from_slot: int, to_container: Variant,
		to_slot: int, count: int, msg: String) -> void:
	if not assert_true(cmd is ContainerMoveCommand, msg + ": ContainerMoveCommand"):
		return
	var move: ContainerMoveCommand = cmd
	assert_eq(move.from_container, from_container, msg + ": from container")
	assert_eq(move.from_slot, from_slot, msg + ": from slot")
	assert_eq(move.to_container, to_container, msg + ": to container")
	assert_eq(move.to_slot, to_slot, msg + ": to slot")
	assert_eq(move.count, count, msg + ": count")
	assert_eq(move.player_id, 1, msg + ": player id")
	assert_eq(cmd.validate(_state), "", msg + ": validates")


func test_inventory_to_inventory_is_move_item() -> void:
	var cmd: Command = SlotActions.drag_command(_state, 1, _p(0), _p(5))
	if not assert_true(cmd is MoveItemCommand, "MoveItemCommand"):
		return
	var move: MoveItemCommand = cmd
	assert_eq(move.from, 0)
	assert_eq(move.to, 5)
	assert_eq(move.player_id, 1)
	assert_eq(cmd.validate(_state), "")
	var swap: Command = SlotActions.drag_command(_state, 1, _p(12), _p(3))
	assert_true(swap is MoveItemCommand, "onto another stack: still MoveItemCommand (swap)")
	assert_eq(swap.validate(_state), "")


func test_inventory_and_chest_moves_are_container_moves() -> void:
	_assert_container_move(SlotActions.drag_command(_state, 1, _p(0), _c(2)),
			SlotRef.PLAYER, 0, CHEST_TILE, 2, -1, "inventory -> chest")
	_assert_container_move(SlotActions.drag_command(_state, 1, _c(0), _p(1)),
			CHEST_TILE, 0, SlotRef.PLAYER, 1, -1, "chest -> inventory")
	_assert_container_move(SlotActions.drag_command(_state, 1, _c(5), _c(0)),
			CHEST_TILE, 5, CHEST_TILE, 0, -1, "chest -> chest (swap)")
	_assert_container_move(SlotActions.drag_command(_state, 1, _c(5), _p(3)),
			CHEST_TILE, 5, SlotRef.PLAYER, 3, -1, "chest stone onto inventory stone (merge)")


func test_no_command_for_no_ops() -> void:
	assert_null(SlotActions.drag_command(_state, 1, _p(0), _p(0)), "same slot")
	assert_null(SlotActions.drag_command(_state, 1, _c(0), _c(0)), "same chest slot")
	assert_null(SlotActions.drag_command(_state, 1, _p(1), _p(2)), "empty source")
	assert_null(SlotActions.drag_command(_state, 1, _c(1), _p(2)), "empty chest source")
	assert_null(SlotActions.drag_command(_state, 1, _p(0), _e(0)), "wood onto the weapon slot")
	assert_null(SlotActions.drag_command(_state, 1, _p(0), null), "no target")
	assert_null(SlotActions.drag_command(_state, 2, _p(0), _p(5)), "unknown player")
	assert_true(SlotActions.can_drag(_state, 1, _e(0)), "an equipped item drags (task 17b)")
	assert_false(SlotActions.can_drag(_state, 1, _e(1)), "an empty equipment slot does not")
	assert_true(SlotActions.can_drag(_state, 1, _p(0)))
	assert_false(SlotActions.can_drag(_state, 1, _p(1)), "empty slot")


## Asserts `cmd` is an EquipCommand from inventory slot `slot` that validates.
func _assert_equip(cmd: Command, slot: int, msg: String) -> void:
	if not assert_true(cmd is EquipCommand, msg + ": EquipCommand"):
		return
	var equip: EquipCommand = cmd
	assert_eq(equip.inventory_slot, slot, msg + ": inventory slot")
	assert_eq(equip.player_id, 1, msg + ": player id")
	assert_eq(cmd.validate(_state), "", msg + ": validates")


## Asserts `cmd` is an UnequipCommand of equipment slot `slot` that validates.
func _assert_unequip(cmd: Command, slot: StringName, msg: String) -> void:
	if not assert_true(cmd is UnequipCommand, msg + ": UnequipCommand"):
		return
	var unequip: UnequipCommand = cmd
	assert_eq(unequip.slot, slot, msg + ": equipment slot")
	assert_eq(unequip.player_id, 1, msg + ": player id")
	assert_eq(cmd.validate(_state), "", msg + ": validates")


func test_dragging_onto_an_equipment_slot_equips() -> void:
	_player.inventory.set_slot(5, ItemStack.new(&"wooden_shield", 1))
	_player.inventory.set_slot(6, ItemStack.new(&"copper_sword", 1))
	_player.inventory.set_slot(7, ItemStack.new(&"leather_armor", 1))
	_assert_equip(SlotActions.drag_command(_state, 1, _p(5), _e(1)), 5, "shield -> shield slot")
	_assert_equip(SlotActions.drag_command(_state, 1, _p(6), _e(0)), 6, "sword -> weapon slot (swap)")
	_assert_equip(SlotActions.drag_command(_state, 1, _p(7), _e(2)), 7, "armor -> armor slot")
	assert_null(SlotActions.drag_command(_state, 1, _p(5), _e(0)), "shield onto the weapon slot")
	assert_null(SlotActions.drag_command(_state, 1, _p(7), _e(1)), "armor onto the shield slot")
	assert_null(SlotActions.drag_command(_state, 1, _c(0), _e(0)), "never straight from a chest")
	_chest.set_slot(3, ItemStack.new(&"iron_sword", 1))
	assert_null(SlotActions.drag_command(_state, 1, _c(3), _e(0)), "a sword in a chest neither")


func test_dragging_an_equipped_item_out_unequips_or_swaps() -> void:
	_assert_unequip(SlotActions.drag_command(_state, 1, _e(0), _p(20)), &"weapon", "sword -> empty slot")
	_assert_unequip(SlotActions.drag_command(_state, 1, _e(0), _p(0)), &"weapon",
			"sword -> wood: unequip (wood does not fit the weapon slot)")
	_player.inventory.set_slot(9, ItemStack.new(&"stone_sword", 1))
	_assert_equip(SlotActions.drag_command(_state, 1, _e(0), _p(9)), 9, "sword -> another sword: swap")
	assert_null(SlotActions.drag_command(_state, 1, _e(0), _c(2)), "never into a chest")
	assert_null(SlotActions.drag_command(_state, 1, _e(0), _e(2)), "equipment -> equipment")
	assert_null(SlotActions.drag_command(_state, 1, _e(1), _p(20)), "empty shield slot")


func test_click_and_right_click_on_equipment() -> void:
	_assert_unequip(SlotActions.click_command(_state, 1, _e(0)), &"weapon", "click the equipped sword")
	_assert_unequip(SlotActions.right_click_command(_state, 1, _e(0)), &"weapon", "right-click it")
	assert_null(SlotActions.click_command(_state, 1, _e(1)), "click an empty equipment slot")
	assert_null(SlotActions.click_command(_state, 1, _p(0)), "click an inventory stack")
	assert_null(SlotActions.click_command(_state, 1, _c(0)), "click a chest stack")
	_player.inventory.set_slot(5, ItemStack.new(&"iron_armor", 1))
	_assert_equip(SlotActions.right_click_command(_state, 1, _p(5)), 5, "right-click armor equips it")
	var split: Command = SlotActions.right_click_command(_state, 1, _p(12))
	assert_true(split is SplitStackCommand, "right-click berries still splits")
	assert_true(SlotActions.right_click_command(_state, 1, _c(0)) is ContainerMoveCommand, "chest split")
	_chest.set_slot(3, ItemStack.new(&"iron_sword", 1))
	assert_null(SlotActions.right_click_command(_state, 1, _c(3)), "a single sword in a chest: no split, no equip")
	assert_null(SlotActions.hotbar_command(_state, 1, _e(0), 2), "number keys skip equipment")


func test_same_slot_index_in_another_container_is_a_move() -> void:
	_assert_container_move(SlotActions.drag_command(_state, 1, _c(0), _p(0)),
			CHEST_TILE, 0, SlotRef.PLAYER, 0, -1, "chest 0 -> inventory 0")
	_assert_container_move(SlotActions.drag_command(_state, 1, _c(0), _c(0, OTHER_CHEST)),
			CHEST_TILE, 0, OTHER_CHEST, 0, -1, "chest 0 -> other chest 0")


func test_drop_outside_drops_the_whole_inventory_stack() -> void:
	var cmd: Command = SlotActions.drop_command(_state, 1, _p(12))
	if not assert_true(cmd is DropItemCommand, "DropItemCommand"):
		return
	var drop: DropItemCommand = cmd
	assert_eq(drop.slot, 12)
	assert_eq(drop.count, 7, "whole stack")
	assert_eq(cmd.validate(_state), "")
	assert_null(SlotActions.drop_command(_state, 1, _p(1)), "empty slot")
	assert_null(SlotActions.drop_command(_state, 1, _c(0)), "chest slots do not drop")
	assert_null(SlotActions.drop_command(_state, 1, _e(0)), "equipment does not drop")


func test_split_takes_half_rounded_down() -> void:
	assert_eq(SlotActions.split_amount(10), 5)
	assert_eq(SlotActions.split_amount(7), 3)
	assert_eq(SlotActions.split_amount(2), 1)
	assert_eq(SlotActions.split_amount(1), 0)
	var cmd: Command = SlotActions.split_command(_state, 1, _p(12))
	if not assert_true(cmd is SplitStackCommand, "SplitStackCommand"):
		return
	var split: SplitStackCommand = cmd
	assert_eq(split.slot, 12)
	assert_eq(split.count, 3)
	assert_eq(cmd.validate(_state), "")
	assert_null(SlotActions.split_command(_state, 1, _p(3)), "a single item does not split")
	assert_null(SlotActions.split_command(_state, 1, _p(1)), "empty slot")
	assert_null(SlotActions.split_command(_state, 1, _e(0)), "equipment")


func test_split_in_a_chest_moves_half_into_its_first_empty_slot() -> void:
	_assert_container_move(SlotActions.split_command(_state, 1, _c(0)),
			CHEST_TILE, 0, CHEST_TILE, 1, 3, "chest split")
	for i: int in _chest.slot_count():
		if _chest.get_slot(i) == null:
			_chest.set_slot(i, ItemStack.new(&"stone", 1))
	assert_null(SlotActions.split_command(_state, 1, _c(0)), "full chest: nothing")


func test_hotbar_key_moves_the_hovered_stack_into_that_slot() -> void:
	var cmd: Command = SlotActions.hotbar_command(_state, 1, _p(12), 2)
	if not assert_true(cmd is MoveItemCommand, "MoveItemCommand"):
		return
	var move: MoveItemCommand = cmd
	assert_eq(move.from, 12)
	assert_eq(move.to, 2)
	assert_eq(cmd.validate(_state), "")
	_assert_container_move(SlotActions.hotbar_command(_state, 1, _c(0), 4),
			CHEST_TILE, 0, SlotRef.PLAYER, 4, -1, "chest slot to hotbar")
	assert_null(SlotActions.hotbar_command(_state, 1, _p(3), 3), "already in that hotbar slot")
	assert_null(SlotActions.hotbar_command(_state, 1, _p(1), 0), "empty slot")
	assert_null(SlotActions.hotbar_command(_state, 1, _e(0), 0), "equipment")
	assert_null(SlotActions.hotbar_command(_state, 1, _p(12), Inventory.HOTBAR_SIZE), "out of range")


func test_slot_refs_read_the_shown_stack() -> void:
	assert_eq(_p(12).stack_in(_state, 1).item_id, &"berries")
	assert_eq(_c(5).stack_in(_state, 1).count, 4)
	var sword: ItemStack = _e(0).stack_in(_state, 1)
	if assert_not_null(sword, "equipped weapon"):
		assert_eq(sword.item_id, &"iron_sword")
		assert_eq(sword.count, 1)
	assert_null(_e(1).stack_in(_state, 1), "no shield equipped")
	assert_null(_c(0, Vector2i(1, 1)).stack_in(_state, 1), "no chest there")
	assert_true(_p(3).equals(SlotRef.player_slot(3)))
	assert_false(_p(3).equals(_c(3)), "same index, other container")
	assert_false(_c(3).equals(_c(3, OTHER_CHEST)), "other chest")
	assert_eq(_e(2).equip_slot(), &"armor")
