extends TestCase
## WorldChanges (autotile masks, door runs, crop frames, which tiles an event redraws),
## StructureLooks frames and art, and WorldView redrawing only what changed.

const WorldViewScene: PackedScene = preload("res://src/game/world/world_view.tscn")
const ART: String = "res://assets/placeholder/"

var _state: GameState = null
var _view: WorldView = null


func before_each() -> void:
	_state = MapFixture.grass_state(12, 12)


func after_each() -> void:
	if _view != null:
		_view.free()
		_view = null


func _put(tile: Vector2i, id: StringName) -> void:
	_state.world.structures[tile] = WorldState.make_structure_entry(id)


func _mask(tile: Vector2i) -> int:
	var group: StringName = WorldChanges.connect_group_at(_state.world, tile)
	return WorldChanges.connect_mask(_state.world, tile, group)


func _event(type: StringName, data: Dictionary) -> GameEvent:
	return GameEvent.new(type, data, 1)


func _built_view() -> WorldView:
	_view = WorldViewScene.instantiate() as WorldView
	_view.build_world(_state.world)
	return _view


# --- Autotile masks ----------------------------------------------------------------

func test_lone_wall_has_mask_zero() -> void:
	_put(Vector2i(5, 5), &"wall")
	assert_eq(_mask(Vector2i(5, 5)), 0)


func test_mask_bits_follow_n1_e2_s4_w8() -> void:
	var c: Vector2i = Vector2i(5, 5)
	_put(c, &"wall")
	_put(c + Vector2i(0, -1), &"wall")
	assert_eq(_mask(c), WorldChanges.N)
	_put(c + Vector2i(1, 0), &"wall")
	assert_eq(_mask(c), WorldChanges.N | WorldChanges.E)
	_put(c + Vector2i(0, 1), &"wall")
	assert_eq(_mask(c), 1 | 2 | 4)
	_put(c + Vector2i(-1, 0), &"wall")
	assert_eq(_mask(c), 15)
	assert_eq(_mask(c + Vector2i(1, 0)), WorldChanges.W, "the east neighbour sees the centre to its west")


func test_room_corners_and_runs() -> void:
	# 4 x 3 room: corners, top/bottom runs, side runs.
	for x: int in range(2, 6):
		_put(Vector2i(x, 2), &"wall")
		_put(Vector2i(x, 4), &"wall")
	_put(Vector2i(2, 3), &"wall")
	_put(Vector2i(5, 3), &"wall")
	assert_eq(_mask(Vector2i(2, 2)), WorldChanges.E | WorldChanges.S, "top-left corner")
	assert_eq(_mask(Vector2i(5, 2)), WorldChanges.S | WorldChanges.W, "top-right corner")
	assert_eq(_mask(Vector2i(2, 4)), WorldChanges.N | WorldChanges.E, "bottom-left corner")
	assert_eq(_mask(Vector2i(5, 4)), WorldChanges.N | WorldChanges.W, "bottom-right corner")
	assert_eq(_mask(Vector2i(3, 2)), WorldChanges.E | WorldChanges.W, "east-west run")
	assert_eq(_mask(Vector2i(2, 3)), WorldChanges.N | WorldChanges.S, "north-south run")


func test_doors_join_walls_and_fences_only_fences() -> void:
	_put(Vector2i(4, 4), &"wall")
	_put(Vector2i(5, 4), &"door")
	_put(Vector2i(6, 4), &"wall")
	_put(Vector2i(5, 5), &"fence")
	_put(Vector2i(5, 3), &"chest")
	assert_eq(_mask(Vector2i(4, 4)), WorldChanges.E, "a wall joins the door")
	assert_eq(_mask(Vector2i(5, 4)), WorldChanges.E | WorldChanges.W, "the door joins both walls, not the fence or chest")
	assert_eq(_mask(Vector2i(5, 5)), 0, "a fence does not join the door")
	_put(Vector2i(6, 5), &"fence")
	assert_eq(_mask(Vector2i(5, 5)), WorldChanges.E)


func test_no_group_means_no_mask() -> void:
	_put(Vector2i(4, 4), &"chest")
	_put(Vector2i(5, 4), &"chest")
	assert_eq(_mask(Vector2i(4, 4)), 0)
	assert_eq(WorldChanges.connect_mask(_state.world, Vector2i(4, 4), &""), 0)


