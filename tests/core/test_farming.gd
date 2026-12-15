extends TestCase
## Farming (SPEC 4.8): TillCommand, PlantCommand, WaterCommand (watering and refilling),
## HarvestCommand, FarmingSystem growth over days, berry bush reharvest, tilled soil
## reverting, crops not blocking, Interaction crop targets.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
const T: Vector2i = Vector2i(11, 10) # right of the player
const DOWN: Vector2i = Vector2i(10, 11) # below the player
const LEFT: Vector2i = Vector2i(9, 10)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 6)
	_player = MapFixture.add_player(_state, START)
	_player.facing = Vector2i.RIGHT
	_state.world.farm_day = _state.clock.day
	_sim = Simulation.new(_state)


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


func _types(events: Array[GameEvent]) -> Array[StringName]:
	var out: Array[StringName] = []
	for e: GameEvent in events:
		out.append(e.type)
	return out


## Puts `count` x `item_id` (with `data`) in hotbar slot 0 and selects it; &"" empties it.
func _hold(item_id: StringName, count: int = 1, data: Dictionary = {}) -> void:
	_player.inventory.set_slot(0, null if item_id.is_empty() else ItemStack.new(item_id, count, data))
	_player.hotbar_index = 0


func _held() -> ItemStack:
	return _player.inventory.get_slot(0)


## Validation reason after resetting the cooldown and stamina.
func _reason(cmd: Command) -> String:
	_player.action_cooldown_ticks = 0
	_player.stamina = _player.max_stamina
	return cmd.validate(_state)


## Applies `cmd` directly (cooldown and stamina reset first); returns its events, or a
## single "rejected" event with the reason.
func _do(cmd: Command) -> Array[GameEvent]:
	var reason: String = _reason(cmd)
	if not reason.is_empty():
		fail("%s rejected: %s" % [cmd.type_name(), reason])
		return [GameEvent.new(&"rejected", {"reason": reason})]
	return cmd.apply(_state)


func _till(tile: Vector2i) -> void:
	var keep: ItemStack = _held()
	_hold(&"hoe")
	_do(TillCommand.new(tile))
	_player.inventory.set_slot(0, keep)


func _plant(tile: Vector2i, seed_item: StringName) -> void:
	var keep: ItemStack = _held()
	_hold(seed_item)
	_do(PlantCommand.new(tile))
	_player.inventory.set_slot(0, keep)


func _water(tile: Vector2i) -> void:
	var keep: ItemStack = _held()
	_hold(Farming.CAN_FULL)
	_do(WaterCommand.new(tile))
	_player.inventory.set_slot(0, keep)


## Runs the simulation over the next day start (05:00); returns that step's events.
func _next_day() -> Array[GameEvent]:
	_state.clock.tick_in_day = ClockState.TICKS_PER_DAY - 1
	return _sim.step()


func _crop(tile: Vector2i) -> Dictionary:
	return _state.world.crops.get(tile, {})


func _set_stage(tile: Vector2i, stage: int) -> void:
	var c: Dictionary = _crop(tile)
	_state.world.crops[tile] = WorldState.make_crop_entry(c["crop_id"], stage, 0, c["watered"])


# --- Till --------------------------------------------------------------------------


func test_till_grass_and_dirt() -> void:
	_hold(&"hoe")
	var events: Array[GameEvent] = _do(TillCommand.new(T))
	assert_eq(_types(events), [&"tile_tilled"] as Array[StringName])
	assert_eq(events[0].data, {"tile": T})
	assert_eq(events[0].player_id, 1)
	assert_eq(_state.world.tile_overrides.get(T, -1), Terrain.TILLED_DRY)
	assert_eq(_state.world.terrain_at(T), Terrain.TILLED_DRY)
	assert_true(_state.world.is_tilled(T))
	assert_almost_eq(_player.stamina, _player.max_stamina - Farming.STAMINA_COST)
	assert_eq(_player.action_cooldown_ticks, Farming.COOLDOWN_TICKS)
	_state.world.map.terrain[_state.world.map.index_of(DOWN)] = Terrain.DIRT
	_do(TillCommand.new(DOWN))
	assert_eq(_state.world.terrain_at(DOWN), Terrain.TILLED_DRY, "dirt can be tilled")
	assert_eq(_held().item_id, &"hoe", "the hoe is not used up")


