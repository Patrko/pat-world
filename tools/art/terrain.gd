extends "res://tools/art/art_module.gd"
## Terrain: 16x16 base tiles (no outlines, seamless, tileable) and dual-grid transition
## sets, packed in terrain/terrain.png with terrain.json mapping names to atlas coords.
##
## Look (docs/SPEC.md 9.2): flat colour fills, no per-pixel noise. Variation comes from
## rare weighted variants with hand-placed details that stay off the tile edges (grass
## tufts, single flowers, a soft lighter patch; forest floor tufts; pebbles on dirt and
## rocky ground; light specks on sand). Rocky ground is cool grey with clean 1 px cracks
## that outline plates, lit on their far edge (ROCKY_CRACKS). Water: deep core, shallow
## water with ripple dashes and sparkles (2 animation frames), a lighter shallow band
## and a dashed foam line along the shore.
##
## A transition tile holds only its upper material plus its edge decoration; the rest
## is fully transparent (alpha 0), so the renderer stacks one layer per set and the
## layers below show through. Edges are clean curves of a smooth field (low-frequency
## wobble only). Each land edge gets a 1 px darker rim on the lower material's side,
## drawn by the upper set; the shore (sand over water) gets the shallow band and foam
## instead, drawn on the water side. The land sets share one edge noise field
## (LAND_SALT), a child set's threshold is never below its parent's, and every child
## pixel (rim included) is clipped to its parent's upper area: a child tile only covers
## pixels that its parent's tile with the same mask covers, and where water, sand and
## grass meet, a line of sand always stays between the grass and the water.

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
	["grass_3", "grass", 3, 0],
]
## Extra base tiles (rare variants) in the last atlas row, same fields. Animated ones
## keep their frames next to each other.
const EXTRA_TILES: Array[Array] = [
	["water_shallow_s_0", "water_shallow", 1, 0],
	["water_shallow_s_1", "water_shallow", 1, 1],
	["water_deep_s_0", "water_deep", 1, 0],
	["water_deep_s_1", "water_deep", 1, 1],
	["sand_1", "sand", 1, 0],
	["dirt_1", "dirt", 1, 0],
	["grass_4", "grass", 4, 0],
	["grass_5", "grass", 5, 0],
	["grass_6", "grass", 6, 0],
]
## Variant groups (first = the plain tile) and their weights: details stay rare.
const VARIANTS: Dictionary = {
	"grass": ["grass_0", "grass_1", "grass_2", "grass_3", "grass_4", "grass_5", "grass_6"],
	"forest_floor": ["forest_floor_0", "forest_floor_1"],
	"rocky": ["rocky_0", "rocky_1"],
	"sand": ["sand", "sand_1"],
	"dirt": ["dirt", "dirt_1"],
	"water_shallow": ["water_shallow_0", "water_shallow_s_0"],
	"water_deep": ["water_deep_0", "water_deep_s_0"],
}
const VARIANT_WEIGHTS: Dictionary = {
	# Plain, tuft, soft patch, then one single flower each: white, pink, gold, sky.
	"grass": [24, 3, 1, 2, 1, 1, 1],
	"forest_floor": [2, 1],
	"rocky": [5, 1],
	"sand": [3, 1],
	"dirt": [3, 1],
	"water_shallow": [5, 1],
	"water_deep": [6, 1],
}

## Edge noise of the land sets (shared, see above) and of deep water.
const LAND_SALT: int = 103
const DEEP_SALT: int = 133
## Wobble of the edges (field units; the field drops 1/16 per px across a straight edge).
const NOISE_AMP: float = 0.09
## Edge thresholds (0..1, upper where field >= threshold). EDGE puts the edge on the tile
## border; GRASS_EDGE is about 2 px further into the upper material (room for the sand
## line and the grass rim). The children of grass use the same threshold, so where
## dirt, forest or rocky ground meets the beach it covers the grass exactly and meets
## the sand rim directly (no 1 px grass sliver).
const EDGE: float = 0.5
const GRASS_EDGE: float = 0.62
const CHILD_EDGE: float = GRASS_EDGE
## Padding of the edge grids around a tile (px): the widest decoration (the shore band)
## plus the distance search.
const PAD: int = 5

