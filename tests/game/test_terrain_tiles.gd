extends TestCase
## TerrainTiles: the terrain TileSet built from terrain.png + terrain.json.

var _tiles: TerrainTiles = null


func before_each() -> void:
	_tiles = TerrainTiles.build_from(TerrainTiles.TERRAIN_JSON)


func _source() -> TileSetAtlasSource:
	return _tiles.tile_set.get_source(TerrainTiles.SOURCE_ID) as TileSetAtlasSource


func _alpha_count(coords: Vector2i) -> Vector2i:
	# (transparent, opaque) pixel counts of one atlas tile.
	var image: Image = _source().texture.get_image()
	var out: Vector2i = Vector2i.ZERO
	for y: int in TerrainTiles.TILE:
		for x: int in TerrainTiles.TILE:
			var a: float = image.get_pixel(coords.x * TerrainTiles.TILE + x, coords.y * TerrainTiles.TILE + y).a
			if a == 0.0:
				out.x += 1
			else:
				out.y += 1
	return out


func test_builds_without_errors() -> void:
	assert_eq(_tiles.errors, PackedStringArray())
	assert_not_null(_tiles.tile_set)
	assert_eq(_tiles.tile_set.tile_size, Vector2i(16, 16))
	assert_not_null(_source())


func test_water_animates_two_frames() -> void:
	for tile_name: StringName in [&"water_deep_0", &"water_shallow_0"]:
		var c: Vector2i = _tiles.coords[tile_name]
		assert_eq(_source().get_tile_animation_frames_count(c), 2, String(tile_name))
		assert_almost_eq(_source().get_tile_animation_frame_duration(c, 0), TerrainTiles.WATER_FRAME_SECONDS)
		assert_almost_eq(_source().get_tile_animation_frame_duration(c, 1), TerrainTiles.WATER_FRAME_SECONDS)
	assert_false(_source().has_tile(_tiles.coords[&"water_deep_1"]), "frame 1 is part of the animation")


func test_ground_variants() -> void:
	assert_eq(_tiles.ground[Terrain.GRASS].size(), 3)
	assert_eq(_tiles.ground[Terrain.FOREST].size(), 2)
	assert_eq(_tiles.ground[Terrain.ROCKY].size(), 2)
	assert_eq(_tiles.ground[Terrain.SAND], [_tiles.coords[&"sand"]])
	assert_eq(_tiles.ground[Terrain.DIRT], _tiles.ground[Terrain.GRASS], "dirt is drawn by its own layer")
	assert_eq(_tiles.dirt, _tiles.coords[&"dirt"])
	assert_eq(_tiles.edge_ground, _tiles.coords[&"water_shallow_0"])
	for terrain: int in Terrain.COUNT:
		for c: Vector2i in _tiles.ground[terrain]:
			assert_true(_source().has_tile(c), "terrain %d tile %s" % [terrain, c])


func test_transition_rows_and_fills() -> void:
	assert_eq(_tiles.transition_rows, PackedInt32Array([1, 2, 3, 4]))
	assert_eq(_tiles.edge_coords(DualGrid.LAYER_GRASS, Vector2i(5, 7), 6), Vector2i(6, 2))
	assert_eq(_tiles.edge_coords(DualGrid.LAYER_SAND, Vector2i(5, 7), DualGrid.FULL), _tiles.coords[&"sand"])
	var fill: Vector2i = _tiles.edge_coords(DualGrid.LAYER_ROCKY, Vector2i(5, 7), DualGrid.FULL)
	assert_true(fill == _tiles.coords[&"rocky_0"] or fill == _tiles.coords[&"rocky_1"])


func test_lower_material_of_transitions_is_transparent() -> void:
	for row: int in _tiles.transition_rows:
		assert_eq(_alpha_count(Vector2i(0, row)), Vector2i(256, 0), "row %d mask 0 is all lower" % row)
		var partial: Vector2i = _alpha_count(Vector2i(5, row))
		assert_true(partial.x > 40 and partial.y > 40, "row %d mask 5 is half and half: %s" % [row, partial])
	assert_eq(_alpha_count(Vector2i(15, 1)), Vector2i(0, 256), "sand over water mask 15 is all sand")
	assert_eq(_alpha_count(_tiles.coords[&"grass_0"]), Vector2i(0, 256), "base tiles stay opaque")


func test_variant_index_is_stable_and_spread() -> void:
	var seen: Dictionary = {}
	for y: int in range(-8, 24):
		for x: int in range(-8, 24):
			var v: int = TerrainTiles.variant_index(Vector2i(x, y), 3)
			assert_true(v >= 0 and v < 3)
			assert_eq(TerrainTiles.variant_index(Vector2i(x, y), 3), v)
			seen[v] = int(seen.get(v, 0)) + 1
	assert_eq(seen.size(), 3)
	for v: int in seen:
		assert_true(int(seen[v]) > 200, "variant %d used %d of 1024 times" % [v, seen[v]])
	assert_eq(TerrainTiles.variant_index(Vector2i(3, 4), 1), 0)
