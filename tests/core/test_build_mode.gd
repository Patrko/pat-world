extends TestCase
## Build mode and what stands afterwards (SPEC 11.5): BuildCommand and its price, BuildMenu,
## roofs, hangings, health, repair, gates and rooms, Shelter, and saving all of it.

const START: Vector2 = Vector2(168, 168) # feet centre on tile (10, 10)
const T: Vector2i = Vector2i(11, 10)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(40, 40, 4)
	# Saved states can take the hand-made map back instead of generating one.
	_state.world.map.world_seed = _state.world.seed
	_state.world.map.gen_version = _state.world.gen_version
	_player = MapFixture.add_player(_state, START)
	_sim = Simulation.new(_state)


func _run(commands: Array[Command]) -> Array[GameEvent]:
	for cmd: Command in commands:
		_sim.submit(cmd)
	return _sim.step()


func _put(tile: Vector2i, id: StringName) -> void:
	_state.world.put_structure(tile, WorldState.make_structure_entry(id))


func _hold(item_id: StringName, count: int = 1) -> void:
	_player.inventory.set_slot(0, ItemStack.new(item_id, count))
	_player.hotbar_index = 0


func _on_ground() -> Dictionary:
	var out: Dictionary = {}
	for id: int in _state.entities:
		var e: EntityState = _state.entities[id]
		if e.kind == EntityState.KIND_GROUND_ITEM:
			out[e.def_id] = SerialUtil.to_int(out.get(e.def_id), 0) + GroundItems.count_of(e)
	return out


func _reason(id: StringName, tile: Vector2i = T) -> String:
	return Building.build_check(_state, 1, id, tile)


# --- Paying ---------------------------------------------------------------------------


func test_building_takes_the_materials() -> void:
	_put(Vector2i(4, 10), &"workbench")
	_player.inventory.add(&"stone", 9)
	var events: Array[GameEvent] = _run([BuildCommand.new(&"stone_wall", T)])
	assert_eq(CombatFixture.rejection(events), "")
	var placed: Array[GameEvent] = CombatFixture.of_type(events, &"structure_placed")
	assert_eq([placed.size(), placed[0].data, placed[0].player_id], [1, {"tile": T, "id": &"stone_wall"}, 1])
	assert_eq(CombatFixture.of_type(events, &"inventory_changed").size(), 1)
	assert_eq(_state.world.structures[T], {"id": &"stone_wall"})
	assert_eq(_player.inventory.count_of(&"stone"), 5)
	assert_eq(_player.inventory.count_of(&"stone_wall"), 0, "no item in between")


func test_a_finished_piece_is_used_first() -> void:
	_player.inventory.add(&"stone", 9)
	_player.inventory.add(&"stone_wall", 1)
	assert_eq(_reason(&"stone_wall"), "", "and needs no workbench")
	_run([BuildCommand.new(&"stone_wall", T)])
	assert_eq([_player.inventory.count_of(&"stone"), _player.inventory.count_of(&"stone_wall")], [9, 0])
	assert_eq(_reason(&"stone_wall", Vector2i(11, 11)), "needs a workbench nearby")


func test_a_recipe_that_makes_two_leaves_one() -> void:
	_player.inventory.add(&"wood", 1)
	_player.inventory.add(&"fiber", 1)
	_run([BuildCommand.new(&"torch", T)])
	assert_eq(_state.world.structure_id_at(T), &"torch")
	assert_eq([_player.inventory.count_of(&"wood"), _player.inventory.count_of(&"torch")], [0, 1])
	_run([BuildCommand.new(&"torch", Vector2i(11, 11))])
	assert_eq([_state.world.structure_id_at(Vector2i(11, 11)), _player.inventory.count_of(&"torch")], [&"torch", 0])