## Transition sets from atlas row 1 down: [name, lower material, upper material, noise
## salt, threshold, frames, parent set ("" = none)]. An animated set (frames > 1) takes
## one row per frame: frame k of mask m is at column m, row + k.
const TRANSITIONS: Array[Array] = [
	["sand_over_water", "water_shallow", "sand", LAND_SALT, EDGE, 1, ""],
	["grass_over_sand", "sand", "grass", LAND_SALT, GRASS_EDGE, 1, "sand_over_water"],
	["forest_over_grass", "grass", "forest_floor", LAND_SALT, CHILD_EDGE, 1, "grass_over_sand"],
	["rocky_over_grass", "grass", "rocky", LAND_SALT, CHILD_EDGE, 1, "grass_over_sand"],
	["dirt_over_grass", "grass", "dirt", LAND_SALT, CHILD_EDGE, 1, "grass_over_sand"],
	["deep_over_shallow", "water_shallow", "water_deep", DEEP_SALT, EDGE, 2, ""],
]
## Rim colour (1 px on the lower material's side) per transition set; "" = none.
const RIMS: Dictionary = {
	"grass_over_sand": "SAND_LO",
	"forest_over_grass": "GRASS_LO",
	"rocky_over_grass": "GRASS_LO",
	"dirt_over_grass": "GRASS_LO",
}
## Materials whose transition texture is drawn in world phase (shifted half a tile, like
## the display cell), so it lines up with the base tiles on the normal grid. Needed for
## water: its ripple marks are a regular pattern.
const WORLD_PHASE: PackedStringArray = ["water_deep"]

## Ripple dashes per water material and frame: [x, y, length] (wrap at 16).
const RIPPLES_DEEP: Array[Array] = [
	[[2, 4, 3], [10, 11, 4]],
	[[3, 4, 3], [9, 11, 4]],
]
const RIPPLES_SHALLOW: Array[Array] = [
	[[1, 3, 4], [9, 9, 3], [4, 13, 3]],
	[[2, 3, 3], [10, 9, 4], [3, 13, 3]],
]

## Hand-placed details. Legend keys: H tip, P mid, B base (tufts); c petal, y centre,
## s stem (flowers). '.' is transparent.
const TUFT: PackedStringArray = ["H.H.H", ".PPP.", ".BBB."]
## Rocky ground cracks, rows 0-7 of the 16x16 texture: x a crack (ROCK_LO), o the lit
## edge of the plate beyond it (ROCK_HI), on ROCK. Rows 8-15 repeat these rows shifted
## 8 px in x, so the texture is unchanged by a (8, 8) shift: base tiles (normal grid)
## and the rocky transition set (display cells, half a tile off) line up wherever they
## meet. Arcs join from tile to tile into irregular plates.
const ROCKY_CRACKS: PackedStringArray = [
	"................",
	"..x.............",
	"..xo.........x..",
	"...x........x...",
	"...xx......xo...",
	"....x.xxxxx.....",
	"....xxo.........",
	".....x..........",
]
const TUFT_SMALL: PackedStringArray = ["H.H", ".B."]
const FLOWER: PackedStringArray = [".c.", "cyc", ".c.", ".s."]


