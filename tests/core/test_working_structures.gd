extends TestCase
## Structures that do something (SPEC 11.5): spikes, turrets, the alarm, sprinklers, hives,
## scarecrows, wells, troughs, braziers and teleporters, and the index they are found with.

const T: Vector2i = Vector2i(11, 10)

var _c: CombatFixture
var _state: GameState


func before_each() -> void:
	_c = CombatFixture.new(7, 60)
	_state = _c.state
	# Saved states can take the hand-made map back instead of generating one.
	_state.world.map.world_seed = _state.world.seed
	_state.world.map.gen_version = _state.world.gen_version


func _put(tile: Vector2i, id: StringName, player_id: int = 1) -> void:
	Structures.place(_state, ContentDB.structure(id), tile, player_id)


## A hit of attack power `power` on a slime (defence 0) that had 100 HP, `hits` times.
func _assert_hit(enemy: EntityState, power: int, hits: int = 1) -> void:
	var most: float = power * (1.0 + Combat.DAMAGE_VARIANCE) + 0.5
	var least: float = power * (1.0 - Combat.DAMAGE_VARIANCE) - 0.5
	assert_true(100 - enemy.hp >= least * hits and 100 - enemy.hp <= most * hits, "%d HP left" % enemy.hp)


func _next_dawn() -> Array[GameEvent]:
	_state.clock.day += 1
	return _c.step()


func _links() -> Array[int]:
	var out: Array[int] = []
	for tile: Vector2i in _state.world.working_structures(StructureDef.WORK_TELEPORTER):
		out.append(Teleporters.link_of(_state.world, tile))
	return out


# --- The index -------------------------------------------------------------------------


func test_the_index_follows_what_is_built() -> void:
	var world: WorldState = _state.world
	assert_eq(world.working_structures(StructureDef.WORK_SPIKES).size(), 0)
	for tile: Vector2i in [Vector2i(9, 9), Vector2i(3, 9), Vector2i(20, 2)]:
		_put(tile, &"spike_trap")
	_put(Vector2i(1, 1), &"wall")
	var expected: Array[Vector2i] = [Vector2i(20, 2), Vector2i(3, 9), Vector2i(9, 9)]
	assert_eq(world.working_structures(StructureDef.WORK_SPIKES), expected, "row by row, not in building order")
	var loaded: WorldState = WorldState.from_dict(world.to_dict())
	assert_eq(loaded.working_structures(StructureDef.WORK_SPIKES), expected, "the same after loading")
	Structures.take_away(_state, Vector2i(3, 9), StructureDef.LAYER_OBJECT, 1)
	assert_eq(world.working_structures(StructureDef.WORK_SPIKES).size(), 2)
	# Written past put_structure(), as tests and loading do.
	world.structures[Vector2i(0, 0)] = WorldState.make_structure_entry(&"spike_trap")
	assert_eq(world.working_structures(StructureDef.WORK_SPIKES)[0], Vector2i(0, 0))
	world.structures.clear()
	assert_eq(world.working_structures(StructureDef.WORK_SPIKES).size(), 0)


# --- Defence ----------------------------------------------------------------------------


func test_spikes_hurt_what_walks_on_them() -> void:
	_put(Vector2i(20, 20), &"spike_trap")
	var slime: EntityState = _c.enemy(&"slime", WorldState.tile_center(Vector2i(20, 20)), 100)
	var events: Array[GameEvent] = _c.step()
	assert_eq(CombatFixture.of_type(events, &"trap_triggered")[0].data, {"tile": Vector2i(20, 20), "entity_id": slime.id})
	assert_eq(CombatFixture.of_type(events, &"enemy_hit").size(), 1)
	_assert_hit(slime, 16)
	assert_eq(CombatFixture.of_type(_c.steps(18), &"trap_triggered").size(), 0, "once a second")
	assert_eq(CombatFixture.of_type(_c.steps(3), &"trap_triggered").size(), 1)
	_c.put_player(WorldState.tile_center(Vector2i(20, 20)))
	assert_false(Collision.is_tile_blocked(_state, Vector2i(20, 20)))
	var hp: int = _c.player.hp
	_state.entities.clear()
	_c.steps(30)
	assert_eq(_c.player.hp, hp, "players walk over them safely")