func test_mask_for_a_tile_not_placed_yet() -> void:
	# The placement ghost asks for the shape a wall would join into.
	_put(Vector2i(4, 4), &"wall")
	_put(Vector2i(5, 3), &"wall")
	assert_eq(WorldChanges.connect_mask(_state.world, Vector2i(5, 4), &"wall"), WorldChanges.N | WorldChanges.W)
	assert_eq(WorldChanges.connect_mask(_state.world, Vector2i(5, 4), &"fence"), 0)


func test_door_run_orientation() -> void:
	assert_false(WorldChanges.door_runs_north_south(0), "no walls: east-west art")
	assert_false(WorldChanges.door_runs_north_south(WorldChanges.E | WorldChanges.W))
	assert_false(WorldChanges.door_runs_north_south(WorldChanges.W))
	assert_true(WorldChanges.door_runs_north_south(WorldChanges.N | WorldChanges.S))
	assert_true(WorldChanges.door_runs_north_south(WorldChanges.S))
	assert_false(WorldChanges.door_runs_north_south(WorldChanges.N | WorldChanges.E), "any east-west wall wins")


func test_structure_frames() -> void:
	var ns: int = WorldChanges.N | WorldChanges.S
	var ew: int = WorldChanges.E | WorldChanges.W
	assert_eq(StructureLooks.frame_for(&"door", ew, false), 0)
	assert_eq(StructureLooks.frame_for(&"door", ew, true), 1)
	assert_eq(StructureLooks.frame_for(&"door", ns, false), 2)
	assert_eq(StructureLooks.frame_for(&"door", ns, true), 3)
	for mask: int in 16:
		assert_eq(StructureLooks.frame_for(&"wall", mask, false), mask, "wall frame = mask")
		assert_eq(StructureLooks.frame_for(&"fence", mask, false), mask, "fence frame = mask")
	assert_eq(StructureLooks.frame_for(&"chest", 15, false), 0)
	# Loops stay inside their lit frames and advance one frame per step.
	var tile: Vector2i = Vector2i(3, 7)
	for step: int in 6:
		var f: int = StructureLooks.frame_for(&"campfire", 0, false, step, tile)
		assert_true(f >= 1 and f <= 3, "campfire lit frames 1-3")
		assert_eq(StructureLooks.loop_frame(&"campfire", step + 1, tile), 1 + posmod(f - 1 + 1, 3))
		var t: int = StructureLooks.loop_frame(&"torch", step, tile)
		assert_true(t >= 0 and t <= 2)


func test_every_structure_has_art_matching_its_frames() -> void:
	var manifest: Dictionary = SerialUtil.to_dict(JSON.parse_string(FileAccess.get_file_as_string(ART + "manifest.json")))
	var sheets: Dictionary = SerialUtil.to_dict(manifest.get("files"))
	for id: StringName in ContentDB.structure_ids():
		var def: StructureDef = ContentDB.structure(id)
		if def.is_floor():
			assert_true(StructureLooks.floor_source(id) >= 0, "floor %s has a tile" % id)
			continue
		if not assert_true(StructureLooks.has_look(id), "structure %s has a look" % id):
			continue
		var look: Dictionary = StructureLooks.LOOKS[id]
		var texture: Texture2D = StructureLooks.texture_at(str(look["path"]))
		# The cells as the art was made (the ballista and the cannon turn: 24 px wide).
		var sheet: Dictionary = sheets.get(str(look["path"]).trim_prefix(ART), {})
		if assert_false(sheet.is_empty(), "%s: its sheet is in the manifest" % id):
			# A sheet of one picture has no frame count.
			assert_eq(int(look["frames"]), SerialUtil.to_int(sheet.get("frames"), 1), "%s: frames" % id)
			var cell: int = SerialUtil.to_int(SerialUtil.to_array(sheet["cell"])[0], 0)
			assert_eq(texture.get_width(), int(look["frames"]) * cell, "%s: sheet width = frames x %d" % [id, cell])
		if def.connect_group == &"wall" or def.connect_group == &"fence":
			assert_true(StructureLooks.kind_of(id) == StructureLooks.KIND_AUTOTILE
					or StructureLooks.kind_of(id) == StructureLooks.KIND_DOOR, "%s autotiles" % id)
		# The dragon egg glows by its state, not all the time (EggsView).
		if def.light_radius_tiles > 0 and id != Pets.EGG:
			assert_true(StructureLooks.is_animated(id), "light source %s burns (animated)" % id)


# --- Crop frames -------------------------------------------------------------------

func test_crop_frame_equal_stages_and_frames() -> void:
	for stage: int in 4:
		assert_eq(WorldChanges.crop_frame(stage, 4, 4), stage)