func build() -> void:
	var rows: int = 2
	for tr: Array in TRANSITIONS:
		rows += int(tr[5])
	var extra_row: int = rows - 1
	var atlas: Canvas = canvas(ATLAS_COLS * T, rows * T)
	var tiles: Dictionary = {}
	for i: int in range(BASE_TILES.size()):
		var spec: Array = BASE_TILES[i]
		atlas.blit_image(base_tile(spec[1], spec[2], spec[3]).img, i * T, 0)
		tiles[spec[0]] = [i, 0]
	for i: int in range(EXTRA_TILES.size()):
		var spec2: Array = EXTRA_TILES[i]
		atlas.blit_image(base_tile(spec2[1], spec2[2], spec2[3]).img, i * T, extra_row * T)
		tiles[spec2[0]] = [i, extra_row]
	var transitions: Dictionary = {}
	var animations: Dictionary = {
		"water_deep": ["water_deep_0", "water_deep_1"],
		"water_shallow": ["water_shallow_0", "water_shallow_1"],
		"water_deep_s": ["water_deep_s_0", "water_deep_s_1"],
		"water_shallow_s": ["water_shallow_s_0", "water_shallow_s_1"],
	}
	var row: int = 1
	for tr: Array in TRANSITIONS:
		var set_name: String = tr[0]
		var frames: int = tr[5]
		for mask: int in range(16):
			var first: String = "%s_%d" % [set_name, mask]
			var frame_names: Array[String] = [first]
			for f: int in range(frames):
				atlas.blit_image(_transition_tile(tr, mask, f).img, mask * T, (row + f) * T)
				var tile_name: String = first if f == 0 else "%s_f%d_%d" % [set_name, f, mask]
				tiles[tile_name] = [mask, row + f]
				if f > 0:
					frame_names.append(tile_name)
			if frames > 1:
				animations[first] = frame_names
		# Mask 15 next to borders: the upper material's base tiles, or for an animated
		# set its own full tile (base tiles would be half a tile out of phase).
		var lower: String = tr[1]
		var upper: String = tr[2]
		var fill: String = upper if frames == 1 else "%s_15" % set_name
		transitions[set_name] = {"lower": lower, "upper": upper, "row": row, "fill": fill}
		row += frames
	add_png("terrain/terrain.png", atlas, {
		"purpose": "terrain atlas: base tiles (row 0), dual-grid transition sets (rows 1-5), the animated deep_over_shallow set (rows 6-7, one row per frame) and more base tile variants (row 8); lower-material areas are transparent; see terrain.json",
		"tile_size": [T, T],
	})
	add_json("terrain/terrain.json", {
		"image": "terrain/terrain.png",
		"tile_size": T,
		"coords": "atlas coords in tiles: [column, row]",
		"tiles": tiles,
		"animations": animations,
		"animation_frames": "frames of one animation lie next to each other: base tiles left to right, transition tiles top to bottom (one atlas row per frame)",
		"variants": VARIANTS,
		"variant_weights": VARIANT_WEIGHTS,
		"transitions": transitions,
		"transition_mask": {
			"layout": "dual grid: a transition tile is drawn offset by half a tile, over the point where 4 world cells meet; its 4 quadrants show those 4 cells",
			"bits": {"TL": 1, "TR": 2, "BL": 4, "BR": 8},
			"bit_set_means": "that cell is the upper material",
			"order": "the tile for mask m is at column m of the set's row (m = 0..15); mask 0 is all lower, 15 all upper",
			"lower_area": "transparent (alpha 0) except the upper material's edge decoration (rim, shore band): a transition tile holds only the upper material and its edge; draw it over the layers below",
			"fill": "what to draw for mask 15 next to borders: a material (its variants) or a tile",
			"note": "deep_over_shallow animates like the water base tiles (see animations) and draws its water half a tile shifted, so it lines up with the base tiles on the normal grid",
		},
	}, "terrain atlas names -> coords, animations, variants, dual-grid mask order")


# --- Base tiles --------------------------------------------------------------------

## One 16x16 base tile: the flat material texture plus the variant's details.
func base_tile(mat: String, variant: int, frame: int) -> Canvas:
	var tile: Canvas = canvas(T, T)
	for y: int in range(T):
		for x: int in range(T):
			tile.px(x, y, _tex(mat, frame, x, y))
	_details(tile, mat, variant, frame)
	return tile


## Colour of a material texture at tile-local (x, y); every texture tiles with period 16
## and has no variant details (transition tiles use it).
func _tex(mat: String, frame: int, x: int, y: int) -> Color:
	x = posmod(x, T)
	y = posmod(y, T)
	match mat:
		"water_deep":
			return _water(x, y, "WATER_DEEP", "WATER", RIPPLES_DEEP[frame])
		"water_shallow":
			return _water(x, y, "WATER", "RIPPLE", RIPPLES_SHALLOW[frame])
		"sand":
			return c("SAND")
		"grass":
			return c("GRASS")
		"forest_floor":
			return c("FOREST")
		"dirt":
			return c("DIRT")
		"rocky":
			var mark: String = ROCKY_CRACKS[y & 7][(x + (y & 8)) & 15]
			if mark == "x":
				return c("ROCK_LO")
			if mark == "o":
				return c("ROCK_HI")
			return c("ROCK")
		"tilled_dry":
			return _tilled(y, "DIRT_HI", "DIRT", "DIRT_LO")
		"tilled_wet":
			return _tilled(y, "DIRT", "DIRT_LO", "UMBER")
	errors.append("unknown terrain material " + mat)
	return Color(1, 0, 1)


## Flat water with short ripple dashes (a dash whose ends dip one row).
func _water(x: int, y: int, base: String, mark: String, ripples: Array) -> Color:
	for m: Array in ripples:
		var mx: int = m[0]
		var my: int = m[1]
		var ml: int = m[2]
		for i: int in range(ml):
			var wx: int = posmod(mx + i, T)
			var wy: int = my if (i > 0 and i < ml - 1) or ml <= 2 else posmod(my + 1, T)
			if wx == x and wy == y:
				return c(mark)
	return c(base)


## Tilled soil: flat furrows every 4 rows (lit ridge, body, dark furrow).
func _tilled(y: int, ridge: String, body: String, furrow: String) -> Color:
	match y % 4:
		0:
			return c(ridge)
		3:
			return c(furrow)
	return c(body)