func test_a_trap_kill_gives_the_builder_xp() -> void:
	_put(Vector2i(20, 20), &"spike_trap")
	_c.enemy(&"slime", WorldState.tile_center(Vector2i(20, 20)), 1)
	var killed: Array[GameEvent] = CombatFixture.of_type(_c.step(), &"enemy_killed")
	assert_eq([killed.size(), killed[0].player_id], [1, 1])
	assert_true(_c.player.xp > 0)
	_put(Vector2i(22, 20), &"spike_trap", 5)
	_c.enemy(&"slime", WorldState.tile_center(Vector2i(22, 20)), 1)
	killed = CombatFixture.of_type(_c.step(), &"enemy_killed")
	assert_eq([killed.size(), killed[0].player_id], [1, 0], "the builder is not in the world")


func test_a_ballista_shoots_over_walls() -> void:
	var at: Vector2i = Vector2i(20, 20)
	_put(at, &"ballista")
	for y: int in range(16, 25):
		_c.place_wall(Vector2i(22, y))
	var near: EntityState = _c.enemy(&"slime", WorldState.tile_center(Vector2i(25, 20)), 100)
	_c.enemy(&"slime", WorldState.tile_center(Vector2i(13, 20)), 100)
	assert_eq(CombatFixture.of_type(_c.steps(20), &"turret_fired").size(), 0, "no arrows")
	_state.world.container_at(at).set_slot(1, ItemStack.new(&"arrow", 3))
	var events: Array[GameEvent] = _c.steps(120)
	var fired: Array[GameEvent] = CombatFixture.of_type(events, &"turret_fired")
	assert_eq(fired.size(), 3, "one arrow each")
	assert_eq([fired[0].data["tile"], fired[0].data["id"]], [at, &"ballista"])
	assert_null(_state.world.container_at(at).get_slot(1))
	var hits: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_hit")
	assert_eq(hits.size(), 3)
	_assert_hit(near, 16, 3)
	assert_eq(hits[0].player_id, 1, "for the builder")


func test_a_turret_does_not_reach_further() -> void:
	_put(Vector2i(20, 20), &"ballista")
	_state.world.container_at(Vector2i(20, 20)).set_slot(0, ItemStack.new(&"arrow", 3))
	_c.enemy(&"slime", WorldState.tile_center(Vector2i(29, 20)), 100)
	assert_eq(CombatFixture.of_type(_c.steps(40), &"turret_fired").size(), 0)


func test_a_cannon_ball_explodes() -> void:
	var at: Vector2i = Vector2i(20, 20)
	_put(at, &"cannon")
	_state.world.container_at(at).set_slot(0, ItemStack.new(&"bomb", 1))
	var enemies: Array[EntityState] = []
	for x: int in [26, 27, 32]:
		enemies.append(_c.enemy(&"slime", WorldState.tile_center(Vector2i(x, 20)), 100))
	_c.place_wall(Vector2i(27, 21))
	var events: Array[GameEvent] = _c.steps(60)
	var boom: Array[GameEvent] = CombatFixture.of_type(events, &"explosion")
	assert_eq([boom.size(), boom[0].data["radius"], boom[0].player_id], [1, 32.0, 1])
	_assert_hit(enemies[0], 36)
	_assert_hit(enemies[1], 36)
	assert_eq(enemies[2].hp, 100, "only what is close to it")
	assert_false(Structures.is_damaged(_state.world, Vector2i(27, 21)), "but nothing built")


func test_the_alarm_rings_once_a_minute() -> void:
	var at: Vector2i = Vector2i(20, 20)
	_put(at, &"alarm_bell")
	assert_eq(CombatFixture.of_type(_c.steps(10), &"alarm_rang").size(), 0)
	_c.enemy(&"slime", WorldState.tile_center(Vector2i(33, 20)), 100)
	assert_eq(CombatFixture.of_type(_c.steps(10), &"alarm_rang").size(), 0, "thirteen tiles")
	var goblin: EntityState = _c.enemy(&"goblin", WorldState.tile_center(Vector2i(31, 20)), 100)
	var rang: Array[GameEvent] = CombatFixture.of_type(_c.steps(10), &"alarm_rang")
	assert_eq([rang.size(), rang[0].data["tile"], rang[0].data["def_id"]], [1, at, &"goblin"])
	assert_eq(CombatFixture.of_type(_c.steps(1185), &"alarm_rang").size(), 0)
	goblin.position = WorldState.tile_center(Vector2i(28, 20)) # it may have wandered off
	assert_eq(CombatFixture.of_type(_c.steps(20), &"alarm_rang").size(), 1)


