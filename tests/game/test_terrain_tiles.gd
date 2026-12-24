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


## Weighted option list of `terrain`: [tile name, weight] pairs, plain tile first.
func _assert_weights(terrain: int, expected: Array) -> void:
	var g: Array = _tiles.ground[terrain]
	var total: int = 0
	for pair: Array in expected:
		total += int(pair[1])
		assert_eq(g.count(_tiles.coords[StringName(str(pair[0]))]), int(pair[1]), "terrain %d %s" % [terrain, pair[0]])
	assert_eq(g.size(), total, "terrain %d options" % terrain)


func test_ground_variants() -> void:
	# Detailed variants are rare; the plain tile is the first variant.
	_assert_weights(Terrain.GRASS, [["grass_0", 24], ["grass_1", 3], ["grass_2", 1], ["grass_3", 2], ["grass_4", 1],
			["grass_5", 1], ["grass_6", 1]])
	_assert_weights(Terrain.FOREST, [["forest_floor_0", 2], ["forest_floor_1", 1]])
	_assert_weights(Terrain.ROCKY, [["rocky_0", 5], ["rocky_1", 1]])
	_assert_weights(Terrain.SAND, [["sand", 3], ["sand_1", 1]])
	_assert_weights(Terrain.DIRT, [["dirt", 3], ["dirt_1", 1]])
	_assert_weights(Terrain.WATER_SHALLOW, [["water_shallow_0", 5], ["water_shallow_s_0", 1]])
	_assert_weights(Terrain.WATER_DEEP, [["water_deep_0", 6], ["water_deep_s_0", 1]])
	_assert_weights(Terrain.SNOW, [["snow_0", 14], ["snow_1", 1], ["snow_2", 1]])
	assert_eq(_tiles.edge_ground, _tiles.coords[&"water_shallow_0"])
	for terrain: int in Terrain.GENERATED:
		for c: Vector2i in _tiles.ground[terrain]:
			assert_true(_source().has_tile(c), "terrain %d tile %s" % [terrain, c])


func test_water_sparkle_variants_animate_like_the_water() -> void:
	for tile_name: StringName in [&"water_deep_s_0", &"water_shallow_s_0"]:
		var c: Vector2i = _tiles.coords[tile_name]
		assert_eq(_source().get_tile_animation_frames_count(c), 2, String(tile_name))
		assert_eq(_source().get_tile_animation_columns(c), 0, "frames left to right")
		assert_almost_eq(_source().get_tile_animation_frame_duration(c, 1), TerrainTiles.WATER_FRAME_SECONDS)
		assert_false(_source().has_tile(c + Vector2i(1, 0)), "frame 1 is part of the animation")


func test_grass_variants_spread_by_weight() -> void:
	var seen: Dictionary = {}
	for y: int in 64:
		for x: int in 64:
			var c: Vector2i = _tiles.ground_coords(Terrain.GRASS, Vector2i(x, y))
			assert_eq(_tiles.ground_coords(Terrain.GRASS, Vector2i(x, y)), c, "stable")
			seen[c] = int(seen.get(c, 0)) + 1
	var plain: int = int(seen.get(_tiles.coords[&"grass_0"], 0))
	var tuft: int = int(seen.get(_tiles.coords[&"grass_1"], 0))
	var patch: int = int(seen.get(_tiles.coords[&"grass_3"], 0))
	var flowers: int = 0
	for flower: StringName in [&"grass_2", &"grass_4", &"grass_5", &"grass_6"]:
		flowers += int(seen.get(_tiles.coords[flower], 0))
	# 4096 tiles at 24:3:1:2:1:1:1 (33): expected plain 2979, tuft 372, patch 248, the
	# four single flowers together 496.
	assert_true(plain > 2830 and plain < 3130, "plain %d" % plain)
	assert_true(tuft > 300 and tuft < 450, "tuft %d" % tuft)
	assert_true(patch > 190 and patch < 310, "patch %d" % patch)
	assert_true(flowers > 410 and flowers < 590, "flowers %d" % flowers)


