extends TestCase
## Quests (task 18): every objective type, prerequisites, readiness, tracking, rewards
## (XP, items with overflow, recipe unlocks) and the quest state in saves.

var f: NpcFixture
var p: PlayerState


func before_each() -> void:
	f = NpcFixture.new()
	f.freeze_npcs()
	p = f.player


## Starts `quest_id` directly (prerequisites marked done first).
func _start(quest_id: StringName) -> Array[GameEvent]:
	for prerequisite: StringName in ContentDB.quest(quest_id).prerequisites:
		p.quests.completed[prerequisite] = true
	assert_eq(Quests.start_check(f.state, 1, quest_id), "", "%s can start" % quest_id)
	return Quests.start(f.state, 1, quest_id)


func _process(events: Array[GameEvent]) -> Array[GameEvent]:
	return QuestSystem.process(f.state, events)


func _progress(quest_id: StringName) -> Array:
	return Array(Quests.progress_of(p, quest_id))


func test_gather_counts_gathering_and_harvest_only() -> void:
	_start(&"farmer_harvest") # gather 10 wheat
	var gather: GameEvent = GameEvent.new(&"items_gained", {"items": {&"wheat": 3, &"wheat_seeds": 2}, "source": "gather"}, 1)
	var out: Array[GameEvent] = _process([gather])
	assert_eq(_progress(&"farmer_harvest"), [3])
	var progress: Array[GameEvent] = NpcFixture.of_type(out, &"quest_progress")
	if assert_eq(progress.size(), 1):
		assert_eq(progress[0].data, {"quest": &"farmer_harvest", "objective": 0, "value": 3, "count": 10})
		assert_eq(progress[0].player_id, 1)
	for source: String in ["pickup", "craft", "trade", "quest", "dialogue"]:
		_process([GameEvent.new(&"items_gained", {"items": {&"wheat": 5}, "source": source}, 1)])
	assert_eq(_progress(&"farmer_harvest"), [3], "pickups, crafting, trades and rewards do not count")
	_process([GameEvent.new(&"items_gained", {"items": {&"wheat": 5}, "source": "gather"}, 2)])
	assert_eq(_progress(&"farmer_harvest"), [3], "another player's gathering does not count")
	out = _process([GameEvent.new(&"items_gained", {"items": {"wheat": 9}, "source": "harvest"}, 1)])
	assert_eq(_progress(&"farmer_harvest"), [10], "harvest counts, capped at the count")
	assert_eq(NpcFixture.of_type(out, &"quest_ready").size(), 1, "ready")
	assert_eq(Quests.status(p, &"farmer_harvest"), Quests.STATUS_READY)
	out = _process([gather])
	assert_true(out.is_empty(), "nothing more once full")


func test_gather_through_real_commands() -> void:
	_start(&"farmer_harvest")
	var tile: Vector2i = Vector2i(11, 9) + Vector2i(0, 2) # in front of the player (facing down)
	f.player.facing = Vector2i.DOWN
	f.state.world.tile_overrides[tile] = Terrain.TILLED_WET
	f.state.world.crops[tile] = WorldState.make_crop_entry(&"wheat", ContentDB.crop(&"wheat").final_stage(), 0, false)
	var events: Array[GameEvent] = f.run(HarvestCommand.new(tile))
	assert_eq(NpcFixture.rejection(events), "")
	var gained: int = 0
	for e: GameEvent in NpcFixture.of_type(events, &"items_gained"):
		gained += SerialUtil.to_int(SerialUtil.to_dict(e.data["items"]).get(&"wheat"), 0)
	assert_true(gained > 0, "harvested wheat")
	assert_eq(_progress(&"farmer_harvest"), [gained], "counted in the same step")