## Two simulations with the same defences and enemies stay equal, one of them loaded from a
## save half-way.
func test_defences_are_deterministic() -> void:
	for i: int in 6:
		_put(Vector2i(20 + i * 2, 20), [&"ballista", &"spike_trap", &"cannon"][i % 3])
	for tile: Vector2i in _state.world.working_structures(StructureDef.WORK_TURRET):
		var ammo: StringName = _state.world.structure_def_at(tile).work_item
		_state.world.container_at(tile).set_slot(0, ItemStack.new(ammo, 20))
	for i: int in 5:
		_c.with_ai(_c.enemy(&"goblin", Vector2(330 + i * 30, 380), 200))
	_c.steps(37)
	var text: String = JSON.stringify(SerialUtil.json_safe(_state.to_dict()), "", false, true)
	var other: GameState = GameState.from_dict(SerialUtil.from_json_safe(JSON.parse_string(text)), _state.world.map)
	var other_sim: Simulation = Simulation.new(other)
	for i: int in 80:
		_c.step()
		other_sim.step()
	assert_eq(StateHash.of_state(other), StateHash.of_state(_state))


## A base with thousands of pieces must not cost every tick.
func test_many_buildings_cost_little() -> void:
	for y: int in range(20, 58):
		for x: int in range(2, 58):
			_state.world.structures[Vector2i(x, y)] = WorldState.make_structure_entry(&"wall")
	for x: int in range(2, 58):
		_put(Vector2i(x, 5), &"ballista")
	for i: int in 30:
		_c.enemy(&"slime", Vector2(400, 40 + i * 4), 100)
	var system: DefenceSystem = DefenceSystem.new()
	system.tick(_state)
	var start: int = Time.get_ticks_usec()
	for i: int in 100:
		_state.tick += 1
		system.tick(_state)
	var ms: float = (Time.get_ticks_usec() - start) / 100000.0
	assert_true(ms < 3.0, "%.3f ms a tick" % ms)


# --- Farm -------------------------------------------------------------------------------


func test_sprinklers_water_at_dawn() -> void:
	var at: Vector2i = Vector2i(20, 20)
	_put(at, &"sprinkler")
	_c.step()
	for tile: Vector2i in [Vector2i(19, 19), Vector2i(21, 21), Vector2i(22, 20)]:
		_state.world.tile_overrides[tile] = Terrain.TILLED_DRY
	_state.world.crops[Vector2i(21, 21)] = WorldState.make_crop_entry(&"wheat", 0, 0, false)
	var watered: Array[GameEvent] = CombatFixture.of_type(_next_dawn(), &"sprinkler_watered")
	assert_eq(watered.size(), 1)
	assert_eq(watered[0].data, {"tile": at, "tiles": [Vector2i(19, 19), Vector2i(21, 21)] as Array[Vector2i]})
	assert_eq(_state.world.tile_overrides[Vector2i(19, 19)], Terrain.TILLED_WET)
	assert_eq(_state.world.tile_overrides[Vector2i(22, 20)], Terrain.TILLED_DRY, "two tiles away stays dry")
	assert_true(_state.world.crops[Vector2i(21, 21)]["watered"])
	assert_eq(CombatFixture.of_type(_c.steps(5), &"sprinkler_watered").size(), 0)
	for i: int in 40:
		_next_dawn()
	var crop: Dictionary = _state.world.crops[Vector2i(21, 21)]
	assert_eq(crop["stage"], ContentDB.crop(&"wheat").final_stage(), "it grows without a hand")


func test_a_beehive_fills_and_is_emptied() -> void:
	_put(T, &"beehive")
	_c.step()
	assert_eq(CombatFixture.rejection(_c.step(InteractCommand.new(T))), "nothing ready yet")
	assert_eq(CombatFixture.of_type(_next_dawn(), &"hive_filled").size(), 0)
	var filled: Array[GameEvent] = CombatFixture.of_type(_next_dawn(), &"hive_filled")
	assert_eq(filled[0].data, {"tile": T, "stock": 1}, "two days for one honey")
	for i: int in 20:
		_next_dawn()
	assert_eq(_state.world.structure_int(T, WorldState.KEY_STOCK), 3, "no more room")
	var events: Array[GameEvent] = _c.step(InteractCommand.new(T))
	assert_eq(CombatFixture.of_type(events, &"structure_collected")[0].data, {"tile": T, "item_id": &"honey", "count": 3})
	assert_eq(CombatFixture.of_type(events, &"items_gained")[0].data, {"items": {"honey": 3}, "source": "structure"})
	assert_eq(_c.player.inventory.count_of(&"honey"), 3)
	assert_eq(CombatFixture.rejection(_c.step(InteractCommand.new(T))), "nothing ready yet")
	_next_dawn()
	assert_eq(_state.world.structure_int(T, WorldState.KEY_STOCK), 0, "starts from the beginning")
	_state.clock.day += 100
	_c.step()
	assert_eq(_state.world.structure_int(T, WorldState.KEY_STOCK), 3)


