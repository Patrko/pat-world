extends TestCase
## The daily jobs (SPEC 11.8): the draw, taking, progress of every kind, handing in.

var f: NpcFixture


func before_each() -> void:
	f = NpcFixture.new()
	f.freeze_npcs()


## Makes `job` the smith's / giver's job of today.
func _offer(job: StringName) -> StringName:
	var giver: StringName = ContentDB.job(job).giver
	f.state.npcs[giver].job_id = job
	f.state.npcs[giver].job_day = f.state.clock.day
	return giver


func _process(event: StringName, data: Dictionary, times: int = 1) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for i: int in times:
		events.append(GameEvent.new(event, data, 1))
	return QuestSystem.process(f.state, events)


func test_one_job_a_day_for_each_npc() -> void:
	Jobs.draw_daily(f.state)
	var first: Dictionary = {}
	for npc_id: StringName in f.state.npcs:
		var npc: NpcState = f.state.npcs[npc_id]
		first[npc_id] = npc.job_id
		assert_eq(ContentDB.job(npc.job_id).giver, npc_id, "its own job")
	Jobs.draw_daily(f.state)
	for npc_id: StringName in first:
		assert_eq(f.state.npcs[npc_id].job_id, first[npc_id], "the same all day")
	for day: int in range(2, 12):
		var before: StringName = f.state.npcs[&"smith"].job_id
		f.state.clock.day = day
		Jobs.draw_daily(f.state)
		assert_ne(f.state.npcs[&"smith"].job_id, before, "another one the next day")
	var other: NpcFixture = NpcFixture.new()
	Jobs.draw_daily(other.state)
	assert_eq(other.state.npcs[&"smith"].job_id, first[&"smith"], "deterministic")


func test_deliver_job_through_the_dialogue() -> void:
	_offer(&"smith_coal")
	f.talk(&"smith")
	f.choose("Any small job today?")
	assert_true(str(Dialogue.current(f.state, 1)["text"]).contains("Six lumps of coal"), "the text of the job")
	var events: Array[GameEvent] = f.choose("I'll do it.")
	assert_eq(NpcFixture.of_type(events, &"job_taken")[0].data, {"npc_id": &"smith", "job": &"smith_coal"})
	f.player.inventory.add(&"coal", 4)
	events = f.step()
	assert_eq(NpcFixture.of_type(events, &"job_progress")[0].data, {"npc_id": &"smith", "job": &"smith_coal", "value": 4,
			"count": 6})
	f.talk(&"smith")
	assert_false(f.offered_texts().has("Any small job today?"), "one at a time")
	f.choose("About that small job...")
	assert_true(str(Dialogue.current(f.state, 1)["text"]).ends_with("(4/6)"))
	f.player.inventory.add(&"coal", 3)
	assert_eq(NpcFixture.of_type(f.step(), &"job_ready").size(), 1)
	assert_eq(Jobs.taken(f.state, 1)[0]["ready"], true)
	f.talk(&"smith")
	var xp: int = f.player.xp
	events = f.choose("The small job is done.")
	var def: JobDef = ContentDB.job(&"smith_coal")
	assert_eq(NpcFixture.of_type(events, &"job_completed")[0].data, {"npc_id": &"smith", "job": &"smith_coal",
			"coins": def.reward_coins, "xp": def.reward_xp, "items": {&"coin": def.reward_coins}})
	assert_eq([f.player.inventory.count_of(&"coal"), f.player.inventory.count_of(&"coin"), f.player.xp - xp],
			[1, def.reward_coins, def.reward_xp])
	assert_eq(Friendship.points(f.player, &"smith"), def.friendship)
	assert_true(str(Dialogue.current(f.state, 1)["text"]).contains("Listen to it roar"), "its thanks")
	f.choose("Any time.")
	assert_false(f.offered_texts().has("Any small job today?"), "one a day")
	f.state.clock.day += 1
	_offer(&"smith_stone")
	assert_true(f.offered_texts().has("Any small job today?"), "tomorrow again")


func test_progress_of_every_kind() -> void:
	var cases: Array = [
		[&"smith_bats", &"enemy_killed", {"def_id": &"cave_bat", "killer": 1}, 3],
		[&"farmer_carrots", &"items_gained", {"items": {&"carrot": 2}, "source": "harvest"}, 2],
		[&"farmer_fence", &"structure_placed", {"id": &"fence", "tile": Vector2i.ZERO}, 4],
		[&"farmer_chicken", &"animal_tamed", {"animal_id": &"chicken"}, 1],
	]
	for case: Array in cases:
		f.player.bonds.clear()
		var giver: StringName = _offer(case[0])
		assert_eq(Jobs.take_check(f.state, 1, giver), "", case[0])
		Jobs.take(f.state, 1, giver)
		var times: int = case[3]
		if times > 1:
			_process(case[1], case[2], times - 1)
			assert_eq(Jobs.status(f.state, f.player, giver), Jobs.STATUS_ACTIVE, case[0])
			assert_eq(Jobs.turn_in_check(f.state, 1, giver), "job not finished")
		_process(case[1], case[2])
		assert_eq(Jobs.status(f.state, f.player, giver), Jobs.STATUS_READY, case[0])


