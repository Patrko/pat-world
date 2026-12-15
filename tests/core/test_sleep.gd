extends TestCase
## Sleeping in a bed (InteractCommand on a bed, rules in Sleep): only at dusk or night,
## not with an enemy nearby; skips to 06:00 with each clock event once, farming
## processed once, spawn point set next to the bed, stamina restored.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
const BED: Vector2i = Vector2i(11, 10)
const CROP: Vector2i = Vector2i(4, 4)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 5)
	_player = MapFixture.add_player(_state, START, 1, Vector2(40, 40))
	_player.facing = Vector2i.RIGHT
	_state.world.structures[BED] = WorldState.make_structure_entry(&"bed")
	_state.clock.day = 3
	_state.world.farm_day = 3
	_state.world.tile_overrides[CROP] = Terrain.TILLED_WET
	_state.world.crops[CROP] = WorldState.make_crop_entry(&"wheat", 0, 0, true)
	_sim = Simulation.new(_state)


func _set_time(hour: int, minute: int = 0) -> void:
	_state.clock.tick_in_day = ClockState.ticks_at(hour, minute)


func _run(cmd: Command) -> Array[GameEvent]:
	_sim.submit(cmd)
	return _sim.step()


func _types(events: Array[GameEvent]) -> Array[StringName]:
	var out: Array[StringName] = []
	for e: GameEvent in events:
		out.append(e.type)
	return out


func _of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


func _phases(events: Array[GameEvent]) -> Array[StringName]:
	var out: Array[StringName] = []
	for e: GameEvent in _of(events, &"phase_changed"):
		out.append(SerialUtil.to_string_name(e.data["phase"]))
	return out


func _reason() -> String:
	return InteractCommand.new(BED).validate(_state)


func test_only_at_dusk_or_night() -> void:
	for t: Vector2i in [Vector2i(5, 0), Vector2i(5, 30), Vector2i(6, 0), Vector2i(7, 0), Vector2i(12, 0),
			Vector2i(19, 59)]:
		_set_time(t.x, t.y)
		assert_eq(_reason(), "can only sleep at night", "%02d:%02d" % [t.x, t.y])
	for t: Vector2i in [Vector2i(20, 0), Vector2i(20, 30), Vector2i(21, 0), Vector2i(23, 59), Vector2i(0, 0),
			Vector2i(2, 0), Vector2i(4, 59)]:
		_set_time(t.x, t.y)
		assert_eq(_reason(), "", "%02d:%02d" % [t.x, t.y])


func test_enemy_nearby_blocks_sleep() -> void:
	_set_time(22)
	var enemy: EntityState = EntityState.new(_state.next_entity_id, EntityState.KIND_ENEMY, &"slime")
	_state.next_entity_id += 1
	_state.entities[enemy.id] = enemy
	enemy.position = START + Vector2(0, 160) # exactly 10 tiles
	assert_eq(_reason(), "enemies nearby")
	enemy.position = START + Vector2(96, -128) # 160 px diagonally
	assert_eq(_reason(), "enemies nearby")
	enemy.position = START + Vector2(0, 160.5)
	assert_eq(_reason(), "", "just over 10 tiles")
	enemy.position = START
	enemy.kind = EntityState.KIND_NPC
	assert_eq(_reason(), "", "NPCs are not hostile")
	enemy.kind = EntityState.KIND_GROUND_ITEM
	assert_eq(_reason(), "")


func test_sleep_at_night() -> void:
	_set_time(22, 15)
	_player.stamina = 10.0
	_player.stamina_regen_delay_ticks = 15
	var events: Array[GameEvent] = _run(InteractCommand.new(BED))
	assert_eq(_types(events), [&"day_started", &"phase_changed", &"phase_changed", &"slept", &"crop_grew"]
			as Array[StringName])
	assert_eq(events[0].data, {"day": 4})
	assert_eq(_phases(events), [ClockState.PHASE_DAWN, ClockState.PHASE_DAY] as Array[StringName])
	var slept: Array[GameEvent] = _of(events, &"slept")
	assert_eq(slept[0].data, {"day": 4})
	assert_eq(slept[0].player_id, 1)
	assert_eq([_state.clock.day, _state.clock.hour(), _state.clock.minute()], [4, 6, 0])
	assert_eq(_state.clock.tick_in_day, ClockState.ticks_at(6) + 1, "the clock system ran its tick after")
	assert_eq(_player.stamina, _player.max_stamina, "stamina restored")
	assert_eq(_player.stamina_regen_delay_ticks, 0)
	assert_eq(_state.world.farm_day, 4)
	assert_eq(_state.world.crops[CROP], WorldState.make_crop_entry(&"wheat", 1, 0, false), "grew one day")
	for i: int in 40:
		var later: Array[GameEvent] = _sim.step()
		assert_eq(_of(later, &"day_started").size(), 0, "no second day start")
		assert_eq(_of(later, &"crop_grew").size(), 0, "farming processed once")
		assert_eq(_of(later, &"phase_changed").size(), 0)


