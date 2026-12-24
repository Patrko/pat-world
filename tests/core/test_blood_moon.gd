extends TestCase
## The blood moon (SPEC 11.7): when it comes, its waves and raiders, what it does to beds, and
## the reward. The nights in a real house are in test_blood_moon_night.gd.

var _f: CombatFixture
var _state: GameState


func before_each() -> void:
	_f = CombatFixture.new(5, 80)
	_state = _f.state
	_state.world.events.enabled = true
	_f.put_player(WorldState.tile_center(Vector2i(40, 40)))
	_f.player.spawn_point = _f.player.position
	_at(6, 19, 59)
	_state.world.events.moon_day = 6


func _at(day: int, hour: int, minute: int = 0) -> void:
	_state.clock.day = day
	_state.clock.tick_in_day = ClockState.ticks_at(hour, minute)


func _put(id: StringName, tile: Vector2i) -> void:
	Structures.place(_state, ContentDB.structure(id), tile, 1)


func _night() -> void:
	_at(6, 21)
	_f.step()
	assert_true(BloodMoon.is_active(_state))


## A raider of kind `def_id` whose body centre is on tile `tile`.
func _raider(def_id: StringName, tile: Vector2i, hp: int = 0) -> EntityState:
	var e: EntityState = _f.with_ai(_f.enemy(def_id, WorldState.tile_center(tile), hp))
	RaidSystem.enlist(e)
	e.ai[RaidSystem.KEY_RAID] = RaidSystem.FOR_PLAYER
	return e


# --- When -------------------------------------------------------------------------------


func test_first_night_and_the_next_ones() -> void:
	var state: GameState = MapFixture.grass_state(30, 30)
	state.world.events.enabled = true
	var sim: Simulation = Simulation.new(state)
	assert_eq(BloodMoon.nights_until(state), -1, "not planned yet")
	sim.step()
	assert_eq(BloodMoon.nights_until(state), 5, "a new world: night 6")
	state.clock.day = 5
	assert_eq(BloodMoon.nights_until(state), 1)
	state.clock.day = 6
	assert_eq(BloodMoon.nights_until(state), 0)
	var gaps: Dictionary[int, bool] = {}
	for i: int in 60:
		var night: int = state.world.events.moon_day
		BloodMoon.start(state)
		BloodMoon.finish(state)
		var gap: int = state.world.events.moon_day - night
		assert_true(gap >= 6 and gap <= 9, "%d nights" % gap)
		gaps[gap] = true
		state.clock.day = state.world.events.moon_day
	assert_eq(gaps.size(), 4)


func test_an_old_world_gets_time() -> void:
	_at(23, 20, 30)
	_state.world.events.moon_day = -1
	_f.step()
	assert_eq(BloodMoon.nights_until(_state), 2)
	_state.world.events.moon_day = 9
	_f.step()
	assert_eq(BloodMoon.nights_until(_state), 2, "one that was missed")


func test_the_night_from_warning_to_morning() -> void:
	var log: Array[StringName] = []
	var waves: Array[GameEvent] = []
	for i: int in ClockState.TICKS_PER_DAY:
		_f.player.hp = 100
		_f.player.fainted = false
		for e: GameEvent in _f.step():
			if String(e.type).begins_with("blood_moon"):
				log.append(e.type)
				if e.type == &"blood_moon_wave":
					waves.append(e)
		assert_true(Enemies.living(_state).size() <= BloodMoon.max_living(_state))
		if log.has(&"blood_moon_ended"):
			break
	assert_eq(log.slice(0, 3), [&"blood_moon_coming", &"blood_moon_started", &"blood_moon_wave"])
	assert_eq(log.slice(-2), [&"blood_moon_ended", &"blood_moon_survived"])
	assert_eq(waves.size(), 6, "one every 40 s")
	for i: int in waves.size():
		assert_eq(waves[i].data["wave"], i + 1)
		assert_eq(waves[i].data["count"], BloodMoon.wave_size(_state, i + 1))
		assert_true(absf((waves[i].data["direction"] as Vector2).length() - 1.0) < 0.001)
	assert_eq(_state.clock.phase(), ClockState.PHASE_DAWN)
	assert_true(Enemies.living(_state).is_empty(), "all gone in smoke")
	assert_false(BloodMoon.is_active(_state))


