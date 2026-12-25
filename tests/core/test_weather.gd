extends TestCase
## The weather (SPEC 11.7): when it changes, what falls where, and what rain, storm, fog and
## ash fall do.

const HERE: Vector2i = Vector2i(10, 10)

var _f: CombatFixture
var _state: GameState


func before_each() -> void:
	_f = CombatFixture.new(5, 40)
	_state = _f.state
	_state.world.events.enabled = true
	_state.clock.day = 2
	_state.clock.tick_in_day = ClockState.ticks_at(10)
	_state.world.events.moon_day = 100


func _sky(weather: StringName) -> void:
	WeatherSystem.change(_state, weather, _state.clock.total_ticks() + 1000000)


func _put(id: StringName, tile: Vector2i) -> void:
	Structures.place(_state, ContentDB.structure(id), tile, 1)


## Walls around a 3 x 3 room whose middle is `middle`.
func _room(middle: Vector2i) -> void:
	for y: int in range(-2, 3):
		for x: int in range(-2, 3):
			if maxi(absi(x), absi(y)) == 2:
				_put(&"wall", middle + Vector2i(x, y))


# --- What it is -------------------------------------------------------------------------


func test_it_changes_every_quarter_to_whole_day() -> void:
	var e: WorldEvents = _state.world.events
	_f.step()
	assert_eq(e.weather, Weather.CLEAR, "a world starts clear")
	var seen: Dictionary[StringName, int] = {}
	var before: StringName = e.weather
	for i: int in 300:
		var from: int = _state.clock.total_ticks()
		assert_true(e.weather_until - from <= ClockState.TICKS_PER_DAY, "at most a day")
		_state.clock.day += 1
		_state.world.events.moon_day = _state.clock.day + 50
		var events: Array[GameEvent] = CombatFixture.of_type(_f.step(), &"weather_changed")
		if events.is_empty():
			continue
		assert_eq(events[0].data, {"weather": e.weather})
		assert_true(e.weather_until - _state.clock.total_ticks() >= WeatherSystem.MIN_TICKS - 1, "at least a quarter")
		assert_ne(e.weather, before, "never the same twice in a row")
		before = e.weather
		seen[e.weather] = seen.get(e.weather, 0) + 1
	for id: StringName in Weather.GLOBAL:
		assert_true(seen.get(id, 0) >= 10, "%s came %d times" % [id, seen.get(id, 0)])
	assert_true(seen[Weather.CLEAR] > seen[Weather.STORM])


## Rain, storm and fog together take less than half of the time.
func test_the_sky_is_clear_most_of_the_time() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	_state.clock.day = 9
	var e: WorldEvents = _state.world.events
	e.moon_day = 50
	var ticks: Dictionary[StringName, int] = {}
	var all: int = 0
	for i: int in 2000:
		e.weather = WeatherSystem.draw(_state, rng)
		var length: int = WeatherSystem.ticks_of(e.weather, rng)
		ticks[e.weather] = ticks.get(e.weather, 0) + length
		all += length
	var clear: float = float(ticks[Weather.CLEAR]) / float(all)
	assert_true(clear > 0.5 and clear < 0.65, "clear for %.2f of the time" % clear)


func test_no_storm_on_day_one_nor_with_other_events() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var storms: Callable = func() -> int:
		var count: int = 0
		for i: int in 200:
			count += 1 if WeatherSystem.draw(_state, rng) == Weather.STORM else 0
		return count
	assert_true(storms.call() > 5)
	_state.clock.day = 1
	assert_eq(storms.call(), 0, "not on day 1")
	_state.clock.day = 7
	_state.world.events.moon_day = 7
	assert_eq(storms.call(), 0, "not with a blood moon")
	_state.world.events.moon_day = 9
	_state.world.events.meteors_left = 2
	assert_eq(storms.call(), 0, "not with meteors")


