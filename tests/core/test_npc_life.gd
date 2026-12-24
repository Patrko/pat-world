extends TestCase
## The day of the dwelling NPCs (SPEC 11.8): work spots, dusk, inside, knocking, running
## from enemies, path-finding.

const DOOR: Vector2i = Vector2i(11, 8)

var f: NpcFixture


func before_each() -> void:
	f = NpcFixture.new()
	f.put_player(Vector2i(44, 3)) # far away


func _hour(hour: int) -> void:
	f.state.clock.tick_in_day = ClockState.ticks_at(hour)


func _tile(npc: EntityState) -> Vector2i:
	return WorldMap.world_to_tile(Interaction.feet_center(npc.position))


func _knock() -> Array[GameEvent]:
	f.put_player(NpcFixture.PLAYER_TILE + Vector2i.UP)
	return f.run(KnockCommand.new(DOOR))


func test_a_whole_day() -> void:
	_hour(6)
	var home: Vector2i = f.state.npcs[&"hermit"].home_tile
	var acts: Dictionary = {}
	while f.state.clock.hour() < 20:
		f.step()
		var hermit: EntityState = f.npc(&"hermit")
		if hermit.ai_state == NpcLife.STATE_WORK:
			acts[hermit.data[NpcLife.DATA_ACT]] = _tile(hermit) - home
			assert_eq(hermit.velocity, Vector2.ZERO)
	var expected: Dictionary = {}
	for spot: Dictionary in ContentDB.npc(&"hermit").work_spots:
		expected[String(NpcDef.spot_act(spot))] = NpcDef.spot_offset(spot)
	assert_eq(acts, expected, "worked at every spot")
	f.step(500)
	assert_eq([_tile(f.npc(&"hermit")), f.npc(&"hermit").ai_state, f.npc(&"hermit").facing],
			[home, NpcLife.STATE_REST, Vector2i.DOWN], "in front of the door at dusk")
	var body: int = f.npc(&"hermit").id
	var events: Array[GameEvent] = f.step(300)
	var gone: Array[GameEvent] = NpcFixture.of_type(events, &"npc_went_inside").filter(func(e: GameEvent) -> bool:
		return e.data["npc_id"] == &"hermit")
	assert_eq(gone.size(), 1, "goes in at 21:00")
	assert_null(f.npc(&"hermit"), "no body on the map")
	assert_false(f.state.entities.has(body))
	assert_true(f.state.npcs[&"hermit"].inside)
	Npcs.place_missing(f.state)
	assert_null(f.npc(&"hermit"), "loading a save at night leaves it inside")
	_hour(6)
	events = f.step(NpcLife.COME_OUT_EVERY)
	assert_eq(NpcFixture.of_type(events, &"npc_came_out").size(), 3, "everybody up")
	assert_true((_tile(f.npc(&"hermit")) - home).length() <= 1.0, "at the door")
	assert_eq(f.state.npcs[&"hermit"].home_tile, home)


func test_schedule_wraps_over_midnight() -> void:
	var def: NpcDef = ContentDB.npc(&"smith")
	var got: Array = []
	for hour: int in [0, 5, 6, 12, 20, 21, 23]:
		got.append(NpcDef.entry_do(NpcLife.entry_at(def, hour)))
	assert_eq(got, [&"inside", &"inside", &"work", &"work", &"door", &"inside", &"inside"])


