extends TestCase
## PanelManager (task 10) on a sample state (state_override): one panel open at a
## time, panel_changed, the chest panel opening and closing by itself, slot binding,
## Craft buttons and rejection toasts. Not added to the tree (no GameServer), so
## _ready() never runs and nothing is submitted; commands are read from command_sent.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
const CHEST_TILE: Vector2i = Vector2i(11, 10)

var _state: GameState
var _player: PlayerState
var _manager: PanelManager
var _changes: Array[StringName] = []
var _sent: Array[Command] = []


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 3)
	_player = MapFixture.add_player(_state, START)
	_state.world.structures[CHEST_TILE] = WorldState.make_structure_entry(&"chest")
	_state.world.container_at(CHEST_TILE).set_slot(2, ItemStack.new(&"coal", 6))
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 10))
	_player.inventory.set_slot(12, ItemStack.new(&"fiber", 7))
	_player.hotbar_index = 0
	_player.equipment[&"armor"] = &"leather_armor"
	_manager = PanelManager.new()
	_manager.state_override = _state
	_changes.clear()
	_sent.clear()
	_manager.panel_changed.connect(func(panel: StringName) -> void: _changes.append(panel))
	_manager.command_sent.connect(func(cmd: Command) -> void: _sent.append(cmd))


func after_each() -> void:
	_manager.free()


func _visible_panels() -> Array[String]:
	var out: Array[String] = []
	for panel: GamePanel in [_manager.inventory_panel, _manager.crafting_panel, _manager.chest_panel]:
		if panel.visible:
			out.append(str(panel.name))
	return out


func test_one_panel_at_a_time() -> void:
	assert_eq(_manager.open_panel(), PanelRules.NONE)
	assert_eq(_manager.root.mouse_filter, Control.MOUSE_FILTER_IGNORE, "closed: clicks reach the world")
	_manager.open(PanelRules.INVENTORY)
	assert_eq(_visible_panels(), ["InventoryPanel"])
	assert_eq(_manager.root.mouse_filter, Control.MOUSE_FILTER_STOP, "open: the catcher takes clicks")
	_manager.open(PanelRules.CRAFTING)
	assert_eq(_visible_panels(), ["CraftingPanel"], "crafting replaces the inventory")
	_manager.open(PanelRules.CRAFTING)
	_manager.close()
	assert_eq(_visible_panels(), [] as Array[String])
	assert_eq(_manager.root.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(_changes, [PanelRules.INVENTORY, PanelRules.CRAFTING, PanelRules.NONE] as Array[StringName],
			"one change per real switch")


func test_panel_is_centred_above_the_hotbar() -> void:
	_manager.open(PanelRules.INVENTORY)
	var panel: InventoryPanel = _manager.inventory_panel
	var rect: Rect2i = Rect2i(Vector2i(panel.position), Vector2i(panel.size))
	assert_eq(Vector2(rect.position), panel.position.round(), "whole pixels")
	assert_true(rect.size.x > 0 and rect.size.y > 0, "sized to its contents")
	assert_true(rect.end.y <= 270 - PanelManager.BOTTOM_RESERVE, "above the HUD hotbar")
	assert_true(absi(rect.position.x - (480 - rect.end.x)) <= 1, "centred horizontally")


func test_chest_opens_replacing_the_open_panel_and_closes_out_of_range() -> void:
	_manager.open(PanelRules.CRAFTING)
	_manager.open_chest(CHEST_TILE)
	assert_eq(_manager.open_panel(), PanelRules.CHEST)
	assert_eq(_visible_panels(), ["ChestPanel"])
	assert_eq(_manager.chest_panel.chest_grid.slots.size(), 16, "a chest's 16 slots")
	var coal: PanelSlot = _manager.chest_panel.find_slot(SlotRef.chest_slot(CHEST_TILE, 2))
	if assert_not_null(coal):
		assert_eq(coal.stack.item_id, &"coal")
	_manager._process(0.0)
	assert_eq(_manager.open_panel(), PanelRules.CHEST, "still in range")
	_player.position = START + Vector2(-60.0, 0.0)
	_manager._process(0.0)
	assert_eq(_manager.open_panel(), PanelRules.NONE, "walked out of range")


func test_chest_closes_when_removed_and_needs_a_container() -> void:
	_manager.open_chest(Vector2i(3, 3))
	assert_eq(_manager.open_panel(), PanelRules.NONE, "no chest there: nothing opens")
	_manager.open_chest(CHEST_TILE)
	_state.world.structures.erase(CHEST_TILE)
	_manager._process(0.0)
	assert_eq(_manager.open_panel(), PanelRules.NONE, "chest picked up")


func test_inventory_panel_shows_slots_equipment_and_hotbar_selection() -> void:
	_manager.open(PanelRules.INVENTORY)
	var panel: InventoryPanel = _manager.inventory_panel
	assert_eq(panel.panel_slots().size(), Inventory.SIZE + SlotRef.EQUIP_SLOTS.size())
	assert_eq(panel.find_slot(SlotRef.player_slot(12)).stack.item_id, &"fiber")
	assert_null(panel.find_slot(SlotRef.player_slot(5)).stack)
	assert_eq(panel.find_slot(SlotRef.equipment_slot(2)).stack.item_id, &"leather_armor", "armor slot")
	assert_null(panel.find_slot(SlotRef.equipment_slot(0)).stack)
	assert_true(panel.find_slot(SlotRef.player_slot(0)).hotbar_selected, "selected hotbar slot marked")
	assert_false(panel.find_slot(SlotRef.player_slot(8)).hotbar_selected, "backpack slots never are")
	_player.inventory.set_slot(5, ItemStack.new(&"stone", 3))
	_player.hotbar_index = 5
	_state.tick += 1
	_manager._process(0.0)
	assert_eq(panel.find_slot(SlotRef.player_slot(5)).stack.count, 3, "re-bound on the next tick")
	assert_true(panel.find_slot(SlotRef.player_slot(5)).hotbar_selected)


func test_craft_buttons_send_craft_commands() -> void:
	_manager.open(PanelRules.CRAFTING)
	var panel: CraftingPanel = _manager.crafting_panel
	panel.select(&"torch")
	assert_eq(panel.details()["recipe_id"], &"torch")
	assert_false(panel.buttons[0].disabled, "x1: wood + fiber are there")
	assert_false(panel.buttons[1].disabled, "x5: 10 wood, 7 fiber")
	panel.buttons[1].pressed.emit()
	assert_eq(_sent.size(), 1)
	if _sent.size() == 1 and assert_true(_sent[0] is CraftCommand):
		var craft: CraftCommand = _sent[0]
		assert_eq(craft.recipe_id, &"torch")
		assert_eq(craft.times, 5)
		assert_eq(craft.player_id, 1)
	panel.select(&"campfire")
	assert_true(panel.buttons[0].disabled, "no stone")
	assert_eq(panel.reason_label.text, "Missing ingredients")


func test_rejections_of_panel_commands_show_a_toast() -> void:
	_manager._on_command_rejected(1, ContainerMoveCommand.TYPE, "too far")
	assert_true(_manager.toast.visible)
	assert_eq(_manager.toast.text(), "Too far")
	_manager._process(PanelManager.TOAST_SECONDS + 0.1)
	assert_false(_manager.toast.visible, "gone after TOAST_SECONDS")
	_manager._on_command_rejected(1, MoveCommand.TYPE, "too fast")
	assert_false(_manager.toast.visible, "not a panel command")
	_manager._on_command_rejected(2, CraftCommand.TYPE, "missing ingredients")
	assert_false(_manager.toast.visible, "another player")
