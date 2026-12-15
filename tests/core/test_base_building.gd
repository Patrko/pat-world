extends TestCase
## Base building (SPEC 4.7): PlaceStructureCommand, RemoveStructureCommand, doors,
## chests (InteractCommand + ContainerMoveCommand), light sources and Enclosure.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
const T: Vector2i = Vector2i(11, 10) # right of the feet tile
const OWN: Vector2i = Vector2i(10, 10) # the tile under the player's feet
const FAR: Vector2i = Vector2i(13, 10) # 40 px from the feet centre: out of reach

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 4)
	_player = MapFixture.add_player(_state, START)
	_player.facing = Vector2i.RIGHT
	_player.hotbar_index = 2
	_sim = Simulation.new(_state)


func _hold(item_id: StringName, count: int = 1) -> void:
	_player.inventory.set_slot(2, null if item_id.is_empty() else ItemStack.new(item_id, count))


func _held() -> ItemStack:
	return _player.inventory.get_slot(2)


func _run(cmd: Command) -> Array[GameEvent]:
	_sim.submit(cmd)
	return _sim.step()


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


func _rejection(events: Array[GameEvent]) -> String:
	var rejected: Array[GameEvent] = _events_of(events, &"command_rejected")
	return "" if rejected.is_empty() else str(rejected[0].data["reason"])


func _reason(cmd: Command) -> String:
	return cmd.validate(_state)


func _place(tile: Vector2i, item_id: StringName) -> Array[GameEvent]:
	_hold(item_id)
	return _run(PlaceStructureCommand.new(tile))


## What a save does: JSON text and back.
func _round_trip(d: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(JSON.stringify(d, "", true, true))
	if not parsed is Dictionary:
		fail("JSON round trip did not give a Dictionary")
		return {}
	return parsed


## The world saved and loaded (with the test map, which worldgen cannot rebuild).
func _reloaded_world() -> WorldState:
	var w: WorldState = WorldState.from_dict(_round_trip(_state.world.to_dict()))
	w.map = _state.world.map
	return w


func _ground_items() -> Array[EntityState]:
	var out: Array[EntityState] = []
	for id: int in _state.entities:
		if _state.entities[id].kind == EntityState.KIND_GROUND_ITEM:
			out.append(_state.entities[id])
	return out


func _add_entity(kind: StringName, pos: Vector2) -> EntityState:
	var e: EntityState = EntityState.new(_state.next_entity_id, kind, &"slime")
	_state.next_entity_id += 1
	e.position = pos
	_state.entities[e.id] = e
	return e


# --- Placing -----------------------------------------------------------------------


func test_place_wall() -> void:
	_hold(&"wall", 3)
	var events: Array[GameEvent] = _run(PlaceStructureCommand.new(T))
	assert_eq(_rejection(events), "")
	var placed: Array[GameEvent] = _events_of(events, &"structure_placed")
	if assert_eq(placed.size(), 1):
		assert_eq(placed[0].data, {"tile": T, "id": &"wall"})
		assert_eq(placed[0].player_id, 1)
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)
	assert_eq(_state.world.structures[T], {"id": &"wall"})
	assert_eq(_held().count, 2, "one item used")
	assert_true(Collision.is_tile_blocked(_state, T), "the wall blocks")
	_hold(&"wall", 1)
	_run(PlaceStructureCommand.new(Vector2i(10, 9)))
	assert_null(_held(), "the last item is used up")


func test_new_entries_by_kind() -> void:
	for item: StringName in [&"door", &"chest"]:
		_place(T, item)
		var entry: Dictionary = _state.world.structures[T]
		_state.world.structures.erase(T)
		if item == &"door":
			assert_eq(entry, {"id": &"door", "open": false}, "doors start closed")
		else:
			var inventory: Inventory = entry["inventory"]
			assert_eq(inventory.slot_count(), 16, "a chest has 16 slots")
			assert_eq(inventory.first_empty_slot(), 0, "and starts empty")