func test_knocking() -> void:
	assert_eq(NpcFixture.rejection(_knock()), "nobody is home", "it is outside")
	f.put_player(Vector2i(44, 3))
	_hour(22)
	f.step(600)
	assert_true(f.state.npcs[&"hermit"].inside)
	assert_eq(Interaction.contents(f.state, DOOR), {"tile": DOOR, "kind": Interaction.KIND_DWELLING, "id": &"hermit",
			"knock": true})
	assert_false(Interaction.contents(f.state, DOOR + Vector2i.LEFT).has("knock"), "only the door")
	assert_true(HeldItemActions.interact_for(f.state, 1, DOOR) is KnockCommand, "the E key")
	assert_eq(NpcFixture.rejection(f.run(KnockCommand.new(DOOR))), "out of reach")
	var events: Array[GameEvent] = _knock()
	assert_eq(NpcFixture.rejection(events), "")
	var hermit: EntityState = f.npc(&"hermit")
	if not assert_not_null(hermit, "came to the door"):
		return
	assert_eq(NpcFixture.of_type(events, &"npc_knocked")[0].data, {"npc_id": &"hermit", "entity_id": hermit.id, "tile": DOOR})
	assert_eq(NpcFixture.of_type(events, &"npc_emote")[0].data["emote"], &"sleepy")
	assert_eq(NpcFixture.of_type(events, &"dialogue_opened").size(), 1)
	assert_true(str(Dialogue.current(f.state, 1)["text"]).contains("middle of the night"), "grumpy")
	assert_eq(_tile(hermit), DOOR, "in the doorway")
	f.step(300)
	assert_not_null(f.npc(&"hermit"), "stays while talking")
	f.run(CloseDialogueCommand.new())
	f.step(NpcLife.LINGER_TICKS + 5)
	assert_null(f.npc(&"hermit"), "back to bed")


func test_quests_work_at_night() -> void:
	f.talk(&"hermit")
	f.choose("Do you need a hand?")
	f.choose("I'll do it.")
	_hour(23)
	f.put_player(Vector2i(44, 3))
	f.step(600)
	f.player.inventory.add(&"wood", 50)
	_knock()
	f.step()
	assert_eq(NpcFixture.rejection(f.choose("Here is your wood.")), "")
	assert_eq(Quests.status(f.player, &"hermit_firewood"), Quests.STATUS_DONE)


func test_woken_npc_starts_its_day_from_the_door() -> void:
	_hour(22)
	f.step(600)
	_knock()
	_hour(6)
	f.run(CloseDialogueCommand.new())
	f.put_player(Vector2i(44, 3))
	f.step(1200)
	var hermit: EntityState = f.npc(&"hermit")
	assert_false(NpcLife.is_at_door(hermit) or NpcLife.is_woken(hermit))
	assert_eq(hermit.ai_state, NpcLife.STATE_WORK, "went to work")


func test_runs_home_from_enemies() -> void:
	f.step(700)
	var hermit: EntityState = f.npc(&"hermit")
	assert_eq(_tile(hermit), Vector2i(8, 10), "at work")
	f.sim.remove_system(EnemyAISystem)
	var slime: EntityState = Enemies.spawn(f.state, &"slime", hermit.position + Vector2(-48, 0))
	var events: Array[GameEvent] = f.step(NpcLife.FLEE_CHECK_EVERY + 1)
	assert_eq(NpcFixture.of_type(events, &"npc_emote")[0].data, {"entity_id": hermit.id, "npc_id": &"hermit",
			"emote": &"alarm"})
	assert_eq(hermit.ai_state, NpcLife.STATE_FLEE)
	f.step(120)
	assert_true(f.state.npcs[&"hermit"].inside, "safe behind the door")
	assert_true(slime.hp > 0)
	slime.position = NpcFixture.feet(Vector2i(13, 11))
	f.step(400)
	assert_true(f.state.npcs[&"hermit"].inside, "an enemy at the door")
	var knock: Array[GameEvent] = _knock()
	assert_eq(NpcFixture.of_type(knock, &"npc_knocked").size(), 1, "still answers")
	assert_true(NpcFixture.of_type(knock, &"npc_emote").is_empty(), "was not asleep")
	f.run(CloseDialogueCommand.new())
	f.put_player(Vector2i(44, 3))
	f.step(100)
	f.state.entities.erase(slime.id)
	f.step(NpcLife.COME_OUT_EVERY)
	assert_not_null(f.npc(&"hermit"), "comes out when it is gone")