func test_reasons_not_to_build() -> void:
	_put(Vector2i(4, 10), &"workbench")
	assert_eq(_reason(&"wall"), "missing materials")
	_player.inventory.add(&"wood", 99)
	_player.inventory.add(&"fiber", 99)
	assert_eq(_reason(&"wall"), "")
	assert_eq(_reason(&"no_such_thing"), "unknown structure")
	assert_eq(_reason(&""), "unknown structure")
	assert_eq(_reason(&"wall", Vector2i(10, 10)), "something is in the way", "not into a player")
	assert_eq(_reason(&"wall", Vector2i(14, 10)), "", "four tiles further")
	assert_eq(_reason(&"wall", Vector2i(16, 10)), "out of reach")
	assert_eq(_reason(&"wall", Vector2i(-1000000, 5)), "out of reach")
	MapFixture.set_water(_state, Vector2i(12, 10))
	assert_eq(_reason(&"wall", Vector2i(12, 10)), "cannot build on water")
	MapFixture.set_node(_state, Vector2i(12, 11), NodeTypes.ROCK)
	assert_eq(_reason(&"wall", Vector2i(12, 11)), "resource node in the way")
	_state.world.erase_structure(Vector2i(4, 10))
	_put(Vector2i(1, 10), &"workbench")
	assert_eq(_reason(&"wall"), "needs a workbench nearby", "nine tiles away")
	assert_eq(_reason(&"hedge"), "", "a hedge needs none")
	_player.fainted = true
	assert_eq(_reason(&"hedge"), "player fainted")


func test_two_players_on_one_tile_in_one_tick() -> void:
	var friend: PlayerState = MapFixture.add_player(_state, Vector2(200, 168), 2)
	for player: PlayerState in [_player, friend]:
		player.inventory.add(&"fiber", 10)
		player.inventory.add(&"wood", 10)
	var mine: BuildCommand = BuildCommand.new(&"hedge", T)
	var theirs: BuildCommand = BuildCommand.new(&"torch", T)
	theirs.player_id = 2
	var events: Array[GameEvent] = _run([mine, theirs])
	assert_eq(CombatFixture.of_type(events, &"structure_placed").size(), 1)
	assert_eq(CombatFixture.rejection(events), "structure in the way")
	assert_eq(_state.world.structure_id_at(T), &"hedge", "the first one wins")
	assert_eq([_player.inventory.count_of(&"wood"), friend.inventory.count_of(&"wood")], [9, 10], "the second pays nothing")


func test_a_line_in_one_tick() -> void:
	_player.inventory.add(&"stone", 5)
	var line: Array[Command] = []
	for x: int in range(6, 14):
		line.append(BuildCommand.new(&"gravel_path", Vector2i(x, 12)))
	var events: Array[GameEvent] = _run(line)
	assert_eq(_state.world.floors.size(), 5, "as far as the stone goes")
	assert_eq(CombatFixture.of_type(events, &"command_rejected").size(), 3)
	assert_eq(_player.inventory.count_of(&"stone"), 0)


func test_menu_entries() -> void:
	_player.inventory.add(&"wood", 7)
	_player.inventory.add(&"door", 1)
	var by_id: Dictionary = {}
	for category: StringName in BuildMenu.categories():
		for entry: BuildMenu.Entry in BuildMenu.entries(_state, 1, category):
			by_id[entry.structure_id] = entry
	var wall: BuildMenu.Entry = by_id[&"wall"]
	assert_eq([wall.cost, wall.missing, wall.station, wall.is_station_near, wall.is_affordable, wall.reason],
			[{&"wood": 3}, {}, &"workbench", false, false, "needs a workbench nearby"])
	assert_eq([by_id[&"door"].owned, by_id[&"door"].is_affordable], [1, true])
	_put(Vector2i(8, 8), &"workbench")
	assert_true(BuildMenu.entry_for(_state, _player, ContentDB.structure(&"wall")).is_affordable)
	var big: BuildMenu.Entry = BuildMenu.entry_for(_state, _player, ContentDB.structure(&"big_chest"))
	assert_eq([big.missing, big.reason], [{&"wood": 9, &"nails": 4}, "missing materials"])
	assert_eq(BuildMenu.entries(_state, 9, &"walls").size(), 0)


