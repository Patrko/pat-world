extends TestCase
## How the building pieces of version 2.0 are drawn (SPEC 11.5): floors with edges, roofs in
## their own layer that open over the player, cracks by health, and the frame a working piece
## shows for its state.

const WorldViewScene: PackedScene = preload("res://src/game/world/world_view.tscn")

var _state: GameState = null
var _view: WorldView = null


func before_each() -> void:
	_state = MapFixture.grass_state(40, 40)


func after_each() -> void:
	if _view != null:
		_view.free()
		_view = null


func _put(tile: Vector2i, id: StringName) -> void:
	_state.world.put_structure(tile, WorldState.make_structure_entry(id))


func _roof(tile: Vector2i, id: StringName = &"thatch_roof") -> void:
	_state.world.roofs[tile] = id


func _event(type: StringName, data: Dictionary) -> GameEvent:
	return GameEvent.new(type, data, 1)


func _built_view() -> WorldView:
	_view = WorldViewScene.instantiate() as WorldView
	_view.build_world(_state.world)
	_view.live.enemy_positions = func(_world: WorldState) -> PackedVector2Array: return PackedVector2Array()
	return _view


func _frame(tile: Vector2i, step: int = 0, aim: int = StructureFrames.AIM_REST, act: int = StructureFrames.ACT_NONE) -> int:
	return StructureFrames.frame_of(_state.world, tile, _state.world.structure_def_at(tile), 0, step, aim, act)


func test_a_roof_has_its_ridge_in_the_middle() -> void:
	for y: int in range(4, 9):
		_roof(Vector2i(6, y))
	_roof(Vector2i(7, 8))
	assert_eq(RoofsView.ridge_row(_state.world.roofs, Vector2i(6, 4)), 6)
	assert_eq(RoofsView.ridge_row(_state.world.roofs, Vector2i(6, 8)), 6, "the same from every tile of the column")
	assert_eq(RoofsView.ridge_row(_state.world.roofs, Vector2i(7, 8)), 8, "one tile: only the front")


# --- Floors and walls --------------------------------------------------------------

func test_floors_with_edges_join_only_their_own_kind() -> void:
	var c: Vector2i = Vector2i(5, 5)
	_state.world.floors[c] = &"gravel_path"
	_state.world.floors[c + Vector2i.UP] = &"gravel_path"
	_state.world.floors[c + Vector2i.RIGHT] = &"carpet_red"
	assert_eq(WorldChanges.floor_mask(_state.world, c, &"gravel_path"), WorldChanges.N)
	assert_eq(WorldChanges.floor_mask(_state.world, c + Vector2i.DOWN, &"gravel_path"), WorldChanges.N, "a tile without a floor yet")
	assert_eq(WorldChanges.floor_mask(_state.world, c, &"floor"), 0, "wood floor has no edges")
	assert_true(StructureLooks.is_joined_floor(&"carpet_blue"))
	assert_false(StructureLooks.is_joined_floor(&"checker_floor"))


func test_a_new_path_tile_redraws_its_neighbours() -> void:
	var c: Vector2i = Vector2i(5, 5)
	var path: WorldChanges.Redraw = WorldChanges.redraw_for(_state.world, _event(&"structure_placed", {"tile": c, "id": &"gravel_path"}))
	assert_eq(path.floors.size(), 5)
	var wood: WorldChanges.Redraw = WorldChanges.redraw_for(_state.world, _event(&"structure_placed", {"tile": c, "id": &"floor"}))
	assert_eq(wood.floors.size(), 1)


func test_all_wall_kinds_join_and_hedges_stay_apart() -> void:
	var c: Vector2i = Vector2i(5, 5)
	_put(c + Vector2i.UP, &"brick_wall")
	_put(c + Vector2i.RIGHT, &"window_wall")
	_put(c + Vector2i.DOWN, &"iron_door")
	_put(c + Vector2i.LEFT, &"hedge")
	assert_eq(WorldChanges.connect_mask(_state.world, c, &"wall"), WorldChanges.N | WorldChanges.E | WorldChanges.S)
	assert_eq(WorldChanges.connect_mask(_state.world, c, &"hedge"), WorldChanges.W)


func test_every_piece_of_the_build_menu_has_a_look() -> void:
	for category: StringName in BuildMenu.categories():
		for def: StructureDef in BuildMenu.pieces(category):
			assert_true(StructureLooks.has_look(def.id) or StructureLooks.floor_source(def.id) >= 0, "no look for %s" % def.id)