func test_what_falls_depends_on_the_land() -> void:
	var map: WorldMap = _state.world.map
	for x: int in 40:
		map.terrain[map.index_of(Vector2i(x, 1))] = Terrain.SNOW
		map.terrain[map.index_of(Vector2i(x, 38))] = Terrain.ASH
		map.terrain[map.index_of(Vector2i(x, 0))] = Terrain.WATER_DEEP
	map.terrain[map.index_of(Vector2i(5, 37))] = Terrain.LAVA
	for row: Array in [[Weather.RAIN, Weather.RAIN], [Weather.STORM, Weather.STORM]]:
		_sky(row[0])
		assert_eq(Weather.at(_state, WorldState.tile_center(HERE)), row[1])
		assert_eq(Weather.at_tile(_state, Vector2i(5, 1)), Weather.SNOW)
		assert_eq(Weather.at_tile(_state, Vector2i(5, 38)), Weather.ASH)
		assert_eq(Weather.at_tile(_state, Vector2i(5, 37)), Weather.ASH, "over lava")
	_sky(Weather.FOG)
	assert_eq(Weather.at_tile(_state, Vector2i(5, 1)), Weather.FOG)
	_sky(Weather.CLEAR)
	assert_eq(Weather.at_tile(_state, Vector2i(5, 1)), Weather.CLEAR)
	_state.world.tile_overrides[HERE] = Terrain.TILLED_DRY
	_sky(Weather.RAIN)
	assert_true(Weather.is_rained_on(_state, HERE), "a field in the rain")


func test_shelter() -> void:
	_sky(Weather.RAIN)
	assert_true(Weather.is_rained_on(_state, HERE))
	_state.world.roofs[HERE] = &"thatch_roof"
	assert_false(Weather.is_rained_on(_state, HERE), "a roof")
	_state.world.roofs.clear()
	_room(HERE)
	assert_false(Weather.is_rained_on(_state, HERE), "a room")
	assert_true(Weather.is_rained_on(_state, HERE + Vector2i(3, 0)), "next to it")
	Structures.take_away(_state, HERE + Vector2i(2, 1), StructureDef.LAYER_OBJECT, 0)
	assert_true(Weather.is_rained_on(_state, HERE), "a room with a hole")


# --- Rain -------------------------------------------------------------------------------


func test_rain_makes_wet_outside_only() -> void:
	_sky(Weather.RAIN)
	var slime: EntityState = _f.enemy(&"slime", WorldState.tile_center(Vector2i(30, 30)))
	StatusEffects.apply(_f.player, StatusEffects.BURNING, 100)
	_f.steps(WeatherSystem.WET_EVERY_TICKS)
	assert_true(StatusEffects.has(_f.player, StatusEffects.WET))
	assert_true(StatusEffects.has(slime, StatusEffects.WET))
	assert_false(StatusEffects.has(_f.player, StatusEffects.BURNING), "rain puts it out")
	_room(HERE)
	_f.steps(WeatherSystem.WET_TICKS + 2)
	assert_false(StatusEffects.has(_f.player, StatusEffects.WET), "dry again inside")
	assert_true(StatusEffects.has(slime, StatusEffects.WET), "still outside")
	_sky(Weather.CLEAR)
	_f.steps(WeatherSystem.WET_TICKS + 2)
	assert_false(StatusEffects.has(slime, StatusEffects.WET))


func test_rain_waters_the_fields_outside() -> void:
	var world: WorldState = _state.world
	for x: int in range(20, 32):
		world.tile_overrides[Vector2i(x, 20)] = Terrain.TILLED_DRY
	world.crops[Vector2i(21, 20)] = WorldState.make_crop_entry(&"wheat", 0, 0, false)
	world.roofs[Vector2i(22, 20)] = &"thatch_roof"
	_f.steps(WeatherSystem.WATER_EVERY_TICKS * 4)
	assert_eq(world.terrain_at(Vector2i(21, 20)), Terrain.TILLED_DRY, "no rain, no water")
	_sky(Weather.RAIN)
	var events: Array[GameEvent] = _f.steps(WeatherSystem.WATER_EVERY_TICKS * 20)
	var tiles: Array = []
	for e: GameEvent in CombatFixture.of_type(events, &"rain_watered"):
		tiles.append_array(e.data["tiles"])
	assert_eq(tiles.size(), 11, "each once")
	assert_eq(world.terrain_at(Vector2i(31, 20)), Terrain.TILLED_WET)
	assert_true(world.crops[Vector2i(21, 20)]["watered"])
	assert_eq(world.terrain_at(Vector2i(22, 20)), Terrain.TILLED_DRY, "not under a roof")


