extends TestCase
## CharacterPanel in a PanelManager on a sample state (task 17b; state_override, not
## added to the tree, so nothing is submitted: commands are read from command_sent):
## what it shows, which command the [+] buttons, skill picks / drops and equipment
## clicks send, and the inventory panel's right-click equip. Q/R keys and real drags
## are covered by the windowless input check (src/game/dev/panel_input_check.gd).

const START: Vector2 = Vector2(168, 168)

var _state: GameState
var _player: PlayerState
var _manager: PanelManager
var _panel: CharacterPanel
var _sent: Array[Command] = []


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 3)
	_player = MapFixture.add_player(_state, START)
	_player.level = 6
	_player.xp = 140
	_player.stat_points = 5
	_player.stats[&"str"] = 9
	_player.stats[&"vit"] = 8
	_player.skill_slots[0] = &"power_strike"
	_player.equipment[&"weapon"] = &"iron_sword"
	_player.equipment[&"armor"] = &"leather_armor"
	_player.inventory.set_slot(1, ItemStack.new(&"wooden_shield", 1))
	_player.inventory.set_slot(2, ItemStack.new(&"wood", 9))
	_manager = PanelManager.new()
	_manager.state_override = _state
	_panel = _manager.character_panel
	_sent.clear()
	_manager.command_sent.connect(func(cmd: Command) -> void: _sent.append(cmd))
	_manager.stage_mouse(Vector2(1, 1))


func after_each() -> void:
	_manager.free()


func _last() -> Command:
	return null if _sent.is_empty() else _sent[_sent.size() - 1]