func test_till_rejections() -> void:
	_hold(&"")
	assert_eq(_reason(TillCommand.new(T)), "needs a hoe")
	_hold(&"wooden_axe")
	assert_eq(_reason(TillCommand.new(T)), "needs a hoe")
	_hold(&"hoe")
	assert_eq(_reason(TillCommand.new(Vector2i(13, 10))), "out of reach")
	_do(TillCommand.new(T))
	assert_eq(_reason(TillCommand.new(T)), "already tilled")
	var map: WorldMap = _state.world.map
	for terrain: int in [Terrain.SAND, Terrain.FOREST, Terrain.ROCKY]:
		map.terrain[map.index_of(DOWN)] = terrain
		assert_eq(_reason(TillCommand.new(DOWN)), "cannot till here", Terrain.name_of(terrain))
	MapFixture.set_water(_state, DOWN)
	assert_eq(_reason(TillCommand.new(DOWN)), "cannot till here", "water")
	MapFixture.set_node(_state, LEFT, &"fiber_grass")
	assert_eq(_reason(TillCommand.new(LEFT)), "resource node in the way")
	_state.world.node_state[LEFT] = WorldState.make_node_entry(1, true, 999999)
	assert_eq(_reason(TillCommand.new(LEFT)), "resource node in the way", "depleted nodes too")
	var up: Vector2i = Vector2i(10, 9)
	_state.world.structures[up] = WorldState.make_structure_entry(&"wall")
	assert_eq(_reason(TillCommand.new(up)), "structure in the way")
	_state.world.structures.erase(up)
	_state.world.floors[up] = &"floor"
	assert_eq(_reason(TillCommand.new(up)), "structure in the way", "a floor too")
	_state.world.floors.erase(up)
	map.dwellings[&"hermit"] = Rect2i(up, Vector2i(1, 1))
	assert_eq(_reason(TillCommand.new(up)), "blocked", "dwelling footprint")
	map.dwellings.clear()
	assert_eq(_reason(TillCommand.new(up)), "")


func test_action_rules_shared_by_farming_commands() -> void:
	_till(T)
	_hold(&"hoe")
	var cmds: Array[Command] = [TillCommand.new(DOWN), PlantCommand.new(T), WaterCommand.new(T), HarvestCommand.new(T)]
	for cmd: Command in cmds:
		_player.stamina = _player.max_stamina
		_player.action_cooldown_ticks = 3
		assert_eq(cmd.validate(_state), "action on cooldown", "%s cooldown" % cmd.type_name())
		_player.action_cooldown_ticks = 0
		_player.stamina = Farming.STAMINA_COST - 0.01
		assert_eq(cmd.validate(_state), "not enough stamina", "%s stamina" % cmd.type_name())
		_player.stamina = _player.max_stamina
		_player.fainted = true
		assert_eq(cmd.validate(_state), "player fainted", "%s fainted" % cmd.type_name())
		_player.fainted = false
		cmd.player_id = 5
		assert_eq(cmd.validate(_state), "unknown player", "%s player" % cmd.type_name())


# --- Plant -------------------------------------------------------------------------


func test_plant() -> void:
	_till(T)
	_hold(&"wheat_seeds", 3)
	var events: Array[GameEvent] = _do(PlantCommand.new(T))
	assert_eq(_types(events), [&"crop_planted", &"inventory_changed"] as Array[StringName])
	assert_eq(events[0].data, {"tile": T, "crop_id": &"wheat"})
	assert_eq(_crop(T), WorldState.make_crop_entry(&"wheat", 0, 0, false))
	assert_eq(_held().count, 2)
	assert_false(_state.world.tilled_idle_days.has(T))
	assert_eq(_player.action_cooldown_ticks, Farming.COOLDOWN_TICKS)
	assert_eq(_reason(PlantCommand.new(T)), "already planted")
	assert_eq(_reason(PlantCommand.new(LEFT)), "not tilled soil")
	_till(DOWN)
	_hold(&"carrot_seeds")
	_do(PlantCommand.new(DOWN))
	assert_eq(_crop(DOWN)["crop_id"], &"carrot")
	assert_null(_held(), "the last seed is used up")