func test_waves_grow() -> void:
	var first: int = BloodMoon.wave_size(_state, 1)
	assert_true(BloodMoon.wave_size(_state, 6) > first, "with the night")
	_state.clock.day = 25
	assert_true(BloodMoon.wave_size(_state, 1) > first, "with the days")
	_state.clock.day = 6
	MapFixture.add_player(_state, Vector2(500, 500), 2)
	assert_true(BloodMoon.wave_size(_state, 1) > first, "with the players")
	assert_eq(BloodMoon.max_living(_state), 32)
	for id: int in [3, 4]:
		MapFixture.add_player(_state, Vector2(500, 500), id)
	assert_eq(BloodMoon.max_living(_state), 40, "never more")


func test_beds_do_not_help() -> void:
	_at(6, 19)
	assert_false(BloodMoon.keeps_awake(_state))
	_at(6, 20, 30)
	assert_eq(Sleep.check(_state, 1), BloodMoon.NO_SLEEP, "the dusk before")
	_night()
	assert_eq(Sleep.check(_state, 1), BloodMoon.NO_SLEEP)
	_at(7, 20, 30)
	_f.step()
	assert_eq(Sleep.check(_state, 1), "", "the next evening")


# --- Who comes --------------------------------------------------------------------------


func test_more_enemies_nearer_to_the_beds() -> void:
	_at(6, 22)
	var tile: Vector2i = Vector2i(42, 42)
	assert_eq(SpawnSystem.cap(_state), SpawnSystem.NIGHT_CAP)
	assert_true(SpawnSystem.in_safe_zone(_state, tile))
	_night()
	assert_eq(SpawnSystem.cap(_state), 2 * SpawnSystem.NIGHT_CAP)
	assert_false(SpawnSystem.in_safe_zone(_state, tile))
	_state.world.map.dwellings[&"hermit"] = Rect2i(44, 42, 3, 3)
	assert_true(SpawnSystem.in_safe_zone(_state, tile), "NPCs stay safe")


func test_a_wave_makes_room_for_itself() -> void:
	_night()
	for i: int in BloodMoon.max_living(_state):
		_f.with_ai(_f.enemy(&"slime", WorldState.tile_center(Vector2i(4 + i * 3, 4))))
	var events: Array[GameEvent] = _f.steps(BloodMoon.FIRST_WAVE_TICKS + 200)
	assert_eq(Enemies.living(_state).filter(RaidSystem.is_raider).size(), BloodMoon.wave_size(_state, 1))
	assert_eq(Enemies.living(_state).size(), BloodMoon.max_living(_state))
	assert_true(CombatFixture.of_type(events, &"enemy_despawned").size() >= BloodMoon.wave_size(_state, 1))


func test_raiders_find_a_player_far_away() -> void:
	_night()
	_state.world.events.wave_tick = 1000000
	var wolf: EntityState = _raider(&"wolf", Vector2i(12, 20))
	_f.player.hp = 100
	var events: Array[GameEvent] = _f.steps_until(&"player_hit", 600)
	assert_eq(CombatFixture.of_type(events, &"player_hit").size(), 1, "it is %s away" % wolf.position.distance_to(_f.player.position))


func test_raiders_walk_around_nature() -> void:
	_night()
	_state.world.events.wave_tick = 1000000
	# A pond with a tree line, wider than one detour.
	for y: int in range(34, 47):
		MapFixture.set_water(_state, Vector2i(33, y))
	var wolf: EntityState = _raider(&"wolf", Vector2i(26, 40))
	var hit: bool = not CombatFixture.of_type(_f.steps_until(&"player_hit", 1200), &"player_hit").is_empty()
	assert_true(hit, "stuck at %s" % wolf.position)