# --- Roofs -------------------------------------------------------------------------

func test_roofs_make_a_group_per_connected_piece() -> void:
	for x: int in 3:
		_roof(Vector2i(5 + x, 5))
	_roof(Vector2i(8, 5), &"tile_roof")
	_roof(Vector2i(20, 20))
	var view: WorldView = _built_view()
	assert_eq(view.roofs.group_count(), 2, "different kinds side by side are one roof")
	assert_true(view.roofs.has_roof(Vector2i(6, 5)))
	assert_false(view.roofs.has_roof(Vector2i(6, 6)))
	assert_eq(RoofsView.mask_of(_state.world.roofs, Vector2i(7, 5), &"thatch_roof"), WorldChanges.W, "the drawing joins its own kind")


func test_a_new_roof_tile_joins_two_groups_and_taking_it_away_parts_them() -> void:
	_roof(Vector2i(5, 5))
	_roof(Vector2i(7, 5))
	var view: WorldView = _built_view()
	assert_eq(view.roofs.group_count(), 2)
	_roof(Vector2i(6, 5))
	view.apply_event(_event(&"structure_placed", {"tile": Vector2i(6, 5), "id": &"thatch_roof"}))
	view._process(0.01)
	assert_eq(view.roofs.group_count(), 1)
	_state.world.roofs.erase(Vector2i(6, 5))
	view.apply_event(_event(&"structure_removed", {"tile": Vector2i(6, 5), "id": &"thatch_roof"}))
	view._process(0.01)
	assert_eq(view.roofs.group_count(), 2)
	assert_false(view.roofs.has_roof(Vector2i(6, 5)))


func test_only_the_roof_over_the_player_opens_and_it_closes_again() -> void:
	_roof(Vector2i(5, 5))
	_roof(Vector2i(6, 5))
	_roof(Vector2i(20, 20))
	var view: WorldView = _built_view()
	view.roofs.update(Vector2i(5, 5), RoofsView.FADE_SECONDS * 0.5)
	assert_almost_eq(view.roofs.alpha_at(Vector2i(6, 5)), 0.5, 0.01, "half way, over the whole roof")
	view.roofs.update(Vector2i(5, 5), RoofsView.FADE_SECONDS)
	assert_almost_eq(view.roofs.alpha_at(Vector2i(6, 5)), 0.0)
	assert_false(view.roofs.strips_at(Vector2i(6, 5))[0].visible)
	assert_almost_eq(view.roofs.alpha_at(Vector2i(20, 20)), 1.0)
	view.roofs.update(Vector2i(5, 6), RoofsView.FADE_SECONDS)
	assert_almost_eq(view.roofs.alpha_at(Vector2i(6, 5)), 1.0, 0.00001, "standing in front of it is not under it")


func test_a_roof_covers_who_is_inside_and_not_who_stands_in_front() -> void:
	for y: int in 3:
		_roof(Vector2i(5, 5 + y))
	var view: WorldView = _built_view()
	var strip: Node2D = view.roofs.strips_at(Vector2i(5, 5))[0]
	assert_true(strip.position.y > 8.0 * 16.0, "over the wall of its last row")
	assert_true(strip.position.y <= 8.0 * 16.0 + 2.0, "behind the feet in front of the house")
	assert_eq(strip.get_parent(), view.entities_root)


func test_rebind_keeps_an_open_roof_open() -> void:
	_roof(Vector2i(5, 5))
	var view: WorldView = _built_view()
	view.roofs.update(Vector2i(5, 5), 1.0)
	var strip: Node2D = view.roofs.strips_at(Vector2i(5, 5))[0]
	view.rebind(_state.world)
	assert_almost_eq(view.roofs.alpha_at(Vector2i(5, 5)), 0.0)
	assert_eq(view.roofs.strips_at(Vector2i(5, 5))[0], strip, "nothing changed, nothing made again")


# --- Damage ------------------------------------------------------------------------

func test_cracks_come_below_two_thirds_and_one_third() -> void:
	assert_eq(StructureCracks.level(60, 60), StructureCracks.LEVEL_NONE)
	assert_eq(StructureCracks.level(41, 60), StructureCracks.LEVEL_NONE)
	assert_eq(StructureCracks.level(39, 60), StructureCracks.LEVEL_LIGHT)
	assert_eq(StructureCracks.level(19, 60), StructureCracks.LEVEL_HEAVY)