# --- Roofs, hangings, the hammer --------------------------------------------------------


func test_roofs_need_a_wall_nearby() -> void:
	_player.inventory.add(&"thatch_roof", 9)
	assert_eq(_reason(&"thatch_roof"), "needs a wall within 4 tiles")
	_put(Vector2i(15, 14), &"fence")
	assert_eq(_reason(&"thatch_roof"), "needs a wall within 4 tiles", "a fence holds no roof")
	_put(Vector2i(15, 14), &"window_wall")
	assert_eq(_reason(&"thatch_roof"), "")
	_run([BuildCommand.new(&"thatch_roof", T)])
	assert_eq(_state.world.roof_at(T), &"thatch_roof")
	assert_eq(_reason(&"thatch_roof"), "roof already there")
	assert_false(Collision.is_tile_blocked(_state, T))
	_hold(&"campfire")
	assert_eq(PlaceStructureCommand.new(T).validate(_state), "", "there is room under it")


func test_the_hammer_works_from_the_top() -> void:
	_put(Vector2i(12, 9), &"wall")
	_put(T, &"table")
	_state.world.floors[T] = &"stone_floor"
	_state.world.roofs[T] = &"tile_roof"
	_hold(&"hammer")
	var order: Array = []
	for i: int in 3:
		assert_true(HeldItemActions.command_for(_state, 1, T) is RemoveStructureCommand)
		for e: GameEvent in CombatFixture.of_type(_run([RemoveStructureCommand.new(T)]), &"structure_removed"):
			order.append(e.data["id"])
	assert_eq(order, [&"tile_roof", &"table", &"stone_floor"])
	assert_eq(RemoveStructureCommand.new(T).validate(_state), "nothing to remove")
	assert_eq(_player.inventory.count_of(&"tile_roof"), 1)


func test_what_a_wall_held_falls_with_it() -> void:
	_put(T, &"wall")
	_put(Vector2i(17, 10), &"wall")
	_player.inventory.add(&"painting", 1)
	assert_eq(_reason(&"painting", Vector2i(12, 10)), "needs a wall behind it")
	_run([BuildCommand.new(&"painting", Vector2i(11, 11))])
	assert_eq(_state.world.structure_id_at(Vector2i(11, 11)), &"painting")
	for x: int in [9, 12, 13, 14]:
		_state.world.roofs[Vector2i(x, 10)] = &"thatch_roof"
	_hold(&"hammer")
	var events: Array[GameEvent] = _run([RemoveStructureCommand.new(T)])
	assert_eq(CombatFixture.of_type(events, &"structure_removed").size(), 4, "wall, painting, two roofs")
	assert_eq(_state.world.roofs.keys(), [Vector2i(13, 10), Vector2i(14, 10)], "the other wall still holds these")
	assert_eq(_on_ground(), {&"painting": 1, &"thatch_roof": 2})


# --- Health ------------------------------------------------------------------------------