func test_crop_frame_only_mature_stage_shows_the_ripe_frame() -> void:
	assert_eq(WorldChanges.crop_frame(0, 3, 4), 0)
	assert_eq(WorldChanges.crop_frame(1, 3, 4), 1)
	assert_eq(WorldChanges.crop_frame(2, 3, 4), 3, "mature")
	for stage: int in 9:
		assert_true(WorldChanges.crop_frame(stage, 10, 4) < 3, "stage %d of 10 is not ripe" % stage)
	assert_eq(WorldChanges.crop_frame(9, 10, 4), 3)


func test_crop_frame_clamps() -> void:
	assert_eq(WorldChanges.crop_frame(-2, 4, 4), 0)
	assert_eq(WorldChanges.crop_frame(9, 4, 4), 3)
	assert_eq(WorldChanges.crop_frame(1, 4, 1), 0, "one frame")


func test_every_crop_strip_matches_its_stages() -> void:
	for id: StringName in ContentDB.crop_ids():
		var def: CropDef = ContentDB.crop(id)
		if not assert_true(WorldView.CROP_ART.has(id), "crop %s has a growth strip" % id):
			continue
		var texture: Texture2D = load(ArtStandIns.file(str(WorldView.CROP_ART[id]))) as Texture2D
		@warning_ignore("integer_division")
		var frames: int = texture.get_width() / 16
		assert_eq(frames, def.stages, "%s: one frame per stage" % id)
		assert_eq(WorldChanges.crop_frame(def.final_stage(), def.stages, frames), frames - 1)
		if def.reharvest_to_stage >= 0:
			assert_eq(WorldChanges.crop_frame(def.reharvest_to_stage, def.stages, frames), def.reharvest_to_stage,
					"%s regrows to its own stage frame" % id)


# --- Which tiles an event redraws ----------------------------------------------------

func test_wall_placed_redraws_tile_and_neighbours() -> void:
	var t: Vector2i = Vector2i(5, 5)
	var r: WorldChanges.Redraw = WorldChanges.redraw_for(_state.world, _event(&"structure_placed", {"tile": t, "id": &"wall"}))
	assert_eq(r.structures, [t, t + Vector2i(0, -1), t + Vector2i(1, 0), t + Vector2i(0, 1), t + Vector2i(-1, 0)])
	assert_eq(r.floors, [])
	assert_eq(r.ground, [])
	assert_eq(r.crops, [])
	r = WorldChanges.redraw_for(_state.world, _event(&"structure_removed", {"tile": t, "id": &"fence"}))
	assert_eq(r.structures.size(), 5, "removing an autotiled structure redraws its neighbours too")


func test_plain_structure_and_floor_redraw_only_their_tile() -> void:
	var t: Vector2i = Vector2i(5, 5)
	var r: WorldChanges.Redraw = WorldChanges.redraw_for(_state.world, _event(&"structure_placed", {"tile": t, "id": &"chest"}))
	assert_eq(r.structures, [t])
	assert_eq(r.floors, [])
	r = WorldChanges.redraw_for(_state.world, _event(&"structure_removed", {"tile": t, "id": &"floor"}))
	assert_eq(r.floors, [t])
	assert_eq(r.structures, [])


func test_door_and_farming_events() -> void:
	var t: Vector2i = Vector2i(3, 4)
	var r: WorldChanges.Redraw = WorldChanges.redraw_for(_state.world, _event(&"door_toggled", {"tile": t, "open": true}))
	assert_eq(r.structures, [t])
	for type: StringName in [&"tile_tilled", &"crop_watered", &"soil_reverted"]:
		r = WorldChanges.redraw_for(_state.world, _event(type, {"tile": t}))
		assert_eq(r.ground, [t], "%s redraws the soil" % type)
		assert_eq(r.crops, [])
		assert_eq(r.structures, [])
	for type: StringName in [&"crop_planted", &"crop_grew", &"crop_harvested"]:
		r = WorldChanges.redraw_for(_state.world, _event(type, {"tile": t, "crop_id": &"wheat"}))
		assert_eq(r.crops, [t], "%s redraws the crop" % type)
		assert_eq(r.ground, [])


func test_day_start_redraws_every_override_and_nothing_else() -> void:
	_state.world.tile_overrides[Vector2i(4, 2)] = Terrain.TILLED_DRY
	_state.world.tile_overrides[Vector2i(1, 3)] = Terrain.TILLED_WET
	_state.world.tile_overrides[Vector2i(2, 2)] = Terrain.TILLED_DRY
	var r: WorldChanges.Redraw = WorldChanges.redraw_for(_state.world, GameEvent.new(&"day_started", {"day": 2}))
	assert_eq(r.ground, [Vector2i(2, 2), Vector2i(4, 2), Vector2i(1, 3)], "row by row")
	assert_eq(r.structures, [])
	assert_eq(r.crops, [])