func test_kill_counts_the_killers_kills_of_that_kind() -> void:
	_start(&"hermit_slimes") # kill 5 slimes
	_process([GameEvent.new(&"enemy_killed", {"def_id": &"slime", "killer": 1}, 1)])
	_process([GameEvent.new(&"enemy_killed", {"def_id": &"wolf", "killer": 1}, 1)])
	_process([GameEvent.new(&"enemy_killed", {"def_id": &"slime", "killer": 0}, 0)])
	_process([GameEvent.new(&"enemy_killed", {"def_id": &"slime", "killer": 2}, 2)])
	assert_eq(_progress(&"hermit_slimes"), [1], "only player 1's slime kills")
	# A real kill through Combat.kill_enemy.
	var slime: EntityState = Enemies.spawn(f.state, &"slime", f.player.position + Vector2(40, 0))
	var events: Array[GameEvent] = Combat.kill_enemy(f.state, slime, 1)
	_process(events)
	assert_eq(_progress(&"hermit_slimes"), [2])


func test_build_counts_placed_structures() -> void:
	_start(&"hermit_shelter") # build a bed and a door
	f.player.facing = Vector2i.DOWN
	f.player.inventory.set_slot(0, ItemStack.new(&"bed", 1))
	var events: Array[GameEvent] = f.run(PlaceStructureCommand.new(Vector2i(11, 11)))
	assert_eq(NpcFixture.rejection(events), "")
	assert_eq(_progress(&"hermit_shelter"), [1, 0], "the bed")
	_process([GameEvent.new(&"structure_placed", {"tile": Vector2i(5, 5), "id": &"wall"}, 1)])
	assert_eq(_progress(&"hermit_shelter"), [1, 0], "a wall is not a door")
	var out: Array[GameEvent] = _process([GameEvent.new(&"structure_placed", {"tile": Vector2i(5, 5), "id": &"door"}, 1)])
	assert_eq(_progress(&"hermit_shelter"), [1, 1])
	assert_eq(NpcFixture.of_type(out, &"quest_ready").size(), 1)


func test_deliver_follows_the_inventory_and_is_taken_at_turn_in() -> void:
	p.inventory.add(&"wood", 4)
	var events: Array[GameEvent] = _start(&"hermit_firewood") # deliver 10 wood
	assert_eq(_progress(&"hermit_firewood"), [4], "items already held count at once")
	assert_eq(NpcFixture.of_type(events, &"quest_progress").size(), 1)
	p.inventory.add(&"wood", 20)
	var out: Array[GameEvent] = _process([])
	assert_eq(_progress(&"hermit_firewood"), [10], "capped")
	assert_eq(NpcFixture.of_type(out, &"quest_ready").size(), 1)
	p.inventory.remove(&"wood", 20)
	_process([])
	assert_eq(_progress(&"hermit_firewood"), [4], "dropping items lowers it again")
	assert_eq(Quests.turn_in_check(f.state, 1, &"hermit_firewood"), "quest not finished")
	p.inventory.add(&"wood", 7)
	out = _process([])
	assert_eq(NpcFixture.of_type(out, &"quest_ready").size(), 1, "ready again")
	assert_eq(Quests.turn_in_check(f.state, 1, &"hermit_firewood"), "")
	Quests.turn_in(f.state, 1, &"hermit_firewood")
	assert_eq(p.inventory.count_of(&"wood"), 1, "10 taken, 1 left")


func test_reach_the_lair() -> void:
	_start(&"hermit_lair") # reach the lair, radius 4
	var lair: Rect2i = NpcFixture.LAIR_RECT
	f.put_player(lair.position + Vector2i(-6, 0))
	_process([])
	assert_eq(_progress(&"hermit_lair"), [0], "6 tiles off")
	f.put_player(lair.position + Vector2i(-4, 1))
	var out: Array[GameEvent] = _process([])
	assert_eq(_progress(&"hermit_lair"), [1], "within 4 tiles")
	assert_eq(NpcFixture.of_type(out, &"quest_ready").size(), 1)
	f.put_player(Vector2i(2, 2))
	_process([])
	assert_eq(_progress(&"hermit_lair"), [1], "stays reached")
	var tile_objective: Dictionary = {"type": &"reach", "tile": Vector2i(2, 2), "radius": 0}
	assert_true(Quests.reached(f.state, p, tile_objective), "a tile target")
	assert_false(Quests.reached(f.state, p, {"type": &"reach", "target": &"smith", "radius": 3}))