func test_floor_and_object_layers() -> void:
	assert_eq(_rejection(_place(T, &"floor")), "")
	assert_eq(_state.world.floors.keys(), [T])
	assert_eq(_state.world.floor_at(T), &"floor")
	assert_false(_state.world.structures.has(T), "floors are their own layer")
	assert_false(Collision.is_tile_blocked(_state, T), "floors never block")
	assert_eq(_rejection(_place(T, &"floor")), "floor already there")
	assert_eq(_rejection(_place(T, &"chest")), "", "an object on a floor")
	assert_eq(_rejection(_place(T, &"torch")), "structure in the way")
	var below: Vector2i = Vector2i(11, 11)
	assert_eq(_rejection(_place(below, &"workbench")), "")
	assert_eq(_rejection(_place(below, &"floor")), "", "a floor under an object")
	assert_eq(_state.world.floor_at(below), &"floor")
	assert_eq(_state.world.structure_id_at(below), &"workbench")


func test_place_rejections() -> void:
	for item: StringName in [&"", &"wood", &"hammer", &"no_such_item"]:
		_hold(item)
		assert_eq(_reason(PlaceStructureCommand.new(T)), "not placeable", "holding %s" % item)
	_hold(&"wall")
	assert_eq(_reason(PlaceStructureCommand.new(FAR)), "out of reach")
	assert_eq(_reason(PlaceStructureCommand.new(Vector2i(12, 10))), "", "24 px is in reach")
	MapFixture.set_water(_state, T)
	assert_eq(_reason(PlaceStructureCommand.new(T)), "cannot build on water")
	_hold(&"floor")
	assert_eq(_reason(PlaceStructureCommand.new(T)), "cannot build on water", "floors too")
	_state.world.map.terrain[_state.world.map.index_of(T)] = Terrain.GRASS
	_state.world.map.dwellings[&"hermit"] = Rect2i(T, Vector2i(1, 1))
	assert_eq(_reason(PlaceStructureCommand.new(T)), "blocked", "dwelling footprint")
	_state.world.map.dwellings.clear()
	_state.world.tile_overrides[T] = Terrain.TILLED_DRY
	assert_eq(_reason(PlaceStructureCommand.new(T)), "tilled soil in the way")
	_state.world.crops[T] = WorldState.make_crop_entry(&"wheat", 1, 0, false)
	assert_eq(_reason(PlaceStructureCommand.new(T)), "crop in the way")
	_state.world.crops.erase(T)
	_state.world.tile_overrides.erase(T)
	_player.fainted = true
	assert_eq(_reason(PlaceStructureCommand.new(T)), "player fainted")
	_player.fainted = false
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(T)
	cmd.player_id = 9
	assert_eq(_reason(cmd), "unknown player")
	assert_eq(_reason(PlaceStructureCommand.new(T)), "")


func test_place_on_resource_nodes() -> void:
	_hold(&"wall")
	for node: StringName in [&"oak_tree", &"berry_bush", &"fiber_grass", &"rock"]:
		MapFixture.set_node(_state, T, node)
		_state.world.node_state.erase(T)
		assert_eq(_reason(PlaceStructureCommand.new(T)), "resource node in the way", "live %s" % node)
	for node: StringName in [&"oak_tree", &"berry_bush"]:
		MapFixture.set_node(_state, T, node)
		_state.world.node_state[T] = WorldState.make_node_entry(8, true, 999999)
		assert_eq(_reason(PlaceStructureCommand.new(T)), "resource node in the way", "%s remains" % node)
		_state.world.node_state[T] = WorldState.make_node_entry(2, false, 0)
		assert_eq(_reason(PlaceStructureCommand.new(T)), "resource node in the way", "%s half gathered" % node)


func test_place_on_a_fully_depleted_node_removes_it() -> void:
	MapFixture.set_node(_state, T, &"rock")
	var regrow_tick: int = _state.clock.total_ticks() + 3
	_state.world.node_state[T] = WorldState.make_node_entry(6, true, regrow_tick)
	assert_eq(_rejection(_place(T, &"wall")), "")
	assert_true(_state.world.removed_nodes.has(T), "the node is gone for good")
	assert_false(_state.world.node_state.has(T))
	assert_eq(_state.world.node_id_at(T), &"")
	assert_eq(_state.world.map.node_at(T), &"rock", "the generated map is not changed")
	_hold(&"hammer")
	_run(RemoveStructureCommand.new(T))
	for i: int in 10:
		assert_eq(_events_of(_sim.step(), &"node_regrown").size(), 0, "never regrows")
	assert_eq(_state.world.node_id_at(T), &"")
	assert_eq(Interaction.contents(_state, T)["kind"], Interaction.KIND_NONE)
	assert_eq(_reason(GatherCommand.new(T)), "no resource node")
	assert_eq(_reloaded_world().node_id_at(T), &"", "removal survives a save")


