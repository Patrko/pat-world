extends TestCase
## The wandering trader (task 18): visit odds, where it stands, leaving at dusk.

const ROOM: Rect2i = Rect2i(28, 16, 7, 7) # walls on the edge, 5 x 5 closed room inside
const LAKE: Rect2i = Rect2i(14, 27, 30, 18)

var f: NpcFixture


func before_each() -> void:
	f = NpcFixture.new()


## Water south of the spawn point and a closed room east of it, both inside the
## trader's 20-tile circle.
func _add_lake_and_room() -> void:
	for y: int in range(LAKE.position.y, LAKE.end.y):
		for x: int in range(LAKE.position.x, LAKE.end.x):
			MapFixture.set_water(f.state, Vector2i(x, y))
	for y: int in range(ROOM.position.y, ROOM.end.y):
		for x: int in range(ROOM.position.x, ROOM.end.x):
			if x == ROOM.position.x or y == ROOM.position.y or x == ROOM.end.x - 1 or y == ROOM.end.y - 1:
				f.state.world.structures[Vector2i(x, y)] = WorldState.make_structure_entry(&"wall")


## Runs TraderSystem at dawn of `day`, then at dusk. Returns [arrival tile or null,
## events].
func _day(system: TraderSystem, day: int) -> Array:
	f.state.clock.day = day
	f.state.clock.tick_in_day = 0
	var events: Array[GameEvent] = system.tick(f.state)
	var arrived: Array[GameEvent] = NpcFixture.of_type(events, &"trader_arrived")
	var tile: Variant = null
	if not arrived.is_empty():
		tile = arrived[0].data["tile"]
	events.append_array(system.tick(f.state)) # same day: no second decision
	f.state.clock.tick_in_day = ClockState.ticks_at(ClockState.DUSK_HOUR)
	events.append_array(system.tick(f.state))
	return [tile, events]


func test_visits_about_one_day_in_five_and_never_on_water_or_in_rooms() -> void:
	_add_lake_and_room()
	var system: TraderSystem = TraderSystem.new()
	var days: int = 600
	var visits: int = 0
	var anchor: Vector2i = NpcFixture.SPAWN_TILE
	for day: int in range(2, 2 + days):
		var result: Array = _day(system, day)
		var events: Array[GameEvent] = result[1]
		assert_true(NpcFixture.of_type(events, &"trader_arrived").size() <= 1, "one visit per day")
		if result[0] == null:
			continue
		visits += 1
		var tile: Vector2i = result[0]
		var offset: Vector2i = tile - anchor
		assert_true(offset.length_squared() <= 400, "within 20 tiles: %s" % tile)
		assert_true(offset.length_squared() >= 9, "not on top of the spawn point: %s" % tile)
		assert_true(Terrain.is_land(f.state.world.terrain_at(tile)), "not on water: %s" % tile)
		assert_false(ROOM.has_point(tile), "not in the closed room: %s" % tile)
		assert_false(f.state.world.map.is_footprint(tile), "not in a footprint: %s" % tile)
		assert_eq(NpcFixture.of_type(events, &"trader_left").size(), 1, "left at dusk")
		assert_null(Npcs.entity_of(f.state, Npcs.TRADER), "gone after dusk")
	var ratio: float = float(visits) / float(days)
	print("    trader: %d visits in %d days (%.3f)" % [visits, days, ratio])
	assert_true(ratio >= 0.14 and ratio <= 0.26, "about 1 day in 5: %.3f" % ratio)
	assert_true(f.state.rng.stream_names().has(TraderSystem.RNG_STREAM), "own stream")


func test_odds_hold_for_other_seeds() -> void:
	for rng_seed: int in [7, 99, 2024]:
		f = NpcFixture.new(rng_seed)
		var system: TraderSystem = TraderSystem.new()
		var visits: int = 0
		for day: int in range(2, 302):
			if _day(system, day)[0] != null:
				visits += 1
		assert_true(visits >= 36 and visits <= 84, "seed %d: %d visits in 300 days" % [rng_seed, visits])