func test_troll_already_dead_counts() -> void:
	f.state.world.defeated_bosses[&"forest_troll"] = true
	var events: Array[GameEvent] = _start(&"hermit_troll")
	assert_eq(_progress(&"hermit_troll"), [1], "the boss never respawns: an earlier kill counts")
	assert_eq(NpcFixture.of_type(events, &"quest_ready").size(), 1)


func test_prerequisites_and_start_rules() -> void:
	assert_true(Quests.is_available(p, &"hermit_firewood"), "no prerequisites")
	assert_false(Quests.is_available(p, &"hermit_slimes"), "needs the firewood quest")
	assert_eq(Quests.start_check(f.state, 1, &"hermit_slimes"), "quest not available")
	assert_eq(Quests.start_check(f.state, 1, &"no_quest"), "unknown quest")
	assert_eq(Quests.start_check(f.state, 7, &"hermit_firewood"), "unknown player")
	Quests.start(f.state, 1, &"hermit_firewood")
	assert_eq(Quests.start_check(f.state, 1, &"hermit_firewood"), "quest already started")
	assert_false(Quests.is_available(p, &"hermit_slimes"), "active is not done")
	p.inventory.add(&"wood", 10)
	Quests.refresh(f.state, p)
	Quests.turn_in(f.state, 1, &"hermit_firewood")
	assert_true(Quests.is_available(p, &"hermit_slimes"), "unlocked by the prerequisite")
	assert_eq(Quests.start_check(f.state, 1, &"hermit_firewood"), "quest already started", "done quests stay done")
	assert_eq(Quests.status(p, &"hermit_firewood"), Quests.STATUS_DONE)


func test_rewards_xp_items_and_recipe_unlock() -> void:
	_start(&"hermit_shelter")
	Quests.set_progress(p, &"hermit_shelter", 0, 1)
	Quests.set_progress(p, &"hermit_shelter", 1, 1)
	assert_eq(Crafting.check(f.state, 1, &"health_potion"), "recipe locked", "locked before")
	var listed: Array = Crafting.available(f.state, 1).map(func(e: Dictionary) -> StringName: return e["recipe_id"])
	assert_false(listed.has(&"health_potion"), "not listed while locked")
	var events: Array[GameEvent] = Quests.turn_in(f.state, 1, &"hermit_shelter")
	var completed: Array[GameEvent] = NpcFixture.of_type(events, &"quest_completed")
	if assert_eq(completed.size(), 1):
		assert_eq(completed[0].data, {"quest": &"hermit_shelter", "xp": 50, "items": {&"coin": 10},
				"recipes": [&"health_potion"]})
	var xp: Array[GameEvent] = NpcFixture.of_type(events, &"xp_gained")
	if assert_eq(xp.size(), 1):
		assert_eq(xp[0].data, {"amount": 50, "source": "quest"})
	assert_eq(p.level, 2, "50 XP: level 2 (40 needed) with 10 left")
	assert_eq(p.xp, 10)
	assert_eq(p.inventory.count_of(&"coin"), 10)
	assert_true(p.unlocked_recipes.has(&"health_potion"))
	assert_false(ContentDB.recipe(&"health_potion").unlocked, "only for this player")
	p.inventory.add(&"berries", 3)
	p.inventory.add(&"slime_gel", 1)
	f.state.world.structures[Vector2i(12, 10)] = WorldState.make_structure_entry(&"campfire")
	assert_eq(Crafting.check(f.state, 1, &"health_potion"), "", "craftable now")
	listed = Crafting.available(f.state, 1).map(func(e: Dictionary) -> StringName: return e["recipe_id"])
	assert_true(listed.has(&"health_potion"), "listed now")


