extends "res://src/game/dev/story_input_check.gd"
## Dev check (SPEC 11.8 to 11.10): the people and the player's news in the real game, driven
## only by input events pushed into the viewport, as story_input_check.gd does it:
##   tools/godot.sh --headless --path . res://src/game/dev/people_input_check.tscn
## 1 walking up to the Hermit: a remark or an emote in a bubble whole on the screen;
## 2 E talks: portrait, name and hearts; the mouse on the hearts tells what they are worth;
##   the number key of "Give a gift" opens the strip, Esc closes only the strip, a click on
##   the berries gives them: a smile, more hearts, and no second gift that day;
## 3 the small job taken with number keys: the HUD row, the message, the quest log's part
##   with "Give up"; with six berries it is ready and is handed in: coins, message, gone;
## 4 a second job given up in the quest log with two clicks;
## 5 a good friend pays the trader less and sees the normal price too;
## 6 the middle mouse button marks a place in the world;
## 7 a hint closes with Esc without the pause menu; the next Esc opens the menu.
## Prints one line per check; exit code 0 when all pass, 1 otherwise. Settings and hints of
## the player are not touched: the hints go to a file of this scene, removed at the end.

const HINTS_PATH: String = "user://_people_input_check_hints.cfg"
const JOB_CHOICE: String = "Any small job today?"
const JOB_DONE_CHOICE: String = "The small job is done."
const FAR: Vector2 = Vector2(-160, 0)
const BERRIES: StringName = &"berries"
const JOB: StringName = &"hermit_berries"
const BERRY_SLOT: int = 12


func stage(state: GameState, player: PlayerState) -> void:
	super(state, player)
	state.npcs[&"hermit"].job_id = JOB
	state.npcs[&"hermit"].job_day = state.clock.day
	for i: int in player.inventory.slot_count():
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack != null and stack.item_id == BERRIES:
			player.inventory.set_slot(i, null)
	player.inventory.set_slot(BERRY_SLOT, ItemStack.new(BERRIES, 1))


func _run() -> void:
	GameServer.make_friend_codes = false
	HintStore.path = HINTS_PATH
	await _frames(3)
	var state: GameState = GameServer.state
	var player: PlayerState = state.players[1]
	var panels: PanelManager = _main.get("panels") as PanelManager
	var people: PeopleOverlay = _main.get("people") as PeopleOverlay
	var hud: Hud = _main.get_node_or_null(^"Hud") as Hud
	await _walk_up(state, player, people)
	if not await _gift(state, player, panels):
		_finish()
		return
	await _job(state, player, panels, hud)
	await _give_up(state, player, panels, hud)
	await _price(state, player, panels)
	await _mark(state, people)
	await _hint(panels, people)
	DirAccess.remove_absolute(HINTS_PATH)
	_finish()


func _walk_up(state: GameState, player: PlayerState, people: PeopleOverlay) -> void:
	var hermit: EntityState = Npcs.entity_of(state, &"hermit")
	stand_by(state, &"hermit")
	var near: Vector2 = player.position
	player.position = near + FAR
	await _ticks(5)
	player.position = near
	await _ticks(5)
	await _frames(2)
	var speech: SpeechBubble = people.bubbles.speech_of(hermit.id)
	var emote: EmoteBubble = people.bubbles.emote_of(hermit.id)
	_check(speech != null or emote != null, "coming near: the Hermit reacts")
	if speech == null:
		return
	var started: int = Time.get_ticks_msec()
	while is_instance_valid(speech) and not speech.visible and Time.get_ticks_msec() - started < 5000:
		await get_tree().process_frame
	_check(is_instance_valid(speech) and speech.visible and Rect2(0, 0, 480, 270).encloses(speech.get_global_rect()),
			"the remark is whole on the screen: %s" % " ".join(speech.lines))