func test_damage_and_repair() -> void:
	_put(T, &"wall")
	assert_eq([Structures.hp_of(_state.world, T), Structures.is_damaged(_state.world, T)], [60, false])
	var events: Array[GameEvent] = Structures.damage(_state, T, 45, &"goblin")
	assert_eq(events.size(), 1)
	assert_eq([events[0].type, events[0].player_id, events[0].data], [&"structure_damaged", 0,
			{"tile": T, "id": &"wall", "damage": 45, "hp_left": 15, "max_hp": 60, "source": &"goblin"}])
	assert_eq(_state.world.structures[T], {"id": &"wall", "hp": 15}, "stored only now")
	_hold(&"hammer")
	assert_true(HeldItemActions.command_for(_state, 1, T) is RemoveStructureCommand, "nothing to repair it with")
	assert_eq(RepairStructureCommand.new(T).validate(_state), "missing materials")
	_player.inventory.add(&"wood", 3)
	assert_true(HeldItemActions.command_for(_state, 1, T) is RepairStructureCommand)
	events = _run([RepairStructureCommand.new(T)])
	assert_eq(CombatFixture.of_type(events, &"structure_repaired")[0].data, {"tile": T, "id": &"wall", "hp_left": 45, "max_hp": 60})
	assert_eq(RepairStructureCommand.new(T).validate(_state), "action on cooldown")
	for i: int in 10:
		_sim.step()
	_run([RepairStructureCommand.new(T)])
	assert_eq(_state.world.structures[T], {"id": &"wall"}, "as new")
	assert_eq(_player.inventory.count_of(&"wood"), 1)
	assert_true(HeldItemActions.command_for(_state, 1, T) is RemoveStructureCommand)
	_player.action_cooldown_ticks = 0
	assert_eq(RepairStructureCommand.new(T).validate(_state), "nothing to repair")


func test_destruction_drops_half_and_the_contents() -> void:
	_put(T, &"big_chest")
	_state.world.container_at(T).set_slot(31, ItemStack.new(&"coal", 7))
	assert_eq(Structures.damage(_state, T, 0, &"x").size(), 0)
	assert_eq(Structures.damage(_state, Vector2i(5, 5), 10, &"x").size(), 0, "nothing there")
	var types: Array = []
	for e: GameEvent in Structures.damage(_state, T, 1000, &"slime"):
		types.append(e.type)
	assert_eq(types, [&"structure_damaged", &"structure_destroyed", &"structure_removed"])
	assert_false(_state.world.structures.has(T))
	assert_eq(_on_ground(), {&"coal": 7, &"wood": 8, &"nails": 2})


func test_enemies_leave_buildings_alone() -> void:
	var fight: CombatFixture = CombatFixture.new()
	for x: int in range(8, 13):
		for y: int in [8, 12]:
			fight.place_wall(Vector2i(x, y))
	for y: int in range(9, 12):
		fight.place_wall(Vector2i(8, y))
		fight.place_wall(Vector2i(12, y))
	fight.engage(fight.enemy(&"goblin", Vector2(230, 165)))
	fight.steps(300)
	assert_eq(fight.state.world.structures.size(), 16)
	for tile: Vector2i in fight.state.world.structures:
		assert_false(Structures.is_damaged(fight.state.world, tile))


# --- Rooms --------------------------------------------------------------------------------


## A ring of `id` around (20, 20) with `gate` in its south side.
func _ring(id: StringName, gate: StringName) -> void:
	for y: int in range(18, 23):
		for x: int in range(18, 23):
			if x in [18, 22] or y in [18, 22]:
				_put(Vector2i(x, y), gate if Vector2i(x, y) == Vector2i(20, 22) else id)


func test_every_wall_and_gate_closes_a_room() -> void:
	var inside: Vector2i = Vector2i(20, 20)
	for ring: Array in [[&"stone_wall", &"stone_door"], [&"brick_wall", &"iron_door"], [&"iron_wall", &"window_wall"],
			[&"brick_window", &"door"], [&"fence", &"fence_gate"], [&"hedge", &"hedge"]]:
		_ring(ring[0], ring[1])
		assert_true(Enclosure.is_enclosed(_state, inside), "%s closed" % ring[0])
		var is_room: bool = not (ring[0] in [&"fence", &"hedge"])
		assert_eq(Shelter.is_sheltered(_state, inside), is_room, "%s against rain" % ring[0])
		if _state.world.structures[Vector2i(20, 22)].has(WorldState.KEY_OPEN):
			_state.world.structures[Vector2i(20, 22)][WorldState.KEY_OPEN] = true
			assert_false(Collision.is_tile_blocked(_state, Vector2i(20, 22)))
			assert_false(Enclosure.is_enclosed(_state, inside), "%s open" % ring[1])
			assert_eq(Shelter.is_sheltered(_state, inside), is_room, "an open door lets no rain in")