func test_plant_rejections() -> void:
	_till(T)
	for item: StringName in [&"", &"wood", &"hoe", &"wheat"]:
		_hold(item)
		assert_eq(_reason(PlantCommand.new(T)), "not a seed", "holding %s" % item)
	_hold(&"berry_seeds")
	_state.world.structures[T] = WorldState.make_structure_entry(&"torch")
	assert_eq(_reason(PlantCommand.new(T)), "structure in the way")
	_state.world.structures.erase(T)
	_state.world.floors[T] = &"floor"
	assert_eq(_reason(PlantCommand.new(T)), "structure in the way", "a floor too")
	_state.world.floors.erase(T)
	assert_eq(_reason(PlantCommand.new(Vector2i(13, 10))), "out of reach")
	assert_eq(_reason(PlantCommand.new(T)), "")


func test_plant_on_watered_soil_is_watered() -> void:
	_till(T)
	_water(T)
	_plant(T, &"wheat_seeds")
	assert_true(_crop(T)["watered"])


# --- Water and refill --------------------------------------------------------------


func test_water_crop_and_bare_soil() -> void:
	_till(T)
	_plant(T, &"wheat_seeds")
	_hold(Farming.CAN_FULL) # no data: a full can
	assert_eq(Farming.can_uses(_held()), Farming.CAN_USES)
	var events: Array[GameEvent] = _do(WaterCommand.new(T))
	assert_eq(_types(events), [&"crop_watered", &"inventory_changed"] as Array[StringName])
	assert_eq(events[0].data, {"tile": T, "crop_id": &"wheat", "uses_left": 4})
	assert_true(_crop(T)["watered"])
	assert_eq(_state.world.terrain_at(T), Terrain.TILLED_WET)
	assert_eq([_held().item_id, _held().data], [Farming.CAN_FULL, {"uses": 4.0}])
	assert_eq(_reason(WaterCommand.new(T)), "already watered")
	_till(DOWN)
	events = _do(WaterCommand.new(DOWN))
	assert_eq(_player.action_cooldown_ticks, Farming.COOLDOWN_TICKS)
	assert_almost_eq(_player.stamina, _player.max_stamina - Farming.STAMINA_COST)
	assert_eq(events[0].data, {"tile": DOWN, "crop_id": &"", "uses_left": 3})
	assert_eq(_state.world.terrain_at(DOWN), Terrain.TILLED_WET)
	assert_eq(_reason(WaterCommand.new(DOWN)), "already watered")


func test_can_runs_dry() -> void:
	_till(T)
	_till(DOWN)
	_hold(Farming.CAN_FULL, 1, {"uses": 1.0})
	var events: Array[GameEvent] = _do(WaterCommand.new(T))
	assert_eq(events[0].data["uses_left"], 0)
	assert_eq(_held().item_id, Farming.CAN_EMPTY, "an empty can")
	assert_true(_held().data.is_empty())
	assert_eq(_reason(WaterCommand.new(DOWN)), "watering can is empty")
	# Five waterings per filled can.
	_hold(Farming.CAN_EMPTY)
	MapFixture.set_water(_state, Vector2i(9, 9))
	_do(WaterCommand.new(Vector2i(9, 9)))
	var watered: int = 0
	for tile: Vector2i in [Vector2i(9, 11), Vector2i(11, 11), Vector2i(10, 10), Vector2i(11, 9), LEFT]:
		_till(tile)
		if _do(WaterCommand.new(tile))[0].type == &"crop_watered":
			watered += 1
	assert_eq(watered, 5)
	assert_eq(_held().item_id, Farming.CAN_EMPTY)


func test_refill() -> void:
	MapFixture.set_water(_state, T)
	_hold(Farming.CAN_EMPTY)
	var events: Array[GameEvent] = _do(WaterCommand.new(T))
	assert_eq(_types(events), [&"can_refilled", &"inventory_changed"] as Array[StringName])
	assert_eq(events[0].data, {"tile": T, "uses": Farming.CAN_USES})
	assert_eq([_held().item_id, _held().data], [Farming.CAN_FULL, {"uses": 5.0}])
	assert_eq(_reason(WaterCommand.new(T)), "watering can is full")
	_hold(Farming.CAN_FULL)
	assert_eq(_reason(WaterCommand.new(T)), "watering can is full", "a can without data is full")
	# A partly used can, at a tile next to water.
	_hold(Farming.CAN_FULL, 1, {"uses": 2.0})
	assert_eq(_types(_do(WaterCommand.new(Vector2i(11, 11)))),
			[&"can_refilled", &"inventory_changed"] as Array[StringName], "(11, 11) is next to water at (11, 10)")
	assert_eq(Farming.can_uses(_held()), 5)
	# Diagonal to water does not count.
	_hold(Farming.CAN_EMPTY)
	assert_eq(_reason(WaterCommand.new(Vector2i(10, 11))), "nothing to water")
	_hold(&"hoe")
	assert_eq(_reason(WaterCommand.new(T)), "needs a watering can")