func test_free_tile_rules() -> void:
	_add_lake_and_room()
	assert_true(TraderSystem.is_free_tile(f.state, Vector2i(20, 20)), "open grass")
	assert_false(TraderSystem.is_free_tile(f.state, Vector2i(20, 30)), "water")
	assert_false(TraderSystem.is_free_tile(f.state, Vector2i(31, 19)), "inside the closed room")
	assert_false(TraderSystem.is_free_tile(f.state, Vector2i(28, 19)), "a wall")
	assert_false(TraderSystem.is_free_tile(f.state, Vector2i(11, 6)), "a dwelling's roof row")
	assert_false(TraderSystem.is_free_tile(f.state, NpcFixture.PLAYER_TILE), "a body stands there")
	assert_eq(TraderSystem.anchor_tile(f.state), NpcFixture.SPAWN_TILE, "the player's spawn point (bed)")
	f.player.spawn_point = NpcFixture.feet(Vector2i(5, 40))
	assert_eq(TraderSystem.anchor_tile(f.state), Vector2i(5, 40), "follows the bed")


func test_arrives_through_the_simulation_and_leaves_at_dusk() -> void:
	var events: Array[GameEvent] = []
	var day: int = 2
	while Npcs.entity_of(f.state, Npcs.TRADER) == null and day < 200:
		f.state.clock.day = day
		f.state.clock.tick_in_day = ClockState.ticks_at(ClockState.DUSK_HOUR) - 300
		events = f.step()
		day += 1
	var trader: EntityState = Npcs.entity_of(f.state, Npcs.TRADER)
	if not assert_not_null(trader, "the trader came within 200 days"):
		return
	var arrived: Array[GameEvent] = NpcFixture.of_type(events, &"trader_arrived")
	if assert_eq(arrived.size(), 1):
		assert_eq(arrived[0].data["entity_id"], trader.id)
		assert_eq(arrived[0].player_id, 0, "global")
	assert_eq(trader.kind, EntityState.KIND_NPC)
	# Talk and open the shop before it goes.
	f.player.position = trader.position + Vector2(0, 14)
	f.run(TalkCommand.new(trader.id))
	var opened: Array[GameEvent] = NpcFixture.of_type(f.choose("Show me your wares."), &"shop_opened")
	if assert_eq(opened.size(), 1, "trade window"):
		assert_eq(opened[0].data, {"npc": trader.id, "shop": &"trader"})
	f.run(TalkCommand.new(trader.id))
	var left: Array[GameEvent] = []
	for i: int in 400:
		var step_events: Array[GameEvent] = f.step()
		left = NpcFixture.of_type(step_events, &"trader_left")
		if not left.is_empty():
			assert_eq(NpcFixture.of_type(step_events, &"dialogue_closed").size(), 1, "its dialogue closes")
			break
	assert_eq(left.size(), 1, "left at dusk")
	assert_eq(f.state.clock.hour(), ClockState.DUSK_HOUR, "at 20:00")
	assert_false(f.state.entities.has(trader.id), "gone")
	assert_eq(f.player.dialogue_npc, 0)
	assert_eq(f.state.npcs[Npcs.TRADER].entity_id, 0)


func test_no_visit_decided_after_dusk() -> void:
	var system: TraderSystem = TraderSystem.new()
	for day: int in range(2, 100):
		f.state.clock.day = day
		f.state.clock.tick_in_day = ClockState.ticks_at(ClockState.DUSK_HOUR) + 10
		assert_true(NpcFixture.of_type(system.tick(f.state), &"trader_arrived").is_empty(), "day %d" % day)
		assert_eq(f.state.npcs[Npcs.TRADER].schedule_day, day, "the day counts as decided")
	assert_false(f.state.rng.stream_names().has(TraderSystem.RNG_STREAM), "no draws for days decided at night")


func test_worlds_without_a_trader_do_nothing() -> void:
	var state: GameState = MapFixture.grass_state(16, 16)
	MapFixture.add_player(state, NpcFixture.feet(Vector2i(8, 8)))
	state.clock.day = 5
	assert_true(TraderSystem.new().tick(state).is_empty())
	assert_true(state.rng.stream_names().is_empty(), "no stream created")
