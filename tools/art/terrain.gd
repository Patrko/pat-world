extends "res://tools/art/art_module.gd"
## Terrain: 16x16 base tiles (no outlines, seamless, tileable) and dual-grid transition
## sets, packed in terrain/terrain.png with terrain.json mapping names to atlas coords.

const T: int = 16
const ATLAS_COLS: int = 16

## Base tiles in atlas order (row 0): [name, material, variant, frame].
const BASE_TILES: Array[Array] = [
	["water_deep_0", "water_deep", 0, 0],
	["water_deep_1", "water_deep", 0, 1],
	["water_shallow_0", "water_shallow", 0, 0],
	["water_shallow_1", "water_shallow", 0, 1],
	["sand", "sand", 0, 0],
	["grass_0", "grass", 0, 0],
	["grass_1", "grass", 1, 0],
	["grass_2", "grass", 2, 0],
	["forest_floor_0", "forest_floor", 0, 0],
	["forest_floor_1", "forest_floor", 1, 0],
	["dirt", "dirt", 0, 0],
	["rocky_0", "rocky", 0, 0],
	["rocky_1", "rocky", 1, 0],
	["tilled_dry", "tilled_dry", 0, 0],
	["tilled_wet", "tilled_wet", 0, 0],
]

## Transition sets (rows 1..4): [name, lower material, upper material, noise salt].
const TRANSITIONS: Array[Array] = [
	["sand_over_water", "water_shallow", "sand", 11],
	["grass_over_sand", "sand", "grass", 23],
	["forest_over_grass", "grass", "forest_floor", 37],
	["rocky_over_grass", "grass", "rocky", 41],
]

## Wave marks per water material and frame: [x, y, length] (wrap at 16).
const WAVES_DEEP: Array[Array] = [
	[[1, 2, 3], [9, 4, 4], [4, 9, 3], [12, 11, 3], [7, 14, 2]],
	[[2, 3, 2], [10, 5, 3], [3, 8, 4], [13, 12, 2], [6, 13, 3]],
]
const WAVES_SHALLOW: Array[Array] = [
	[[2, 1, 3], [10, 3, 3], [5, 7, 2], [13, 8, 3], [1, 12, 3], [8, 13, 4]],
	[[3, 2, 2], [9, 3, 4], [6, 6, 3], [12, 9, 2], [2, 11, 4], [9, 14, 3]],
]


func build() -> void:
	var rows: int = 1 + TRANSITIONS.size()
	var atlas: Canvas = canvas(ATLAS_COLS * T, rows * T)
	var tiles: Dictionary = {}
	for i: int in range(BASE_TILES.size()):
		var spec: Array = BASE_TILES[i]
		var tile: Canvas = canvas(T, T)
		for y: int in range(T):
			for x: int in range(T):
				tile.px(x, y, _tex(spec[1], spec[2], spec[3], x, y))
		atlas.blit_image(tile.img, i * T, 0)
		tiles[spec[0]] = [i, 0]
	var transitions: Dictionary = {}
	for r: int in range(TRANSITIONS.size()):
		var tr: Array = TRANSITIONS[r]
		for mask: int in range(16):
			atlas.blit_image(_transition_tile(tr, mask).img, mask * T, (r + 1) * T)
			tiles["%s_%d" % [tr[0], mask]] = [mask, r + 1]
		transitions[tr[0]] = {"lower": tr[1], "upper": tr[2], "row": r + 1}
	add_png("terrain/terrain.png", atlas, {
		"purpose": "terrain atlas: base tiles (row 0) and dual-grid transition sets (rows 1-4); see terrain.json",
		"tile_size": [T, T],
	})
	add_json("terrain/terrain.json", {
		"image": "terrain/terrain.png",
		"tile_size": T,
		"coords": "atlas coords in tiles: [column, row]",
		"tiles": tiles,
		"animations": {
			"water_deep": ["water_deep_0", "water_deep_1"],
			"water_shallow": ["water_shallow_0", "water_shallow_1"],
		},
		"variants": {
			"grass": ["grass_0", "grass_1", "grass_2"],
			"forest_floor": ["forest_floor_0", "forest_floor_1"],
			"rocky": ["rocky_0", "rocky_1"],
		},
		"transitions": transitions,
		"transition_mask": {
			"layout": "dual grid: a transition tile is drawn offset by half a tile, over the point where 4 world cells meet; its 4 quadrants show those 4 cells",
			"bits": {"TL": 1, "TR": 2, "BL": 4, "BR": 8},
			"bit_set_means": "that cell is the upper material",
			"order": "the tile for mask m is at column m of the set's row (m = 0..15); mask 0 is all lower, 15 all upper",
			"note": "transition tiles use frame 0 of animated water; base water tiles animate",
		},
	}, "terrain atlas names -> coords, animations, variants, dual-grid mask order")


