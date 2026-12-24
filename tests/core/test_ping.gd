extends TestCase
## Marking a place for everybody (PingCommand, SPEC 11.10) and giving a job up from the
## quest log (DropJobCommand, SPEC 11.8).

var f: NpcFixture


func before_each() -> void:
	f = NpcFixture.new()
	f.freeze_npcs()


func _ping(tile: Vector2i, player_id: int = 1) -> String:
	var cmd: PingCommand = PingCommand.new(tile)
	cmd.player_id = player_id
	return cmd.validate(f.state)


func test_a_mark_is_an_event_and_nothing_else() -> void:
	var before: Dictionary = f.state.to_dict()
	var cmd: PingCommand = PingCommand.new(Vector2i(20, 12))
	cmd.player_id = 1
	assert_eq(cmd.validate(f.state), "")
	var events: Array[GameEvent] = cmd.apply(f.state)
	assert_eq(events.size(), 1)
	assert_eq([events[0].type, events[0].player_id, events[0].data], [&"pinged", 1, {"tile": Vector2i(20, 12)}])
	assert_eq(f.player.last_ping_tick, f.state.tick)
	f.player.last_ping_tick = -1
	assert_eq(JSON.stringify(f.state.to_dict()), JSON.stringify(before), "nothing else changed")


func test_only_within_range_and_on_the_map() -> void:
	f.put_player(Vector2i(2, 2))
	assert_eq(_ping(Vector2i(2 + int(PingCommand.RANGE_TILES), 2)), "")
	assert_eq(_ping(Vector2i(3 + int(PingCommand.RANGE_TILES), 2)), "too far away")
	assert_eq(_ping(Vector2i(47, 47)), "too far away", "as the crow flies")
	for tile: Vector2i in [Vector2i(-1, 2), Vector2i(2, 48), Vector2i(-1000000, -1000000)]:
		assert_eq(_ping(tile), "off the map", str(tile))
	assert_eq(_ping(Vector2i(2, 2), 9), "unknown player")


func test_one_a_second_for_each_player() -> void:
	MapFixture.add_player(f.state, NpcFixture.feet(Vector2i(20, 20)), 2)
	f.player.last_ping_tick = f.state.tick
	assert_eq(_ping(Vector2i(12, 12)), "too soon")
	assert_eq(_ping(Vector2i(12, 12), 2), "", "everybody has their own")
	f.state.tick += PingCommand.COOLDOWN_TICKS - 1
	assert_eq(_ping(Vector2i(12, 12)), "too soon")
	f.state.tick += 1
	assert_eq(_ping(Vector2i(12, 12)), "")


func test_through_the_simulation() -> void:
	var events: Array[GameEvent] = []
	for i: int in 2:
		var cmd: PingCommand = PingCommand.new(Vector2i(12, 12))
		cmd.player_id = 1
		f.sim.submit(cmd)
		events.append_array(f.sim.step())
	assert_eq(NpcFixture.of_type(events, &"pinged").size(), 1)
	assert_eq(NpcFixture.of_type(events, &"command_rejected").size(), 1)


func test_giving_a_job_up_from_the_quest_log() -> void:
	var cmd: DropJobCommand = DropJobCommand.new(&"smith")
	cmd.player_id = 1
	assert_eq(cmd.validate(f.state), "no job taken")
	f.state.npcs[&"smith"].job_id = &"smith_coal"
	f.state.npcs[&"smith"].job_day = f.state.clock.day
	Jobs.take(f.state, 1, &"smith")
	assert_eq(cmd.validate(f.state), "", "far away from the Smith")
	var events: Array[GameEvent] = cmd.apply(f.state)
	assert_eq([events[0].type, events[0].data], [&"job_dropped", {"npc_id": &"smith", "job": &"smith_coal"}])
	assert_false(Jobs.has_any(f.player))
	cmd.npc_id = &"nobody"
	assert_eq(cmd.validate(f.state), "no job taken")
	cmd.player_id = 7
	assert_eq(cmd.validate(f.state), "unknown player")