func test_crack_frames_follow_mask_and_door() -> void:
	assert_eq(StructureCracks.frame_for(&"brick_wall", 5, 5, StructureCracks.LEVEL_LIGHT), 5)
	assert_eq(StructureCracks.frame_for(&"brick_wall", 5, 5, StructureCracks.LEVEL_HEAVY), 21)
	assert_eq(StructureCracks.frame_for(&"door", 0, 3, StructureCracks.LEVEL_HEAVY), 7)
	assert_eq(StructureCracks.frame_for(&"chest", 0, 1, StructureCracks.LEVEL_LIGHT), 0)


func test_a_damaged_wall_shows_cracks_until_it_is_repaired() -> void:
	var tile: Vector2i = Vector2i(5, 5)
	_put(tile, &"wall")
	var view: WorldView = _built_view()
	assert_null(view.structure_sprite(tile).material)
	_state.world.structures[tile][WorldState.KEY_HP] = 10
	view.apply_event(_event(&"structure_damaged", {"tile": tile, "id": &"wall", "hp_left": 10, "max_hp": 60}))
	assert_not_null(view.structure_sprite(tile).material)
	_state.world.structures[tile].erase(WorldState.KEY_HP)
	view.apply_event(_event(&"structure_repaired", {"tile": tile, "id": &"wall", "hp_left": 60, "max_hp": 60}))
	assert_null(view.structure_sprite(tile).material)


# --- Frames ------------------------------------------------------------------------

func test_containers_and_hives_show_what_is_in_them() -> void:
	var tile: Vector2i = Vector2i(5, 5)
	_put(tile, &"feeding_trough")
	assert_eq(_frame(tile), 0)
	_state.world.container_at(tile).add(&"wheat", 1)
	assert_eq(_frame(tile), 1)
	_put(tile, &"beehive")
	assert_eq(_frame(tile, 1), 0)
	_state.world.structures[tile][WorldState.KEY_STOCK] = 1
	assert_eq([_frame(tile, 0), _frame(tile, 1)], [1, 2])


func test_turrets_look_at_their_target_and_show_the_shot() -> void:
	assert_eq(StructureFrames.aim_of(Vector2(10, 0)), 0, "east")
	assert_eq(StructureFrames.aim_of(Vector2(0, 10)), 2, "south")
	assert_eq(StructureFrames.aim_of(Vector2(-10, -10)), 5, "north-west")
	var tile: Vector2i = Vector2i(5, 5)
	_put(tile, &"ballista")
	assert_eq(_frame(tile, 0, 4), 12, "without arrows the string hangs loose")
	_state.world.container_at(tile).add(&"arrow", 5)
	assert_eq(_frame(tile, 0, 4), 4)
	assert_eq(_frame(tile, 0, 4, StructureFrames.ACT_SHOT), 12)


func test_a_turret_turns_to_the_nearest_enemy_in_range() -> void:
	var tile: Vector2i = Vector2i(10, 10)
	_put(tile, &"ballista")
	var view: WorldView = _built_view()
	var center: Vector2 = WorldState.tile_center(tile)
	var spots: PackedVector2Array = PackedVector2Array([center + Vector2(-60, 0), center + Vector2(0, -90), center + Vector2(500, 0)])
	view.live.enemy_positions = func(_world: WorldState) -> PackedVector2Array: return spots
	view._process(StructureLooks.LOOP_FRAME_SECONDS * 1.5)
	assert_eq(view.live.aim_on(tile), 4, "west: the nearest")
	assert_eq(view.structure_sprite(tile).frame, 12)


func test_a_trap_is_up_for_a_moment() -> void:
	var tile: Vector2i = Vector2i(5, 5)
	_put(tile, &"spike_trap")
	var view: WorldView = _built_view()
	view.apply_event(_event(&"trap_triggered", {"tile": tile, "entity_id": 3}))
	assert_eq(view.structure_sprite(tile).frame, 1)
	view._process(1.0)
	assert_eq(view.structure_sprite(tile).frame, 0)