# --- Textures ----------------------------------------------------------------------

## Color of a material texture at tile-local (x, y); every texture tiles with period 16.
func _tex(mat: String, variant: int, frame: int, x: int, y: int) -> Color:
	x = posmod(x, T)
	y = posmod(y, T)
	match mat:
		"water_deep":
			return _water(x, y, frame, "WATER_DEEP", "WATER", WAVES_DEEP)
		"water_shallow":
			return _water(x, y, frame, "WATER", "WATER_HI", WAVES_SHALLOW)
		"sand":
			return _sand(x, y)
		"grass":
			return _grass(x, y, variant)
		"forest_floor":
			return _forest(x, y, variant)
		"dirt":
			return _dirt(x, y)
		"rocky":
			return _rocky(x, y, variant)
		"tilled_dry":
			return _tilled(x, y, "WOOD", "WOOD_LO", "UMBER", 5)
		"tilled_wet":
			return _tilled(x, y, "WOOD_LO", "UMBER", "INK", 6)
	errors.append("unknown terrain material " + mat)
	return Color(1, 0, 1)


func _water(x: int, y: int, frame: int, base: String, mark: String, waves: Array[Array]) -> Color:
	var marks: Array = waves[frame]
	for m: Array in marks:
		var mx: int = m[0]
		var my: int = m[1]
		var ml: int = m[2]
		# A short crest: a flat dash whose ends dip one row down.
		for i: int in range(ml):
			var wx: int = posmod(mx + i, T)
			var wy: int = my if (i > 0 and i < ml - 1) or ml <= 2 else posmod(my + 1, T)
			if wx == x and wy == y:
				return c(mark)
	return c(base)


func _sand(x: int, y: int) -> Color:
	var n: float = Canvas.hash01(x, y, 3)
	if n < 0.06:
		return c("SAND_LO")
	# Small two-pixel ripples.
	if (x + 2 * y) % 11 == 0 and y % 5 == 2:
		return c("SAND_LO")
	if n > 0.965:
		return c("PARCHMENT")
	return c("SAND")


## A small grass tuft shape anchored at (tx, ty): blades in GRASS_LO with a lit tip.
func _tuft_hit(x: int, y: int, tx: int, ty: int) -> int:
	var dx: int = posmod(x - tx, T)
	var dy: int = posmod(y - ty, T)
	# Shape (relative):  .h.   row 0: highlight tip
	#                    l.l   row 1: blades
	#                    .l.   row 2
	if dx == 1 and dy == 0:
		return 2
	if (dx == 0 or dx == 2) and dy == 1:
		return 1
	if dx == 1 and dy == 2:
		return 1
	return 0


func _grass(x: int, y: int, variant: int) -> Color:
	var tufts: Array[Vector2i] = [Vector2i(2, 3), Vector2i(10, 9)]
	if variant == 1:
		tufts = [Vector2i(2, 3), Vector2i(10, 9), Vector2i(11, 1), Vector2i(4, 11), Vector2i(7, 6)]
	elif variant == 2:
		tufts = [Vector2i(10, 9)]
	for t: Vector2i in tufts:
		var hit: int = _tuft_hit(x, y, t.x, t.y)
		if hit == 1:
			return c("GRASS_LO")
		if hit == 2:
			return c("GRASS_HI")
	if variant == 2:
		# Little flowers: cream petals around a gold center.
		var flowers: Array[Vector2i] = [Vector2i(3, 3), Vector2i(12, 2), Vector2i(5, 12)]
		for f: Vector2i in flowers:
			if x == f.x and y == f.y:
				return c("GOLD")
			if (absi(x - f.x) + absi(y - f.y)) == 1 and y <= f.y:
				return c("CREAM")
			if x == f.x and y == f.y + 1:
				return c("GRASS_LO")
	var n: float = Canvas.hash01(x, y, 5 + variant)
	if n < 0.07:
		return c("GRASS_LO")
	if n > 0.975:
		return c("GRASS_HI")
	return c("GRASS")