func test_rain_puts_out_campfires_and_wood_lights_them() -> void:
	var fire: Vector2i = Vector2i(11, 10)
	var dry: Vector2i = Vector2i(20, 10)
	_put(&"campfire", fire)
	_put(&"campfire", dry)
	_put(&"brazier", Vector2i(15, 15))
	_state.world.roofs[dry] = &"thatch_roof"
	assert_true(Warmth.is_near_campfire(_state, _f.center()))
	assert_true(Crafting.station_in_range(_state, _f.player.position, RecipeDef.STATION_CAMPFIRE))
	assert_eq(_state.world.light_sources().size(), 3)
	_sky(Weather.RAIN)
	var out: Array[GameEvent] = CombatFixture.of_type(_f.steps(WeatherSystem.FIRE_EVERY_TICKS * 2), &"campfire_out")
	assert_eq(out.size(), 1, "once")
	assert_eq(out[0].data, {"tile": fire})
	assert_true(Campfires.is_out(_state.world, fire))
	assert_false(Campfires.is_out(_state.world, dry), "under a roof")
	assert_false(Warmth.is_near_campfire(_state, _f.center()))
	assert_false(Crafting.station_in_range(_state, _f.player.position, RecipeDef.STATION_CAMPFIRE))
	assert_false(Building.station_near(_state, _f.player.position, RecipeDef.STATION_CAMPFIRE))
	assert_eq(_state.world.light_sources().size(), 2)
	assert_true(Campfires.is_out(_f.reloaded().world, fire), "saved")
	_f.hold(&"wood", 2)
	assert_eq(CombatFixture.rejection(_f.step(_light(fire))), "too wet, it needs a roof")
	_sky(Weather.CLEAR)
	var target: Dictionary = Interaction.target_at(_state, 1, fire)
	assert_eq(HudModel.interaction_verb(target), Campfires.VERB_RELIGHT)
	assert_true(HeldItemActions.interact_for(_state, 1, fire) is InteractCommand)
	var events: Array[GameEvent] = _f.step(_light(fire))
	assert_eq(CombatFixture.of_type(events, &"campfire_lit")[0].data, {"tile": fire})
	assert_eq(_f.player.inventory.count_of(&"wood"), 1)
	assert_true(Warmth.is_near_campfire(_state, _f.center()))
	assert_eq(HudModel.interaction_verb(Interaction.target_at(_state, 1, fire)), "", "nothing to do on one that burns")
	_state.world.structures[fire][WorldState.KEY_OUT] = 1
	_f.hold(&"")
	assert_eq(CombatFixture.rejection(_f.step(_light(fire))), "needs wood")


func _light(tile: Vector2i) -> InteractCommand:
	var cmd: InteractCommand = InteractCommand.new(tile)
	cmd.player_id = 1
	return cmd


func test_fish_bite_sooner_in_the_rain() -> void:
	assert_false(Fishing.is_raining(_state))
	_sky(Weather.STORM)
	assert_true(Fishing.is_raining(_state))
	_sky(Weather.FOG)
	assert_false(Fishing.is_raining(_state))


# --- Storm ------------------------------------------------------------------------------


