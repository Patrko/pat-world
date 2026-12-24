extends TestCase
## The jobs a player has taken, on screen (SPEC 11.8): the quest log's part "Jobs today" with
## "Give up", the HUD's job rows and the short messages about them.

var _fx: NpcFixture


func before_each() -> void:
	_fx = NpcFixture.new()
	_fx.freeze_npcs()


## A job of `npc_id` with progress `value` for player 1; returns its def.
func _take(npc_id: StringName, value: int = 0) -> JobDef:
	var def: JobDef = ContentDB.jobs_of(npc_id)[0]
	var bond: NpcBond = Friendship.bond_of(_fx.player, npc_id)
	bond.job_id = def.id
	bond.job_day = _fx.state.clock.day
	bond.job_progress = value
	return def


func _need(def: JobDef) -> int:
	return QuestDef.objective_count(def.objective)


func test_a_job_reads_like_a_quest() -> void:
	assert_eq(JobsModel.entries(_fx.state, 1), [] as Array[Dictionary])
	var def: JobDef = _take(&"smith", 1)
	var entry: Dictionary = JobsModel.entries(_fx.state, 1)[0]
	assert_eq(entry["quest_id"], &"job:smith")
	assert_eq(JobsModel.npc_of(entry["quest_id"]), &"smith")
	assert_eq(JobsModel.npc_of(&"hermit_firewood"), &"", "a quest")
	assert_eq(entry["title"], def.title)
	assert_eq(entry["giver"], "Smith")
	assert_eq(entry["objectives"][0]["count"], 1)
	assert_eq(entry["objectives"][0]["need"], _need(def))
	assert_eq(entry["rewards"]["xp"], def.reward_xp)
	assert_eq(entry["rewards"]["items"][0]["item_id"], ShopDef.MONEY, "coins first")
	assert_eq(entry["return_text"], "")


func test_ready_jobs_come_first() -> void:
	_take(&"smith")
	_take(&"farmer")
	var last: StringName = JobsModel.entries(_fx.state, 1)[1]["npc_id"]
	_take(last, 99)
	var entries: Array[Dictionary] = JobsModel.entries(_fx.state, 1)
	assert_eq(entries[0]["npc_id"], last)
	assert_true(entries[0]["ready"])
	assert_eq(entries[0]["return_text"], "Return to %s" % JobsModel.npc_name(last))


func test_hud_rows() -> void:
	assert_eq(JobsModel.tracker(_fx.state, 1), {}, "no job: hidden")
	var def: JobDef = _take(&"smith", 1)
	var shown: Dictionary = JobsModel.tracker(_fx.state, 1)
	assert_eq(shown["objectives"].size(), 1)
	assert_eq(shown["objectives"][0]["text"], "Smith: " + QuestLogModel.objective_text(def.objective))
	assert_eq(shown["objectives"][0]["need"], _need(def))
	_take(&"smith", 99)
	assert_eq(JobsModel.tracker(_fx.state, 1)["objectives"][0]["text"], "Return to Smith")
	for npc_id: StringName in [&"farmer", &"hermit", &"ranger", &"fisher"]:
		_take(npc_id)
	var rows: Array = JobsModel.tracker(_fx.state, 1)["objectives"]
	assert_eq(rows.size(), JobsModel.TRACKER_ROWS + 1)
	assert_eq(rows[-1]["text"], "and 2 more")


func test_quest_log_shows_and_gives_up_a_job() -> void:
	var panel: QuestLogPanel = QuestLogPanel.new()
	var sent: Array[Command] = []
	panel.command_requested.connect(func(cmd: Command) -> void: sent.append(cmd))
	panel.bind(_fx.state)
	assert_eq(panel.selected, &"", "no quest and no job")
	var def: JobDef = _take(&"smith", 1)
	panel.bind(_fx.state)
	assert_eq(panel.selected, &"job:smith", "the only thing to show")
	assert_true(panel.row_of(&"job:smith") > 0, "below its heading")
	assert_eq(panel.title_label.text.replace("\n", " "), def.title)
	assert_true(panel.portrait.visible)
	assert_true(panel.give_up_button.visible)
	assert_false(panel.track_button.visible)
	panel.give_up_button.pressed.emit()
	assert_true(sent.is_empty(), "asks once more")
	assert_eq(panel.give_up_button.text, QuestLogPanel.GIVE_UP_SURE)
	panel.give_up_button.pressed.emit()
	assert_eq(sent.size(), 1)
	var events: Array[GameEvent] = _fx.run(sent[0])
	assert_eq(NpcFixture.of_type(events, &"job_dropped").size(), 1)
	assert_eq(Jobs.taken(_fx.state, 1).size(), 0)
	panel.bind(_fx.state)
	assert_eq(panel.selected, &"")
	assert_false(panel.give_up_button.visible)
	assert_ne(NpcFixture.rejection(_fx.run(DropJobCommand.new(&"smith"))), "", "nothing left to give up")
	assert_ne(NpcFixture.rejection(_fx.run(DropJobCommand.new(&"nobody"))), "")
	panel.free()


func test_a_quest_has_no_give_up() -> void:
	_fx.player.quests.active[&"hermit_firewood"] = PackedInt32Array([0])
	_take(&"smith")
	var panel: QuestLogPanel = QuestLogPanel.new()
	panel.bind(_fx.state)
	assert_eq(panel.selected, &"hermit_firewood", "quests before jobs")
	assert_false(panel.give_up_button.visible or panel.portrait.visible)
	assert_true(panel.track_button.visible)
	panel.free()


func test_news_one_after_the_other() -> void:
	var news: JobNews = JobNews.new()
	var def: JobDef = ContentDB.jobs_of(&"smith")[0]
	assert_eq(news.take(), "")
	news.taken(1, &"smith", def.id)
	news.taken(2, &"smith", def.id)
	assert_eq(news.take(), "New job: %s" % def.title)
	assert_eq(news.take(), "", "a friend's job is no news")
	news.completed(1, &"smith", def.id, 15, {ShopDef.MONEY: 25})
	assert_eq(news.take(), "Job done: 25 coins, 15 XP")


func test_progress_does_not_flood() -> void:
	var news: JobNews = JobNews.new()
	var def: JobDef = ContentDB.jobs_of(&"smith")[0]
	var need: int = _need(def)
	for value: int in range(1, need):
		news.progress(1, &"smith", def.id, value, need)
		news.advance(0.05)
		assert_eq(news.take(), "", "waits for more")
	news.advance(JobNews.PROGRESS_WAIT_SECONDS)
	assert_eq(news.take(), "%s %d/%d" % [QuestLogModel.objective_text(def.objective), need - 1, need], "only the newest")
	assert_eq(news.take(), "")
	news.progress(1, &"smith", def.id, 1, need)
	news.ready(1, &"smith", def.id)
	news.advance(5.0)
	assert_eq(news.take(), "%s: return to Smith" % def.title)
	assert_eq(news.take(), "", "ready instead of the count")
