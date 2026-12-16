extends TestCase
## PanelRules (tasks 10, 17b, 19a): one panel at a time, the toggle keys (incl. K, J, M),
## Esc (ending a dialogue), the chest's, dialogue's and shop's auto-close, placement and
## which rejections become toasts.

const NONE: StringName = PanelRules.NONE
const INVENTORY: StringName = PanelRules.INVENTORY
const CRAFTING: StringName = PanelRules.CRAFTING
const CHEST: StringName = PanelRules.CHEST
const CHARACTER: StringName = PanelRules.CHARACTER
const INV_KEY: StringName = PanelRules.ACTION_INVENTORY
const CRAFT_KEY: StringName = PanelRules.ACTION_CRAFTING
const CHAR_KEY: StringName = PanelRules.ACTION_CHARACTER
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


func test_character_key_toggles_and_switches() -> void:
	assert_eq(PanelRules.after_action(NONE, CHAR_KEY), CHARACTER, "K opens")
	assert_eq(PanelRules.after_action(CHARACTER, CHAR_KEY), NONE, "K closes")
	for open: StringName in [INVENTORY, CRAFTING, CHEST]:
		assert_eq(PanelRules.after_action(open, CHAR_KEY), CHARACTER, "switches from %s" % open)
	assert_eq(PanelRules.after_action(CHARACTER, INV_KEY), INVENTORY, "Tab switches to the inventory")
	assert_eq(PanelRules.after_action(CHARACTER, CRAFT_KEY), CRAFTING)
	assert_true(PanelRules.handles(NONE, CHAR_KEY))
	assert_true(PanelRules.ACTIONS.has(CHAR_KEY), "the manager listens to K")
	assert_true(InputMap.has_action(CHAR_KEY), "input action exists")


func test_escape_closes_and_is_left_alone_with_nothing_open() -> void:
	for open: StringName in [INVENTORY, CRAFTING, CHEST, CHARACTER]:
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
	assert_eq(PanelRules.toast_text(EquipCommand.TYPE, "not equippable"), "Not equippable", "task 17b")
	assert_eq(PanelRules.toast_text(UnequipCommand.TYPE, "inventory full"), "Inventory full")
	assert_eq(PanelRules.toast_text(SpendStatPointCommand.TYPE, "no stat points"), "No stat points")
	assert_eq(PanelRules.toast_text(AssignSkillCommand.TYPE, "skill locked"), "Skill locked")
	assert_eq(PanelRules.toast_text(TradeCommand.TYPE, "not enough coins"), "Not enough coins", "task 19a")
	assert_eq(PanelRules.toast_text(DialogueChoiceCommand.TYPE, "out of reach"), "Out of reach")
	assert_eq(PanelRules.toast_text(TrackQuestCommand.TYPE, "quest not active"), "Quest not active")
	assert_eq(PanelRules.toast_text(TalkCommand.TYPE, "out of reach"), "", "E in the world is not a panel command")


func test_quest_log_and_map_keys_toggle_and_switch() -> void:
	for pair: Array in [[PanelRules.ACTION_QUESTS, PanelRules.QUESTS], [PanelRules.ACTION_MAP, PanelRules.MAP]]:
		var action: StringName = pair[0]
		var panel: StringName = pair[1]
		assert_eq(PanelRules.after_action(NONE, action), panel, "%s opens" % action)
		assert_eq(PanelRules.after_action(panel, action), NONE, "%s closes" % action)
		for open: StringName in [INVENTORY, CRAFTING, CHEST, CHARACTER, PanelRules.DIALOGUE, PanelRules.SHOP]:
			assert_eq(PanelRules.after_action(open, action), panel, "%s switches from %s" % [action, open])
		assert_true(PanelRules.handles(NONE, action))
		assert_true(PanelRules.ACTIONS.has(action), "the manager listens to %s" % action)
		assert_true(InputMap.has_action(action), "input action %s exists" % action)
	assert_eq(PanelRules.after_action(PanelRules.QUESTS, PanelRules.ACTION_MAP), PanelRules.MAP, "J -> M")


func test_escape_closes_the_story_panels_and_ends_the_dialogue() -> void:
	for open: StringName in [PanelRules.DIALOGUE, PanelRules.SHOP, PanelRules.QUESTS, PanelRules.MAP]:
		assert_true(PanelRules.handles(open, ESC), "Esc handled with %s open" % open)
		assert_eq(PanelRules.after_action(open, ESC), NONE)
	assert_true(PanelRules.ends_dialogue(PanelRules.DIALOGUE, NONE), "Esc")
	assert_true(PanelRules.ends_dialogue(PanelRules.DIALOGUE, INVENTORY), "another panel replaces the box")
	assert_false(PanelRules.ends_dialogue(PanelRules.DIALOGUE, PanelRules.DIALOGUE))
	assert_false(PanelRules.ends_dialogue(INVENTORY, NONE), "no dialogue open")


func test_dialogue_and_shop_close_by_themselves() -> void:
	var fx: NpcFixture = NpcFixture.new()
	fx.freeze_npcs()
	assert_true(PanelRules.dialogue_should_close(fx.state, 1), "talking to nobody")
	fx.talk(&"hermit")
	assert_false(PanelRules.dialogue_should_close(fx.state, 1), "in a dialogue")
	assert_true(PanelRules.dialogue_should_close(fx.state, 2), "unknown player")
	var trader: EntityState = Npcs.spawn(fx.state, Npcs.TRADER, Vector2i(12, 10))
	assert_false(PanelRules.shop_should_close(fx.state, 1, trader.id), "in range")
	assert_true(PanelRules.shop_should_close(fx.state, 1, fx.npc(&"hermit").id), "the Hermit has no shop")
	fx.player.position += Vector2(Npcs.DIALOGUE_RANGE_PX + 20.0, 0.0)
	assert_true(PanelRules.shop_should_close(fx.state, 1, trader.id), "walked off")
	fx.player.position -= Vector2(Npcs.DIALOGUE_RANGE_PX + 20.0, 0.0)
	fx.player.fainted = true
	assert_true(PanelRules.shop_should_close(fx.state, 1, trader.id), "fainted")
	fx.player.fainted = false
	Npcs.despawn(fx.state, Npcs.TRADER)
	assert_true(PanelRules.shop_should_close(fx.state, 1, trader.id), "the trader left")


func test_panel_positions() -> void:
	var screen: Vector2i = Vector2i(480, 270)
	var dialogue: Vector2i = PanelRules.panel_position(PanelRules.DIALOGUE, screen, Vector2i(400, 60), 42, 2)
	assert_eq(dialogue, Vector2i(40, 270 - PanelRules.DIALOGUE_BOTTOM - 60), "bottom, over the hotbar")
	var map: Vector2i = PanelRules.panel_position(PanelRules.MAP, screen, Vector2i(368, 266), 42, 2)
	assert_eq(map, Vector2i(56, 2), "centred on the whole screen")
	var shop: Vector2i = PanelRules.panel_position(PanelRules.SHOP, screen, Vector2i(390, 182), 42, 2)
	assert_eq(shop, Vector2i(45, 23), "centred above the hotbar")
	var huge: Vector2i = PanelRules.panel_position(PanelRules.QUESTS, screen, Vector2i(600, 400), 42, 2)
	assert_eq(huge, Vector2i(2, 2), "never past the top-left gap")