func test_other_events_redraw_nothing() -> void:
	assert_true(WorldChanges.redraw_for(_state.world, _event(&"node_hit", {"tile": Vector2i(1, 1)})).is_empty())
	assert_true(WorldChanges.redraw_for(_state.world, _event(&"inventory_changed", {})).is_empty())
	assert_true(WorldChanges.redraw_for(_state.world, _event(&"structure_placed", {"id": &"wall"})).is_empty(),
			"no tile")


# --- WorldView redraws -------------------------------------------------------------

func test_view_draws_the_loaded_state() -> void:
	var world: WorldState = _state.world
	MapFixture.set_node(_state, Vector2i(1, 1), &"oak_tree")
	MapFixture.set_node(_state, Vector2i(2, 1), &"oak_tree")
	world.removed_nodes[Vector2i(2, 1)] = true
	_put(Vector2i(5, 5), &"wall")
	_put(Vector2i(6, 5), &"wall")
	world.floors[Vector2i(5, 6)] = &"floor"
	world.tile_overrides[Vector2i(8, 8)] = Terrain.TILLED_WET
	world.crops[Vector2i(8, 8)] = WorldState.make_crop_entry(&"carrot", 2, 0, true)
	var view: WorldView = _built_view()
	assert_not_null(view.node_sprite(Vector2i(1, 1)))
	assert_null(view.node_sprite(Vector2i(2, 1)), "a node removed for good is not drawn")
	assert_eq(view.structure_sprite(Vector2i(5, 5)).frame, WorldChanges.E)
	assert_eq(view.structure_sprite(Vector2i(6, 5)).frame, WorldChanges.W)
	var floors: TileMapLayer = view.get_node("Floors") as TileMapLayer
	assert_eq(floors.get_cell_source_id(Vector2i(5, 6)), StructureLooks.floor_source(&"floor"))
	var overrides: TileMapLayer = view.get_node("GroundOverrides") as TileMapLayer
	assert_eq(overrides.get_cell_atlas_coords(Vector2i(8, 8)), TerrainTiles.shared().coords[&"tilled_wet"])
	assert_eq(view.crop_sprite(Vector2i(8, 8)).frame, 2)


func test_one_structure_redraws_only_its_tiles_without_rebuilding_layers() -> void:
	_put(Vector2i(4, 4), &"wall")
	var view: WorldView = _built_view()
	var builds: int = view.build_count
	var ground: TileMapLayer = view.get_node("Ground") as TileMapLayer
	var ground_cells: int = ground.get_used_cells().size()
	var left: Sprite2D = view.structure_sprite(Vector2i(4, 4))
	assert_eq(left.frame, 0)
	_put(Vector2i(5, 4), &"wall")
	view.apply_event(_event(&"structure_placed", {"tile": Vector2i(5, 4), "id": &"wall"}))
	assert_eq(view.build_count, builds, "no rebuild")
	assert_eq(ground.get_used_cells().size(), ground_cells)
	assert_eq(view.structure_sprite(Vector2i(4, 4)), left, "the neighbour's sprite is reused")
	assert_eq(left.frame, WorldChanges.E, "the neighbour joins the new wall")
	assert_eq(view.structure_sprite(Vector2i(5, 4)).frame, WorldChanges.W)
	_state.world.structures.erase(Vector2i(5, 4))
	view.apply_event(_event(&"structure_removed", {"tile": Vector2i(5, 4), "id": &"wall"}))
	assert_null(view.structure_sprite(Vector2i(5, 4)))
	assert_eq(left.frame, 0, "back to a lone post")
	assert_eq(view.build_count, builds)