func test_blocking_structure_needs_a_free_tile() -> void:
	var other: PlayerState = MapFixture.add_player(_state, WorldMap.tile_to_world(T) + Vector2(0, 8), 2)
	_hold(&"wall")
	assert_eq(_reason(PlaceStructureCommand.new(T)), "something is in the way", "another player")
	_hold(&"torch")
	assert_eq(_reason(PlaceStructureCommand.new(T)), "", "a torch does not block")
	_hold(&"floor")
	assert_eq(_reason(PlaceStructureCommand.new(T)), "", "nor does a floor")
	_hold(&"chest")
	other.fainted = true
	assert_eq(_reason(PlaceStructureCommand.new(T)), "something is in the way", "a fainted body counts")
	# Feet on tile (10, 11), 4 px left of its right edge: the 10 px box reaches x 177,
	# into tile (11, 11).
	other.position = Vector2(172, 184)
	assert_eq(_reason(PlaceStructureCommand.new(Vector2i(11, 11))), "something is in the way",
			"the box overlaps the tile right of its feet tile")
	other.position = Vector2(300, 300)
	assert_eq(_reason(PlaceStructureCommand.new(T)), "")
	assert_eq(_reason(PlaceStructureCommand.new(OWN)), "something is in the way", "not on the placer itself")
	var enemy: EntityState = _add_entity(EntityState.KIND_ENEMY, WorldMap.tile_to_world(T))
	assert_eq(_reason(PlaceStructureCommand.new(T)), "something is in the way", "an enemy")
	enemy.kind = EntityState.KIND_NPC
	assert_eq(_reason(PlaceStructureCommand.new(T)), "something is in the way", "an NPC")
	enemy.kind = EntityState.KIND_GROUND_ITEM
	assert_eq(_reason(PlaceStructureCommand.new(T)), "", "a ground item is no body")


func test_validate_does_not_change_state() -> void:
	MapFixture.set_node(_state, T, &"rock")
	_state.world.node_state[T] = WorldState.make_node_entry(6, true, 999999)
	_hold(&"wall")
	var before: Dictionary = _state.to_dict()
	PlaceStructureCommand.new(T).validate(_state)
	Building.place_check(_state, 1, T)
	RemoveStructureCommand.new(T).validate(_state)
	InteractCommand.new(T).validate(_state)
	ContainerMoveCommand.new(&"player", 2, T, 0).validate(_state)
	assert_eq(_state.to_dict(), before)


# --- Removing ----------------------------------------------------------------------


func test_remove_returns_the_item() -> void:
	_place(T, &"wall")
	_hold(&"hammer")
	var events: Array[GameEvent] = _run(RemoveStructureCommand.new(T))
	assert_eq(_rejection(events), "")
	var removed: Array[GameEvent] = _events_of(events, &"structure_removed")
	if assert_eq(removed.size(), 1):
		assert_eq(removed[0].data, {"tile": T, "id": &"wall"})
	var gained: Array[GameEvent] = _events_of(events, &"items_gained")
	if assert_eq(gained.size(), 1):
		assert_eq(gained[0].data, {"items": {"wall": 1}, "source": "structure"})
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)
	assert_false(_state.world.structures.has(T))
	assert_eq(_player.inventory.count_of(&"wall"), 1)
	assert_eq(_held().item_id, &"hammer", "the hammer stays")
	assert_false(Collision.is_tile_blocked(_state, T))


func test_remove_object_before_floor() -> void:
	_place(T, &"floor")
	_place(T, &"torch")
	_hold(&"hammer")
	assert_eq(_events_of(_run(RemoveStructureCommand.new(T)), &"structure_removed")[0].data["id"], &"torch")
	assert_eq(_state.world.floor_at(T), &"floor", "the floor stays")
	assert_eq(_events_of(_run(RemoveStructureCommand.new(T)), &"structure_removed")[0].data["id"], &"floor")
	assert_false(_state.world.has_structure_or_floor(T))
	assert_eq([_player.inventory.count_of(&"torch"), _player.inventory.count_of(&"floor")], [1, 1])
	assert_eq(_reason(RemoveStructureCommand.new(T)), "nothing to remove")