func test_a_scarecrow_makes_crops_grow_faster() -> void:
	_put(Vector2i(20, 20), &"scarecrow")
	var near: Vector2i = Vector2i(23, 20)
	var far: Vector2i = Vector2i(25, 20)
	assert_true(Farming.is_scared_off(_state, near))
	assert_false(Farming.is_scared_off(_state, far))
	var days: Dictionary = {near: 0, far: 0}
	for tile: Vector2i in days:
		for day: int in range(1, 41):
			_state.clock.day = day
			days[tile] += Farming.growth_days(_state, tile)
	assert_eq(days, {near: 50, far: 40}, "25 percent")
	_state.clock.day = 3
	_state.world.farm_day = 3
	_state.world.structure_day = 3
	var def: CropDef = ContentDB.crop(&"wheat")
	for tile: Vector2i in days:
		_state.world.tile_overrides[tile] = Terrain.TILLED_WET
		_state.world.crops[tile] = WorldState.make_crop_entry(&"wheat", 0, 0, false)
		_state.world.crops[tile]["watered"] = true
	_next_dawn()
	var grown: Array[int] = []
	for tile: Vector2i in [near, far]:
		var crop: Dictionary = _state.world.crops[tile]
		grown.append(SerialUtil.to_int(crop["stage"], 0) * def.days_per_stage + SerialUtil.to_int(crop.get("progress_days"), 0))
	assert_eq(grown, [2, 1] as Array[int], "day 4 counts twice")


func test_a_well_is_water() -> void:
	_put(T, &"well")
	assert_true(Farming.is_at_water(_state, T))
	assert_false(Farming.is_at_water(_state, Vector2i(12, 10)), "the well itself, not beside it")
	_c.hold(&"watering_can")
	assert_eq(WaterCommand.new(T).validate(_state), "")
	assert_true(HeldItemActions.command_for(_state, 1, T) is WaterCommand)
	_c.step(WaterCommand.new(T))
	assert_eq(_c.player.inventory.get_slot(0).item_id, Farming.CAN_FULL)


func test_animals_eat_from_a_trough() -> void:
	var at: Vector2i = Vector2i(20, 20)
	_put(at, &"feeding_trough")
	var foods: Array[StringName] = [&"wheat", &"berries"]
	var from: Vector2 = WorldState.tile_center(Vector2i(25, 20))
	var events: Array[GameEvent] = []
	assert_eq(Troughs.take_food(_state, from, foods, events), &"", "empty")
	_state.world.container_at(at).set_slot(0, ItemStack.new(&"berries", 1))
	_state.world.container_at(at).set_slot(2, ItemStack.new(&"wheat", 1))
	assert_true(Troughs.has_food(_state, from, foods))
	assert_false(Troughs.has_food(_state, from, [&"carrot"] as Array[StringName]))
	assert_eq(Troughs.take_food(_state, WorldState.tile_center(Vector2i(27, 20)), foods, events), &"", "too far")
	assert_eq(events.size(), 0)
	assert_eq(Troughs.take_food(_state, from, foods, events), &"wheat")
	assert_eq(Troughs.take_food(_state, from, foods, events), &"berries")
	assert_eq(Troughs.take_food(_state, from, foods, events), &"")
	assert_eq([events.size(), events[0].type, events[0].data], [2, &"container_changed", {"tile": at}])


func test_digging_sand() -> void:
	var sand: Vector2i = Vector2i(11, 11)
	_state.world.tile_overrides[sand] = Terrain.SAND
	assert_eq(DigSandCommand.new(sand).validate(_state), "needs a hoe")
	_c.hold(&"hoe")
	assert_eq(DigSandCommand.new(T).validate(_state), "no sand to dig here")
	assert_true(HeldItemActions.command_for(_state, 1, sand) is DigSandCommand)
	assert_true(HeldItemActions.command_for(_state, 1, T) is TillCommand)
	var stamina: float = _c.player.stamina
	var events: Array[GameEvent] = _c.step(DigSandCommand.new(sand))
	assert_eq(CombatFixture.of_type(events, &"sand_dug").size(), 1)
	var got: int = _c.player.inventory.count_of(&"sand")
	assert_true(got >= 1 and got <= 2)
	assert_true(_c.player.stamina < stamina)
	assert_eq(DigSandCommand.new(sand).validate(_state), "action on cooldown")
	_state.world.floors[sand] = &"floor"
	_c.steps(20)
	assert_eq(DigSandCommand.new(sand).validate(_state), "no sand to dig here")


