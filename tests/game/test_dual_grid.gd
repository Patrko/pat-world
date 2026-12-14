extends TestCase
## DualGrid: tile codes, corner masks and the layout of transition layers.


func _layout(rows: Array[String]) -> DualGrid.Layout:
	# Map legend: ~ deep water, w shallow, s sand, g grass, d dirt, F forest, R rocky.
	var legend: String = "~wsgFdR"
	var h: int = rows.size()
	var w: int = rows[0].length()
	var terrain: PackedByteArray = PackedByteArray()
	terrain.resize(w * h)
	for y: int in h:
		for x: int in w:
			terrain[y * w + x] = legend.find(rows[y][x])
	return DualGrid.layout(terrain, w, h)


## {Vector2i cell: mask} of one layer.
func _cells(layout: DualGrid.Layout, layer: int) -> Dictionary:
	var out: Dictionary = {}
	var list: PackedInt32Array = layout.layers[layer]
	for n: int in range(0, list.size(), 3):
		out[Vector2i(list[n], list[n + 1])] = list[n + 2]
	return out


func test_tile_codes_follow_the_material_tree() -> void:
	assert_eq(DualGrid.tile_code(Terrain.WATER_DEEP), 0)
	assert_eq(DualGrid.tile_code(Terrain.WATER_SHALLOW), 0)
	assert_eq(DualGrid.tile_code(Terrain.SAND), 0b0001)
	assert_eq(DualGrid.tile_code(Terrain.GRASS), 0b0011)
	assert_eq(DualGrid.tile_code(Terrain.DIRT), DualGrid.tile_code(Terrain.GRASS), "dirt counts as grass")
	assert_eq(DualGrid.tile_code(Terrain.FOREST), 0b0111)
	assert_eq(DualGrid.tile_code(Terrain.ROCKY), 0b1011, "rocky sits on grass, not on forest")


func test_mask_bits_match_terrain_json() -> void:
	var on: int = DualGrid.tile_code(Terrain.SAND)
	assert_eq(DualGrid.mask_of(on, 0, 0, 0, DualGrid.LAYER_SAND), DualGrid.TL)
	assert_eq(DualGrid.mask_of(0, on, 0, 0, DualGrid.LAYER_SAND), DualGrid.TR)
	assert_eq(DualGrid.mask_of(0, 0, on, 0, DualGrid.LAYER_SAND), DualGrid.BL)
	assert_eq(DualGrid.mask_of(0, 0, 0, on, DualGrid.LAYER_SAND), DualGrid.BR)
	assert_eq([DualGrid.TL, DualGrid.TR, DualGrid.BL, DualGrid.BR], [1, 2, 4, 8])
	assert_eq(DualGrid.mask_of(on, on, on, on, DualGrid.LAYER_GRASS), 0)


func test_single_sand_tile_gets_four_corner_cells() -> void:
	var layout: DualGrid.Layout = _layout(["~~~~~", "~~~~~", "~~s~~", "~~~~~", "~~~~~"])
	# Display cell (i, j) has world tile (i, j) as its BR corner.
	assert_eq(_cells(layout, DualGrid.LAYER_SAND), {
		Vector2i(2, 2): DualGrid.BR, Vector2i(3, 2): DualGrid.BL,
		Vector2i(2, 3): DualGrid.TR, Vector2i(3, 3): DualGrid.TL,
	})
	for layer: int in [DualGrid.LAYER_GRASS, DualGrid.LAYER_FOREST, DualGrid.LAYER_ROCKY]:
		assert_eq(_cells(layout, layer), {}, "layer %d" % layer)
	assert_eq(layout.interior[0], 1, "corner water tile is two tiles from the sand")
	assert_eq(layout.interior[1 * 5 + 1], 0, "water next to the sand is an edge tile")
	assert_eq(layout.interior[2 * 5 + 2], 0, "the sand tile itself is an edge tile")