func test_watering_beats_refilling_next_to_water() -> void:
	MapFixture.set_water(_state, Vector2i(12, 10))
	_till(T)
	_hold(Farming.CAN_FULL, 1, {"uses": 2.0})
	assert_eq(_do(WaterCommand.new(T))[0].type, &"crop_watered", "tilled tile next to water: water it")
	assert_eq(_do(WaterCommand.new(T))[0].type, &"can_refilled", "already watered: refill instead")
	_hold(Farming.CAN_EMPTY)
	_till(Vector2i(11, 11))
	assert_eq(_reason(WaterCommand.new(Vector2i(11, 11))), "watering can is empty", "not next to water")


# --- Harvest -----------------------------------------------------------------------


func test_harvest_removes_wheat() -> void:
	_till(T)
	_plant(T, &"wheat_seeds")
	assert_eq(_reason(HarvestCommand.new(T)), "not ready")
	_set_stage(T, 2)
	assert_eq(_reason(HarvestCommand.new(T)), "not ready")
	_set_stage(T, 3)
	_hold(&"")
	var expected: Array = Farming.roll_harvest(ContentDB.crop(&"wheat"), RngService.new(6).stream(&"farm"))
	var events: Array[GameEvent] = _do(HarvestCommand.new(T))
	assert_eq(_player.action_cooldown_ticks, Farming.COOLDOWN_TICKS)
	assert_almost_eq(_player.stamina, _player.max_stamina - Farming.STAMINA_COST)
	assert_eq(_types(events), [&"crop_harvested", &"items_gained", &"inventory_changed"] as Array[StringName])
	assert_eq(events[0].data, {"tile": T, "crop_id": &"wheat", "removed": true})
	var gained: Dictionary = {}
	for drop: Array in expected:
		gained[String(drop[0])] = drop[1]
	assert_eq(events[1].data, {"items": gained, "source": "harvest"}, "drops rolled on the farm stream")
	var wheat: int = _player.inventory.count_of(&"wheat")
	assert_true(wheat >= 2 and wheat <= 3, "wheat 2..3, got %d" % wheat)
	assert_false(_state.world.crops.has(T), "wheat is removed")
	assert_true(_state.world.is_tilled(T), "the soil stays tilled")
	assert_true(_state.rng.stream_names().has(&"farm"))
	assert_eq(_reason(HarvestCommand.new(T)), "no crop")


func test_harvest_rejections() -> void:
	assert_eq(_reason(HarvestCommand.new(T)), "no crop")
	_state.world.crops[T] = WorldState.make_crop_entry(&"no_such_crop", 9, 0, false)
	assert_eq(_reason(HarvestCommand.new(T)), "no crop", "unknown crop")
	_state.world.crops[Vector2i(13, 10)] = WorldState.make_crop_entry(&"wheat", 3, 0, false)
	assert_eq(_reason(HarvestCommand.new(Vector2i(13, 10))), "out of reach")


func test_harvest_overflow_goes_to_the_ground() -> void:
	_till(T)
	_plant(T, &"wheat_seeds")
	_set_stage(T, 3)
	for i: int in Inventory.SIZE:
		_player.inventory.set_slot(i, ItemStack.new(&"stone", 99))
	var before: Dictionary = _player.inventory.to_dict()
	var events: Array[GameEvent] = _do(HarvestCommand.new(T))
	assert_eq(_types(events), [&"crop_harvested"] as Array[StringName], "nothing went into the inventory")
	assert_eq(_player.inventory.to_dict(), before)
	var on_ground: int = 0
	for id: int in _state.entities:
		var e: EntityState = _state.entities[id]
		assert_eq(e.position, WorldMap.tile_to_world(T), "dropped on the crop tile")
		if e.def_id == &"wheat":
			on_ground += GroundItems.count_of(e)
	assert_true(on_ground >= 2 and on_ground <= 3, "wheat on the ground: %d" % on_ground)