func test_sleep_at_dusk_and_after_midnight() -> void:
	_set_time(20, 30)
	var events: Array[GameEvent] = _run(InteractCommand.new(BED))
	assert_eq(_phases(events), [ClockState.PHASE_NIGHT, ClockState.PHASE_DAWN, ClockState.PHASE_DAY]
			as Array[StringName])
	assert_eq(_of(events, &"day_started").size(), 1)
	assert_eq(_state.clock.day, 4)
	# 02:00 is still day 4 (the counter moves at 05:00): wakes on day 5.
	_set_time(2)
	events = _run(InteractCommand.new(BED))
	assert_eq(_of(events, &"day_started")[0].data, {"day": 5})
	assert_eq(_phases(events), [ClockState.PHASE_DAWN, ClockState.PHASE_DAY] as Array[StringName])
	assert_eq([_state.clock.day, _state.clock.hour()], [5, 6])
	assert_eq(_of(events, &"slept")[0].data, {"day": 5})


func test_advance_clock_edges() -> void:
	var clock: ClockState = ClockState.new()
	clock.day = 2
	clock.tick_in_day = ClockState.ticks_at(21)
	var events: Array[GameEvent] = Sleep.advance_clock_to(clock, ClockState.ticks_at(6))
	assert_eq(_types(events), [&"day_started", &"phase_changed", &"phase_changed"] as Array[StringName],
			"night already started: no second night event")
	assert_eq(_phases(events), [ClockState.PHASE_DAWN, ClockState.PHASE_DAY] as Array[StringName])
	assert_eq([clock.day, clock.tick_in_day], [3, ClockState.ticks_at(6)])
	clock.tick_in_day = ClockState.ticks_at(4, 59)
	events = Sleep.advance_clock_to(clock, ClockState.ticks_at(5, 30))
	assert_eq(_types(events), [&"day_started", &"phase_changed"] as Array[StringName])
	assert_eq(clock.day, 4)


func test_spawn_point_next_to_the_bed() -> void:
	_set_time(23)
	_run(InteractCommand.new(BED))
	assert_eq(_player.spawn_point, WorldMap.tile_to_world(Vector2i(10, 10)), "the free tile nearest the sleeper")
	# Block that tile: (10, 9) and (10, 11) are both 16 px away; (10, 11) comes first
	# in Sleep.NEIGHBOURS.
	_state.world.structures[Vector2i(10, 10)] = WorldState.make_structure_entry(&"wall")
	assert_eq(Sleep.spawn_point_for(_state, BED, START), WorldMap.tile_to_world(Vector2i(10, 11)))
	_state.world.structures[Vector2i(10, 11)] = WorldState.make_structure_entry(&"wall")
	assert_eq(Sleep.spawn_point_for(_state, BED, START), WorldMap.tile_to_world(Vector2i(10, 9)))
	for offset: Vector2i in Sleep.NEIGHBOURS:
		_state.world.structures[BED + offset] = WorldState.make_structure_entry(&"wall")
	assert_eq(Sleep.spawn_point_for(_state, BED, START), START, "no free tile: where the sleeper is")
	_state.world.structures[BED + Vector2i.RIGHT] = WorldState.make_structure_entry(&"door")
	assert_eq(Sleep.spawn_point_for(_state, BED, START), START, "a closed door is not walkable")
	_state.world.structures[BED + Vector2i.RIGHT][WorldState.KEY_OPEN] = true
	assert_eq(Sleep.spawn_point_for(_state, BED, START), WorldMap.tile_to_world(BED + Vector2i.RIGHT),
			"an open door is")


func test_rejected_sleep_changes_nothing() -> void:
	_set_time(12)
	var before: Dictionary = _state.to_dict()
	assert_eq(_reason(), "can only sleep at night")
	assert_eq(_state.to_dict(), before)
	var spawn: Vector2 = _player.spawn_point
	_run(InteractCommand.new(BED))
	assert_eq(_player.spawn_point, spawn)
	assert_eq(_state.clock.day, 3)
