extends TestCase
## Meteor showers (SPEC 11.7): on which nights, where they fall, and the rocks they leave.

var _f: CombatFixture
var _state: GameState


func before_each() -> void:
	_f = CombatFixture.new(5, 80)
	_state = _f.state
	_state.world.events.enabled = true
	_state.world.events.moon_day = 100
	_state.world.events.weather_until = 100000000
	_f.put_player(WorldState.tile_center(Vector2i(40, 40)))
	_state.clock.day = 3
	_state.clock.tick_in_day = ClockState.ticks_at(20)


func _announce() -> GameEvent:
	return Meteors.announce(_state, _state.rng.stream(Meteors.RNG_STREAM))


func test_about_one_night_in_five() -> void:
	var coming: int = 0
	for day: int in range(2, 402):
		_state.clock.day = day
		_state.clock.tick_in_day = ClockState.ticks_at(20)
		_state.world.events.moon_day = day + 50
		_state.world.events.weather_until = 100000000
		var events: Array[GameEvent] = CombatFixture.of_type(_f.steps(2), &"meteor_shower_coming")
		assert_true(events.size() <= 1, "asked once a night")
		coming += events.size()
		_state.world.events.meteors_left = 0
	assert_true(coming >= 55 and coming <= 110, "%d of 400" % coming)


func test_not_on_these_nights() -> void:
	assert_true(Meteors.can_come(_state))
	_state.world.events.weather = Weather.STORM
	assert_false(Meteors.can_come(_state), "a storm")
	_state.world.events.weather = Weather.CLEAR
	_state.world.events.moon_day = 3
	assert_false(Meteors.can_come(_state), "a blood moon")
	_state.world.events.moon_day = 9
	_state.clock.day = 1
	assert_false(Meteors.can_come(_state), "the first day")


func test_a_whole_shower() -> void:
	var count: int = _announce().data["count"]
	assert_true(count >= Meteors.COUNT_MIN and count <= Meteors.COUNT_MAX)
	var marks: Array[GameEvent] = []
	var landed: int = 0
	var rocks: Array[Vector2i] = []
	for i: int in 5400:
		_f.player.hp = 100
		for e: GameEvent in _f.step():
			match e.type:
				&"danger_area":
					if e.data["attack_id"] == Strikes.METEOR:
						assert_true(_state.clock.is_night())
						marks.append(e)
						assert_true((e.data["position"] as Vector2).distance_to(_f.player.position) <= 30.0 * 16.0)
				&"strike_landed":
					landed += 1
				&"meteor_rock_left":
					rocks.append(e.data["tile"])
	assert_eq(marks.size(), count)
	assert_eq(marks[0].data["ticks"], 40, "two seconds")
	assert_eq(landed, count)
	assert_eq(rocks.size(), count)
	for tile: Vector2i in rocks:
		assert_eq(_state.world.live_node_at(tile), Meteors.ROCK)
	assert_eq(StateHash.of_state(_f.reloaded()), StateHash.of_state(_state))


func test_the_morning_ends_it() -> void:
	_announce()
	_state.clock.day = 4
	_state.clock.tick_in_day = 0
	_f.step()
	assert_eq(_state.world.events.meteors_left, 0)


func test_where_they_never_fall() -> void:
	var here: Vector2i = Vector2i(20, 20)
	assert_true(Meteors.can_fall_on(_state, here))
	_state.world.put_structure(here + Vector2i(3, 3), WorldState.make_structure_entry(&"wall"))
	assert_false(Meteors.can_fall_on(_state, here), "near something built")
	_state.world.erase_structure(here + Vector2i(3, 3))
	_state.world.floors[here + Vector2i(-3, 0)] = &"floor"
	assert_false(Meteors.can_fall_on(_state, here), "near a floor")
	_state.world.floors.clear()
	MapFixture.set_water(_state, here)
	assert_false(Meteors.can_fall_on(_state, here), "water")
	here = Vector2i(60, 60)
	_state.world.map.dwellings[&"hermit"] = Rect2i(61, 64, 3, 3)
	assert_false(Meteors.can_fall_on(_state, here), "a house")
	_state.world.map.dwellings.clear()
	_state.world.map.lairs[&"some_lair"] = Rect2i(61, 64, 5, 5)
	assert_false(Meteors.can_fall_on(_state, here), "a lair")
	assert_false(Meteors.can_fall_on(_state, Vector2i(-3, 5)), "outside")


func test_it_hurts_and_pushes() -> void:
	var slime: EntityState = _f.enemy(&"slime", _f.center() + Vector2(20, 0), 500)
	_f.sim.remove_system(EnemyAISystem)
	var before: Vector2 = _f.player.position
	Strikes.mark(_state, Strikes.METEOR, _f.center() - Vector2(20, 0), 50.0, 0, Meteors.POWER)
	_f.step()
	assert_true(_f.player.hp >= 65 and _f.player.hp <= 80, "%d HP" % _f.player.hp)
	assert_true(slime.hp < 460)
	_f.steps(20)
	assert_true(_f.player.position.x - before.x > 30.0, "%s px" % (_f.player.position.x - before.x))


func test_the_rock_is_mined_once_with_iron() -> void:
	var tile: Vector2i = Vector2i(41, 40)
	var left: Array[GameEvent] = Meteors.leave_rock(_state, tile)
	assert_eq(left[0].data, {"tile": tile})
	assert_eq(left[1].data, {"tile": tile, "node_id": Meteors.ROCK})
	assert_true(Collision.is_tile_blocked(_state, tile))
	_f.player.max_stamina = 1000
	_f.player.stamina = 1000.0
	_f.hold(&"copper_pickaxe")
	assert_eq(CombatFixture.of_type(_f.step(GatherCommand.new(tile)), &"gather_failed").size(), 1)
	_f.hold(&"iron_pickaxe")
	var depleted: int = 0
	for i: int in 400:
		var events: Array[GameEvent] = _f.step(GatherCommand.new(tile) if _f.player.action_cooldown_ticks == 0 else null)
		depleted += CombatFixture.of_type(events, &"node_depleted").size()
		if depleted > 0:
			break
	assert_eq(depleted, 1)
	var stars: int = _f.player.inventory.count_of(&"star_shard")
	for id: int in _state.entities:
		if _state.entities[id].def_id == &"star_shard":
			stars += GroundItems.count_of(_state.entities[id])
	assert_true(stars >= 1 and stars <= 3, "%d star shards" % stars)
	assert_true(_state.world.node_id_at(tile).is_empty(), "nothing is left")
	assert_false(Collision.is_tile_blocked(_state, tile))
	_state.clock.day += 30
	_f.step()
	assert_true(_state.world.node_id_at(tile).is_empty(), "and it does not grow back")


func test_optional_drops_wait_for_their_item() -> void:
	var drops: Array[Dictionary] = [{"item_id": &"no_such_thing", "min": 1, "max": 1, "optional": true}, {"item_id": &"wood", "min": 2, "max": 2}]
	assert_eq(Gathering.roll_drop_list(drops, RandomNumberGenerator.new()), [[&"wood", 2]])
	assert_true(NodeDef.validate_drop(drops[0]).is_empty())
	assert_false(NodeDef.validate_drop({"item_id": &"wood", "min": 1, "max": 1, "optional": 3}).is_empty())