func test_the_sprinkler_sprays_after_it_watered() -> void:
	var tile: Vector2i = Vector2i(5, 5)
	_put(tile, &"sprinkler")
	var view: WorldView = _built_view()
	assert_eq(view.structure_sprite(tile).frame, 0)
	view.apply_event(_event(&"sprinkler_watered", {"tile": tile, "tiles": []}))
	assert_true(view.structure_sprite(tile).frame in [1, 2, 3])
	view._process(30.0)
	assert_eq(view.structure_sprite(tile).frame, 0)


func test_a_teleporter_rests_until_it_has_a_partner() -> void:
	var a: Vector2i = Vector2i(5, 5)
	var b: Vector2i = Vector2i(12, 5)
	_put(a, &"teleporter")
	_state.world.structures[a][WorldState.KEY_LINK] = 5
	var view: WorldView = _built_view()
	assert_eq(view.structure_sprite(a).frame, 5, "link 5 is green, resting")
	assert_eq(view.structure_sprite(a).self_modulate, StructureLive.RESTING_TINT)
	assert_not_null(view.structure_sprite(a).get_node_or_null(StructureLive.MARK_NAME), "and marked, green is used twice")
	_put(b, &"teleporter")
	_state.world.structures[b][WorldState.KEY_LINK] = 5
	view.apply_event(_event(&"structure_placed", {"tile": b, "id": &"teleporter"}))
	assert_true(view.structure_sprite(a).frame in [6, 7, 8, 9], "the other one lights up too")
	assert_eq(view.structure_sprite(a).self_modulate, Color.WHITE)


func test_a_wall_torch_hangs_on_its_wall() -> void:
	var tile: Vector2i = Vector2i(5, 5)
	assert_eq(StructureFrames.torch_side(_state.world, tile), StructureFrames.SIDE_NORTH)
	_put(tile + Vector2i.RIGHT, &"stone_wall")
	assert_eq(StructureFrames.torch_side(_state.world, tile), StructureFrames.SIDE_EAST)
	_put(tile + Vector2i.LEFT, &"stone_wall")
	assert_eq(StructureFrames.torch_side(_state.world, tile), StructureFrames.SIDE_WEST)
	_put(tile + Vector2i.UP, &"stone_wall")
	assert_eq(StructureFrames.torch_side(_state.world, tile), StructureFrames.SIDE_NORTH)


func test_a_character_walks_in_front_of_what_hangs_and_lies() -> void:
	var tile: Vector2i = Vector2i(5, 5)
	for id: StringName in [&"wall_torch", &"painting", &"spike_trap", &"teleporter"]:
		assert_true(StructureLooks.is_underfoot(id), "%s" % id)
	for id: StringName in [&"wall", &"chest", &"torch"]:
		assert_false(StructureLooks.is_underfoot(id), "%s" % id)
	var sprite: Sprite2D = Sprite2D.new()
	StructureLooks.apply(sprite, &"spike_trap", tile, 0)
	assert_eq(sprite.position.y, 5.0 * 16.0 + 1.0)
	assert_eq(sprite.position.y + sprite.offset.y, 5.0 * 16.0, "drawn on its tile all the same")
	sprite.free()


# --- Cost --------------------------------------------------------------------------

func test_a_base_of_600_pieces_stays_cheap() -> void:
	for y: int in 20:
		for x: int in 20:
			var tile: Vector2i = Vector2i(5 + x, 5 + y)
			_state.world.floors[tile] = &"floor"
			_roof(tile)
			if x == 0 or y == 0 or x == 19 or y == 19 or (x % 4 == 0 and y % 2 == 0):
				_put(tile, &"stone_wall")
	var view: WorldView = _built_view()
	assert_true(view.roofs.strips_at(Vector2i(10, 10)).size() == 1, "one node for the whole roof")
	var start: int = Time.get_ticks_usec()
	for i: int in 60:
		view.roofs.update(Vector2i(0, 0), 0.016)
		view._process(0.016)
	var idle: float = float(Time.get_ticks_usec() - start) / 60.0
	assert_true(idle < 1000.0, "a frame without changes costs %.0f us" % idle)
	var tile: Vector2i = Vector2i(8, 8)
	start = Time.get_ticks_usec()
	view.apply_event(_event(&"structure_placed", {"tile": tile, "id": &"stone_wall"}))
	var placed: int = Time.get_ticks_usec() - start
	assert_true(placed < 5000, "one new piece costs %d us" % placed)