func _gift(state: GameState, player: PlayerState, panels: PanelManager) -> bool:
	var box: DialogueBox = panels.dialogue_box
	_key(KEY_E)
	if not await _wait_panel(panels, PanelRules.DIALOGUE):
		_check(false, "E talks to the Hermit")
		return false
	await _frames(1)
	_check(box.portrait.face.texture != null and box.portrait.is_visible_in_tree(), "the Hermit's portrait")
	_check(box.portrait.get_global_rect().end.x < box.text_label.get_global_rect().position.x, "left of the text")
	_check(not box.hearts_label.text.contains("of 5 hearts"), "the hearts say nothing yet")
	_motion(box.hearts.get_global_rect().get_center().floor())
	await _frames(1)
	_check(box.hearts_label.text.contains("0 of 5 hearts"), "the mouse on them: %s" % box.hearts_label.text)
	_key(KEY_E)
	await _frames(1)
	_check(box.is_revealed(), "E shows the whole text")
	var number: int = DialogueModel.gift_number(box.view())
	_check(number > 0 and box.gift_row != null, "\"Give a gift\" on key %d" % number)
	_key(KEY_0 + number)
	await _frames(2)
	_check(box.gifts_open() and not box.choices_box.visible, "opens the strip")
	_key(KEY_ESCAPE)
	await _ticks(2)
	_check(not box.gifts_open() and panels.open_panel() == PanelRules.DIALOGUE, "Esc closes only the strip")
	_click(box.gift_row.get_global_rect().get_center().floor())
	await _frames(2)
	_check(box.gifts_open(), "a click on the row opens it again")
	var berries: PanelSlot = null
	while berries == null and box.gift_strip.page() < 5:
		for slot: PanelSlot in box.gift_strip.slots:
			if slot.is_visible_in_tree() and slot.stack != null and slot.stack.item_id == BERRIES:
				berries = slot
		if berries == null:
			var before: int = box.gift_strip.page()
			_click(box.gift_strip.more_button.get_global_rect().get_center().floor())
			await _frames(2)
			if box.gift_strip.page() == before:
				break
	_check(berries != null, "the berries are in it")
	if berries == null:
		return false
	_motion(berries.get_global_rect().get_center().floor())
	await _frames(1)
	_check(box.gift_strip.title_label.text == "Give Berries?", "their name under the mouse")
	_click(berries.get_global_rect().get_center().floor())
	await _ticks(SETTLE_TICKS)
	await _frames(1)
	_check(player.inventory.get_slot(BERRY_SLOT) == null, "a click gives them")
	_check(box.portrait.mood() == Portraits.HAPPY, "the Hermit smiles")
	_check(player.bonds[&"hermit"].friendship > 0 and box.hearts.asked, "friendship %d: %s" % [
			player.bonds[&"hermit"].friendship, box.hearts_label.text])
	_key(KEY_ESCAPE)
	await _ticks(SETTLE_TICKS)
	player.inventory.set_slot(BERRY_SLOT, ItemStack.new(BERRIES, 1))
	_key(KEY_E)
	await _wait_panel(panels, PanelRules.DIALOGUE)
	_key(KEY_SPACE)
	await _frames(1)
	_key(KEY_0 + DialogueModel.gift_number(box.view()))
	await _frames(1)
	_check(not box.gifts_open() and box.view()["gift"]["reason"] == GiftModel.GIVEN_TODAY, "one gift a day")
	return true


func _job(state: GameState, player: PlayerState, panels: PanelManager, hud: Hud) -> void:
	var box: DialogueBox = panels.dialogue_box
	await _pick(box, JOB_CHOICE)
	_check(player.dialogue_node == &"job_offer", "asks for a small job")
	_key(KEY_SPACE)
	await _frames(1)
	_key(KEY_1)
	await _ticks(SETTLE_TICKS)
	_check(Jobs.taken(state, 1).size() == 1, "key 1 takes it")
	if panels.open_panel() != PanelRules.NONE:
		_key(KEY_ESCAPE)
	await _ticks(SETTLE_TICKS)
	await _frames(2)
	_check(hud.job_tracker.visible and hud.job_tracker.quest()["objectives"][0]["count"] == 1, "the HUD shows it (1/6)")
	_check(hud.quest_ping.text().begins_with("New job: "), "message: %s" % hud.quest_ping.text())
	_key(KEY_J)
	await _frames(2)
	await _click_job(panels.quest_panel, &"job:hermit")
	_check(panels.quest_panel.selected == &"job:hermit" and panels.quest_panel.give_up_button.is_visible_in_tree(),
			"in the quest log with \"Give up\"")
	_key(KEY_J)
	player.inventory.set_slot(BERRY_SLOT, ItemStack.new(BERRIES, 6))
	await _ticks(25)
	_check(Jobs.taken(state, 1)[0]["ready"] and hud.job_tracker.quest()["objectives"][0]["text"] == "Return to Hermit",
			"six berries: ready")
	var coins: int = player.inventory.count_of(ShopDef.MONEY)
	_key(KEY_E)
	await _wait_panel(panels, PanelRules.DIALOGUE)
	_key(KEY_SPACE)
	await _frames(1)
	await _pick(box, JOB_DONE_CHOICE)
	_check(player.inventory.count_of(ShopDef.MONEY) == coins + ContentDB.job(JOB).reward_coins and not Jobs.has_any(player),
			"handed in for %d coins" % ContentDB.job(JOB).reward_coins)
	_check(box.portrait.mood() == Portraits.HAPPY, "the Hermit is happy")
	_key(KEY_ESCAPE)
	await _ticks(SETTLE_TICKS)
	var told: String = ""
	var started: int = Time.get_ticks_msec()
	while not told.begins_with("Job done") and Time.get_ticks_msec() - started < 8000:
		told = hud.quest_ping.text()
		await get_tree().process_frame
	_check(told.begins_with("Job done: 6 coins"), "message: %s" % told)
	_check(not hud.job_tracker.visible, "gone from the HUD")