## Hand-placed details of a base tile variant (all 1+ px away from the tile edges, so
## any two tiles meet on a plain fill). Variant 0 of every material is plain; the
## detailed variants are rare (VARIANT_WEIGHTS).
func _details(tile: Canvas, mat: String, variant: int, frame: int) -> void:
	match mat:
		"water_shallow", "water_deep":
			if variant == 1:
				# A sparkle that twinkles: a small star, then a single glint.
				if frame == 0:
					tile.stamp(PackedStringArray([".h.", "hwh", ".h."]), 10, 4, legend({"h": "WATER_HI", "w": "WHITE"}))
				else:
					tile.px(11, 5, c("WHITE"))
		"sand":
			if variant == 1:
				for sp: Vector2i in [Vector2i(3, 4), Vector2i(4, 4), Vector2i(11, 9), Vector2i(7, 12)]:
					tile.px(sp.x, sp.y, c("SAND_HI"))
		"grass":
			var tuft: Dictionary[String, Color] = legend({"H": "GRASS_HI", "P": "GRASS_PATCH", "B": "FOREST"})
			match variant:
				1:
					tile.stamp(TUFT, 6, 7, tuft)
				2:
					_flower(tile, 6, 5, "WHITE", "GOLD")
				3:
					_patch(tile)
					tile.stamp(TUFT_SMALL, 6, 7, tuft)
				4:
					_flower(tile, 9, 8, "PINK", "WHITE")
				5:
					_flower(tile, 4, 9, "GOLD", "ORANGE")
				6:
					_flower(tile, 8, 3, "SKY", "WHITE")
		"forest_floor":
			var ftuft: Dictionary[String, Color] = legend({"H": "GRASS", "P": "GRASS_LO", "B": "FOREST_LO"})
			if variant == 1:
				tile.stamp(TUFT, 2, 9, ftuft)
				tile.stamp(TUFT_SMALL, 11, 3, ftuft)
		"dirt":
			if variant == 1:
				_pebble(tile, 4, 5, 2, "DIRT_HI", "DIRT_LO")
				_pebble(tile, 11, 10, 1, "DIRT_HI", "DIRT_LO")
		"rocky":
			if variant == 1:
				# Two loose pebbles on the plates, clear of the cracks.
				_pebble(tile, 7, 11, 2, "ROCK_HI", "ROCK_LO")
				_pebble(tile, 13, 6, 1, "ROCK_HI", "ROCK_LO")


## Single flower: a plus of petals around a centre, a dark stem pixel under it; (x, y)
## is the top-left of its 3x4 box.
func _flower(tile: Canvas, x: int, y: int, petal: String, centre: String) -> void:
	tile.stamp(FLOWER, x, y, legend({"c": petal, "y": centre, "s": "FOREST_LO"}))


## Pebble `w` px wide at (x, y): lit top row, shaded row under it.
func _pebble(tile: Canvas, x: int, y: int, w: int, hi: String, lo: String) -> void:
	tile.hline(x, x + w - 1, y, c(hi))
	tile.hline(x, x + w - 1, y + 1, c(lo))


## Soft lighter patch of grass (two overlapping clean ellipses), inside the tile.
func _patch(tile: Canvas) -> void:
	tile.ellipse(6.5, 9.0, 5.0, 3.0, c("GRASS_PATCH"))
	tile.ellipse(9.5, 10.5, 4.0, 2.5, c("GRASS_PATCH"))


# --- Transitions -------------------------------------------------------------------

## Smooth periodic noise in about [-1, 1] with period 16 on both axes: low frequencies
## only, so edges wave gently instead of fraying.
static func pnoise(x: float, y: float, salt: int) -> float:
	var total: float = 0.0
	var freqs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
	var amps: Array[float] = [0.4, 0.4, 0.25, 0.2]
	for i: int in range(freqs.size()):
		var phase: float = Canvas.hash01(i, salt, 77) * TAU
		var arg: float = TAU * (float(freqs[i].x) * x + float(freqs[i].y) * y) / float(T) + phase
		total += amps[i] * sin(arg)
	return total / 1.25


## Field value: bilinear blend of the 4 corner bits plus periodic noise.
func _field(mask: int, x: int, y: int, salt: int) -> float:
	var u: float = clampf((float(x) + 0.5) / float(T), 0.0, 1.0)
	var v: float = clampf((float(y) + 0.5) / float(T), 0.0, 1.0)
	var tl: float = 1.0 if mask & 1 else 0.0
	var tr: float = 1.0 if mask & 2 else 0.0
	var bl: float = 1.0 if mask & 4 else 0.0
	var br: float = 1.0 if mask & 8 else 0.0
	var f: float = tl * (1.0 - u) * (1.0 - v) + tr * u * (1.0 - v) + bl * (1.0 - u) * v + br * u * v
	return f + NOISE_AMP * pnoise(float(x), float(y), salt)