func _mouse(button: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


func test_opens_alone_and_shows_level_xp_stats_and_derived() -> void:
	_manager.open(PanelRules.CHARACTER)
	assert_eq(_manager.open_panel(), PanelRules.CHARACTER)
	assert_true(_panel.visible)
	assert_false(_manager.inventory_panel.visible or _manager.crafting_panel.visible or _manager.chest_panel.visible)
	assert_eq(_panel.level_label.text, "Level 6")
	assert_eq(_panel.xp_label.text, "140/220 XP")
	assert_almost_eq(_panel.xp_bar.value, 140.0 / 220.0, 0.0001)
	assert_eq(_panel.points_label.text, "5 points to spend")
	assert_true(_panel.points_label.visible)
	assert_eq((_panel.stat_widgets[&"str"]["value"] as Label).text, "9")
	assert_eq(_panel.max_hp_label.text, "130")
	assert_eq(_panel.attack_label.text, str(9 + 18), "strength + equipped iron sword")
	assert_eq(_panel.weapon_label.text, "(Iron Sword)")
	assert_eq(_panel.defense_label.text, str(5 + 3), "defense + leather armor")
	assert_eq(_panel.crit_label.text, "5%")
	assert_eq(_panel.equipment_slots[0].stack.item_id, &"iron_sword")
	assert_null(_panel.equipment_slots[1].stack, "no shield")
	assert_eq(_panel.equipment_slots[2].stack.item_id, &"leather_armor")
	assert_eq(_panel.panel_slots().size(), SlotRef.EQUIP_SLOTS.size(), "its slots: the equipment")


func test_skill_rows_show_lock_slot_and_icons() -> void:
	_manager.open(PanelRules.CHARACTER)
	var second_wind: Dictionary = _panel.skill_widgets[&"second_wind"]
	assert_true((second_wind["slot"] as SkillSlot).faded, "locked: icon faded")
	assert_eq((second_wind["name"] as Label).theme_type_variation, &"LabelMuted", "locked: name muted")
	assert_eq((second_wind["detail"] as Label).text, "Unlocks at level 8")
	var power: Dictionary = _panel.skill_widgets[&"power_strike"]
	assert_false((power["slot"] as SkillSlot).faded)
	assert_eq((power["key"] as Label).text, "Q")
	assert_false((power["slot"] as SkillSlot).is_empty(), "icon shown")
	assert_false(_panel.skill_targets[0].is_empty(), "Q shows power strike")
	assert_true(_panel.skill_targets[1].is_empty(), "R empty")


func test_plus_buttons_show_with_points_and_send_spend_commands() -> void:
	_manager.open(PanelRules.CHARACTER)
	for stat: StringName in PlayerState.STAT_KEYS:
		assert_true(_panel.plus_button(stat).visible, "[+] %s shown with points" % stat)
	_panel.plus_button(&"agi").pressed.emit()
	if assert_true(_last() is SpendStatPointCommand, "SpendStatPointCommand"):
		var spend: SpendStatPointCommand = _last()
		assert_eq(spend.stat, &"agi")
		assert_eq(spend.player_id, 1)
	_player.stat_points = 0
	_state.tick += 1
	_manager._process(0.0)
	for stat: StringName in PlayerState.STAT_KEYS:
		assert_false(_panel.plus_button(stat).visible, "[+] %s hidden without points" % stat)
	assert_false(_panel.points_label.visible)


func test_pick_then_key_assigns_and_locked_skills_do_nothing() -> void:
	_manager.open(PanelRules.CHARACTER)
	assert_false(_panel.wants_skill_keys(), "nothing picked or hovered")
	assert_null(_panel.assign_picked(0), "nothing to assign")
	_panel.pick(&"spin_slash")
	assert_eq(_panel.picked_skill, &"spin_slash")
	assert_true((_panel.skill_widgets[&"spin_slash"]["slot"] as SkillSlot).selected, "picked: highlight frame")
	assert_true(_panel.wants_skill_keys())
	var cmd: Command = _panel.assign_picked(1)
	if assert_true(cmd is AssignSkillCommand, "R assigns"):
		var assign: AssignSkillCommand = cmd
		assert_eq(assign.slot, 1)
		assert_eq(assign.skill_id, &"spin_slash")
		assert_eq(cmd.validate(_state), "")
	assert_eq(_last(), cmd, "sent")
	assert_eq(_panel.picked_skill, &"", "unpicked after assigning")
	_panel.pick(&"second_wind")
	assert_eq(_panel.picked_skill, &"", "locked skills cannot be picked")
	_panel.pick(&"lunge")
	_panel.pick(&"lunge")
	assert_eq(_panel.picked_skill, &"", "a second click unpicks")
	_panel.pick(&"lunge")
	_manager.close()
	assert_eq(_panel.picked_skill, &"", "closing drops the pick")


func test_dropping_a_skill_on_a_slot_assigns_it() -> void:
	_manager.open(PanelRules.CHARACTER)
	var cmd: Command = _panel.drop_skill(&"lunge", 0)
	if assert_true(cmd is AssignSkillCommand, "drop on Q"):
		var assign: AssignSkillCommand = cmd
		assert_eq(assign.slot, 0)
		assert_eq(assign.skill_id, &"lunge")
	assert_null(_panel.drop_skill(&"power_strike", 0), "already there")
	assert_null(_panel.drop_skill(&"second_wind", 1), "locked")
	assert_eq(_sent.size(), 1)


func test_clicking_equipment_unequips() -> void:
	_manager.open(PanelRules.CHARACTER)
	var weapon: PanelSlot = _panel.find_slot(SlotRef.equipment_slot(0))
	_manager._on_slot_input(weapon, _mouse(MOUSE_BUTTON_LEFT, true))
	_manager._on_slot_input(weapon, _mouse(MOUSE_BUTTON_LEFT, false))
	if assert_true(_last() is UnequipCommand, "click: UnequipCommand"):
		var unequip: UnequipCommand = _last()
		assert_eq(unequip.slot, &"weapon")
		assert_eq(_last().validate(_state), "")
	var shield: PanelSlot = _panel.find_slot(SlotRef.equipment_slot(1))
	_sent.clear()
	_manager._on_slot_input(shield, _mouse(MOUSE_BUTTON_LEFT, true))
	_manager._on_slot_input(shield, _mouse(MOUSE_BUTTON_LEFT, false))
	assert_eq(_sent.size(), 0, "empty slot: nothing")
	var armor: PanelSlot = _panel.find_slot(SlotRef.equipment_slot(2))
	_manager._on_slot_input(armor, _mouse(MOUSE_BUTTON_RIGHT, true))
	assert_true(_last() is UnequipCommand, "right-click: UnequipCommand")


func test_inventory_panel_right_click_equips_and_splits() -> void:
	_manager.open(PanelRules.INVENTORY)
	var panel: InventoryPanel = _manager.inventory_panel
	_manager._on_slot_input(panel.find_slot(SlotRef.player_slot(1)), _mouse(MOUSE_BUTTON_RIGHT, true))
	if assert_true(_last() is EquipCommand, "right-click the shield: EquipCommand"):
		var equip: EquipCommand = _last()
		assert_eq(equip.inventory_slot, 1)
		assert_eq(_last().validate(_state), "")
	_manager._on_slot_input(panel.find_slot(SlotRef.player_slot(2)), _mouse(MOUSE_BUTTON_RIGHT, true))
	assert_true(_last() is SplitStackCommand, "right-click wood: split")
	_sent.clear()
	var inventory_slot: PanelSlot = panel.find_slot(SlotRef.player_slot(2))
	_manager._on_slot_input(inventory_slot, _mouse(MOUSE_BUTTON_LEFT, true))
	_manager._on_slot_input(inventory_slot, _mouse(MOUSE_BUTTON_LEFT, false))
	assert_eq(_sent.size(), 0, "clicking an inventory stack sends nothing")