func test_shelter() -> void:
	assert_false(Shelter.is_sheltered(_state, Vector2i(20, 20)), "open land")
	_state.world.roofs[Vector2i(20, 20)] = &"thatch_roof"
	assert_true(Shelter.is_sheltered(_state, Vector2i(20, 20)))
	assert_true(Shelter.is_position_sheltered(_state, WorldMap.tile_to_world(Vector2i(20, 20))))
	assert_false(Shelter.is_sheltered(_state, Vector2i(21, 20)), "only right under it")
	assert_false(Shelter.is_sheltered(_state, Vector2i(-5, 0)))
	_ring(&"wall", &"door")
	assert_true(Shelter.is_sheltered(_state, Vector2i(21, 20)), "a room")
	assert_false(Shelter.is_sheltered(_state, Vector2i(18, 18)), "not in the wall")
	_state.world.erase_structure(Vector2i(19, 18))
	assert_false(Shelter.is_sheltered(_state, Vector2i(21, 20)), "a hole in it")


func test_a_gate_stops_animals_and_opens() -> void:
	_put(T, &"fence_gate")
	assert_true(Collision.is_tile_blocked(_state, T))
	_run([InteractCommand.new(T)])
	assert_false(Collision.is_tile_blocked(_state, T))


# --- Containers ----------------------------------------------------------------------------


func test_big_chest_and_barrel() -> void:
	_put(T, &"big_chest")
	_put(Vector2i(9, 10), &"barrel")
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 5))
	_run([ContainerMoveCommand.new(&"player", 0, T, 31)])
	assert_eq(_state.world.container_at(T).get_slot(31).count, 5)
	_run([ContainerMoveCommand.new(T, 31, Vector2i(9, 10), 11, 2)])
	assert_eq(_state.world.container_at(Vector2i(9, 10)).get_slot(11).count, 2)
	assert_eq(ContainerMoveCommand.new(T, 32, &"player", 0).validate(_state), "slot out of range")
	assert_eq(ContainerMoveCommand.new(T, 31, Vector2i(9, 10), 12).validate(_state), "slot out of range")


func test_containers_that_take_only_some_things() -> void:
	_put(T, &"ballista")
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 5))
	_player.inventory.set_slot(1, ItemStack.new(&"arrow", 9))
	var no: String = "does not go in there"
	assert_eq(ContainerMoveCommand.new(&"player", 0, T, 0).validate(_state), no)
	assert_eq(ContainerMoveCommand.new(&"player", 0, T, 0, 2).validate(_state), no)
	assert_eq(CombatFixture.rejection(_run([ContainerMoveCommand.new(&"player", 1, T, 0)])), "")
	assert_eq(ContainerMoveCommand.new(T, 0, &"player", 0).validate(_state), no, "a swap would put the wood in")
	assert_eq(ContainerMoveCommand.new(T, 0, &"player", 1).validate(_state), "", "taking out is fine")
	_put(T, &"armor_stand")
	_player.inventory.set_slot(2, ItemStack.new(&"iron_armor", 1))
	_player.inventory.set_slot(3, ItemStack.new(&"iron_sword", 1))
	assert_eq(ContainerMoveCommand.new(&"player", 0, T, 0).validate(_state), no)
	assert_eq(ContainerMoveCommand.new(&"player", 2, T, 0).validate(_state), "")
	assert_eq(ContainerMoveCommand.new(&"player", 3, T, 0).validate(_state), "")


# --- Saving --------------------------------------------------------------------------------