func test_berry_bush_reharvest() -> void:
	_till(T)
	_plant(T, &"berry_seeds")
	_set_stage(T, 3)
	_water(T)
	var events: Array[GameEvent] = _do(HarvestCommand.new(T))
	assert_eq(events[0].data, {"tile": T, "crop_id": &"berry_bush", "removed": false})
	assert_eq(_crop(T), WorldState.make_crop_entry(&"berry_bush", 2, 0, true), "back to stage 2, still watered")
	var berries: int = _player.inventory.count_of(&"berries")
	assert_true(berries >= 2 and berries <= 4, "berries 2..4, got %d" % berries)
	assert_eq(_reason(HarvestCommand.new(T)), "not ready")
	_next_day() # watered today: 1 of 2 days
	assert_eq(_crop(T)["stage"], 2)
	_water(T)
	_next_day()
	assert_eq(_crop(T)["stage"], 3, "mature again after 2 watered days")
	assert_eq(_reason(HarvestCommand.new(T)), "")


# --- Growth (FarmingSystem) --------------------------------------------------------


func test_growth_when_watered_every_day() -> void:
	_till(T)
	_plant(T, &"wheat_seeds")
	for day: int in 3:
		_water(T)
		var events: Array[GameEvent] = _next_day()
		var grew: Array[GameEvent] = _events_of(events, &"crop_grew")
		if assert_eq(grew.size(), 1, "day %d" % day):
			assert_eq(grew[0].data, {"tile": T, "crop_id": &"wheat", "stage": day + 1})
			assert_eq(grew[0].player_id, 0, "global event")
		assert_eq(_crop(T), WorldState.make_crop_entry(&"wheat", day + 1, 0, false), "day %d" % day)
		assert_eq(_state.world.terrain_at(T), Terrain.TILLED_DRY, "soil dries at the day start")
	assert_true(Farming.is_mature(_state, T))
	_water(T)
	assert_true(_events_of(_next_day(), &"crop_grew").is_empty(), "mature crops stop growing")
	assert_eq(_crop(T)["stage"], 3)


func test_unwatered_crops_do_not_grow() -> void:
	_till(T)
	_plant(T, &"wheat_seeds")
	for day: int in 3:
		assert_true(_events_of(_next_day(), &"crop_grew").is_empty())
	assert_eq(_crop(T), WorldState.make_crop_entry(&"wheat", 0, 0, false))
	_water(T)
	_next_day()
	_next_day()
	_water(T)
	_next_day()
	assert_eq(_crop(T)["stage"], 2, "two watered days of four")


func test_days_per_stage() -> void:
	_till(T)
	_plant(T, &"berry_seeds")
	_water(T)
	_next_day()
	assert_eq(_crop(T), WorldState.make_crop_entry(&"berry_bush", 0, 1, false), "1 of 2 days")
	_next_day()
	assert_eq(_crop(T)["progress_days"], 1, "progress kept while not watered")
	_water(T)
	_next_day()
	assert_eq(_crop(T), WorldState.make_crop_entry(&"berry_bush", 1, 0, false))


func test_day_start_detected_from_the_clock() -> void:
	_till(T)
	_plant(T, &"wheat_seeds")
	_water(T)
	_state.world.farm_day = -1
	_next_day()
	assert_eq(_state.world.farm_day, _state.clock.day, "first run only starts counting")
	assert_eq(_crop(T)["stage"], 0)
	assert_true(_crop(T)["watered"])
	_sim.step()
	assert_eq(_crop(T)["stage"], 0, "same day: nothing")
	# Several days at once (e.g. a skipped night): processed in order, growth once.
	_state.clock.day += 4
	var events: Array[GameEvent] = _sim.step()
	assert_eq(_events_of(events, &"crop_grew").size(), 1)
	assert_eq(_crop(T), WorldState.make_crop_entry(&"wheat", 1, 0, false))
	assert_eq(_state.world.farm_day, _state.clock.day)
	# A farm_day ahead of the clock (e.g. a changed clock) resyncs without processing.
	_water(T)
	_state.world.farm_day = _state.clock.day + 10
	_sim.step()
	assert_eq(_state.world.farm_day, _state.clock.day)
	assert_true(_crop(T)["watered"])
	# The ClockSystem's day_started event is not needed: only the clock is read.
	_state.clock.day += 1
	_sim.step()
	assert_eq(_crop(T)["stage"], 2)


# --- Tilled soil reverting ---------------------------------------------------------