func test_remove_rejections() -> void:
	_place(T, &"wall")
	for item: StringName in [&"", &"wood", &"stone_pickaxe", &"wall"]:
		_hold(item)
		assert_eq(_reason(RemoveStructureCommand.new(T)), "needs a hammer", "holding %s" % item)
	_hold(&"hammer")
	assert_eq(_reason(RemoveStructureCommand.new(Vector2i(11, 11))), "nothing to remove")
	_state.world.structures[FAR] = WorldState.make_structure_entry(&"wall")
	assert_eq(_reason(RemoveStructureCommand.new(FAR)), "out of reach")
	_player.hp = 0
	assert_eq(_reason(RemoveStructureCommand.new(T)), "player fainted")


func test_remove_chest_drops_its_contents() -> void:
	_place(T, &"chest")
	var chest: Inventory = _state.world.container_at(T)
	chest.set_slot(0, ItemStack.new(&"wood", 37))
	chest.set_slot(9, ItemStack.new(&"watering_can_full", 1, {"uses": 2.0}))
	_hold(&"hammer")
	assert_eq(_rejection(_run(RemoveStructureCommand.new(T))), "")
	var piles: Array[EntityState] = _ground_items()
	if assert_eq(piles.size(), 2):
		assert_eq([piles[0].def_id, GroundItems.count_of(piles[0]), piles[0].position],
				[&"wood", 37, WorldMap.tile_to_world(T)])
		assert_eq([piles[1].def_id, GroundItems.count_of(piles[1])], [&"watering_can_full", 1])
		assert_eq(GroundItems.item_data_of(piles[1]), {"uses": 2.0}, "item data kept")
	assert_eq(_player.inventory.count_of(&"chest"), 1)


func test_remove_with_full_inventory_drops_the_item() -> void:
	_place(T, &"door")
	_hold(&"hammer")
	for i: int in Inventory.SIZE:
		if _player.inventory.get_slot(i) == null:
			_player.inventory.set_slot(i, ItemStack.new(&"stone", 99))
	var events: Array[GameEvent] = _run(RemoveStructureCommand.new(T))
	assert_eq(_rejection(events), "")
	assert_eq(_events_of(events, &"items_gained").size(), 0)
	assert_eq(_events_of(events, &"inventory_changed").size(), 0)
	var piles: Array[EntityState] = _ground_items()
	if assert_eq(piles.size(), 1):
		assert_eq([piles[0].def_id, GroundItems.count_of(piles[0])], [&"door", 1])


func test_closed_door_with_a_body_inside_can_be_removed() -> void:
	_state.world.structures[T] = WorldState.make_structure_entry(&"door")
	MapFixture.add_player(_state, WorldMap.tile_to_world(T), 2)
	_hold(&"hammer")
	assert_eq(_rejection(_run(RemoveStructureCommand.new(T))), "", "doors never trap")
	assert_false(_state.world.structures.has(T))


# --- Doors -------------------------------------------------------------------------


func test_door_toggle() -> void:
	_place(T, &"door")
	assert_true(Collision.is_tile_blocked(_state, T), "closed")
	var events: Array[GameEvent] = _run(InteractCommand.new(T))
	assert_eq(_rejection(events), "")
	var toggled: Array[GameEvent] = _events_of(events, &"door_toggled")
	if assert_eq(toggled.size(), 1):
		assert_eq(toggled[0].data, {"tile": T, "open": true})
		assert_eq(toggled[0].player_id, 0, "global: everyone sees the door")
	assert_true(_state.world.is_door_open(T))
	assert_false(Collision.is_tile_blocked(_state, T), "open")
	assert_true(Collision.move_and_slide(_state, START, Vector2(16, 0), Collision.PLAYER_BOX).x > START.x + 15.0,
			"walks into the open doorway")
	events = _run(InteractCommand.new(T))
	assert_eq(_events_of(events, &"door_toggled")[0].data, {"tile": T, "open": false})
	assert_true(Collision.is_tile_blocked(_state, T), "closed again")