## The state after a save file: text and back (the test map kept).
func _reloaded() -> GameState:
	var text: String = JSON.stringify(SerialUtil.json_safe(_state.to_dict()), "", false, true)
	var d: Dictionary = SerialUtil.from_json_safe(JSON.parse_string(text))
	return GameState.from_dict(d, _state.world.map)


func test_everything_built_is_saved() -> void:
	_put(T, &"stone_wall")
	Structures.damage(_state, T, 7, &"x")
	_state.world.roofs[Vector2i(3, 4)] = &"tile_roof"
	_state.world.structure_day = 6
	_player.teleport_cooldown_ticks = 33
	for id: StringName in [&"ballista", &"beehive", &"teleporter", &"big_chest", &"fence_gate"]:
		Structures.place(_state, ContentDB.structure(id), Vector2i(_state.world.structures.size() * 2, 20), 1)
	var hive: Vector2i = Vector2i(4, 20)
	_state.world.structures[hive][WorldState.KEY_STOCK] = 2
	_state.world.structures[hive][WorldState.KEY_DAYS] = 1
	_state.world.structures[Vector2i(2, 20)][WorldState.KEY_READY] = 900
	var loaded: GameState = _reloaded()
	assert_eq(JSON.stringify(loaded.to_dict()), JSON.stringify(_state.to_dict()))
	assert_eq(StateHash.of_state(loaded), StateHash.of_state(_state))
	assert_eq([Structures.hp_of(loaded.world, T), loaded.world.roof_at(Vector2i(3, 4)), loaded.world.structure_day,
			loaded.players[1].teleport_cooldown_ticks], [153, &"tile_roof", 6, 33])
	assert_eq(loaded.world.structure_int(Vector2i(2, 20), WorldState.KEY_OWNER), 1)
	assert_eq(loaded.world.working_structures(StructureDef.WORK_HIVE), [hive] as Array[Vector2i])
	var copy: WorldState = _state.world.frozen_copy()
	assert_eq(JSON.stringify(copy.to_dict()), JSON.stringify(_state.world.to_dict()), "the copy for a friend has it too")
	_state.world.roofs.clear()
	assert_eq(copy.roofs.size(), 1)


func test_the_hash_sees_what_is_new() -> void:
	_put(T, &"beehive")
	var changes: Array[Callable] = [
		func() -> void: Structures.damage(_state, T, 1, &"x"),
		func() -> void: _state.world.structures[T][WorldState.KEY_STOCK] = 1,
		func() -> void: _state.world.roofs[T] = &"tile_roof",
		func() -> void: _state.world.structure_day = 3,
		func() -> void: _player.teleport_cooldown_ticks = 5,
	]
	for change: Callable in changes:
		var before: String = StateHash.of_state(_state)
		change.call()
		assert_ne(StateHash.of_state(_state), before)


func test_an_older_save_and_broken_values() -> void:
	_put(T, &"wall")
	var d: Dictionary = _state.to_dict()
	d["version"] = 4
	d["world"].erase("roofs")
	d["world"].erase("structure_day")
	d["players"]["1"].erase("teleport_cooldown_ticks")
	var old: GameState = GameState.from_dict(d, _state.world.map)
	assert_eq([old.world.structures[T], old.world.roofs.size(), old.world.structure_day], [{"id": &"wall"}, 0, -1])
	for hp: Variant in [0, -5, 60, 1000]:
		d["world"]["structures"][SerialUtil.vec2i_key(T)]["hp"] = hp
		assert_false(Structures.is_damaged(GameState.from_dict(d, _state.world.map).world, T), "hp %s" % hp)
	d["world"]["roofs"] = {"3,3": "no_such_roof", "nonsense": "tile_roof", "4,4": "tile_roof"}
	var state: GameState = GameState.from_dict(d, _state.world.map)
	assert_eq(SaveSanitizer.drop_unknown_content(state).size(), 1)
	assert_eq(state.world.roofs, {Vector2i(4, 4): &"tile_roof"} as Dictionary[Vector2i, StringName])