func _give_up(state: GameState, player: PlayerState, panels: PanelManager, hud: Hud) -> void:
	var bond: NpcBond = Friendship.bond_of(player, &"smith")
	bond.job_id = &"smith_coal"
	bond.job_day = state.clock.day
	await _ticks(2)
	_key(KEY_J)
	await _frames(2)
	await _click_job(panels.quest_panel, &"job:smith")
	for i: int in 2:
		_click(panels.quest_panel.give_up_button.get_global_rect().get_center().floor())
		await _ticks(SETTLE_TICKS)
		await _frames(1)
		_check(Jobs.has_any(player) == (i == 0), "\"Give up\" %s" % ["asks once more", "gives the job up"][i])
	_key(KEY_J)
	await _frames(2)
	_check(not hud.job_tracker.visible, "and it is off the HUD")


func _price(state: GameState, player: PlayerState, panels: PanelManager) -> void:
	Friendship.bond_of(player, Npcs.TRADER).friendship = 100
	var trader: EntityState = Npcs.entity_of(state, Npcs.TRADER)
	trader.ai.clear()
	trader.ai[NpcSystem.KEY_WAIT] = HOLD_TICKS
	await _ticks(2)
	stand_by(state, Npcs.TRADER)
	await _ticks(2)
	await _frames(1)
	_key(KEY_E)
	await _wait_panel(panels, PanelRules.DIALOGUE)
	_key(KEY_SPACE)
	await _frames(1)
	await _pick(panels.dialogue_box, "Show me your wares.")
	if not await _wait_panel(panels, PanelRules.SHOP):
		_check(false, "the trade window opens")
		return
	await _frames(2)
	var row: Dictionary = panels.shop_panel._row_of(BANDAGE_ROW)
	_check(row["price"] < row["full_price"], "a bandage for %d instead of %d" % [row["price"], row["full_price"]])
	var coins: int = player.inventory.count_of(ShopDef.MONEY)
	_click(panels.shop_panel.button(BANDAGE_ROW, 1).get_global_rect().get_center().floor())
	await _ticks(SETTLE_TICKS)
	_check(player.inventory.count_of(ShopDef.MONEY) == coins - int(row["price"]), "and that is what it costs")
	_key(KEY_ESCAPE)
	await _ticks(SETTLE_TICKS)


func _mark(state: GameState, people: PeopleOverlay) -> void:
	var at: Vector2 = Vector2(300, 90)
	var wanted: Vector2i = people.ping_at(at).tile
	_motion(at)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_MIDDLE
		event.pressed = pressed
		get_viewport().push_input(event, true)
	await _ticks(SETTLE_TICKS)
	await _frames(1)
	_check(people.ping_board.pings.size() == 1, "the middle button marks a place")
	if people.ping_board.pings.is_empty():
		return
	var tile: Vector2i = people.ping_board.pings[0]["tile"]
	_check(state.players[1].last_ping_tick >= 0 and tile.distance_squared_to(wanted) <= 2, "%s, asked for %s" % [tile, wanted])
	_check(people.ping_view.marks.size() == 1 and not people.ping_view.marks[0]["off"], "seen on the screen")


func _hint(panels: PanelManager, people: PeopleOverlay) -> void:
	var pause_menu: PauseMenu = _main.get("pause_menu") as PauseMenu
	var hints: HintView = people.hints
	_check(not hints.enabled, "no hints in a world that is not saved")
	hints.start("check_1", 1)
	hints.guide.shown = HintRules.FRIENDS
	await _frames(2)
	_check(hints.panel.visible, "a hint: %s" % hints.text_label.text.replace("\n", " "))
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not hints.panel.visible and not pause_menu.is_open(), "Esc closes the hint only")
	_check(HintStore.load_seen("check_1").has(HintRules.FRIENDS), "it will not come again")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(pause_menu.is_open() and panels.open_panel() == PanelRules.NONE, "the next Esc opens the menu")


## Presses the number key of the choice with `text`.
func _pick(box: DialogueBox, text: String) -> void:
	var key: int = _choice_key(box, text)
	_check(key >= 0, "\"%s\" offered" % text)
	if key >= 0:
		_key(KEY_1 + key)
	await _ticks(SETTLE_TICKS)
	await _frames(1)


func _click_job(log_panel: QuestLogPanel, key: StringName) -> void:
	var row: int = log_panel.row_of(key)
	if row < 0:
		_check(false, "%s listed" % key)
		return
	var rect: Rect2 = log_panel.list.get_item_rect(row)
	_click((log_panel.list.get_global_rect().position + rect.get_center()).floor())
	await _frames(1)