## Upper/lower grid for a mask with a PAD px border, single-pixel specks and 1 px
## notches removed. With the same salt, a higher threshold or fewer mask bits only ever
## give a subset (up to the clean-up; callers clip children to their parent).
func _upper_grid(mask: int, salt: int, threshold: float) -> Dictionary[Vector2i, bool]:
	var raw: Dictionary[Vector2i, bool] = {}
	for y: int in range(-PAD - 1, T + PAD + 1):
		for x: int in range(-PAD - 1, T + PAD + 1):
			raw[Vector2i(x, y)] = _field(mask, x, y, salt) >= threshold
	var grid: Dictionary[Vector2i, bool] = raw.duplicate()
	for y: int in range(-PAD, T + PAD):
		for x: int in range(-PAD, T + PAD):
			var p: Vector2i = Vector2i(x, y)
			var same: int = 0
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if raw[p + d] == raw[p]:
					same += 1
			if same <= 1:
				grid[p] = not raw[p]
	return grid


## Grid of set `tr` for `mask`, clipped to its parent set's grid (recursively).
func _set_grid(tr: Array, mask: int) -> Dictionary[Vector2i, bool]:
	var grid: Dictionary[Vector2i, bool] = _upper_grid(mask, tr[3], tr[4])
	var parent: Array = _set_named(tr[6])
	if not parent.is_empty():
		var pg: Dictionary[Vector2i, bool] = _set_grid(parent, mask)
		for p: Vector2i in grid:
			if grid[p] and not pg.get(p, false):
				grid[p] = false
	return grid


func _set_named(set_name: String) -> Array:
	for tr: Array in TRANSITIONS:
		if tr[0] == set_name:
			return tr
	return []


## Distance class from p to the nearest cell whose state differs: 1 = a 4-neighbour,
## 2 = within 2 px (diagonals count 1.41), 3 = within 3 px, else 4.
func _dist_to_other(grid: Dictionary[Vector2i, bool], p: Vector2i) -> int:
	var me: bool = grid[p]
	var best: float = 99.0
	for dy: int in range(-3, 4):
		for dx: int in range(-3, 4):
			var q: Vector2i = p + Vector2i(dx, dy)
			if grid.has(q) and grid[q] != me:
				best = minf(best, Vector2(dx, dy).length())
	if best <= 1.0:
		return 1
	if best <= 2.0:
		return 2
	if best <= 3.0:
		return 3
	return 4


## Foam dash pattern of the shore line: 2x2 blocks on or off by a periodic hash, so
## the line breaks into short dashes whatever its direction.
func _foam_on(x: int, y: int) -> bool:
	return Canvas.hash01(posmod(x, T) >> 1, posmod(y, T) >> 1, 211) < 0.55


## Transition tile `mask` (frame `frame`) of set `tr`: the upper material with its edge
## decoration; everything else stays transparent.
func _transition_tile(tr: Array, mask: int, frame: int) -> Canvas:
	var name: String = tr[0]
	var upper: String = tr[2]
	var grid: Dictionary[Vector2i, bool] = _set_grid(tr, mask)
	var parent: Array = _set_named(tr[6])
	var parent_grid: Dictionary[Vector2i, bool] = {}
	if not parent.is_empty():
		parent_grid = _set_grid(parent, mask)
	var rim: String = RIMS.get(name, "")
	var phase: int = (T >> 1) if WORLD_PHASE.has(upper) else 0
	var tile: Canvas = canvas(T, T)
	for y: int in range(T):
		for x: int in range(T):
			var p: Vector2i = Vector2i(x, y)
			if grid[p]:
				tile.px(x, y, _tex(upper, frame, x + phase, y + phase))
				continue
			var d: int = _dist_to_other(grid, p)
			if name == "sand_over_water":
				# Shore on the water side: light shallow band, dashed foam line.
				match d:
					1:
						tile.px(x, y, c("WATER_HI"))
					2:
						tile.px(x, y, c("FOAM") if _foam_on(x, y) else c("WATER_HI"))
					3:
						tile.px(x, y, c("WATER_MID"))
			elif rim != "" and d == 1 and (parent.is_empty() or parent_grid.get(p, false)):
				tile.px(x, y, c(rim))
	return tile