func test_lightning_strikes_near_players_in_a_storm() -> void:
	_sky(Weather.STORM)
	var marks: Array[GameEvent] = []
	var gaps: Array[int] = []
	var last: int = -1
	for i: int in 6000:
		_f.player.hp = 100
		for e: GameEvent in CombatFixture.of_type(_f.step(), &"danger_area"):
			marks.append(e)
			if last >= 0:
				gaps.append(_state.tick - last)
			last = _state.tick
			var tiles: float = (e.data["position"] as Vector2).distance_to(_f.center()) / 16.0
			assert_true(tiles <= WeatherSystem.LIGHTNING_RANGE_TILES + 2.0, "%s tiles away" % tiles)
	assert_true(marks.size() >= 14 and marks.size() <= 38, "%d in 5 minutes" % marks.size())
	assert_eq(marks[0].data["attack_id"], Strikes.LIGHTNING)
	assert_eq(marks[0].data["ticks"], 20, "a second to get away")
	for gap: int in gaps:
		assert_true(gap >= WeatherSystem.LIGHTNING_MIN_TICKS and gap <= WeatherSystem.LIGHTNING_MAX_TICKS, str(gap))


func test_lightning_hurts_and_stuns_everybody_in_the_circle() -> void:
	_f.sim.remove_system(EnemyAISystem)
	var slime: EntityState = _f.enemy(&"slime", _f.center() + Vector2(12, 0), 500)
	var cow: EntityState = Animals.spawn(_state, &"cow", _f.player.position + Vector2(-10, 0))
	cow.hp = 500
	var far: EntityState = _f.enemy(&"slime", _f.center() + Vector2(60, 0), 500)
	var mark: GameEvent = Strikes.mark(_state, Strikes.LIGHTNING, _f.center(), 24.0, 20, 18)
	assert_eq(mark.data["shape"], &"circle")
	assert_eq(_f.steps(20).filter(_is_landed).size(), 0, "not before the second is over")
	assert_eq(_f.player.hp, 100)
	var events: Array[GameEvent] = _f.step()
	assert_eq(events.filter(_is_landed).size(), 1)
	assert_true(_f.player.hp <= 90 and _f.player.hp >= 84, "18 - 5 defense: %d HP" % _f.player.hp)
	assert_true(StatusEffects.has(_f.player, StatusEffects.STUNNED))
	assert_true(StatusEffects.has(slime, StatusEffects.STUNNED))
	assert_true(slime.hp < 480 and cow.hp < 480)
	assert_eq(far.hp, 500)
	assert_true(_state.world.events.strikes.is_empty())


func _is_landed(e: GameEvent) -> bool:
	return e.type == &"strike_landed"


func test_wet_takes_double() -> void:
	var damage: Dictionary[bool, int] = {}
	for wet: bool in [false, true]:
		var f: CombatFixture = CombatFixture.new(3)
		if wet:
			StatusEffects.apply(f.player, StatusEffects.WET, 100)
		Strikes.mark(f.state, Strikes.LIGHTNING, f.center(), 24.0, 0, 25)
		f.step()
		damage[wet] = 100 - f.player.hp
	assert_true(absi(damage[true] - 2 * damage[false]) <= 2, str(damage))


func test_lightning_spares_shelters_and_houses() -> void:
	_sky(Weather.STORM)
	_room(HERE)
	assert_false(WeatherSystem.can_strike(_state, HERE), "not into a room")
	_state.world.map.dwellings[&"hermit"] = Rect2i(20, 20, 4, 3)
	assert_false(WeatherSystem.can_strike(_state, Vector2i(26, 21)), "3 tiles from a house")
	assert_true(WeatherSystem.can_strike(_state, Vector2i(27, 21)))
	Strikes.mark(_state, Strikes.LIGHTNING, _f.center() + Vector2(20, 0), 40.0, 0, 50)
	_f.step()
	assert_eq(_f.player.hp, 100, "nobody inside is hurt")
	assert_true(StatusEffects.effects_of(_f.player).is_empty())
	assert_false(Structures.is_damaged(_state.world, HERE + Vector2i(2, 0)), "nothing built is hurt")


