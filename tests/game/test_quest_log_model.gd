extends TestCase
## Quest log, tracker and quest toasts (task 19a): QuestLogModel (sorting, objective
## texts and counts, the "Return to" marker, rewards, the tracker's quest, toast and ping
## lines) and the QuestLogPanel / QuestTracker views.

var _fx: NpcFixture
var _quests: QuestState


func before_each() -> void:
	_fx = NpcFixture.new()
	_fx.freeze_npcs()
	_quests = _fx.player.quests


func _ids(rows: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for e: Dictionary in rows:
		out.append(e["quest_id"])
	return out


func _stage_log() -> void:
	_quests.completed[&"hermit_firewood"] = true
	_quests.completed[&"hermit_slimes"] = true
	_quests.active[&"hermit_shelter"] = PackedInt32Array([1, 0])
	_quests.active[&"smith_ore"] = PackedInt32Array([10]) # ready
	_quests.active[&"farmer_harvest"] = PackedInt32Array([4])


func test_active_ready_first_then_by_title_and_completed_by_title() -> void:
	_stage_log()
	var log_entries: Dictionary = QuestLogModel.entries(_fx.state, 1)
	assert_eq(_ids(log_entries["active"]), [&"smith_ore", &"farmer_harvest", &"hermit_shelter"] as Array[StringName],
			"Ore for the Forge (ready), then A Helping Hand, A Safe Bed by title")
	assert_eq(_ids(log_entries["completed"]), [&"hermit_firewood", &"hermit_slimes"] as Array[StringName],
			"Firewood, Slime Trouble")
	assert_eq(QuestLogModel.entries(_fx.state, 9), {"active": [], "completed": []}, "unknown player")


func test_entry_has_giver_objectives_and_ready_marker() -> void:
	_stage_log()
	var shelter: Dictionary = QuestLogModel.entry(_fx.state, _fx.player, &"hermit_shelter")
	assert_eq(shelter["title"], "A Safe Bed")
	assert_eq(shelter["giver"], "Hermit")
	assert_false(shelter["ready"])
	assert_eq(shelter["return_text"], "", "not ready: no marker")
	assert_eq(shelter["objectives"], [
		{"text": "Build a Bed", "count": 1, "need": 1, "done": true},
		{"text": "Build a Door", "count": 0, "need": 1, "done": false},
	])
	var ore: Dictionary = QuestLogModel.entry(_fx.state, _fx.player, &"smith_ore")
	assert_true(ore["ready"])
	assert_eq(ore["return_text"], "Return to Smith")
	assert_eq(ore["objectives"][0], {"text": "Bring Copper Ore", "count": 10, "need": 10, "done": true})
	var done: Dictionary = QuestLogModel.entry(_fx.state, _fx.player, &"hermit_firewood")
	assert_true(done["done"])
	assert_true(done["objectives"][0]["done"], "a done quest shows its objectives complete")
	assert_eq(QuestLogModel.entry(_fx.state, _fx.player, &"no_such_quest"), {})


func test_objective_texts() -> void:
	var cases: Dictionary = {
		"Gather Wheat": {"type": &"gather", "target": &"wheat", "count": 10},
		"Defeat Wolves": {"type": &"kill", "target": &"wolf", "count": 4},
		"Defeat the Forest Troll": {"type": &"kill", "target": &"forest_troll", "count": 1},
		"Build a Bed": {"type": &"build", "target": &"bed", "count": 1},
		"Build Walls": {"type": &"build", "target": &"wall", "count": 6},
		"Bring Wolf Pelt": {"type": &"deliver", "target": &"wolf_pelt", "count": 2},
		"Find the troll's lair": {"type": &"reach", "target": &"lair", "count": 1},
		"Visit the Smith": {"type": &"reach", "target": &"smith", "count": 1},
	}
	for expected: String in cases:
		assert_eq(QuestLogModel.objective_text(cases[expected]), expected)
	for quest_id: StringName in ContentDB.quest_ids():
		for objective: Dictionary in ContentDB.quest(quest_id).objectives:
			var text: String = QuestLogModel.objective_text(objective)
			assert_false(text.is_empty() or text.contains("_"), "%s: '%s'" % [quest_id, text])


func test_plurals_and_articles() -> void:
	var cases: Dictionary = {
		"Wolf": "Wolves", "Cave Bat": "Cave Bats", "Torch": "Torches", "Berry": "Berries",
		"Slime": "Slimes", "Knife": "Knives", "Box": "Boxes", "Key": "Keys", "Goblin": "Goblins",
	}
	for word: String in cases:
		assert_eq(QuestLogModel.plural(word), cases[word])
	assert_eq(QuestLogModel.plural(""), "")
	assert_eq(QuestLogModel.article("Iron Door"), "an")
	assert_eq(QuestLogModel.article("Bed"), "a")


func test_rewards_and_texts() -> void:
	var reward: Dictionary = QuestLogModel.rewards(ContentDB.quest(&"hermit_firewood"))
	assert_eq(reward["xp"], 30)
	assert_eq(reward["items"], [
		{"item_id": &"coin", "name": "Coin", "icon": &"coin", "count": 5},
		{"item_id": &"cooked_meat", "name": "Cooked Meat", "icon": ContentDB.item(&"cooked_meat").icon, "count": 3},
	], "by item id")
	assert_eq(QuestLogModel.reward_text(reward), "30 XP, 5 Coin, 3 Cooked Meat")
	assert_eq(QuestLogModel.rewards(ContentDB.quest(&"smith_ore"))["recipes"], ["Iron Shield"], "recipe names")
	assert_eq(QuestLogModel.return_text(ContentDB.quest(&"farmer_harvest")), "Return to Farmer")


func test_tracker_shows_the_tracked_quest_else_the_first_active() -> void:
	assert_eq(QuestLogModel.tracker_quest(_fx.state, 1), {}, "no quest: hidden")
	_stage_log()
	assert_eq(QuestLogModel.tracker_quest_id(_fx.player), &"farmer_harvest", "first active by id")
	_quests.tracked = &"smith_ore"
	var shown: Dictionary = QuestLogModel.tracker_quest(_fx.state, 1)
	assert_eq(shown["title"], "Ore for the Forge")
	assert_eq(shown["objectives"], [
		{"text": "Bring Copper Ore", "count": 10, "need": 10},
		{"text": "Return to Smith", "count": 0, "need": 1},
	], "ready: the return line")
	_quests.tracked = &"hermit_firewood"
	assert_eq(QuestLogModel.tracker_quest_id(_fx.player), &"farmer_harvest", "a done quest is not tracked")
	assert_eq(QuestLogModel.tracker_quest(_fx.state, 5), {}, "unknown player")


func test_selection_falls_back() -> void:
	_stage_log()
	var log_entries: Dictionary = QuestLogModel.entries(_fx.state, 1)
	assert_eq(QuestLogModel.selection(log_entries, &"hermit_slimes"), &"hermit_slimes", "kept when listed")
	assert_eq(QuestLogModel.selection(log_entries, &"gone"), &"smith_ore", "first active")
	_quests.tracked = &"farmer_harvest"
	log_entries = QuestLogModel.entries(_fx.state, 1)
	assert_eq(QuestLogModel.selection(log_entries, &""), &"farmer_harvest", "the tracked one")
	assert_eq(QuestLogModel.selection({"active": [], "completed": []}, &"x"), &"")


func test_toast_and_ping_lines() -> void:
	var lines: Array[Dictionary] = QuestLogModel.completed_lines(&"smith_ore", 60, {&"coin": 15}, [&"iron_shield"])
	assert_eq(lines, [
		{"text": "Quest complete!", "style": HudModel.STYLE_HIGHLIGHT},
		{"text": "Ore for the Forge", "style": HudModel.STYLE_NORMAL},
		{"text": "+60 XP", "style": HudModel.STYLE_MUTED},
		{"text": "15 Coin", "style": HudModel.STYLE_NORMAL},
		{"text": "New recipe: Iron Shield", "style": HudModel.STYLE_NORMAL},
	])
	assert_eq(QuestLogModel.completed_lines(&"hermit_firewood", 0, {}, []).size(), 2, "heading and title only")
	assert_eq(QuestLogModel.progress_ping(&"hermit_wolves", 0, 3, 4), "Defeat Wolves 3/4")
	assert_eq(QuestLogModel.progress_ping(&"hermit_lair", 0, 1, 1), "Find the troll's lair: done")
	assert_eq(QuestLogModel.progress_ping(&"hermit_wolves", 7, 1, 1), "", "no such objective")
	assert_eq(QuestLogModel.ready_ping(&"hermit_wolves"), "Wolves at Dusk: return to Hermit")
	assert_eq(QuestLogModel.ready_ping(&"nope"), "")


func test_panel_lists_details_and_tracks() -> void:
	_stage_log()
	var panel: QuestLogPanel = QuestLogPanel.new()
	var sent: Array[Command] = []
	panel.command_requested.connect(func(cmd: Command) -> void: sent.append(cmd))
	panel.bind(_fx.state)
	# 3 active, "Jobs today" with none, the "Completed" heading, 2 completed.
	assert_eq(panel.list.item_count, 8)
	assert_eq(panel.list.get_item_text(3), JobsModel.HEADING)
	assert_eq(panel.list.get_item_text(5), QuestLogPanel.COMPLETED_HEADING)
	assert_false(panel.list.is_item_selectable(5), "the heading is not a quest")
	assert_eq(panel.list.get_item_icon(0), QuestLogPanel.READY_ICON, "ready marker")
	assert_eq(panel.selected, &"smith_ore", "first active selected")
	assert_eq(panel.return_label.text, "Return to Smith")
	assert_true(panel.track_button.visible and not panel.track_button.disabled)
	panel.track_button.pressed.emit()
	assert_eq(sent.size(), 1)
	if sent.size() == 1 and assert_true(sent[0] is TrackQuestCommand):
		assert_eq((sent[0] as TrackQuestCommand).quest_id, &"smith_ore")
		_fx.run(sent[0])
	panel.bind(_fx.state)
	assert_true(panel.track_button.disabled, "tracked")
	assert_eq(panel.track_button.text, QuestLogPanel.TRACKED_TEXT)
	panel.select(&"hermit_firewood")
	assert_false(panel.track_button.visible, "a done quest has no Track button")
	assert_false(panel.return_label.visible)
	panel.free()


func test_long_titles_wrap_in_the_log_and_the_tracker() -> void:
	var font: Font = TextWrap.theme_font()
	var size: int = TextWrap.theme_font_size()
	var tracker: QuestTracker = QuestTracker.new()
	tracker.set_quest({"title": "The Very Long Quest Title That Never Seems To End At All",
			"objectives": [{"text": "Defeat every single one of the Forest Trolls on the island", "count": 1,
			"need": 9}]})
	var title: Label = tracker.get_node(^"Rows/Title") as Label
	assert_true(title.text.contains("\n"), "title wraps")
	for line: String in title.text.split("\n"):
		assert_true(TextWrap.text_width(line, font, size) <= QuestTracker.MAX_TEXT_WIDTH)
	assert_true(tracker.get_combined_minimum_size().x <= QuestTracker.MAX_TEXT_WIDTH + 12, "stays narrow")
	tracker.free()