func test_tilled_soil_reverts_after_three_days() -> void:
	_state.world.map.terrain[_state.world.map.index_of(DOWN)] = Terrain.DIRT
	_till(T)
	_till(DOWN)
	_till(LEFT)
	_plant(LEFT, &"wheat_seeds")
	_water(T)
	for day: int in 2:
		assert_true(_events_of(_next_day(), &"soil_reverted").is_empty())
		assert_eq(_state.world.tilled_idle_days.get(T, 0), day + 1)
	assert_true(_state.world.is_tilled(T))
	var reverted: Array[GameEvent] = _events_of(_next_day(), &"soil_reverted")
	assert_eq(reverted.size(), 2)
	assert_eq([reverted[0].data["tile"], reverted[1].data["tile"]], [T, DOWN], "row by row")
	assert_eq(_state.world.terrain_at(T), Terrain.GRASS)
	assert_eq(_state.world.terrain_at(DOWN), Terrain.DIRT, "back to its own terrain")
	assert_false(_state.world.tile_overrides.has(T))
	assert_true(_state.world.is_tilled(LEFT), "soil with a crop stays")
	assert_true(_state.world.tilled_idle_days.is_empty())
	for day: int in 3:
		_next_day()
	assert_true(_state.world.crops.has(LEFT))
	assert_true(_state.world.is_tilled(LEFT))


func test_soil_counts_again_after_the_crop_is_harvested() -> void:
	_till(T)
	_plant(T, &"wheat_seeds")
	_next_day()
	_next_day()
	_set_stage(T, 3)
	_do(HarvestCommand.new(T))
	_next_day()
	_next_day()
	assert_true(_state.world.is_tilled(T))
	_next_day()
	assert_false(_state.world.is_tilled(T), "3 days after the harvest")


# --- Movement and interaction ------------------------------------------------------


func test_crops_and_tilled_soil_do_not_block() -> void:
	_till(T)
	_plant(T, &"berry_seeds")
	_set_stage(T, 3)
	_till(Vector2i(12, 10))
	assert_false(Collision.is_tile_blocked(_state, T))
	assert_false(Collision.is_tile_blocked(_state, Vector2i(12, 10)))
	var moved: Vector2 = Collision.move_and_slide(_state, START, Vector2(40, 0), Collision.PLAYER_BOX)
	assert_eq(moved, START + Vector2(40, 0))


func test_interaction_target() -> void:
	_till(T)
	assert_eq(Interaction.target(_state, 1), {"tile": T, "kind": &"none", "id": &""}, "tilled soil is ground")
	_plant(T, &"wheat_seeds")
	_set_stage(T, 1)
	assert_eq(Interaction.target(_state, 1), {"tile": T, "kind": Interaction.KIND_CROP, "id": &"wheat", "stage": 1})


func test_full_cycle_through_the_simulation() -> void:
	var steps: Array = [
		[&"hoe", TillCommand.new(T)],
		[&"wheat_seeds", PlantCommand.new(T)],
		[Farming.CAN_FULL, WaterCommand.new(T)],
	]
	for step: Array in steps:
		_hold(step[0])
		_player.action_cooldown_ticks = 0
		_sim.submit(step[1])
		var events: Array[GameEvent] = _sim.step()
		assert_true(_events_of(events, &"command_rejected").is_empty(), "%s accepted" % step[1].type_name())
	assert_true(_crop(T)["watered"])
	_hold(&"")
	_player.action_cooldown_ticks = 0
	_sim.submit(HarvestCommand.new(T))
	assert_eq(_events_of(_sim.step(), &"command_rejected")[0].data["reason"], "not ready")


func test_command_serialization() -> void:
	var cmds: Array[Command] = [TillCommand.new(T), PlantCommand.new(T), WaterCommand.new(T), HarvestCommand.new(T)]
	for cmd: Command in cmds:
		var restored: Command = CommandRegistry.from_dict(JSON.parse_string(JSON.stringify(cmd.to_dict())))
		if assert_not_null(restored, "%s registered" % cmd.type_name()):
			assert_eq(restored.type_name(), cmd.type_name())
			assert_eq(restored.get("tile"), T, "%s tile" % cmd.type_name())
			assert_eq(restored.player_id, 1)
		var junk: Command = CommandRegistry.from_dict({"type": String(cmd.type_name()), "player_id": 1,
				"args": {"tile": "x"}})
		assert_eq(_reason(junk), "out of reach", "%s malformed tile" % cmd.type_name())