func test_a_brazier_is_warm() -> void:
	assert_false(Warmth.is_near_campfire(_state, _c.player.position))
	_put(T, &"brazier")
	assert_true(Warmth.is_near_campfire(_state, _c.player.position))


# --- Teleporters --------------------------------------------------------------------------


func test_teleporters_pair_up() -> void:
	for x: int in 5:
		_put(Vector2i(20 + x * 2, 20), &"teleporter")
	assert_eq(_links(), [0, 0, 1, 1, 2] as Array[int], "each joins the one that is alone")
	assert_eq(Teleporters.partner_of(_state.world, Vector2i(22, 20)), Vector2i(20, 20))
	assert_eq(Teleporters.partner_of(_state.world, Vector2i(28, 20)), Structures.NOWHERE)
	assert_eq(Teleporters.partner_of(_state.world, Vector2i(5, 5)), Structures.NOWHERE)
	for x: int in range(5, 18):
		_put(Vector2i(20 + x * 2, 20), &"teleporter")
	assert_eq(_links().slice(14), [7, 7, -1, -1] as Array[int], "all colours used")
	assert_eq(Teleporters.partner_of(_state.world, Vector2i(52, 20)), Structures.NOWHERE)


func test_the_hammer_changes_the_colour() -> void:
	_put(T, &"teleporter")
	_put(Vector2i(30, 20), &"teleporter")
	_put(Vector2i(32, 20), &"teleporter")
	_put(Vector2i(34, 20), &"teleporter")
	_c.hold(&"hammer")
	var events: Array[GameEvent] = _c.step(InteractCommand.new(T))
	assert_eq(CombatFixture.of_type(events, &"teleporter_linked")[0].data, {"tile": T, "link": 2}, "1 has two already")
	assert_eq(_c.player.position, CombatFixture.new().player.position, "it does not jump")
	for i: int in 6:
		_c.step(InteractCommand.new(T))
	assert_eq(Teleporters.link_of(_state.world, T), 0, "round again")


func test_a_jump() -> void:
	var far: Vector2i = Vector2i(40, 40)
	_put(T, &"teleporter")
	assert_eq(CombatFixture.rejection(_c.step(InteractCommand.new(T))), "needs a second teleporter of this colour")
	_put(far, &"teleporter")
	var from: Vector2 = _c.player.position
	var events: Array[GameEvent] = _c.step(InteractCommand.new(T))
	assert_eq(CombatFixture.of_type(events, &"player_teleported")[0].data,
			{"from": from, "position": WorldMap.tile_to_world(far), "tile": T, "to_tile": far})
	assert_eq(_c.player.position, WorldMap.tile_to_world(far))
	assert_eq(Interaction.target(_state, 1)["tile"], far, "it stands on it: the key goes back")
	var back: InteractCommand = HeldItemActions.interact_for(_state, 1, far + _c.player.facing) as InteractCommand
	assert_eq(back.tile, far)
	assert_eq(CombatFixture.rejection(_c.step(InteractCommand.new(far))), "teleporter is recharging")
	_c.steps(600)
	assert_eq(CombatFixture.rejection(_c.step(InteractCommand.new(far))), "")
	assert_eq(_c.player.position, WorldMap.tile_to_world(T))


func test_a_jump_needs_room() -> void:
	var far: Vector2i = Vector2i(40, 40)
	_put(T, &"teleporter")
	_put(far, &"teleporter")
	_c.enemy(&"slime", WorldState.tile_center(far), 100)
	_state.entities.clear()
	MapFixture.add_player(_state, WorldMap.tile_to_world(far), 2)
	_c.step(InteractCommand.new(T))
	var landed: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(_c.player.position))
	assert_true(landed != far and landed.distance_to(far) < 2, "beside the friend: %s" % landed)
	_c.put_player(CombatFixture.START)
	_c.player.teleport_cooldown_ticks = 0
	for y: int in range(37, 44):
		for x: int in range(37, 44):
			if Vector2i(x, y) != far:
				_c.place_wall(Vector2i(x, y))
	assert_eq(CombatFixture.rejection(_c.step(InteractCommand.new(T))), "no room on the other side")
	_state.players.erase(2)
	assert_eq(CombatFixture.rejection(_c.step(InteractCommand.new(T))), "")