func test_the_trader_runs_away_from_enemies() -> void:
	f.sim.remove_system(EnemyAISystem)
	var trader: EntityState = Npcs.spawn(f.state, Npcs.TRADER, Vector2i(24, 20))
	f.state.npcs[Npcs.TRADER].schedule_day = f.state.clock.day
	var wolf: EntityState = Enemies.spawn(f.state, &"wolf", trader.position + Vector2(40, 0))
	f.step(250)
	assert_true(trader.position.distance_to(wolf.position) > NpcLife.FLEE_TILES * 16.0, "got away")
	assert_false(NpcLife.is_fleeing(trader))


func test_never_stuck() -> void:
	# The Hermit's garden is walled in: it works as near as it can and still gets home.
	for x: int in range(5, 18):
		for y: int in [11, 12]:
			f.state.world.structures[Vector2i(x, y)] = {"id": "wall"}
	for y: int in range(4, 13):
		for x: int in [5, 9, 13]:
			f.state.world.structures[Vector2i(x, y)] = {"id": "wall"}
	_hour(6)
	var worked: bool = false
	while f.state.clock.hour() < 20:
		f.step()
		worked = worked or f.npc(&"hermit").ai_state == NpcLife.STATE_WORK
	assert_true(worked, "works somewhere")
	f.step(1300)
	assert_true(f.state.npcs[&"hermit"].inside, "went inside")


func test_paths() -> void:
	var from: Vector2i = Vector2i(20, 20)
	var direct: Array[Vector2i] = NpcPaths.find(f.state, from, Vector2i(23, 20), from, 8)
	assert_eq([direct.size(), direct[0], direct[-1]], [4, from, Vector2i(23, 20)], "straight")
	for y: int in range(17, 24):
		f.state.world.structures[Vector2i(22, y)] = {"id": "wall"}
	var around: Array[Vector2i] = NpcPaths.find(f.state, from, Vector2i(23, 20), from, 8)
	assert_eq(around[-1], Vector2i(23, 20), "around the wall")
	for tile: Vector2i in around:
		assert_true(NpcPaths.is_free(f.state, tile) and NpcPaths.in_box(tile, from, 8), "free: %s" % tile)
	var short: Array[Vector2i] = NpcPaths.find(f.state, from, Vector2i(23, 20), from, 2)
	assert_eq(short[-1], Vector2i(21, 20), "out of reach: the nearest tile")
	assert_false(NpcPaths.is_free(f.state, Vector2i(11, 6)), "never on a roof")


func test_npcs_without_a_home_here_do_not_exist() -> void:
	assert_false(f.state.npcs.has(&"alchemist") or f.state.npcs.has(&"fisher") or f.state.npcs.has(&"ranger"))
	var south: NpcFixture = NpcFixture.new(1, false, true)
	assert_not_null(south.npc(&"alchemist"))
	assert_not_null(south.npc(&"fisher"))


func test_found_at_night_too() -> void:
	_hour(23)
	f.step(600)
	assert_false(f.player.found_npcs.has(&"smith"))
	f.put_player(Vector2i(31, 12))
	var found: Array[GameEvent] = NpcFixture.of_type(f.step(), &"npc_found")
	if assert_eq(found.size(), 1):
		assert_eq([found[0].data["npc_id"], found[0].data["entity_id"], found[0].data["home_tile"]],
				[&"smith", 0, Vector2i(31, 9)])


func test_saved_in_the_middle_of_a_walk() -> void:
	var sim: Simulation = Simulation.new_game(5)
	for i: int in 150:
		sim.step()
	var other: Simulation = Simulation.new(GameState.from_dict(JSON.parse_string(JSON.stringify(sim.state.to_dict(), "", true, true))))
	for i: int in 900:
		sim.step()
		other.step()
	for npc_id: StringName in sim.state.npcs:
		assert_eq(other.state.npcs[npc_id].to_dict(), sim.state.npcs[npc_id].to_dict(), npc_id)
		if Npcs.entity_of(sim.state, npc_id) != null:
			assert_eq(Npcs.entity_of(other.state, npc_id).to_dict(), Npcs.entity_of(sim.state, npc_id).to_dict(),
					"%s goes on the same" % npc_id)
