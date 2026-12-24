extends TestCase
## The content of the NPCs' lives (SPEC 11.8): remarks, jobs, schedules, gifts, presents,
## and what every dialogue needs for them.

const DWELLERS: Array[StringName] = [&"hermit", &"smith", &"farmer", &"ranger", &"alchemist", &"fisher"]


func test_remarks() -> void:
	var texts: Dictionary = {}
	for npc_id: StringName in ContentDB.npc_ids():
		var def: BarkDef = ContentDB.bark(npc_id)
		if not assert_not_null(def, "%s has remarks" % npc_id):
			continue
		assert_true(def.lines.size() >= 14, "%s: %d remarks" % [npc_id, def.lines.size()])
		var always: int = 0
		for line: Dictionary in def.lines:
			var text: String = DialogueDef.text_of(line)
			assert_false(texts.has(text), "said by two: %s" % text)
			texts[text] = true
			always += 1 if DialogueDef.conditions_of(line).is_empty() else 0
		assert_true(always >= 3, "%s always has something to say" % npc_id)


func test_jobs() -> void:
	for npc_id: StringName in ContentDB.npc_ids():
		var jobs: Array[JobDef] = ContentDB.jobs_of(npc_id)
		assert_true(jobs.size() >= 3, "%s has %d jobs" % [npc_id, jobs.size()])
		for def: JobDef in jobs:
			assert_true(def.reward_coins <= 20 and def.reward_xp <= 50, "%s is a small job" % def.id)


func test_schedules_and_presents() -> void:
	for npc_id: StringName in DWELLERS:
		var def: NpcDef = ContentDB.npc(npc_id)
		assert_true(def.work_spots.size() >= 2 and def.work_spots.size() <= 3, "%s has 2-3 work spots" % npc_id)
		assert_eq(NpcDef.entry_do(def.schedule.back()), NpcDef.DO_INSIDE, "%s sleeps at night" % npc_id)
	for npc_id: StringName in ContentDB.npc_ids():
		var def: NpcDef = ContentDB.npc(npc_id)
		assert_true(def.likes.size() >= 3 and not def.dislikes.is_empty(), "%s has a taste" % npc_id)
		assert_eq(def.presents.map(NpcDef.present_hearts), [3, 5], "%s gives presents" % npc_id)


func test_every_dialogue_has_the_life_nodes() -> void:
	for npc_id: StringName in ContentDB.npc_ids():
		var dialogue: DialogueDef = ContentDB.dialogue(ContentDB.npc(npc_id).dialogue)
		for node_id: StringName in [&"chat", &"job_offer", &"job_progress", &"job_done", &"gift_liked", &"gift_okay",
				&"gift_disliked"]:
			assert_true(dialogue.has_node(node_id), "%s: %s" % [npc_id, node_id])
		assert_true(DialogueDef.variants_of(dialogue.node(&"chat")).size() >= 4, "%s: small talk changes" % npc_id)
		var present_texts: int = 0
		for variant: Dictionary in DialogueDef.variants_of(dialogue.node(dialogue.start)):
			for cond: Dictionary in DialogueDef.conditions_of(variant):
				present_texts += 1 if DialogueDef.type_of(cond) == DialogueDef.CONDITION_PRESENT else 0
		assert_eq(present_texts, 2, "%s: words for both presents" % npc_id)


func test_at_most_8_choices() -> void:
	# The keys 1-8 pick a choice: count the most that can be offered at once, one per quest
	# chain state, for a player who knows everybody.
	var f: NpcFixture = NpcFixture.new(1, true, true)
	Jobs.draw_daily(f.state)
	for npc_id: StringName in ContentDB.npc_ids():
		f.player.found_npcs[npc_id] = true
	f.state.world.defeated_bosses[&"forest_troll"] = true
	f.freeze_npcs()
	for npc_id: StringName in DWELLERS:
		f.talk(npc_id)
		assert_true(f.offered_texts().size() <= 8, "%s: %s" % [npc_id, f.offered_texts()])


func test_rejects_broken_life_content() -> void:
	var bark: BarkDef = BarkDef.new()
	bark.id = &"hermit"
	bark.lines = [{"id": &"a", "text": "Hi."}, {"id": &"a", "text": ""},
			{"id": &"b", "text": "x", "conditions": [{"type": &"time", "from": 30, "to": 5}, {"type": &"friendship", "min": 9}]}]
	assert_eq(bark.validate(), PackedStringArray(["line \"a\": duplicate id", "line \"a\": text is empty or longer than 72",
			"line \"b\": time needs \"from\" in 0..23", "line \"b\": friendship needs \"npc\"",
			"line \"b\": friendship needs \"min\" in 1..5"]))
	var job: JobDef = JobDef.new()
	job.id = &"x"
	job.giver = &"hermit"
	job.title = "X"
	job.text = "x"
	job.progress_text = "x"
	job.objective = {"type": &"reach", "target": &"lair"}
	job.place = &"moon"
	assert_eq(job.validate(), PackedStringArray(["done_text is empty", "a job cannot be a reach objective",
			"reward_coins 0 < 1", "unknown place \"moon\""]))
	var npc: NpcDef = NpcDef.new()
	npc.id = &"x"
	npc.display_name = "X"
	npc.sheet = &"x"
	npc.dialogue = &"x"
	npc.work_spots = [{"offset": Vector2i(20, 0), "facing": Vector2i(1, 1), "act": &""}]
	npc.schedule = [{"hour": 8, "do": &"work", "spots": [3]}, {"hour": 8, "do": &"dance"}]
	npc.likes = [&"wood"]
	npc.dislikes = [&"wood"]
	npc.presents = [{"hearts": 6}]
	assert_eq(npc.validate().size(), 9, "\n".join(npc.validate()))