func test_raiders_break_a_wall_and_a_door() -> void:
	for id: StringName in [&"wall", &"door", &"fence_gate"]:
		before_each()
		_night()
		_state.world.events.wave_tick = 1000000
		for y: int in 80:
			_state.world.put_structure(Vector2i(36, y), WorldState.make_structure_entry(id))
		_raider(&"skeleton", Vector2i(32, 40), 5000)
		var events: Array[GameEvent] = _f.steps_until(&"structure_destroyed", 1200)
		var broken: Array[GameEvent] = CombatFixture.of_type(events, &"structure_destroyed")
		assert_eq(broken.size(), 1, id)
		assert_eq(broken[0].data["source"], &"skeleton")
		assert_true(CombatFixture.of_type(events, &"enemy_windup").size() >= 5, "wound up like a hit")
		_f.player.hp = 100
		assert_eq(CombatFixture.of_type(_f.steps_until(&"player_hit", 400), &"player_hit").size(), 1, "and comes in")


func test_raiders_leave_furniture_that_is_not_in_the_way() -> void:
	_night()
	_state.world.events.wave_tick = 1000000
	_put(&"chest", Vector2i(36, 40))
	_put(&"workbench", Vector2i(36, 44))
	var events: Array[GameEvent] = []
	_raider(&"skeleton", Vector2i(30, 40), 5000)
	events = _f.steps_until(&"player_hit", 1000)
	assert_eq(CombatFixture.of_type(events, &"player_hit").size(), 1)
	assert_true(CombatFixture.of_type(events, &"structure_damaged").is_empty(), "it walked around")


func test_ordinary_enemies_leave_buildings_alone() -> void:
	_night()
	_state.world.events.wave_tick = 1000000
	for y: int in 80:
		_state.world.put_structure(Vector2i(36, y), WorldState.make_structure_entry(&"wall"))
	var e: EntityState = _f.enemy(&"skeleton", WorldState.tile_center(Vector2i(34, 40)))
	_f.engage(e)
	assert_true(CombatFixture.of_type(_f.steps(400), &"structure_damaged").is_empty())


func test_raiders_go_for_the_home_when_nobody_is_there() -> void:
	_night()
	_state.world.events.wave_tick = 1000000
	_f.player.fainted = true
	_f.player.faint_ticks_left = 100000
	_f.player.spawn_point = WorldMap.tile_to_world(Vector2i(50, 50))
	var wolf: EntityState = _raider(&"wolf", Vector2i(30, 50))
	_f.steps(400)
	assert_true(wolf.position.distance_to(_f.player.spawn_point) < 40.0, str(wolf.position / 16.0))


func test_a_raider_that_is_stuck_far_away_gives_up() -> void:
	_night()
	_state.world.events.wave_tick = 1000000
	for y: int in 80:
		MapFixture.set_water(_state, Vector2i(20, y))
	_raider(&"wolf", Vector2i(10, 40))
	var events: Array[GameEvent] = _f.steps(1600)
	var gone: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_despawned")
	assert_eq(gone.size(), 1)
	assert_eq(gone[0].data["reason"], RaidSystem.DESPAWN_LOST)


func test_companions_help() -> void:
	_night()
	_state.world.events.wave_tick = 1000000
	for stays: bool in [false, true]:
		var wolf: EntityState = Animals.spawn(_state, &"wolf", _f.player.position + Vector2(20, 0), 1)
		Pets.set_following(_state, wolf, not stays)
		var raider: EntityState = _raider(&"skeleton", Vector2i(43, 41), 5000)
		var events: Array[GameEvent] = _f.steps(80)
		var bites: Array = CombatFixture.of_type(events, &"pet_attacked").filter(
				func(e: GameEvent) -> bool: return e.data["entity_id"] == wolf.id and e.data["target"] == raider.id)
		assert_true(bites.size() >= 1, "stays: %s" % stays)
		_state.entities.clear()
		_f.player.hp = 100


