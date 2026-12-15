extends TestCase
## TerrainTiles: the terrain TileSet built from terrain.png + terrain.json.

## Child transition set -> parent set (the set under it in the material tree).
const PARENTS: Dictionary = {
	"grass_over_sand": "sand_over_water",
	"dirt_over_grass": "grass_over_sand",
	"forest_over_grass": "grass_over_sand",
	"rocky_over_grass": "grass_over_sand",
}

var _tiles: TerrainTiles = null
var _image: Image = null


func before_each() -> void:
	_tiles = TerrainTiles.build_from(TerrainTiles.TERRAIN_JSON)
	_image = _source().texture.get_image()
	_image.convert(Image.FORMAT_RGBA8)


func _source() -> TileSetAtlasSource:
	return _tiles.tile_set.get_source(TerrainTiles.SOURCE_ID) as TileSetAtlasSource


func _pixel(coords: Vector2i, x: int, y: int) -> Color:
	return _image.get_pixel(coords.x * TerrainTiles.TILE + x, coords.y * TerrainTiles.TILE + y)


## (transparent, opaque) pixel counts of one atlas tile; partly transparent pixels count
## in neither.
func _alpha_count(coords: Vector2i) -> Vector2i:
	var out: Vector2i = Vector2i.ZERO
	for y: int in TerrainTiles.TILE:
		for x: int in TerrainTiles.TILE:
			var a: float = _pixel(coords, x, y).a
			if a == 0.0:
				out.x += 1
			elif a == 1.0:
				out.y += 1
	return out


func _row_of(set_name: String) -> int:
	return _tiles.transition_rows[TerrainTiles.TRANSITION_SETS.find(set_name)]


func test_builds_without_errors() -> void:
	assert_eq(_tiles.errors, PackedStringArray())
	assert_not_null(_tiles.tile_set)
	assert_eq(_tiles.tile_set.tile_size, Vector2i(16, 16))
	assert_not_null(_source())
	assert_eq(TerrainTiles.TRANSITION_SETS.size(), DualGrid.LAYER_COUNT)


func test_atlas_is_the_imported_art_unchanged() -> void:
	# No build-time keying: the source draws terrain.png as generated.
	assert_eq(_source().texture.resource_path, "res://assets/placeholder/terrain/terrain.png")


func test_water_animates_two_frames() -> void:
	for tile_name: StringName in [&"water_deep_0", &"water_shallow_0"]:
		var c: Vector2i = _tiles.coords[tile_name]
		assert_eq(_source().get_tile_animation_frames_count(c), 2, String(tile_name))
		assert_eq(_source().get_tile_animation_columns(c), 0, "frames left to right")
		assert_almost_eq(_source().get_tile_animation_frame_duration(c, 0), TerrainTiles.WATER_FRAME_SECONDS)
		assert_almost_eq(_source().get_tile_animation_frame_duration(c, 1), TerrainTiles.WATER_FRAME_SECONDS)
	assert_false(_source().has_tile(_tiles.coords[&"water_deep_1"]), "frame 1 is part of the animation")


func test_deep_over_shallow_animates_in_step_with_deep_water() -> void:
	var row: int = _row_of("deep_over_shallow")
	for mask: int in range(1, 16):
		var c: Vector2i = Vector2i(mask, row)
		assert_eq(_source().get_tile_animation_frames_count(c), 2, "mask %d" % mask)
		assert_eq(_source().get_tile_animation_columns(c), 1, "frame 1 one row below")
		assert_almost_eq(_source().get_tile_animation_frame_duration(c, 1), TerrainTiles.WATER_FRAME_SECONDS)
		assert_false(_source().has_tile(Vector2i(mask, row + 1)), "frame 1 of mask %d is no tile" % mask)
	# Full tile = the deep base tile half a tile shifted (world phase), frame by frame.
	for frame: int in 2:
		var base: Vector2i = _tiles.coords[StringName("water_deep_%d" % frame)]
		var mismatches: int = 0
		for y: int in TerrainTiles.TILE:
			for x: int in TerrainTiles.TILE:
				if _pixel(Vector2i(15, row + frame), x, y) != _pixel(base, (x + 8) % 16, (y + 8) % 16):
					mismatches += 1
		assert_eq(mismatches, 0, "frame %d lines up with the deep base tile" % frame)


func test_ground_variants() -> void:
	var g: Array = _tiles.ground[Terrain.GRASS]
	assert_eq(g.size(), 5, "grass 2:2:1")
	assert_eq(g.count(_tiles.coords[&"grass_0"]), 2, "plain")
	assert_eq(g.count(_tiles.coords[&"grass_1"]), 2, "plain-alt")
	assert_eq(g.count(_tiles.coords[&"grass_2"]), 1, "flowers")
	assert_eq(_tiles.ground[Terrain.FOREST].size(), 2)
	assert_eq(_tiles.ground[Terrain.ROCKY].size(), 2)
	assert_eq(_tiles.ground[Terrain.SAND], [_tiles.coords[&"sand"]])
	assert_eq(_tiles.ground[Terrain.DIRT], [_tiles.coords[&"dirt"]])
	assert_eq(_tiles.ground[Terrain.WATER_DEEP], [_tiles.coords[&"water_deep_0"]])
	assert_eq(_tiles.edge_ground, _tiles.coords[&"water_shallow_0"])
	for terrain: int in Terrain.COUNT:
		for c: Vector2i in _tiles.ground[terrain]:
			assert_true(_source().has_tile(c), "terrain %d tile %s" % [terrain, c])


