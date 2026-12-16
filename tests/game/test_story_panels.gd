extends TestCase
## PanelManager with the task 19a panels on an NPC fixture state (state_override): the
## dialogue box opens for the player's dialogue at the bottom of the screen and ends the
## conversation when Esc or another panel replaces it, closes when the state ends it;
## the trade window closes out of range; the quest log and the map open; the toast moves
## above the dialogue box. Not added to the tree (no GameServer): commands are read
## from command_sent and applied to the fixture by hand.

var _fx: NpcFixture
var _manager: PanelManager
var _sent: Array[Command] = []


func before_each() -> void:
	_fx = NpcFixture.new()
	_fx.freeze_npcs()
	_manager = PanelManager.new()
	_manager.state_override = _fx.state
	_sent.clear()
	_manager.command_sent.connect(func(cmd: Command) -> void: _sent.append(cmd))


func after_each() -> void:
	_manager.free()


func _close_commands() -> int:
	var count: int = 0
	for cmd: Command in _sent:
		if cmd is CloseDialogueCommand:
			count += 1
	return count


func test_dialogue_box_opens_only_in_a_dialogue_at_the_bottom() -> void:
	_manager.open_dialogue()
	assert_eq(_manager.open_panel(), PanelRules.NONE, "talking to nobody: nothing opens")
	_fx.talk(&"hermit")
	_manager._on_dialogue_opened(1, _fx.player.dialogue_npc, &"hermit", &"greet")
	assert_eq(_manager.open_panel(), PanelRules.DIALOGUE)
	assert_true(_manager.dialogue_box.visible)
	var box: Rect2 = Rect2(_manager.dialogue_box.position, _manager.dialogue_box.size)
	assert_eq(box.position, box.position.round(), "whole pixels")
	assert_eq(int(box.end.y), 270 - PanelRules.DIALOGUE_BOTTOM, "bottom edge over the hotbar's")
	assert_true(absi(int(box.position.x) - (480 - int(box.end.x))) <= 1, "centred")
	_manager._on_dialogue_opened(2, 5, &"smith", &"greet")
	assert_eq(_manager.dialogue_box.view()["npc_id"], &"hermit", "another player's dialogue is ignored")


func test_escape_or_another_panel_ends_the_dialogue() -> void:
	_fx.talk(&"hermit")
	_manager.open_dialogue()
	_manager.close()
	assert_eq(_close_commands(), 1, "Esc: CloseDialogueCommand")
	assert_eq(_sent[0].player_id, 1)
	_manager.open_dialogue()
	_manager.open(PanelRules.INVENTORY)
	assert_eq(_close_commands(), 2, "the inventory replaces the box: the conversation ends")
	_fx.run(_sent[_sent.size() - 1])
	assert_eq(_fx.player.dialogue_npc, 0)


func test_box_closes_when_the_state_ends_the_dialogue() -> void:
	_fx.talk(&"hermit")
	_manager.open_dialogue()
	_fx.run(CloseDialogueCommand.new())
	_fx.state.tick += 1
	_manager._process(0.0)
	assert_eq(_manager.open_panel(), PanelRules.NONE, "closed by itself")
	assert_eq(_close_commands(), 0, "nothing to end any more")
	_fx.talk(&"hermit")
	_manager.open_dialogue()
	_manager.open(PanelRules.MAP)
	_manager._on_dialogue_closed(1, _fx.npc(&"hermit").id)
	assert_eq(_manager.open_panel(), PanelRules.MAP, "dialogue_closed only closes the box")


func test_dialogue_node_restarts_the_text() -> void:
	_fx.talk(&"hermit")
	_manager.open_dialogue()
	_manager.dialogue_box.skip_reveal()
	_fx.choose("Do you need a hand?")
	_manager._on_dialogue_node(1, _fx.player.dialogue_npc, &"hermit", &"firewood_offer")
	assert_eq(_manager.dialogue_box.view()["node"], &"firewood_offer")
	assert_false(_manager.dialogue_box.is_revealed(), "the new text types out")
	_manager._process(10.0)
	assert_true(_manager.dialogue_box.is_revealed(), "advanced every frame")


func test_shop_opens_for_its_npc_and_closes_out_of_range() -> void:
	var trader: EntityState = Npcs.spawn(_fx.state, Npcs.TRADER, Vector2i(12, 10))
	_manager.open_shop(_fx.npc(&"hermit").id)
	assert_eq(_manager.open_panel(), PanelRules.NONE, "no shop")
	_manager._on_shop_opened(1, trader.id, &"trader")
	assert_eq(_manager.open_panel(), PanelRules.SHOP)
	assert_eq(_manager.shop_panel.npc(), trader.id)
	var rect: Rect2 = Rect2(_manager.shop_panel.position, _manager.shop_panel.size)
	assert_true(rect.end.y <= 270 - PanelManager.BOTTOM_RESERVE and rect.position.y >= 0.0, "above the hotbar")
	assert_true(rect.position.x >= 0.0 and rect.end.x <= 480.0, "inside the screen")
	_manager._process(0.0)
	assert_eq(_manager.open_panel(), PanelRules.SHOP, "still in range")
	_fx.player.position += Vector2(80, 0)
	_manager._process(0.0)
	assert_eq(_manager.open_panel(), PanelRules.NONE, "walked off")


func test_quest_log_and_map_open() -> void:
	_fx.player.quests.active[&"hermit_firewood"] = PackedInt32Array([3])
	_manager.open(PanelRules.QUESTS)
	assert_eq(_manager.open_panel(), PanelRules.QUESTS)
	assert_eq(_manager.quest_panel.selected, &"hermit_firewood")
	_manager.open(PanelRules.MAP)
	assert_eq(_manager.open_panel(), PanelRules.MAP)
	assert_false(_manager.quest_panel.visible)
	var rect: Rect2 = Rect2(_manager.map_panel.position, _manager.map_panel.size)
	assert_true(rect.position.y >= 0.0 and rect.end.y <= 270.0 and rect.end.x <= 480.0, "inside the screen")
	assert_true(absi(int(rect.position.y) - (270 - int(rect.end.y))) <= 1, "centred on the whole screen")


func test_toast_sits_above_the_dialogue_box() -> void:
	_fx.talk(&"hermit")
	_manager.open_dialogue()
	_manager._on_command_rejected(1, DialogueChoiceCommand.TYPE, "out of reach")
	assert_true(_manager.toast.visible)
	assert_eq(_manager.toast.text(), "Out of reach")
	assert_true(_manager.toast.position.y + _manager.toast.size.y <= _manager.dialogue_box.position.y,
			"not covered by the box")