## Smooth periodic noise in about [-1, 1] with period 16 on both axes.
static func pnoise(x: float, y: float, salt: int) -> float:
	var total: float = 0.0
	var freqs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, -1), Vector2i(1, 2), Vector2i(3, 1)]
	var amps: Array[float] = [0.35, 0.35, 0.3, 0.2, 0.2, 0.12]
	for i: int in range(freqs.size()):
		var phase: float = Canvas.hash01(i, salt, 77) * TAU
		var arg: float = TAU * (float(freqs[i].x) * x + float(freqs[i].y) * y) / float(T) + phase
		total += amps[i] * sin(arg)
	return total / 1.1


func _forest(x: int, y: int, variant: int) -> Color:
	var h: float = Canvas.hash01(x, y, 13 + variant)
	if variant == 1:
		# Twigs and a couple of fallen leaves.
		if (x == 3 and y == 4) or (x == 4 and y == 5) or (x == 5 and y == 5) or (x == 6 and y == 6):
			return c("WOOD_LO")
		if (x == 11 and y == 11) or (x == 12 and y == 12) or (x == 13 and y == 12):
			return c("WOOD_LO")
		if (x == 12 and y == 3) or (x == 4 and y == 13):
			return c("OLIVE")
	# Leaf-litter clumps: at most one small clump per 4x4 cell, placed by hash.
	var cell_x: int = x / 4
	var cell_y: int = y / 4
	var ch: float = Canvas.hash01(cell_x, cell_y, 51 + variant)
	if ch < 0.6:
		var ox: int = cell_x * 4 + int(ch * 7.0) % 3
		var oy: int = cell_y * 4 + int(ch * 13.0) % 3
		if (x == ox or x == ox + 1) and y == oy:
			return c("FOREST_LO")
		if x == ox and y == oy + 1:
			return c("FOREST_LO")
		if x == ox + 1 and y == oy - 1 and ch < 0.3:
			return c("GRASS_LO")
	if h < 0.05:
		return c("GRASS_LO")
	if h > 0.95:
		return c("FOREST_LO")
	return c("FOREST")


func _dirt(x: int, y: int) -> Color:
	var h: float = Canvas.hash01(x, y, 17)
	var pebbles: Array[Vector2i] = [Vector2i(3, 4), Vector2i(11, 2), Vector2i(8, 11), Vector2i(14, 13)]
	for p: Vector2i in pebbles:
		if x == p.x and y == p.y:
			return c("WOOD_HI")
		if x == p.x + 1 and y == p.y + 1:
			return c("WOOD_LO")
	if h < 0.12:
		return c("WOOD_LO")
	return c("WOOD")


func _rocky(x: int, y: int, variant: int) -> Color:
	var pebbles: Array[Vector2i] = [Vector2i(2, 2), Vector2i(12, 6), Vector2i(6, 12)]
	var cracks: Array[Vector2i] = [Vector2i(8, 2), Vector2i(9, 3), Vector2i(9, 4), Vector2i(10, 5), Vector2i(1, 8), Vector2i(2, 8), Vector2i(3, 9)]
	if variant == 1:
		pebbles = [Vector2i(3, 3), Vector2i(4, 3), Vector2i(12, 4), Vector2i(9, 10), Vector2i(10, 10), Vector2i(2, 13)]
		cracks = [Vector2i(6, 5), Vector2i(7, 6), Vector2i(7, 7), Vector2i(8, 8), Vector2i(13, 11), Vector2i(14, 12), Vector2i(12, 12), Vector2i(1, 7)]
	for p: Vector2i in pebbles:
		if x == p.x and y == p.y:
			return c("STONE_HI")
		if (x == p.x + 1 and y == p.y + 1) or (x == p.x and y == p.y + 1):
			return c("STONE_LO")
	for k: Vector2i in cracks:
		if x == k.x and y == k.y:
			return c("STONE_LO")
	var h: float = Canvas.hash01(x, y, 19 + variant)
	if h < 0.06:
		return c("STONE_LO")
	if h > 0.95:
		return c("STONE_HI")
	return c("STONE")


## Tilled soil: horizontal furrows every 4 rows (ridge highlight, body, shadow).
func _tilled(x: int, y: int, ridge: String, body: String, furrow: String, salt: int) -> Color:
	var r: int = y % 4
	var h: float = Canvas.hash01(x, y, salt)
	if r == 3:
		return c(furrow) if h > 0.1 else c(body)
	if r == 0:
		return c(ridge) if h > 0.15 else c(body)
	if h < 0.05:
		return c(furrow)
	return c(body)