func test_lightning_splits_a_tree() -> void:
	var tree: Vector2i = Vector2i(20, 20)
	MapFixture.set_node(_state, tree, &"oak_tree")
	Strikes.mark(_state, Strikes.LIGHTNING, WorldState.tile_center(tree), 24.0, 0, 18)
	var events: Array[GameEvent] = _f.step()
	assert_eq(CombatFixture.of_type(events, &"tree_split")[0].data, {"tile": tree, "node_id": &"oak_tree"})
	assert_eq(CombatFixture.of_type(events, &"node_depleted").size(), 1)
	assert_not_null(Stumps.stump_at(_state.world, tree), "a stump is left")
	var wood: int = 0
	for id: int in _state.entities:
		if _state.entities[id].def_id == &"wood":
			wood += GroundItems.count_of(_state.entities[id])
	assert_true(wood >= 2 and wood <= 4, "%d wood" % wood)


# --- Fog and ash ------------------------------------------------------------------------


func test_enemies_see_less_in_fog() -> void:
	for row: Array in [[Weather.CLEAR, 0.9, true], [Weather.FOG, 0.9, false], [Weather.FOG, 0.55, true]]:
		var f: CombatFixture = CombatFixture.new(9)
		f.state.world.events.weather = row[0]
		var sight: float = ContentDB.enemy(&"goblin").sight_radius_px
		var goblin: EntityState = f.with_ai(f.enemy(&"goblin", f.center() + Vector2(0, sight * float(row[1]))))
		f.steps(EnemyAI.SIGHT_CHECK_TICKS)
		assert_eq(goblin.ai_state == EnemyAI.STATE_NOTICE, row[2], str(row))


func test_ash_fall_is_hot_at_night() -> void:
	_state.world.map.terrain.fill(Terrain.ASH)
	_state.clock.tick_in_day = ClockState.ticks_at(23)
	assert_false(Heat.is_hot(_state, 1))
	_sky(Weather.RAIN)
	assert_true(Heat.is_hot(_state, 1))


# --- State ------------------------------------------------------------------------------


func test_saved_hashed_and_the_same_again() -> void:
	_sky(Weather.STORM)
	Strikes.mark(_state, Strikes.LIGHTNING, Vector2(50.25, 70.5), 24.0, 100, 18, 1)
	var loaded: GameState = _f.reloaded()
	assert_eq(loaded.world.events.to_dict(), _state.world.events.to_dict())
	assert_eq(StateHash.of_state(loaded), StateHash.of_state(_state))
	assert_eq(_state.world.frozen_copy().events.to_dict(), _state.world.events.to_dict())
	var again: Simulation = Simulation.new(loaded)
	for i: int in 900:
		_f.step()
		again.step()
	assert_eq(StateHash.of_state(loaded), StateHash.of_state(_state), "both go on the same way")
	loaded.world.events.weather = Weather.FOG
	assert_ne(StateHash.of_state(loaded), StateHash.of_state(_state))


func test_an_old_world_starts_clear() -> void:
	var saved: Dictionary = _state.world.to_dict()
	saved.erase("events")
	var world: WorldState = WorldState.from_dict(saved)
	assert_true(world.events.enabled)
	assert_eq(world.events.weather, Weather.CLEAR)
	assert_eq(world.events.difficulty, Difficulty.NORMAL)
	assert_eq(world.events.moon_day, -1)
	var bad: WorldEvents = WorldEvents.from_dict({"weather": "frogs", "difficulty": 7, "wave_angle": NAN, "fallen": [3, "x", 1, 3],
			"strikes": [{"kind": "piano"}, 5, {"kind": "meteor", "position": [1.0, 2.0], "radius": 3.0}]})
	assert_eq([bad.weather, bad.difficulty, bad.wave_angle, bad.fallen], [Weather.CLEAR, Difficulty.NORMAL, 0.0, [1, 3]])
	assert_eq(bad.strikes.size(), 1)