func test_door_cannot_close_on_a_body() -> void:
	_place(T, &"door")
	_run(InteractCommand.new(T))
	var other: PlayerState = MapFixture.add_player(_state, WorldMap.tile_to_world(T) + Vector2(0, 8), 2)
	assert_eq(_rejection(_run(InteractCommand.new(T))), "something is in the way")
	assert_true(_state.world.is_door_open(T), "still open")
	other.position = Vector2(300, 300)
	var enemy: EntityState = _add_entity(EntityState.KIND_ENEMY, WorldMap.tile_to_world(T))
	assert_eq(_reason(InteractCommand.new(T)), "something is in the way", "an enemy in the doorway")
	enemy.kind = EntityState.KIND_GROUND_ITEM
	assert_eq(_rejection(_run(InteractCommand.new(T))), "", "a ground item does not stop it")
	assert_false(_state.world.is_door_open(T))
	other.position = WorldMap.tile_to_world(T)
	assert_eq(_rejection(_run(InteractCommand.new(T))), "", "opening with a body inside is fine")


func test_interact_rejections() -> void:
	assert_eq(_reason(InteractCommand.new(T)), "nothing to interact with")
	_place(T, &"wall")
	assert_eq(_reason(InteractCommand.new(T)), "nothing to interact with", "a wall")
	_state.world.structures.erase(T)
	_state.world.floors[T] = &"floor"
	assert_eq(_reason(InteractCommand.new(T)), "nothing to interact with", "a floor")
	_state.world.structures[FAR] = WorldState.make_structure_entry(&"door")
	assert_eq(_reason(InteractCommand.new(FAR)), "out of reach")
	_state.world.structures[T] = WorldState.make_structure_entry(&"chest")
	_player.fainted = true
	assert_eq(_reason(InteractCommand.new(T)), "player fainted")


# --- Chests ------------------------------------------------------------------------


func test_open_chest() -> void:
	_place(T, &"chest")
	var events: Array[GameEvent] = _run(InteractCommand.new(T))
	var opened: Array[GameEvent] = _events_of(events, &"chest_opened")
	if assert_eq(opened.size(), 1):
		assert_eq(opened[0].data, {"tile": T})
		assert_eq(opened[0].player_id, 1)


func test_container_moves_both_ways() -> void:
	_place(T, &"chest")
	var chest: Inventory = _state.world.container_at(T)
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 30))
	var events: Array[GameEvent] = _run(ContainerMoveCommand.new(&"player", 0, T, 5))
	assert_eq(_rejection(events), "")
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)
	var changed: Array[GameEvent] = _events_of(events, &"container_changed")
	if assert_eq(changed.size(), 1):
		assert_eq(changed[0].data, {"tile": T})
	assert_null(_player.inventory.get_slot(0))
	assert_eq([chest.get_slot(5).item_id, chest.get_slot(5).count], [&"wood", 30])
	# Part of it back.
	assert_eq(_rejection(_run(ContainerMoveCommand.new(T, 5, &"player", 3, 12))), "")
	assert_eq([chest.get_slot(5).count, _player.inventory.get_slot(3).count], [18, 12])
	# Merge a part onto the same item.
	assert_eq(_rejection(_run(ContainerMoveCommand.new(T, 5, &"player", 3, 8))), "")
	assert_eq([chest.get_slot(5).count, _player.inventory.get_slot(3).count], [10, 20])
	# Whole stack merges, the rest that does not fit stays.
	_player.inventory.set_slot(3, ItemStack.new(&"wood", 95))
	assert_eq(_rejection(_run(ContainerMoveCommand.new(T, 5, &"player", 3))), "")
	assert_eq([chest.get_slot(5).count, _player.inventory.get_slot(3).count], [6, 99])
	# Whole stack onto a full stack of the same item swaps (like Inventory.move()).
	assert_eq(_rejection(_run(ContainerMoveCommand.new(T, 5, &"player", 3))), "")
	assert_eq([chest.get_slot(5).count, _player.inventory.get_slot(3).count], [99, 6])
	# Whole stack onto another item swaps.
	_player.inventory.set_slot(4, ItemStack.new(&"stone", 7))
	assert_eq(_rejection(_run(ContainerMoveCommand.new(&"player", 4, T, 5, 7))), "", "count = whole stack")
	assert_eq([chest.get_slot(5).item_id, _player.inventory.get_slot(4).item_id], [&"stone", &"wood"])
	# Within the chest.
	events = _run(ContainerMoveCommand.new(T, 5, T, 0))
	assert_eq(_rejection(events), "")
	assert_eq(_events_of(events, &"inventory_changed").size(), 0, "the player inventory is not involved")
	assert_eq(_events_of(events, &"container_changed").size(), 1, "one event per chest")
	assert_eq(chest.get_slot(0).item_id, &"stone")


