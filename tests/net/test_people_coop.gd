extends TestCase
## The people and marked places with friends, over 127.0.0.1 (SPEC 11.8, 11.10): a mark
## reaches everybody under the right name, and two players talk to two people at the same
## time, each with own hearts and own jobs.

var _coop: CoopFixture


func after_each() -> void:
	if _coop != null:
		_coop.close()
		_coop = null


func test_a_mark_reaches_everybody() -> void:
	_coop = CoopFixture.new()
	_coop.pump(5)
	var ann: Node = _coop.join("Ann")
	var seen: Array[Array] = []
	for server: Node in [_coop.host, ann]:
		var who: String = "host" if server == _coop.host else "ann"
		server.connect("pinged", func(player_id: int, tile: Vector2i) -> void: seen.append([who, player_id, tile]))
	var tile: Vector2i = WorldMap.world_to_tile(CoopFixture.me(ann).position) + Vector2i(3, 0)
	var cmd: PingCommand = PingCommand.new(tile)
	cmd.player_id = 1
	ann.call("submit", cmd)
	_coop.pump_until(func() -> bool: return seen.size() >= 2, 5.0)
	seen.sort()
	assert_eq(seen, [["ann", 2, tile], ["host", 2, tile]] as Array[Array], "hers, whoever it says it is from")
	ann.call("submit", PingCommand.new(tile))
	_coop.pump(5)
	assert_eq(seen.size(), 2, "one a second")
	assert_eq(_coop.differences(), "")


func test_two_talk_at_the_same_time_with_own_hearts_and_jobs() -> void:
	_coop = CoopFixture.new()
	_coop.pump(5)
	var ann: Node = _coop.join("Ann")
	_coop.pump(5)
	assert_eq(_coop.differences(), "")
	# The same staging on both computers: the Hermit beside the host, the Smith beside Ann.
	for server: Node in [_coop.host, ann]:
		var state: GameState = CoopFixture.state_of(server)
		state.clock.tick_in_day = ClockState.ticks_at(12, 0)
		for id: int in [1, 2]:
			var npc_id: StringName = &"hermit" if id == 1 else &"smith"
			state.players[id].position = state.players[1].position + Vector2(0, 0 if id == 1 else 64)
			state.players[id].inventory.set_slot(9, ItemStack.new(ContentDB.npc(npc_id).likes[0], 2))
			var npc: EntityState = Npcs.entity_of(state, npc_id)
			npc.position = state.players[id].position + Vector2(18, 0)
			npc.ai.clear()
			npc.ai[NpcSystem.KEY_WAIT] = 400
	for server: Node in [_coop.host, ann]:
		var npc_id: StringName = &"hermit" if server == _coop.host else &"smith"
		server.call("submit", TalkCommand.new(Npcs.entity_of(CoopFixture.state_of(server), npc_id).id))
	_coop.pump(8)
	var state: GameState = CoopFixture.state_of(_coop.host)
	assert_eq([_name_of(state, 1), _name_of(state, 2)], [&"hermit", &"smith"])
	for server: Node in [_coop.host, ann]:
		server.call("submit", GiveGiftCommand.new(CoopFixture.me(server).dialogue_npc, 9))
	_coop.pump(8)
	assert_true(Friendship.points(state.players[1], &"hermit") > 0)
	assert_eq(Friendship.points(state.players[1], &"smith"), 0, "Ann's gift is Ann's")
	assert_true(Friendship.points(state.players[2], &"smith") > 0)
	assert_eq(Friendship.points(state.players[2], &"hermit"), 0)
	assert_eq(_coop.differences(), "")
	var hers: GameState = CoopFixture.state_of(ann)
	assert_eq(Friendship.points(hers.players[2], &"smith"), Friendship.points(state.players[2], &"smith"), "on her screen")


func _name_of(state: GameState, player_id: int) -> StringName:
	var npc: EntityState = Npcs.npc_entity(state, state.players[player_id].dialogue_npc)
	return &"" if npc == null else npc.def_id