# --- The morning ------------------------------------------------------------------------


func test_smoke_and_no_loot() -> void:
	_night()
	_raider(&"wolf", Vector2i(10, 10))
	_f.with_ai(_f.enemy(&"slime", Vector2(100, 700)))
	var troll: EntityState = _f.enemy(&"forest_troll", Vector2(900, 900))
	var events: Array[GameEvent] = BloodMoon.finish(_state)
	var reasons: Array = CombatFixture.of_type(events, &"enemy_despawned").map(
			func(e: GameEvent) -> String: return e.data["reason"])
	assert_eq(reasons, ["smoke", "smoke"])
	assert_true(_state.entities.has(troll.id), "lair bosses take no part")
	assert_true(CombatFixture.of_type(events, &"enemy_killed").is_empty())


func test_a_chest_for_those_who_did_not_faint() -> void:
	var second: PlayerState = MapFixture.add_player(_state, Vector2(200, 200), 2, Vector2(208, 208))
	_night()
	second.fainted = true
	second.faint_ticks_left = 3
	_f.steps(10)
	assert_false(second.fainted, "up again")
	assert_eq(_state.world.events.fallen, [2] as Array[int])
	assert_eq(_f.reloaded().world.events.fallen, [2] as Array[int], "saved")
	var events: Array[GameEvent] = BloodMoon.finish(_state)
	var survived: Array[GameEvent] = CombatFixture.of_type(events, &"blood_moon_survived")
	assert_eq(survived.size(), 1)
	assert_eq(survived[0].player_id, 1)
	assert_eq(survived[0].data["night"], 6)
	var tile: Vector2i = survived[0].data["tile"]
	assert_true(Vector2(tile).distance_to(Vector2(40, 40)) < 2.0)
	assert_eq(_state.world.structure_id_at(tile), &"moon_chest")
	assert_false(_state.world.structure_blocks(tile), "never in the way")
	var chest: Inventory = _state.world.container_at(tile)
	assert_true(chest.count_of(&"star_shard") >= 1 and chest.count_of(&"coin") >= 40)
	# Taken away and put back like any chest, but nobody can make one.
	assert_eq(ContentDB.structure(&"moon_chest").category, &"", "not in the build menu")
	assert_null(ContentDB.recipe(&"moon_chest"))


func test_no_chest_without_room_but_the_things() -> void:
	_night()
	for y: int in range(30, 51):
		for x: int in range(30, 51):
			_state.world.floors[Vector2i(x, y)] = &"floor"
			if Vector2i(x, y) != Vector2i(40, 40):
				_state.world.put_structure(Vector2i(x, y), WorldState.make_structure_entry(&"wall"))
	var events: Array[GameEvent] = BloodMoon.finish(_state)
	assert_eq(CombatFixture.of_type(events, &"blood_moon_survived").size(), 1)
	var stars: int = 0
	for id: int in _state.entities:
		stars += 1 if _state.entities[id].def_id == &"star_shard" else 0
	assert_true(stars >= 1, "they lie there")


# --- State ------------------------------------------------------------------------------


func test_a_saved_night_goes_on_the_same() -> void:
	_at(6, 21)
	MapFixture.add_player(_state, _f.player.position + Vector2(40, 0), 2)
	for x: int in range(30, 50):
		_put(&"wall", Vector2i(x, 36))
	_f.steps(700)
	assert_true(Enemies.living(_state).any(RaidSystem.is_raider))
	var loaded: GameState = _f.reloaded()
	assert_eq(StateHash.of_state(loaded), StateHash.of_state(_state))
	var again: Simulation = Simulation.new(loaded)
	for i: int in 500:
		_f.step()
		again.step()
	assert_eq(StateHash.of_state(loaded), StateHash.of_state(_state))