func test_grass_variants_spread_two_two_one() -> void:
	var seen: Dictionary = {}
	for y: int in 64:
		for x: int in 64:
			var c: Vector2i = _tiles.ground_coords(Terrain.GRASS, Vector2i(x, y))
			assert_eq(_tiles.ground_coords(Terrain.GRASS, Vector2i(x, y)), c, "stable")
			seen[c] = int(seen.get(c, 0)) + 1
	var flowers: int = int(seen.get(_tiles.coords[&"grass_2"], 0))
	var plain: int = int(seen.get(_tiles.coords[&"grass_0"], 0))
	var alt: int = int(seen.get(_tiles.coords[&"grass_1"], 0))
	# 4096 tiles: expected 1638 / 1638 / 819.
	assert_true(flowers > 700 and flowers < 940, "flowers %d" % flowers)
	assert_true(plain > 1500 and plain < 1780, "plain %d" % plain)
	assert_true(alt > 1500 and alt < 1780, "plain-alt %d" % alt)


func test_transition_rows_and_fills() -> void:
	assert_eq(_tiles.transition_rows, PackedInt32Array([6, 1, 2, 5, 3, 4]))
	assert_eq(_tiles.edge_coords(DualGrid.LAYER_GRASS, Vector2i(5, 7), 6), Vector2i(6, 2))
	assert_eq(_tiles.edge_coords(DualGrid.LAYER_DIRT, Vector2i(5, 7), 3), Vector2i(3, 5))
	assert_eq(_tiles.edge_coords(DualGrid.LAYER_DEEP, Vector2i(5, 7), 9), Vector2i(9, 6))
	assert_eq(_tiles.edge_coords(DualGrid.LAYER_SAND, Vector2i(5, 7), DualGrid.FULL), _tiles.coords[&"sand"])
	assert_eq(_tiles.edge_coords(DualGrid.LAYER_DIRT, Vector2i(5, 7), DualGrid.FULL), _tiles.coords[&"dirt"])
	assert_eq(_tiles.edge_coords(DualGrid.LAYER_DEEP, Vector2i(5, 7), DualGrid.FULL),
			_tiles.coords[&"deep_over_shallow_15"], "deep water's own full tile, in world phase")
	var fill: Vector2i = _tiles.edge_coords(DualGrid.LAYER_ROCKY, Vector2i(5, 7), DualGrid.FULL)
	assert_true(fill == _tiles.coords[&"rocky_0"] or fill == _tiles.coords[&"rocky_1"])
	assert_eq(_tiles.layer_fills[DualGrid.LAYER_GRASS], _tiles.ground[Terrain.GRASS], "weighted fills")


func test_lower_material_of_transitions_is_transparent() -> void:
	for set_name: String in TerrainTiles.TRANSITION_SETS:
		var row: int = _row_of(set_name)
		var frames: int = 2 if set_name == "deep_over_shallow" else 1
		for frame: int in frames:
			var r: int = row + frame
			assert_eq(_alpha_count(Vector2i(0, r)), Vector2i(256, 0), "%s frame %d mask 0 is all lower" % [set_name, frame])
			assert_eq(_alpha_count(Vector2i(15, r)), Vector2i(0, 256), "%s frame %d mask 15 is all upper" % [set_name, frame])
			for mask: int in range(1, 15):
				var counts: Vector2i = _alpha_count(Vector2i(mask, r))
				assert_eq(counts.x + counts.y, 256, "%s mask %d: alpha is 0 or 1 only" % [set_name, mask])
			var half: Vector2i = _alpha_count(Vector2i(5, r))
			assert_true(half.x > 70 and half.y > 70, "%s mask 5 is half and half: %s" % [set_name, half])
	assert_eq(_alpha_count(_tiles.coords[&"grass_0"]), Vector2i(0, 256), "base tiles stay opaque")


## Where three materials meet, a child layer must not draw past its parent (grass on
## open water, forest on open sand): every opaque pixel of a child tile is opaque in the
## parent tile with the same mask.
func test_child_transitions_stay_inside_their_parent() -> void:
	for child: String in PARENTS:
		var parent: String = PARENTS[child]
		var child_row: int = _row_of(child)
		var parent_row: int = _row_of(parent)
		for mask: int in range(1, 16):
			var outside: int = 0
			for y: int in TerrainTiles.TILE:
				for x: int in TerrainTiles.TILE:
					if _pixel(Vector2i(mask, child_row), x, y).a > 0.0 \
							and _pixel(Vector2i(mask, parent_row), x, y).a == 0.0:
						outside += 1
			assert_eq(outside, 0, "%s mask %d pixels outside %s" % [child, mask, parent])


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