# --- Transitions -------------------------------------------------------------------

## Field value: bilinear blend of the 4 corner bits plus periodic noise, >= 0.5 is upper.
func _field(mask: int, x: int, y: int, salt: int) -> float:
	var u: float = clampf((float(x) + 0.5) / float(T), 0.0, 1.0)
	var v: float = clampf((float(y) + 0.5) / float(T), 0.0, 1.0)
	var tl: float = 1.0 if mask & 1 else 0.0
	var tr: float = 1.0 if mask & 2 else 0.0
	var bl: float = 1.0 if mask & 4 else 0.0
	var br: float = 1.0 if mask & 8 else 0.0
	var f: float = tl * (1.0 - u) * (1.0 - v) + tr * u * (1.0 - v) + bl * (1.0 - u) * v + br * u * v
	return f + 0.11 * pnoise(float(x), float(y), salt)


## Upper/lower grid for a mask with a 3 px border, single-pixel specks removed.
func _upper_grid(mask: int, salt: int) -> Dictionary[Vector2i, bool]:
	var raw: Dictionary[Vector2i, bool] = {}
	for y: int in range(-3, T + 3):
		for x: int in range(-3, T + 3):
			raw[Vector2i(x, y)] = _field(mask, x, y, salt) >= 0.5
	var grid: Dictionary[Vector2i, bool] = raw.duplicate()
	for y: int in range(-2, T + 2):
		for x: int in range(-2, T + 2):
			var p: Vector2i = Vector2i(x, y)
			var same: int = 0
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if raw[p + d] == raw[p]:
					same += 1
			if same <= 1:
				grid[p] = not raw[p]
	return grid


## Chebyshev distance (1..2) from p to the nearest cell whose state differs, else 3.
func _dist_to_other(grid: Dictionary[Vector2i, bool], p: Vector2i) -> int:
	var me: bool = grid[p]
	for r: int in range(1, 3):
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				var q: Vector2i = p + Vector2i(dx, dy)
				if grid.has(q) and grid[q] != me:
					# Distance 1 only counts 4-neighbours, so edges stay 1 px thin.
					if r == 1 and dx != 0 and dy != 0:
						continue
					return r
	return 3


func _transition_tile(tr: Array, mask: int) -> Canvas:
	var name: String = tr[0]
	var lower: String = tr[1]
	var upper: String = tr[2]
	var salt: int = tr[3]
	var grid: Dictionary[Vector2i, bool] = _upper_grid(mask, salt)
	var tile: Canvas = canvas(T, T)
	for y: int in range(T):
		for x: int in range(T):
			var p: Vector2i = Vector2i(x, y)
			var up: bool = grid[p]
			var col: Color = _tex(upper if up else lower, 0, 0, x, y)
			var d: int = _dist_to_other(grid, p)
			var above_up: bool = grid[p + Vector2i(0, -1)]
			var left_up: bool = grid[p + Vector2i(-1, 0)]
			var below_low: bool = not grid[p + Vector2i(0, 1)]
			var right_low: bool = not grid[p + Vector2i(1, 0)]
			var bay: float = Canvas.bayer(x, y)
			match name:
				"sand_over_water":
					if up and d == 1:
						col = c("SAND_LO")
					elif not up and d == 1:
						col = c("CREAM")
					elif not up and d == 2 and bay < 0.5:
						col = c("WATER_HI")
				"grass_over_sand":
					if up and d == 1 and (below_low or right_low):
						col = c("GRASS_LO")
					elif not up and above_up:
						col = c("SAND_LO")
					elif not up and d == 1 and Canvas.hash01(x, y, 29) < 0.35:
						col = c("GRASS")
				"forest_over_grass":
					if not up and d == 1:
						col = c("GRASS_LO")
					elif not up and d == 2 and bay < 0.5:
						col = c("GRASS_LO")
					elif up and d == 1 and Canvas.hash01(x, y, 31) < 0.3:
						col = c("GRASS_LO")
				"rocky_over_grass":
					if up and d == 1 and (below_low or right_low):
						col = c("STONE_LO")
					elif up and d == 1:
						col = c("STONE_HI")
					elif not up and (above_up or left_up):
						col = c("GRASS_LO")
			tile.px(x, y, col)
	return tile
