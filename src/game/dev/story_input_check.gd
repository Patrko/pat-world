extends "res://src/game/dev/story_preview.gd"
## Dev check (task 19a): the dialogue box, the trade window, the quest log and the map
## in the real game, driven only by input events pushed into the viewport (keys and
## mouse, viewport pixels), the way real input reaches them. Run from the project root:
##   tools/godot.sh --headless --path . res://src/game/dev/story_input_check.tscn
## Stages the story_preview.gd world with no quest started (`shot` "check": only Ore for
## the Forge active, so the log has a second quest to track), then checks, waiting a
## few simulation ticks after each step:
## 1 the HUD prompt says "Talk" facing the Hermit; E opens the dialogue box (a real
##   TalkCommand) at the bottom of the screen over the hotbar, the controller's actions
##   blocked and the prompt hidden; the text types out, Space completes it;
## 2 the number key of "Do you need a hand?" picks it (DialogueChoiceCommand): the long
##   offer wraps inside the box and its {smith_dir} token is filled in; a click on the
##   box completes the text, a click on "I'll do it." starts Firewood: the box closes
##   and the HUD tracker shows the quest;
## 3 E on the Hermit again, Esc: the box closes and the dialogue ends in the state
##   (CloseDialogueCommand); E again, then walking away ends it too;
## 4 at the trader: E, Space, key 1 ("Show me your wares."): the trade window opens;
##   click x1 on the bandages: one bought, coins down by its price; x5 of the iron
##   armor is disabled ("Not enough coins"); Esc closes it;
## 5 J opens the quest log; a click on Ore for the Forge's row selects it, a click on
##   Track tracks it (TrackQuestCommand) and the HUD tracker follows; J closes it;
## 6 M opens the map inside the screen in whole pixels, with the player, home, Hermit
##   and trader markers and no lair marker; Esc closes it and the actions unblock.
## Prints one line per check; exit code 0 when all pass, 1 otherwise.

const SETTLE_TICKS: int = 3
const TIMEOUT_MSEC: int = 60000
const HAND_CHOICE: String = "Do you need a hand?"
const ACCEPT_CHOICE: String = "I'll do it."
const BANDAGE_ROW: String = "b1"
const ARMOR_ROW: String = "b6"
## How far the player walks off (well past Npcs.DIALOGUE_RANGE_PX).
const AWAY: Vector2 = Vector2(-80, 0)

var _failures: int = 0


func _ready() -> void:
	shot = "check"
	super()
	if _main != null:
		_run()


func stage(state: GameState, player: PlayerState) -> void:
	super(state, player)
	player.quests.completed.clear()
	player.quests.active.clear()
	player.quests.active[ORE] = PackedInt32Array([10])
	player.quests.tracked = &""