func test_container_move_partial_rules() -> void:
	_place(T, &"chest")
	var chest: Inventory = _state.world.container_at(T)
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 10))
	chest.set_slot(0, ItemStack.new(&"stone", 5))
	chest.set_slot(1, ItemStack.new(&"wood", 99))
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, T, 0, 4)), "target occupied", "a part cannot swap")
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, T, 1, 4)), "target full")
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, T, 1)), "", "the whole stack swaps")
	# Stacks with data never merge.
	_player.inventory.set_slot(1, ItemStack.new(&"watering_can_full", 1, {"uses": 2.0}))
	chest.set_slot(2, ItemStack.new(&"watering_can_full", 1, {"uses": 4.0}))
	assert_eq(_rejection(_run(ContainerMoveCommand.new(&"player", 1, T, 2))), "")
	assert_eq(chest.get_slot(2).data, {"uses": 2.0}, "swapped, not merged")
	assert_eq(_player.inventory.get_slot(1).data, {"uses": 4.0})
	chest.set_slot(3, ItemStack.new(&"wood", 1, {"note": "x"}))
	_player.inventory.set_slot(5, ItemStack.new(&"wood", 3))
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 5, T, 3, 1)), "target occupied", "data: no partial merge")


func test_container_move_rejections() -> void:
	_place(T, &"chest")
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 10))
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 1, T, 0)), "slot empty")
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, T, 16)), "slot out of range", "16 chest slots")
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 24, T, 0)), "slot out of range")
	assert_eq(_reason(ContainerMoveCommand.new(&"player", -1, T, 0)), "slot out of range")
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, &"player", 0)), "same slot")
	for bad: int in [0, -2, 11]:
		assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, T, 0, bad)), "bad count", "count %d" % bad)
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, Vector2i(11, 11), 0)), "not a container", "no structure")
	_state.world.structures[Vector2i(11, 11)] = WorldState.make_structure_entry(&"wall")
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, Vector2i(11, 11), 0)), "not a container", "a wall")
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, &"chest", 0)), "unknown container")
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, 7, 0)), "unknown container")
	# Range: the chest tile centre (184, 168) within 48 px of the feet centre.
	_player.position = Vector2(184 - 48, 171)
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, T, 0)), "", "48 px is in range")
	_player.position = Vector2(184 - 48.5, 171)
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, T, 0)), "too far")
	assert_eq(_reason(ContainerMoveCommand.new(T, 0, &"player", 1)), "too far", "taking out too")
	_player.position = START
	_player.fainted = true
	assert_eq(_reason(ContainerMoveCommand.new(&"player", 0, T, 0)), "player fainted")


func test_container_move_serialization() -> void:
	var cmd: ContainerMoveCommand = ContainerMoveCommand.new(&"player", 3, Vector2i(-4, 12), 15, 7)
	cmd.player_id = 1
	var d: Dictionary = _round_trip(cmd.to_dict())
	var args: Dictionary = d["args"]
	assert_eq(args["from_container"], "player")
	assert_eq(args["to_container"], "-4,12")
	var restored: Command = Command.from_dict(d)
	if not assert_true(restored is ContainerMoveCommand):
		return
	var move: ContainerMoveCommand = restored
	assert_eq([move.from_container, move.from_slot, move.to_container, move.to_slot, move.count],
			[&"player", 3, Vector2i(-4, 12), 15, 7])
	var bad: Command = Command.from_dict({"type": "container_move", "player_id": 1,
			"args": {"from_container": "x,y", "to_container": 5, "from_slot": "a"}})
	var bad_move: ContainerMoveCommand = bad
	assert_null(bad_move.from_container)
	assert_null(bad_move.to_container)
	assert_eq(bad_move.validate(_state), "unknown container")
	for c: Command in [PlaceStructureCommand.new(T), RemoveStructureCommand.new(T), InteractCommand.new(T)]:
		var round_trip: Command = Command.from_dict(_round_trip(c.to_dict()))
		assert_eq(round_trip.type_name(), c.type_name())
		assert_eq(round_trip.get("tile"), T, "%s tile" % c.type_name())