func test_rocky_next_to_forest_does_not_draw_forest_under_rocky() -> void:
	var layout: DualGrid.Layout = _layout(["FFRR", "FFRR"])
	var cell: Vector2i = Vector2i(2, 1) # corners: forest left, rocky right
	assert_eq(_cells(layout, DualGrid.LAYER_SAND).get(cell), DualGrid.FULL)
	assert_eq(_cells(layout, DualGrid.LAYER_GRASS).get(cell), DualGrid.FULL)
	assert_eq(_cells(layout, DualGrid.LAYER_FOREST).get(cell), DualGrid.TL | DualGrid.BL)
	assert_eq(_cells(layout, DualGrid.LAYER_ROCKY).get(cell), DualGrid.TR | DualGrid.BR)


func test_dirt_and_grass_make_no_transition() -> void:
	var layout: DualGrid.Layout = _layout(["gggggg", "gdgdgg", "ggddgg", "gdgdgg", "gggggg", "gggggg"])
	assert_eq(layout.interior[2 * 6 + 2], 1, "grass and dirt are one material for transitions")
	var grass: Dictionary = _cells(layout, DualGrid.LAYER_GRASS)
	for cell: Vector2i in grass:
		var corners_inside: bool = cell.x >= 1 and cell.y >= 1 and cell.x <= 5 and cell.y <= 5
		if corners_inside:
			assert_eq(grass[cell], DualGrid.FULL, "grass meets dirt at cell %s" % cell)


func test_plain_cells_are_only_drawn_next_to_edges() -> void:
	var rows: Array[String] = []
	for y: int in 7:
		rows.append("ggggggg")
	var layout: DualGrid.Layout = _layout(rows)
	var grass: Dictionary = _cells(layout, DualGrid.LAYER_GRASS)
	assert_false(grass.has(Vector2i(3, 3)), "all four corners are interior: base tiles show")
	assert_eq(grass.get(Vector2i(1, 1)), DualGrid.FULL, "touches the edge tile (0, 0)")
	assert_eq(grass.get(Vector2i(0, 0)), DualGrid.BR, "map outside counts as water")


## Compares layout() with a direct per-cell evaluation of the rules on a mixed map.
func test_layout_matches_the_rules_on_a_mixed_map() -> void:
	var w: int = 24
	var h: int = 20
	var terrain: PackedByteArray = PackedByteArray()
	terrain.resize(w * h)
	for y: int in h:
		for x: int in w:
			# 2x2 blocks of hashed terrain, so most pairs of materials meet somewhere.
			terrain[y * w + x] = TerrainTiles.variant_index(Vector2i(x >> 1, y >> 1), Terrain.COUNT)
	var layout: DualGrid.Layout = DualGrid.layout(terrain, w, h)
	var code: Callable = func(x: int, y: int) -> int:
		if x < 0 or y < 0 or x >= w or y >= h:
			return 0
		return DualGrid.tile_code(terrain[y * w + x])
	var interior: Callable = func(x: int, y: int) -> bool:
		for dy: int in [-1, 0, 1]:
			for dx: int in [-1, 0, 1]:
				if code.call(x + dx, y + dy) != code.call(x, y):
					return false
		return true
	for y: int in h:
		for x: int in w:
			assert_eq(layout.interior[y * w + x] == 1, interior.call(x, y), "interior of %d,%d" % [x, y])
	for k: int in DualGrid.LAYER_COUNT:
		var got: Dictionary = _cells(layout, k)
		var expected: Dictionary = {}
		for j: int in h + 1:
			for i: int in w + 1:
				var corners: Array[Vector2i] = [Vector2i(i - 1, j - 1), Vector2i(i, j - 1), Vector2i(i - 1, j),
						Vector2i(i, j)]
				var mask: int = 0
				var touches_edge: bool = false
				for c: int in 4:
					var t: Vector2i = corners[c]
					if (int(code.call(t.x, t.y)) >> k) & 1:
						mask |= 1 << c
					var inside: bool = t.x >= 0 and t.y >= 0 and t.x < w and t.y < h
					if inside and not interior.call(t.x, t.y):
						touches_edge = true
				# Drawn: any upper corner, and next to an edge tile (always so when partial).
				if mask != 0 and touches_edge:
					expected[Vector2i(i, j)] = mask
		assert_eq(got, expected, "layer %d" % k)