func _run() -> void:
	await _frames(3)
	var state: GameState = GameServer.state
	var player: PlayerState = state.players[1]
	var panels: PanelManager = _main.get("panels") as PanelManager
	var controller: PlayerController = _main.get("controller") as PlayerController
	var hud: Hud = _main.get_node_or_null(^"Hud") as Hud
	var hermit: EntityState = Npcs.entity_of(state, &"hermit")
	stand_by(state, &"hermit")
	await _frames(2)
	_check(hud.prompt.visible and hud.prompt.verb() == HudModel.VERB_TALK, "prompt says Talk facing the Hermit")

	# 1: E opens the dialogue box.
	_key(KEY_E)
	if not await _wait_panel(panels, PanelRules.DIALOGUE):
		_check(false, "E opens the dialogue box")
		_finish()
		return
	await _frames(1)
	var box: DialogueBox = panels.dialogue_box
	var rect: Rect2 = box.get_global_rect()
	_check(player.dialogue_npc == hermit.id, "E talks to the Hermit (TalkCommand)")
	_check(rect.end.y == 270.0 - PanelRules.DIALOGUE_BOTTOM and rect.position.x >= 0.0 and rect.end.x <= 480.0
			and rect.position == rect.position.round() and rect.size.y >= 36.0,
			"box at the bottom over the hotbar, whole pixels (%s)" % rect)
	_check(controller.actions_blocked and not hud.prompt.visible, "actions blocked, prompt hidden")
	_check(not box.is_revealed(), "text types out")
	_key(KEY_SPACE)
	await _frames(1)
	_check(box.is_revealed() and box.text_label.text == box.full_text(), "Space completes the text")

	# 2: the number key picks a choice; click completes, click accepts.
	var key: int = _choice_key(box, HAND_CHOICE)
	_check(key >= 0, "\"%s\" offered" % HAND_CHOICE)
	_key(KEY_1 + key)
	await _ticks(SETTLE_TICKS)
	await _frames(1)
	_check(player.dialogue_node == &"firewood_offer", "number key %d picks it (node %s)" % [key + 1, player.dialogue_node])
	var view: Dictionary = box.view()
	var text: String = str(view.get("text", ""))
	_check(not text.contains("{") and text.contains("Smith works the hills to the "), "directions filled in")
	_check(box.full_text().count("\n") >= 2 and box.text_label.get_combined_minimum_size().x <= DialogueBox.TEXT_WIDTH,
			"long text wraps inside the box")
	rect = box.get_global_rect()
	_check(rect.position.y >= 0.0 and rect.end.y <= 270.0, "box stays inside the screen (%s)" % rect)
	_click(box.speaker_label.get_global_rect().get_center().floor())
	await _frames(1)
	_check(box.is_revealed(), "a click on the box completes the text")
	var accept: int = _choice_key(box, ACCEPT_CHOICE)
	_click(box.choice_rows[accept].get_global_rect().get_center().floor())
	await _ticks(SETTLE_TICKS)
	await _frames(2)
	_check(player.quests.active.has(&"hermit_firewood"), "click on \"%s\" starts Firewood" % ACCEPT_CHOICE)
	_check(panels.open_panel() == PanelRules.NONE and player.dialogue_npc == 0, "the box closes with the dialogue")
	# Nothing tracked: the tracker shows the first active quest by id (hermit_firewood).
	_check(hud.quest_tracker.visible and str(hud.quest_tracker.quest().get("title")) == "Firewood",
			"HUD tracker shows Firewood (%s)" % hud.quest_tracker.quest().get("title"))

	# 3: Esc ends the dialogue; walking away ends it.
	stand_by(state, &"hermit")
	await _frames(1)
	_key(KEY_E)
	await _wait_panel(panels, PanelRules.DIALOGUE)
	_key(KEY_ESCAPE)
	await _ticks(SETTLE_TICKS)
	_check(panels.open_panel() == PanelRules.NONE and player.dialogue_npc == 0, "Esc closes the box and ends the dialogue")
	_key(KEY_E)
	await _wait_panel(panels, PanelRules.DIALOGUE)
	player.position += AWAY
	await _ticks(SETTLE_TICKS)
	await _frames(1)
	_check(panels.open_panel() == PanelRules.NONE and player.dialogue_npc == 0, "walking away ends it")

	# 4: the trade window.
	stand_by(state, &"trader")
	await _frames(1)
	_key(KEY_E)
	if not await _wait_panel(panels, PanelRules.DIALOGUE):
		_check(false, "E talks to the trader")
		_finish()
		return
	_key(KEY_SPACE)
	await _frames(1)
	_key(KEY_1)
	if not await _wait_panel(panels, PanelRules.SHOP):
		_check(false, "key 1 opens the trade window")
		_finish()
		return
	await _frames(2)
	_check(true, "key 1 (\"Show me your wares.\") opens the trade window")
	rect = panels.shop_panel.get_global_rect()
	_check(rect.position.x >= 0.0 and rect.end.x <= 480.0 and rect.position.y >= 0.0
			and rect.end.y <= 270.0 - PanelManager.BOTTOM_RESERVE and rect.position == rect.position.round(),
			"window inside the screen above the hotbar, whole pixels (%s)" % rect)
	var coins: int = player.inventory.count_of(&"coin")
	var bandages: int = player.inventory.count_of(&"bandage")
	_click(panels.shop_panel.button(BANDAGE_ROW, 1).get_global_rect().get_center().floor())
	await _ticks(SETTLE_TICKS)
	_check(player.inventory.count_of(&"bandage") == bandages + 1 and player.inventory.count_of(&"coin") == coins - 6,
			"x1 buys a bandage for 6 coins (%d -> %d coins)" % [coins, player.inventory.count_of(&"coin")])
	await _frames(1)
	var armor: Button = panels.shop_panel.button(ARMOR_ROW, 5)
	_check(armor != null and armor.disabled and armor.tooltip_text == "Not enough coins",
			"x5 iron armor disabled: %s" % (armor.tooltip_text if armor != null else "missing"))
	_check(panels.shop_panel.coins_label.text == str(player.inventory.count_of(&"coin")), "coin count updates")
	_key(KEY_ESCAPE)
	await _frames(1)
	_check(panels.open_panel() == PanelRules.NONE, "Esc closes the trade window")

	# 5: the quest log.
	_key(KEY_J)
	await _frames(2)
	_check(panels.open_panel() == PanelRules.QUESTS, "J opens the quest log")
	var log_panel: QuestLogPanel = panels.quest_panel
	var row: int = log_panel.row_of(ORE)
	_check(row >= 0, "Ore for the Forge listed")
	if row >= 0:
		var item_rect: Rect2 = log_panel.list.get_item_rect(row)
		_click((log_panel.list.get_global_rect().position + item_rect.get_center()).floor())
		await _frames(1)
		_check(log_panel.selected == ORE, "a click on its row selects it")
		_check(log_panel.details().get("ready", false) and log_panel.return_label.visible
				and log_panel.return_label.text == "Return to Smith", "ready: \"%s\"" % log_panel.return_label.text)
		_click(log_panel.track_button.get_global_rect().get_center().floor())
		await _ticks(SETTLE_TICKS)
		await _frames(1)
		_check(player.quests.tracked == ORE and log_panel.track_button.disabled, "Track tracks it (TrackQuestCommand)")
		_check(str(hud.quest_tracker.quest().get("title")) == "Ore for the Forge", "HUD tracker follows")
	_key(KEY_J)
	await _frames(1)
	_check(panels.open_panel() == PanelRules.NONE, "J closes it")

	# 6: the map.
	_key(KEY_M)
	await _frames(2)
	_check(panels.open_panel() == PanelRules.MAP, "M opens the map")
	rect = panels.map_panel.get_global_rect()
	_check(rect.position.x >= 0.0 and rect.end.x <= 480.0 and rect.position.y >= 0.0 and rect.end.y <= 270.0
			and rect.position == rect.position.round(), "map inside the screen, whole pixels (%s)" % rect)
	var kinds: Dictionary[StringName, bool] = {}
	for marker: Dictionary in panels.map_panel.map_view.markers():
		kinds[marker["key"]] = true
	_check(kinds.has(MapModel.player_key(player.facing)) and kinds.has(&"home") and kinds.has(&"hermit")
			and kinds.has(&"trader") and not kinds.has(&"lair"), "markers: %s" % ", ".join(kinds.keys()))
	_key(KEY_ESCAPE)
	await _frames(1)
	_check(panels.open_panel() == PanelRules.NONE and not controller.actions_blocked, "Esc closes; actions unblocked")
	_finish()


## Hotbar key index (0 = key 1) of the offered choice with `text`, or -1.
func _choice_key(box: DialogueBox, text: String) -> int:
	var choices: Array = box.view().get("choices", [])
	for i: int in choices.size():
		if str(choices[i]["text"]) == text:
			return i
	return -1


## Waits until `panel` is open (true) or TIMEOUT_MSEC passes (false).
func _wait_panel(panels: PanelManager, panel: StringName) -> bool:
	var started: int = Time.get_ticks_msec()
	while panels.open_panel() != panel:
		if Time.get_ticks_msec() - started > TIMEOUT_MSEC:
			return false
		await get_tree().process_frame
	return true


func _finish() -> void:
	print("%s: %s (%d failed)" % [(get_script() as Script).resource_path.get_file().get_basename(), "PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _click(at: Vector2) -> void:
	_motion(at)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		get_viewport().push_input(event, true)


func _motion(at: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)


func _key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_viewport().push_input(event, true)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _ticks(count: int) -> void:
	var target: int = GameServer.state.tick + count
	while GameServer.state.tick < target:
		await get_tree().process_frame