func test_catch_and_cook() -> void:
	f = NpcFixture.new(1, false, true)
	_offer(&"fisher_supper")
	Jobs.take(f.state, 1, &"fisher")
	_process(&"fish_caught", {"item_id": &"raw_salmon"})
	assert_eq(f.player.bonds[&"fisher"].job_progress, 0, "another fish")
	_process(&"fish_caught", {"item_id": &"raw_fish"}, 5)
	assert_eq(f.player.bonds[&"fisher"].job_progress, 3, "no more than wanted")
	# Cooking counts the items a recipe makes.
	var bond: NpcBond = f.player.bonds[&"fisher"]
	bond.job_id = &"fisher_cook"
	bond.job_progress = 0
	_process(&"item_crafted", {"recipe_id": &"cooked_meat", "times": 2})
	assert_eq(bond.job_progress, 0, "something else")


func test_giving_a_job_up() -> void:
	_offer(&"hermit_slimes")
	f.talk(&"hermit")
	f.choose("Any small job today?")
	f.choose("I'll do it.")
	f.talk(&"hermit")
	f.choose("About that small job...")
	var events: Array[GameEvent] = f.choose("I can't do it. Sorry.")
	assert_eq(NpcFixture.of_type(events, &"job_dropped").size(), 1)
	assert_eq([Jobs.has_any(f.player), Jobs.status(f.state, f.player, &"hermit")], [false, Jobs.STATUS_NONE],
			"gone for today")


func test_a_job_has_no_deadline_and_is_per_player() -> void:
	_offer(&"hermit_slimes")
	Jobs.take(f.state, 1, &"hermit")
	var friend: PlayerState = MapFixture.add_player(f.state, f.player.position, 2)
	assert_eq(Jobs.status(f.state, friend, &"hermit"), Jobs.STATUS_AVAILABLE, "for the friend too")
	f.state.clock.day += 5
	Jobs.draw_daily(f.state)
	_process(&"enemy_killed", {"def_id": &"slime", "killer": 1}, 3)
	assert_eq(Jobs.status(f.state, f.player, &"hermit"), Jobs.STATUS_READY)
	assert_eq(friend.bonds.size(), 0)


func test_jobs_only_where_they_can_be_done() -> void:
	for job_id: StringName in ContentDB.job_ids():
		var def: JobDef = ContentDB.job(job_id)
		if not def.place.is_empty():
			assert_ne(def.giver, def.place, "a job at home needs no place")
	var old_save: PlayerState = PlayerState.from_dict({"id": 1})
	assert_eq(Jobs.status(f.state, old_save, &"nobody"), Jobs.STATUS_NONE)


func test_a_peaceful_world_asks_for_no_fights() -> void:
	f.state.world.events.difficulty = Difficulty.PEACEFUL
	for day: int in range(2, 40):
		f.state.clock.day = day
		Jobs.draw_daily(f.state)
		for npc_id: StringName in f.state.npcs:
			var objective: Dictionary = ContentDB.job(f.state.npcs[npc_id].job_id).objective
			assert_ne(QuestDef.objective_type(objective), QuestDef.OBJ_KILL, String(npc_id))


func test_a_fight_job_and_quest_end_when_the_world_becomes_peaceful() -> void:
	var giver: StringName = _offer(&"smith_bones")
	Jobs.take(f.state, 1, giver)
	f.player.quests.active[&"hermit_slimes"] = PackedInt32Array([1])
	f.player.quests.active[&"hermit_troll"] = PackedInt32Array([0])
	f.step()
	assert_eq(Jobs.status(f.state, f.player, giver), Jobs.STATUS_ACTIVE)
	f.state.world.events.difficulty = Difficulty.PEACEFUL
	f.step()
	assert_eq(Jobs.status(f.state, f.player, giver), Jobs.STATUS_READY)
	assert_eq(f.player.quests.active[&"hermit_slimes"], PackedInt32Array([5]), "nobody to squash")
	assert_eq(f.player.quests.active[&"hermit_troll"], PackedInt32Array([0]), "the troll is still in its lair")