func test_view_follows_doors_soil_and_crops() -> void:
	var world: WorldState = _state.world
	_put(Vector2i(4, 4), &"wall")
	_put(Vector2i(5, 4), &"door")
	var view: WorldView = _built_view()
	assert_eq(view.structure_sprite(Vector2i(5, 4)).frame, 0, "closed, east-west")
	world.structures[Vector2i(5, 4)][WorldState.KEY_OPEN] = true
	view.apply_event(_event(&"door_toggled", {"tile": Vector2i(5, 4), "open": true}))
	assert_eq(view.structure_sprite(Vector2i(5, 4)).frame, 1, "open")
	var overrides: TileMapLayer = view.get_node("GroundOverrides") as TileMapLayer
	var soil: Vector2i = Vector2i(2, 8)
	world.tile_overrides[soil] = Terrain.TILLED_DRY
	view.apply_event(_event(&"tile_tilled", {"tile": soil}))
	assert_eq(overrides.get_cell_atlas_coords(soil), TerrainTiles.shared().coords[&"tilled_dry"])
	world.tile_overrides[soil] = Terrain.TILLED_WET
	view.apply_event(_event(&"crop_watered", {"tile": soil, "crop_id": &""}))
	assert_eq(overrides.get_cell_atlas_coords(soil), TerrainTiles.shared().coords[&"tilled_wet"])
	world.tile_overrides[soil] = Terrain.TILLED_DRY
	view.apply_event(GameEvent.new(&"day_started", {"day": 2}))
	assert_eq(overrides.get_cell_atlas_coords(soil), TerrainTiles.shared().coords[&"tilled_dry"], "dried")
	world.crops[soil] = WorldState.make_crop_entry(&"wheat", 0, 0, false)
	view.apply_event(_event(&"crop_planted", {"tile": soil, "crop_id": &"wheat"}))
	assert_eq(view.crop_sprite(soil).frame, 0)
	world.crops[soil] = WorldState.make_crop_entry(&"wheat", 3, 0, false)
	view.apply_event(_event(&"crop_grew", {"tile": soil, "crop_id": &"wheat", "stage": 3}))
	assert_eq(view.crop_sprite(soil).frame, 3)
	world.crops.erase(soil)
	view.apply_event(_event(&"crop_harvested", {"tile": soil, "crop_id": &"wheat", "removed": true}))
	assert_null(view.crop_sprite(soil))
	world.tile_overrides.erase(soil)
	view.apply_event(_event(&"soil_reverted", {"tile": soil}))
	assert_eq(overrides.get_cell_source_id(soil), -1, "generated ground again")


# --- Placement ghost ---------------------------------------------------------------

func test_ghost_follows_place_check() -> void:
	var player: PlayerState = MapFixture.add_player(_state, Vector2(88, 88)) # feet on tile (5, 5)
	player.hotbar_index = 0
	var ghost: PlacementGhost = PlacementGhost.new()
	ghost.update_for(_state, 1, Vector2i(6, 5))
	assert_false(ghost.visible, "nothing placeable held: hidden")
	player.inventory.set_slot(0, ItemStack.new(&"wall", 3))
	_put(Vector2i(7, 5), &"wall")
	assert_true(ghost.update_for(_state, 1, Vector2i(6, 5)))
	assert_true(ghost.visible)
	assert_eq(ghost.structure_id, &"wall")
	var sprite: Sprite2D = ghost.get_node("Sprite") as Sprite2D
	assert_eq(sprite.frame, WorldChanges.E, "joins the wall it would touch")
	_state.world.tile_overrides[Vector2i(5, 6)] = Terrain.TILLED_DRY
	assert_false(ghost.update_for(_state, 1, Vector2i(5, 6)))
	assert_true(ghost.visible, "an invalid spot still shows the ghost (red)")
	assert_eq(ghost.reason, Building.place_check(_state, 1, Vector2i(5, 6)))
	ghost.free()


func test_ghost_is_unshaded_with_dark_outline_and_state_tint() -> void:
	var ghost: PlacementGhost = PlacementGhost.new()
	var mat: ShaderMaterial = (ghost.get_node("Sprite") as Sprite2D).material as ShaderMaterial
	if assert_not_null(mat):
		assert_true(mat.shader.code.contains("render_mode unshaded;"), "night tint and lights do not touch it")
		ghost.show_structure(&"wall", Vector2i(3, 3), true)
		assert_eq(mat.get_shader_parameter(&"tint"), PlacementGhost.VALID_TINT)
		ghost.show_structure(&"wall", Vector2i(3, 3), false)
		assert_eq(mat.get_shader_parameter(&"tint"), PlacementGhost.INVALID_TINT)
		var limit: float = mat.get_shader_parameter(&"ink_luminance")
		# Palette (SPEC 9.1): INK stays, the darkest fills take the tint.
		assert_true(_luma(Color("1a1230")) < limit, "INK is outline")
		for fill: Color in [Color("5a2e1a"), Color("4a3a6a"), Color("8a4a26"), Color("5a6a96")]:
			assert_true(_luma(fill) > limit, "%s is fill" % fill.to_html(false))
	ghost.free()


func _luma(c: Color) -> float:
	return Vector3(c.r, c.g, c.b).dot(PlacementGhost.LUMA)