func test_reward_overflow_lands_on_the_ground() -> void:
	for i: int in Inventory.SIZE:
		p.inventory.set_slot(i, ItemStack.new(&"iron_sword", 1))
	_start(&"hermit_slimes")
	Quests.set_progress(p, &"hermit_slimes", 0, 5)
	var before: Array[int] = []
	before.assign(f.state.entities.keys())
	var events: Array[GameEvent] = Quests.turn_in(f.state, 1, &"hermit_slimes")
	var piles: Dictionary = {}
	for entity_id: int in f.state.entities:
		var e: EntityState = f.state.entities[entity_id]
		if not before.has(entity_id) and e.kind == EntityState.KIND_GROUND_ITEM:
			piles[e.def_id] = GroundItems.count_of(e)
	assert_eq(piles, {&"bandage": 5, &"coin": 10}, "every reward on the ground")
	var gained: Array[GameEvent] = NpcFixture.of_type(events, &"items_gained")
	if assert_eq(gained.size(), 1):
		assert_eq(gained[0].data["source"], "quest")


func test_tracking() -> void:
	var events: Array[GameEvent] = _start(&"hermit_firewood")
	assert_eq(p.quests.tracked, &"hermit_firewood", "the first quest is tracked")
	assert_eq(NpcFixture.of_type(events, &"quest_tracked").size(), 1)
	events = _start(&"smith_ore")
	assert_eq(p.quests.tracked, &"hermit_firewood", "a second quest does not take over")
	assert_true(NpcFixture.of_type(events, &"quest_tracked").is_empty())
	events = f.run(TrackQuestCommand.new(&"smith_ore"))
	assert_eq(p.quests.tracked, &"smith_ore")
	assert_eq(NpcFixture.of_type(events, &"quest_tracked")[0].data, {"quest": &"smith_ore"})
	assert_eq(NpcFixture.rejection(f.run(TrackQuestCommand.new(&"hermit_troll"))), "quest not active")
	assert_eq(NpcFixture.rejection(f.run(TrackQuestCommand.new(&""))), "", "untrack")
	assert_eq(p.quests.tracked, &"")
	f.run(TrackQuestCommand.new(&"smith_ore"))
	p.inventory.add(&"copper_ore", 10)
	f.step()
	events = Quests.turn_in(f.state, 1, &"smith_ore")
	assert_eq(p.quests.tracked, &"hermit_firewood", "the tracker moves to another active quest")
	assert_eq(NpcFixture.of_type(events, &"quest_tracked")[0].data, {"quest": &"hermit_firewood"})
	var cmd: Command = Command.from_dict(TrackQuestCommand.new(&"smith_ore").to_dict())
	assert_true(cmd is TrackQuestCommand and (cmd as TrackQuestCommand).quest_id == &"smith_ore", "round trip")


func test_quest_state_survives_a_save() -> void:
	p.inventory.add(&"wood", 3)
	_start(&"hermit_firewood")
	_start(&"hermit_wolves")
	Quests.set_progress(p, &"hermit_wolves", 0, 2)
	p.quests.completed[&"smith_ore"] = true
	var q: PlayerState = PlayerState.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	assert_eq(Quests.progress_of(q, &"hermit_firewood"), PackedInt32Array([3]))
	assert_eq(Quests.progress_of(q, &"hermit_wolves"), PackedInt32Array([2, 0]))
	assert_eq(Quests.status(q, &"smith_ore"), Quests.STATUS_DONE)
	assert_eq(Quests.status(q, &"hermit_shelter"), Quests.STATUS_DONE, "prerequisite marked done")
	assert_eq(q.quests.tracked, &"hermit_firewood")
	assert_eq(q.to_dict(), p.to_dict(), "identical after the round trip")