## Rocky ground: one large pattern by tile position. Each repeat below is shifted sideways.
func test_rocky_ground_pattern() -> void:
	var first: Vector2i = _tiles.ground_coords(Terrain.ROCKY, Vector2i.ZERO)
	assert_eq(first, Vector2i(0, 9), "origin")
	var seen: Dictionary = {}
	for y: int in 12:
		for x: int in 16:
			var c: Vector2i = _tiles.ground_coords(Terrain.ROCKY, Vector2i(x, y))
			assert_eq(c, first + Vector2i(x, y), "tiles in world order")
			assert_true(_source().has_tile(c), "atlas tile %s" % c)
			assert_eq(_alpha_count(c), Vector2i(0, 256), "opaque")
			seen[c] = true
	assert_eq(seen.size(), 192, "no tile twice within 16x12 tiles")
	assert_eq(_tiles.ground_coords(Terrain.ROCKY, Vector2i(16, 3)), first + Vector2i(0, 3))
	assert_eq(_tiles.ground_coords(Terrain.ROCKY, Vector2i(8, 12)), first, "next repeat is shifted 8 tiles")
	assert_eq(_tiles.ground_coords(Terrain.ROCKY, Vector2i(-1, -1)), first + Vector2i(7, 11))


## Snow has its own pattern block below the rocky one (rows 23-34), used the same way.
func test_snow_ground_pattern() -> void:
	var first: Vector2i = _tiles.ground_coords(Terrain.SNOW, Vector2i.ZERO)
	assert_eq(first, Vector2i(0, 23), "origin")
	var plain: int = 0
	var base: Color = _pixel(_tiles.coords[&"snow_0"], 0, 0)
	for y: int in 12:
		for x: int in 16:
			var c: Vector2i = _tiles.ground_coords(Terrain.SNOW, Vector2i(x, y))
			assert_eq(c, first + Vector2i(x, y), "tiles in world order")
			assert_true(_source().has_tile(c), "atlas tile %s" % c)
			assert_eq(_alpha_count(c), Vector2i(0, 256), "opaque")
			for py: int in TerrainTiles.TILE:
				for px: int in TerrainTiles.TILE:
					plain += 1 if _pixel(c, px, py) == base else 0
	assert_eq(_tiles.ground_coords(Terrain.SNOW, Vector2i(8, 12)), first, "next repeat is shifted 8 tiles")
	# SPEC 10.2: mostly plain snow, but not empty.
	var share: float = float(plain) / float(192 * 256)
	assert_true(share > 0.9 and share < 0.99, "plain share %.3f" % share)
	assert_true(base.get_luminance() < 0.95, "never glaring white: %s" % base.to_html(false))


## Snow is drawn last and overlaps its neighbours a little, so no line of grass is left
## between snow and rocky ground: with the same mask, rock and snow meet or overlap.
func test_snow_covers_the_grass_rim_of_rocky_ground() -> void:
	var snow: int = _row_of("snow_over_grass")
	var rocky: int = _row_of("rocky_over_grass")
	for mask: int in range(1, 15):
		var gaps: int = 0
		for y: int in TerrainTiles.TILE:
			for x: int in TerrainTiles.TILE:
				# Snow on the corners of `mask`, rock on all the others.
				if _pixel(Vector2i(mask, snow), x, y).a == 0.0 and _pixel(Vector2i(15 - mask, rocky), x, y).a == 0.0:
					gaps += 1
		assert_true(gaps <= 8, "mask %d: %d uncovered pixels" % [mask, gaps])


func test_transition_rows_and_fills() -> void:
	assert_eq(_tiles.transition_rows, PackedInt32Array([6, 1, 2, 5, 3, 4, 21, 35, 36, 37]))
	assert_eq(_tiles.transition_rows.size(), DualGrid.LAYER_COUNT)
	assert_eq(_tiles.edge_coords(DualGrid.LAYER_SNOW, Vector2i(5, 7), 6), Vector2i(6, 21))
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
		var frames: int = 2 if set_name == "deep_over_shallow" else 4 if set_name == "lava_over_basalt" else 1
		for frame: int in frames:
			var r: int = row + frame
			assert_eq(_alpha_count(Vector2i(0, r)), Vector2i(256, 0), "%s frame %d mask 0 is all lower" % [set_name, frame])
			assert_eq(_alpha_count(Vector2i(15, r)), Vector2i(0, 256), "%s frame %d mask 15 is all upper" % [set_name, frame])
			for mask: int in range(1, 15):
				var counts: Vector2i = _alpha_count(Vector2i(mask, r))
				assert_eq(counts.x + counts.y, 256, "%s mask %d: alpha is 0 or 1 only" % [set_name, mask])
			var half: Vector2i = _alpha_count(Vector2i(5, r))
			# Snow, ash and basalt lie about 3 px over their neighbour, the others end near the tile border.
			var least: int = 50 if set_name in ["snow_over_grass", "ash_over_grass", "basalt_over_ash"] else 71
			assert_true(half.x >= least and half.y >= least, "%s mask 5 is about half and half: %s" % [set_name, half])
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