func test_chest_contents_survive_a_save() -> void:
	_place(T, &"chest")
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 30))
	_run(ContainerMoveCommand.new(&"player", 0, T, 7))
	_place(Vector2i(10, 9), &"door")
	_run(InteractCommand.new(Vector2i(10, 9)))
	_place(Vector2i(11, 11), &"floor")
	var restored: WorldState = _reloaded_world()
	assert_eq(restored.container_at(T).get_slot(7).count, 30)
	assert_true(restored.is_door_open(Vector2i(10, 9)))
	assert_eq(restored.floor_at(Vector2i(11, 11)), &"floor")
	assert_eq(restored.to_dict(), _state.world.to_dict())


# --- Light sources and enclosure ---------------------------------------------------


func test_light_sources() -> void:
	assert_eq(_state.world.light_sources(), [])
	_state.world.structures[Vector2i(5, 6)] = WorldState.make_structure_entry(&"torch")
	_state.world.structures[Vector2i(2, 3)] = WorldState.make_structure_entry(&"campfire")
	_state.world.structures[Vector2i(4, 3)] = WorldState.make_structure_entry(&"furnace")
	_state.world.structures[Vector2i(1, 1)] = WorldState.make_structure_entry(&"wall")
	_state.world.floors[Vector2i(7, 7)] = &"floor"
	assert_eq(_state.world.light_sources(), [
		{"tile": Vector2i(2, 3), "radius_tiles": 5},
		{"tile": Vector2i(4, 3), "radius_tiles": 2},
		{"tile": Vector2i(5, 6), "radius_tiles": 4},
	])


## Walls around the `size` x `size` room whose top-left inside tile is `origin`.
func _room(origin: Vector2i, size: int) -> Array[Vector2i]:
	var walls: Array[Vector2i] = []
	for y: int in range(origin.y - 1, origin.y + size + 1):
		for x: int in range(origin.x - 1, origin.x + size + 1):
			var inside: bool = x >= origin.x and x < origin.x + size and y >= origin.y and y < origin.y + size
			if not inside:
				walls.append(Vector2i(x, y))
				_state.world.structures[Vector2i(x, y)] = WorldState.make_structure_entry(&"wall")
	return walls


func test_enclosure() -> void:
	_state = MapFixture.grass_state(40, 40)
	assert_false(Enclosure.is_enclosed(_state, Vector2i(20, 20)), "open field")
	var walls: Array[Vector2i] = _room(Vector2i(10, 10), 3)
	for y: int in range(10, 13):
		for x: int in range(10, 13):
			assert_true(Enclosure.is_enclosed(_state, Vector2i(x, y)), "inside %d,%d" % [x, y])
	assert_false(Enclosure.is_enclosed(_state, Vector2i(14, 11)), "outside the room")
	assert_false(Enclosure.is_enclosed(_state, walls[0]), "a wall tile itself")
	var door: Vector2i = Vector2i(13, 11)
	_state.world.structures[door] = WorldState.make_structure_entry(&"door")
	assert_true(Enclosure.is_enclosed(_state, Vector2i(11, 11)), "closed door")
	_state.world.structures[door][WorldState.KEY_OPEN] = true
	assert_false(Enclosure.is_enclosed(_state, Vector2i(11, 11)), "open door")
	_state.world.structures.erase(door)
	_state.world.floors[door] = &"floor"
	assert_false(Enclosure.is_enclosed(_state, Vector2i(11, 11)), "a floor gap is open")
	_state.world.structures[door] = WorldState.make_structure_entry(&"fence")
	assert_true(Enclosure.is_enclosed(_state, Vector2i(11, 11)), "fences close it too")


func test_enclosure_size_limit() -> void:
	_state = MapFixture.grass_state(40, 40)
	# 22 x 23 = 506 tiles: enclosed; 23 x 23 = 529: too big, counts as open.
	_room(Vector2i(2, 2), 23)
	assert_false(Enclosure.is_enclosed(_state, Vector2i(10, 10)), "529 tiles")
	for y: int in range(2, 25):
		_state.world.structures[Vector2i(24, y)] = WorldState.make_structure_entry(&"wall")
	assert_true(Enclosure.is_enclosed(_state, Vector2i(10, 10)), "506 tiles")
	# Water closes a room as well.
	_state = MapFixture.grass_state(40, 40)
	_room(Vector2i(10, 10), 2)
	_state.world.structures.erase(Vector2i(12, 10))
	assert_false(Enclosure.is_enclosed(_state, Vector2i(10, 10)))
	MapFixture.set_water(_state, Vector2i(12, 10))
	assert_true(Enclosure.is_enclosed(_state, Vector2i(10, 10)), "water blocks like a wall")
