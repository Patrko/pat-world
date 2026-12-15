extends TestCase
## PanelRules (task 10): one panel at a time, the toggle keys, Esc, the chest's
## auto-close and which rejections become toasts.

const NONE: StringName = PanelRules.NONE
const INVENTORY: StringName = PanelRules.INVENTORY
const CRAFTING: StringName = PanelRules.CRAFTING
const CHEST: StringName = PanelRules.CHEST
const INV_KEY: StringName = PanelRules.ACTION_INVENTORY
const CRAFT_KEY: StringName = PanelRules.ACTION_CRAFTING
const ESC: StringName = PanelRules.ACTION_CLOSE

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
const CHEST_TILE: Vector2i = Vector2i(11, 10)


func test_inventory_key_toggles_and_switches() -> void:
	assert_eq(PanelRules.after_action(NONE, INV_KEY), INVENTORY, "opens")
	assert_eq(PanelRules.after_action(INVENTORY, INV_KEY), NONE, "closes")
	assert_eq(PanelRules.after_action(CRAFTING, INV_KEY), INVENTORY, "switches from crafting")
	assert_eq(PanelRules.after_action(CHEST, INV_KEY), NONE, "closes the chest (it shows the inventory)")


func test_crafting_key_toggles_and_switches() -> void:
	assert_eq(PanelRules.after_action(NONE, CRAFT_KEY), CRAFTING)
	assert_eq(PanelRules.after_action(CRAFTING, CRAFT_KEY), NONE)
	assert_eq(PanelRules.after_action(INVENTORY, CRAFT_KEY), CRAFTING)
	assert_eq(PanelRules.after_action(CHEST, CRAFT_KEY), CRAFTING)


func test_escape_closes_and_is_left_alone_with_nothing_open() -> void:
	for open: StringName in [INVENTORY, CRAFTING, CHEST]:
		assert_true(PanelRules.handles(open, ESC), "Esc handled with %s open" % open)
		assert_eq(PanelRules.after_action(open, ESC), NONE, "Esc closes %s" % open)
	assert_false(PanelRules.handles(NONE, ESC), "nothing open: for the pause menu")
	assert_true(PanelRules.handles(NONE, INV_KEY))
	assert_true(PanelRules.handles(NONE, CRAFT_KEY))
	assert_false(PanelRules.handles(INVENTORY, &"attack"), "other actions are not the panels'")
	assert_eq(PanelRules.after_action(CRAFTING, &"attack"), CRAFTING)


func test_chest_closes_when_out_of_range_or_gone() -> void:
	var state: GameState = MapFixture.grass_state(20, 20, 3)
	var player: PlayerState = MapFixture.add_player(state, START)
	state.world.structures[CHEST_TILE] = WorldState.make_structure_entry(&"chest")
	assert_false(PanelRules.chest_should_close(state, 1, CHEST_TILE), "in range")
	# Chest tile centre (184, 168); feet centre = position - (0, 3).
	player.position = Vector2(184.0 + 47.0, 171.0)
	assert_false(PanelRules.chest_should_close(state, 1, CHEST_TILE), "47 px away: in range")
	player.position = Vector2(184.0 - 49.0, 171.0)
	assert_true(PanelRules.chest_should_close(state, 1, CHEST_TILE), "49 px away: walked out of range")
	player.position = START
	state.world.structures.erase(CHEST_TILE)
	assert_true(PanelRules.chest_should_close(state, 1, CHEST_TILE), "chest removed")
	state.world.structures[CHEST_TILE] = WorldState.make_structure_entry(&"workbench")
	assert_true(PanelRules.chest_should_close(state, 1, CHEST_TILE), "not a container")
	assert_true(PanelRules.chest_should_close(state, 2, CHEST_TILE), "unknown player")


func test_toasts_only_for_panel_commands() -> void:
	assert_eq(PanelRules.toast_text(MoveItemCommand.TYPE, "slot empty"), "Slot empty")
	assert_eq(PanelRules.toast_text(SplitStackCommand.TYPE, "inventory full"), "Inventory full")
	assert_eq(PanelRules.toast_text(DropItemCommand.TYPE, "player fainted"), "Player fainted")
	assert_eq(PanelRules.toast_text(ContainerMoveCommand.TYPE, "too far"), "Too far")
	assert_eq(PanelRules.toast_text(CraftCommand.TYPE, "needs furnace"), "Needs furnace")
	assert_eq(PanelRules.toast_text(MoveCommand.TYPE, "too fast"), "", "movement is not a panel command")
	assert_eq(PanelRules.toast_text(GatherCommand.TYPE, "out of reach"), "")
	assert_eq(PanelRules.toast_text(CraftCommand.TYPE, ""), "", "no reason, no toast")
