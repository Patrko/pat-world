extends "res://tools/art/art_module.gd"
## Terrain: 16x16 base tiles (no outlines, seamless, tileable) and dual-grid transition
## sets, packed in terrain/terrain.png with terrain.json mapping names to atlas coords.
##
## Look (docs/SPEC.md 9.2): flat colour fills, no per-pixel noise. Variation comes from
## rare weighted variants with hand-placed details that stay off the tile edges (grass
## tufts, single flowers, a soft lighter patch; forest floor tufts; pebbles on dirt and
## rocky ground; light specks on sand). Rocky ground is cool grey split by clean 1 px
## cracks into irregular plates, some lit on their far edge: one large pattern cut into
## tiles by world position (ROCK_*, terrain.json "patterns"), so cracks run on from tile
## to tile and nothing repeats at tile size; next to other materials it is plain. Snow
## (SPEC 10.2) works the same way: a mostly plain block with a few low drifts, tufts and
## sparkles placed freely (SNOW_*), so nothing sits on the tile grid. Water:
## deep core, shallow water with ripple dashes and sparkles (2 animation frames), a
## lighter shallow band and a dashed foam line along the shore.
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
## grass meet, a line of sand always stays between the grass and the water. Snow is the
## exception (SNOW_TRANSITION): the top layer, it lies about 3 px over whatever is next to
## it (SNOW_EDGE), with a lumpier edge of its own (_field()), so it is not clipped; in the
## rare places where snow meets water directly it covers the shore's foam line. The Ember
## Wastes (WASTES_TRANSITIONS, SPEC 11.6) lie on top of that in a chain, each over the one
## before: ash over grass with a lumpy edge like the snow's, basalt over ash, lava over
## basalt, so lava always has a dark crust around it. Their materials: wastes_ground.gd.

const WastesPatterns := preload("res://tools/art/wastes_ground.gd")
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
## Snow base tiles (their own atlas row), same fields: used next to borders; elsewhere
## snow shows its pattern.
const SNOW_TILES: Array[Array] = [
	["snow_0", "snow", 0, 0],
	["snow_1", "snow", 1, 0],
	["snow_2", "snow", 2, 0],
]
## Ember Wastes base tiles (their own atlas row), same fields: used next to borders;
## elsewhere ash and basalt show their patterns. Lava has two rows of its own:
## LAVA_LETTERS variants of 4 frames each, "lava_a_0".."lava_a_3", "lava_b_0"...
const WASTES_TILES: Array[Array] = [
	["ash_0", "ash", 0, 0],
	["ash_1", "ash", 1, 0],
	["ash_2", "ash", 2, 0],
	["basalt_0", "basalt", 0, 0],
	["basalt_1", "basalt", 1, 0],
]
const LAVA_LETTERS: PackedStringArray = ["a", "b", "c", "d", "e", "f"]
## Variant groups (first = the plain tile) and their weights: details stay rare.
const VARIANTS: Dictionary = {
	"grass": ["grass_0", "grass_1", "grass_2", "grass_3", "grass_4", "grass_5", "grass_6"],
	"forest_floor": ["forest_floor_0", "forest_floor_1"],
	"rocky": ["rocky_0", "rocky_1"],
	"sand": ["sand", "sand_1"],
	"dirt": ["dirt", "dirt_1"],
	"water_shallow": ["water_shallow_0", "water_shallow_s_0"],
	"water_deep": ["water_deep_0", "water_deep_s_0"],
	"snow": ["snow_0", "snow_1", "snow_2"],
	"ash": ["ash_0", "ash_1", "ash_2"],
	"basalt": ["basalt_0", "basalt_1"],
	"lava": ["lava_a_0", "lava_b_0", "lava_c_0", "lava_d_0", "lava_e_0", "lava_f_0"],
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
	"snow": [14, 1, 1],
	"ash": [12, 1, 1],
	"basalt": [9, 1],
	"lava": [3, 4, 3, 3, 2, 1],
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
## Snow lies about 3 px beyond the tile border: over the grass edge and just onto the rim
## of rocky ground, so no thin green line stays between rock and snow.
const SNOW_EDGE: float = 0.33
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
## Snow over grass, drawn last; its row lies below the rocky pattern (atlas row 21).
const SNOW_TRANSITION: Array = ["snow_over_grass", "grass", "snow", SNOW_SALT, SNOW_EDGE, 1, ""]
## The Ember Wastes, same fields, drawn after the snow in this order (atlas rows after the
## snow pattern). Basalt and lava share their edge noise, so the crust round lava is even.
const WASTES_TRANSITIONS: Array[Array] = [
	["ash_over_grass", "grass", "ash", ASH_EDGE_SALT, 0.33, 1, ""],
	["basalt_over_ash", "ash", "basalt", CRUST_SALT, 0.29, 1, ""],
	["lava_over_basalt", "basalt", "lava", CRUST_SALT, 0.54, 4, "basalt_over_ash"],
]
const ASH_EDGE_SALT: int = 401
const CRUST_SALT: int = 419
## Rim colour (1 px on the lower material's side) per transition set; "" = none.
const RIMS: Dictionary = {
	"grass_over_sand": "SAND_LO",
	"forest_over_grass": "GRASS_LO",
	"rocky_over_grass": "GRASS_LO",
	"dirt_over_grass": "GRASS_LO",
	"snow_over_grass": "SNOW_LO",
	"ash_over_grass": "ASH",
	"basalt_over_ash": "ASH_LO",
}
## Materials whose transition texture is drawn in world phase (shifted half a tile, like
## the display cell), so it lines up with the base tiles on the normal grid. Needed for
## water: its ripple marks are a regular pattern.
const WORLD_PHASE: PackedStringArray = ["water_deep", "lava"]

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
const TUFT_SMALL: PackedStringArray = ["H.H", ".B."]
const FLOWER: PackedStringArray = [".c.", "cyc", ".c.", ".s."]
## Snow details: s SNOW_LO, w WHITE, b SKY (sparkle rays), H / P frosted grass tips.
const SNOW_RIPPLE_ROWS: Array[PackedStringArray] = [
	["..wwww........", "wwssssww..wwww", "ss....ssssssss"],
	["wwww....", "ssssww..", "....ssss"],
	[".wwwww....", "wsssssww..", "s.....ssss"],
]
const SNOW_TUFT_ROWS: Array[PackedStringArray] = [
	["H..H.", ".P.PH", ".PPP.", "sssss"],
	["..H..", "H.P.H", ".PPP.", "sssss"],
]
const SNOW_SPARKLE_ROWS: PackedStringArray = [".b.", "bwb", ".b."]

## Rocky ground pattern: size in tiles (the bottom atlas rows; width = ATLAS_COLS) and
## the shift in tiles of each repeat below the last one, so repeats never line up in a
## column. World tile (x, y) shows pattern tile
## ((x - ROCK_SHIFT * floor(y / ROCK_TILES.y)) mod ROCK_TILES.x, y mod ROCK_TILES.y).
const ROCK_TILES: Vector2i = Vector2i(ATLAS_COLS, 12)
const ROCK_SHIFT: int = 8
const ROCK_SALT: int = 7
## Plate radius range (px), how strongly a large plate pushes its borders outwards, the
## share of borders left out (neighbours merge into larger, less regular plates) and the
## share of plates with a lit upper edge.
const ROCK_RADIUS_MIN: float = 5.0
const ROCK_RADIUS_MAX: float = 17.0
const ROCK_RADIUS_PUSH: float = 0.35
const ROCK_OPEN_BORDERS: float = 0.27
const ROCK_LIT_PLATES: float = 0.65
## Cracks shorter than this (px) are dropped as specks.
const ROCK_MIN_CRACK: int = 6
## Marks of the pattern: plain rock, a crack (ROCK_LO), a lit edge (ROCK_HI).
const ROCK_PLAIN: int = 0
const ROCK_CRACK: int = 1
const ROCK_LIT: int = 2

## Snow: noise salt, how far its edge wobbles and the share of finer lobes in that (field
## units, see NOISE_AMP), and the pattern block, the same size and shift as the rocky one
## (so _rock_at() and _rock_wraps() serve both). Its details keep SNOW_GAP px apart.
const SNOW_SALT: int = 307
const SNOW_AMP: float = 0.1
const SNOW_LOBES: float = 0.07
const SNOW_GAP: float = 9.0
## Details of the snow pattern: how many of each kind.
const SNOW_DRIFTS: int = 15
const SNOW_RIPPLES: int = 10
const SNOW_TUFTS: int = 7
const SNOW_SPARKLES: int = 9

var _wastes: WastesPatterns
var _lava: Array[Canvas] = []


func build() -> void:
	var rows: int = 2
	for tr: Array in TRANSITIONS:
		rows += int(tr[5])
	var extra_row: int = rows - 1
	var rock_row: int = rows
	rows += ROCK_TILES.y
	var snow_edge_row: int = rows
	var snow_base_row: int = rows + 1
	var snow_row: int = rows + 2
	rows += 2 + ROCK_TILES.y
	var wastes_edge_row: int = rows
	for tr: Array in WASTES_TRANSITIONS:
		rows += int(tr[5])
	var wastes_base_row: int = rows
	var ash_row: int = rows + 3
	var basalt_row: int = ash_row + ROCK_TILES.y
	rows = basalt_row + ROCK_TILES.y
	_wastes = WastesPatterns.new(pal)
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
	atlas.blit_image(_rock_pattern().img, 0, rock_row * T)
	for i: int in range(SNOW_TILES.size()):
		var spec3: Array = SNOW_TILES[i]
		atlas.blit_image(base_tile(spec3[1], spec3[2], spec3[3]).img, i * T, snow_base_row * T)
		tiles[spec3[0]] = [i, snow_base_row]
	atlas.blit_image(_snow_pattern().img, 0, snow_row * T)
	var transitions: Dictionary = {}
	var animations: Dictionary = {
		"water_deep": ["water_deep_0", "water_deep_1"],
		"water_shallow": ["water_shallow_0", "water_shallow_1"],
		"water_deep_s": ["water_deep_s_0", "water_deep_s_1"],
		"water_shallow_s": ["water_shallow_s_0", "water_shallow_s_1"],
	}
	var row: int = 1
	for tr: Array in TRANSITIONS:
		_add_set(atlas, tr, row, tiles, animations, transitions)
		row += int(tr[5])
	var snow_set: String = SNOW_TRANSITION[0]
	for mask: int in range(16):
		atlas.blit_image(_transition_tile(SNOW_TRANSITION, mask, 0).img, mask * T, snow_edge_row * T)
		tiles["%s_%d" % [snow_set, mask]] = [mask, snow_edge_row]
	transitions[snow_set] = {"lower": SNOW_TRANSITION[1], "upper": SNOW_TRANSITION[2], "row": snow_edge_row, "fill": SNOW_TRANSITION[2]}
	row = wastes_edge_row
	for tr: Array in WASTES_TRANSITIONS:
		_add_set(atlas, tr, row, tiles, animations, transitions)
		row += int(tr[5])
	for i: int in range(WASTES_TILES.size()):
		var spec4: Array = WASTES_TILES[i]
		atlas.blit_image(base_tile(spec4[1], spec4[2], spec4[3]).img, i * T, wastes_base_row * T)
		tiles[spec4[0]] = [i, wastes_base_row]
	for variant: int in range(WastesPatterns.LAVA_VARIANTS):
		var frames: Array[String] = []
		for f: int in range(WastesPatterns.LAVA_FRAMES):
			var at: int = variant * WastesPatterns.LAVA_FRAMES + f
			var cell: Vector2i = Vector2i(at % ATLAS_COLS, wastes_base_row + 1 + at / ATLAS_COLS)
			atlas.blit_image(base_tile("lava", variant, f).img, cell.x * T, cell.y * T)
			frames.append("lava_%s_%d" % [LAVA_LETTERS[variant], f])
			tiles[frames[f]] = [cell.x, cell.y]
		animations["lava_%s" % LAVA_LETTERS[variant]] = frames
	atlas.blit_image(_wastes.ash_pattern(ROCK_TILES, ROCK_SHIFT).img, 0, ash_row * T)
	atlas.blit_image(_wastes.basalt_pattern(ROCK_TILES, ROCK_SHIFT).img, 0, basalt_row * T)
	errors.append_array(_wastes.errors)
	add_png("terrain/terrain.png", atlas, {
		"purpose": "terrain atlas: base tiles (row 0), dual-grid transition sets (rows 1-5), the animated deep_over_shallow set (rows 6-7, one row per frame) more base tile variants (row 8), the rocky ground pattern (rows 9-20), the snow_over_grass set (row 21), snow base tiles (row 22), the snow pattern (rows 23-34), the Ember Wastes sets ash_over_grass (row 35), basalt_over_ash (row 36) and the animated lava_over_basalt (rows 37-40), ash and basalt base tiles (row 41), lava (rows 42-43: 6 variants of 4 frames), the ash pattern (rows 44-55) and the basalt pattern (rows 56-67); lower-material areas are transparent; see terrain.json",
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
		"patterns": {
			"rocky": {"origin": [0, rock_row], "size": [ROCK_TILES.x, ROCK_TILES.y], "row_shift": ROCK_SHIFT},
			"snow": {"origin": [0, snow_row], "size": [ROCK_TILES.x, ROCK_TILES.y], "row_shift": ROCK_SHIFT},
			"ash": {"origin": [0, ash_row], "size": [ROCK_TILES.x, ROCK_TILES.y], "row_shift": ROCK_SHIFT},
			"basalt": {"origin": [0, basalt_row], "size": [ROCK_TILES.x, ROCK_TILES.y], "row_shift": ROCK_SHIFT},
		},
		"patterns_note": "a material drawn from one large seamless block of tiles instead of its variants, by world position: tile (x, y) shows origin + ((x - row_shift * floor(y / size[1])) mod size[0], y mod size[1]); its variants (plain edges) are used next to borders",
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
	}, "terrain atlas names -> coords, animations, variants, patterns, dual-grid mask order")


## Packs transition set `tr` from atlas row `row` on and lists it in the json tables.
func _add_set(atlas: Canvas, tr: Array, row: int, tiles: Dictionary, animations: Dictionary, transitions: Dictionary) -> void:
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
			return c("ROCK")
		"snow":
			return c("SNOW")
		"ash":
			return c("CINDER")
		"basalt":
			return c("ASH")
		"lava":
			return _lava_plain(frame).get_c(x, y)
		"tilled_dry":
			return _tilled(y, "DIRT_HI", "DIRT", "DIRT_LO")
		"tilled_wet":
			return _tilled(y, "DIRT", "DIRT_LO", "UMBER")
	errors.append("unknown terrain material " + mat)
	return Color(1, 0, 1)


## Lava next to borders: base tile a, one canvas per frame (built once).
func _lava_plain(frame: int) -> Canvas:
	while _lava.size() <= frame:
		var tile: Canvas = canvas(T, T)
		tile.img.fill(c("EMBER"))
		_lava.append(tile)
		_wastes.lava_details(tile, 0, _lava.size() - 1)
	return _lava[frame]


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
				# Two loose pebbles.
				_pebble(tile, 7, 11, 2, "ROCK_HI", "ROCK_LO")
				_pebble(tile, 13, 6, 1, "ROCK_HI", "ROCK_LO")
		"snow":
			match variant:
				1:
					tile.stamp(SNOW_RIPPLE_ROWS[1], 3, 6, legend({"s": "SNOW_LO", "w": "WHITE"}))
				2:
					tile.stamp(SNOW_SPARKLE_ROWS, 9, 5, legend({"w": "WHITE", "b": "SKY"}))
		"ash":
			_wastes.ash_details(tile, variant)
		"basalt":
			_wastes.basalt_details(tile, variant)
		"lava":
			tile.img.fill(c("EMBER"))
			_wastes.lava_details(tile, variant, frame)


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


# --- Rocky ground pattern ------------------------------------------------------------

## Index of pattern pixel (x, y) in the row-major pattern; wraps like the tiles do.
static func _rock_at(x: int, y: int) -> int:
	var w: int = ROCK_TILES.x * T
	var h: int = ROCK_TILES.y * T
	return posmod(y, h) * w + posmod(x - floori(float(y) / float(h)) * ROCK_SHIFT * T, w)


## Offsets of the pattern copies around the first one.
static func _rock_wraps() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for n: int in range(-1, 2):
		for m: int in range(-2, 3):
			out.append(Vector2((m * ROCK_TILES.x + n * ROCK_SHIFT) * T, n * ROCK_TILES.y * T))
	return out


## The whole pattern: plates of very different sizes (borders of a weighted Voronoi
## diagram), cracks along most borders, lit edges under some, a few pebbles.
func _rock_pattern() -> Canvas:
	var w: int = ROCK_TILES.x * T
	var h: int = ROCK_TILES.y * T
	var owner: PackedInt32Array = _rock_owners(_rock_plates())
	var marks: PackedByteArray = PackedByteArray()
	marks.resize(w * h)
	for y: int in range(h):
		for x: int in range(w):
			var me: int = owner[y * w + x]
			for other: int in [owner[_rock_at(x + 1, y)], owner[_rock_at(x, y + 1)]]:
				if other != me and Canvas.hash01(mini(me, other), maxi(me, other), ROCK_SALT + 5) >= ROCK_OPEN_BORDERS:
					marks[y * w + x] = ROCK_CRACK
	_rock_thin(marks)
	_rock_drop_specks(marks)
	var lit: PackedByteArray = marks.duplicate()
	for y: int in range(h):
		for x: int in range(w):
			# Under a flat or shallow stretch of crack: the plate edge facing the light.
			if marks[y * w + x] == ROCK_PLAIN and marks[_rock_at(x, y - 1)] == ROCK_CRACK \
					and (marks[_rock_at(x - 1, y - 1)] == ROCK_CRACK or marks[_rock_at(x + 1, y - 1)] == ROCK_CRACK) \
					and Canvas.hash01(owner[y * w + x], 3, ROCK_SALT + 9) < ROCK_LIT_PLATES:
				lit[y * w + x] = ROCK_LIT
	_rock_pebbles(lit)
	var colors: Array[Color] = [c("ROCK"), c("ROCK_LO"), c("ROCK_HI")]
	var out: Canvas = canvas(w, h)
	for y: int in range(h):
		for x: int in range(w):
			out.px(x, y, colors[lit[y * w + x]])
	return out


## Plates as (x, y, radius), large ones first, spread so that they hardly overlap.
func _rock_plates() -> Array[Vector3]:
	var wraps: Array[Vector2] = _rock_wraps()
	var out: Array[Vector3] = []
	for k: int in range(6000):
		var shrink: float = maxf(1.0 - float(k) / 1500.0, 0.0)
		var radius: float = lerpf(ROCK_RADIUS_MIN, ROCK_RADIUS_MAX,
				shrink * shrink * lerpf(0.5, 1.0, Canvas.hash01(k, 1, ROCK_SALT)))
		var p: Vector2 = Vector2(floorf(Canvas.hash01(k, 2, ROCK_SALT) * float(ROCK_TILES.x * T)),
				floorf(Canvas.hash01(k, 3, ROCK_SALT) * float(ROCK_TILES.y * T)))
		var free: bool = true
		for q: Vector3 in out:
			var reach: float = (radius + q.z) * 0.92
			for wrap: Vector2 in wraps:
				if p.distance_squared_to(Vector2(q.x, q.y) + wrap) < reach * reach:
					free = false
					break
			if not free:
				break
		if free:
			out.append(Vector3(p.x, p.y, radius))
	return out


## Index of the plate each pattern pixel belongs to.
func _rock_owners(plates: Array[Vector3]) -> PackedInt32Array:
	var w: int = ROCK_TILES.x * T
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(w * ROCK_TILES.y * T)
	var wraps: Array[Vector2] = _rock_wraps()
	for ty: int in range(ROCK_TILES.y):
		for tx: int in range(ROCK_TILES.x):
			# Only the plates near this tile can own its pixels: (x, y, push, index).
			var near: Array[Vector4] = []
			for i: int in range(plates.size()):
				for wrap: Vector2 in wraps:
					var q: Vector2 = Vector2(plates[i].x, plates[i].y) + wrap
					if absf(q.x - (float(tx) + 0.5) * T) < 56.0 and absf(q.y - (float(ty) + 0.5) * T) < 56.0:
						near.append(Vector4(q.x, q.y, plates[i].z * plates[i].z * ROCK_RADIUS_PUSH, i))
			for y: int in range(ty * T, (ty + 1) * T):
				for x: int in range(tx * T, (tx + 1) * T):
					var best: float = INF
					for n: Vector4 in near:
						var d: float = (n.x - x) * (n.x - x) + (n.y - y) * (n.y - y) - n.z
						if d < best:
							best = d
							out[y * w + x] = int(n.w)
	return out


## Removes the inner corner pixels of stepped cracks, so lines are 1 px wide.
func _rock_thin(marks: PackedByteArray) -> void:
	var w: int = ROCK_TILES.x * T
	for y: int in range(ROCK_TILES.y * T):
		for x: int in range(w):
			if marks[y * w + x] != ROCK_CRACK:
				continue
			var left: bool = marks[_rock_at(x - 1, y)] == ROCK_CRACK
			var right: bool = marks[_rock_at(x + 1, y)] == ROCK_CRACK
			var up: bool = marks[_rock_at(x, y - 1)] == ROCK_CRACK
			var down: bool = marks[_rock_at(x, y + 1)] == ROCK_CRACK
			if left == right or up == down:
				continue
			var dx: int = -1 if left else 1
			var dy: int = -1 if up else 1
			if marks[_rock_at(x - dx, y - dy)] != ROCK_CRACK and marks[_rock_at(x - dx, y + dy)] != ROCK_CRACK \
					and marks[_rock_at(x + dx, y - dy)] != ROCK_CRACK:
				marks[y * w + x] = ROCK_PLAIN


## Removes connected cracks of fewer than ROCK_MIN_CRACK pixels.
func _rock_drop_specks(marks: PackedByteArray) -> void:
	var w: int = ROCK_TILES.x * T
	var seen: Dictionary[int, bool] = {}
	for y: int in range(ROCK_TILES.y * T):
		for x: int in range(w):
			if marks[y * w + x] != ROCK_CRACK or seen.has(y * w + x):
				continue
			var part: Array[Vector2i] = [Vector2i(x, y)]
			seen[y * w + x] = true
			var k: int = 0
			while k < part.size():
				for dy: int in range(-1, 2):
					for dx: int in range(-1, 2):
						var at: int = _rock_at(part[k].x + dx, part[k].y + dy)
						if marks[at] == ROCK_CRACK and not seen.has(at):
							seen[at] = true
							part.append(part[k] + Vector2i(dx, dy))
				k += 1
			if part.size() < ROCK_MIN_CRACK:
				for p: Vector2i in part:
					marks[_rock_at(p.x, p.y)] = ROCK_PLAIN


## A few loose pebbles, 2-3 px wide, in the open middle of plates.
func _rock_pebbles(marks: PackedByteArray) -> void:
	for k: int in range(60):
		var x: int = int(Canvas.hash01(k, 21, ROCK_SALT) * float(ROCK_TILES.x * T))
		var y: int = int(Canvas.hash01(k, 22, ROCK_SALT) * float(ROCK_TILES.y * T))
		var free: bool = true
		for dy: int in range(-4, 6):
			for dx: int in range(-4, 7):
				if marks[_rock_at(x + dx, y + dy)] != ROCK_PLAIN:
					free = false
		if free:
			for dx: int in range(2 + k % 2):
				marks[_rock_at(x + dx, y)] = ROCK_LIT
				marks[_rock_at(x + dx, y + 1)] = ROCK_CRACK


# --- Snow pattern --------------------------------------------------------------------

## The whole snow block: plain SNOW with a few low drifts, wind ripples, frosted tufts and
## sparkles, spread by dart throwing (never closer than SNOW_GAP px, wrapping like the
## tiles do).
func _snow_pattern() -> Canvas:
	var w: int = ROCK_TILES.x * T
	var h: int = ROCK_TILES.y * T
	var out: Canvas = canvas(w, h)
	out.img.fill(c("SNOW"))
	var wraps: Array[Vector2] = _rock_wraps()
	var taken: Array[Vector3] = []
	# [kind, count, reach (px around its centre)], the largest first.
	var kinds: Array[Array] = [["drift", SNOW_DRIFTS, 13.0], ["ripple", SNOW_RIPPLES, 8.0],
			["tuft", SNOW_TUFTS, 5.0], ["sparkle", SNOW_SPARKLES, 4.0]]
	var k: int = 0
	for kind: Array in kinds:
		var left: int = kind[1]
		var reach: float = kind[2]
		for _try: int in range(4000):
			if left == 0:
				break
			k += 1
			var p: Vector2 = Vector2(floorf(Canvas.hash01(k, 1, SNOW_SALT) * float(w)),
					floorf(Canvas.hash01(k, 2, SNOW_SALT) * float(h)))
			var free: bool = true
			for q: Vector3 in taken:
				for wrap: Vector2 in wraps:
					if p.distance_to(Vector2(q.x, q.y) + wrap) < reach + q.z + SNOW_GAP:
						free = false
			if not free:
				continue
			taken.append(Vector3(p.x, p.y, reach))
			left -= 1
			_snow_detail(out, str(kind[0]), Vector2i(p), k)
		if left > 0:
			errors.append("no room for %d snow %ss" % [left, kind[0]])
	return out


## One detail of the snow pattern centred on `at` (its look picked by `k`).
func _snow_detail(out: Canvas, kind: String, at: Vector2i, k: int) -> void:
	var art: Canvas = canvas(32, 16)
	match kind:
		"drift":
			_snow_drift(art, 16.0, 8.0, 6.5 + 4.0 * Canvas.hash01(k, 3, SNOW_SALT), Canvas.hash01(k, 4, SNOW_SALT) < 0.5)
		"ripple":
			var rows: PackedStringArray = SNOW_RIPPLE_ROWS[k % SNOW_RIPPLE_ROWS.size()]
			art.stamp(rows, 16 - rows[0].length() / 2, 7, legend({"s": "SNOW_LO", "w": "WHITE"}))
		"tuft":
			var tuft: PackedStringArray = SNOW_TUFT_ROWS[k % SNOW_TUFT_ROWS.size()]
			art.stamp(tuft, 14, 6, legend({"H": "PINE_HI", "P": "PINE", "s": "SNOW_LO", "w": "WHITE"}))
		"sparkle":
			art.stamp(SNOW_SPARKLE_ROWS, 15, 7, legend({"w": "WHITE", "b": "SKY"}))
	for y: int in range(art.h):
		for x: int in range(art.w):
			if art.solid(x, y):
				var i: int = _rock_at(at.x + x - 16, at.y + y - 8)
				out.px(i % out.w, i / out.w, art.get_c(x, y))


## A low drift: one or two flat mounds, each a SNOW_LO crescent on the lower right and a
## WHITE line on the upper left; the mounds themselves stay plain snow.
func _snow_drift(art: Canvas, cx: float, cy: float, rx: float, two: bool) -> void:
	var mounds: Array[Vector4] = [Vector4(cx, cy, rx, rx * 0.36)]
	if two:
		mounds.append(Vector4(cx + rx * 0.75, cy + 2.2, rx * 0.62, rx * 0.25))
	for m: Vector4 in mounds:
		for y: int in range(art.h):
			for x: int in range(art.w):
				if not Canvas.in_ellipse(x, y, m.x, m.y, m.z, m.w):
					continue
				var col: String = "SNOW"
				if not Canvas.in_ellipse(x, y, m.x - 1.4, m.y - 1.1, m.z, m.w):
					col = "SNOW_LO"
				elif not Canvas.in_ellipse(x, y, m.x + 1.0, m.y + 0.9, m.z, m.w):
					col = "WHITE"
				art.px(x, y, c(col))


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


## Finer periodic noise in about [-1, 1]: two or three lobes per tile side.
static func lobes(x: float, y: float, salt: int) -> float:
	var total: float = 0.0
	var freqs: Array[Vector2i] = [Vector2i(2, 1), Vector2i(1, -2), Vector2i(3, 0), Vector2i(0, 3)]
	for i: int in range(freqs.size()):
		var phase: float = Canvas.hash01(i, salt, 79) * TAU
		total += 0.35 * sin(TAU * (float(freqs[i].x) * x + float(freqs[i].y) * y) / float(T) + phase)
	return total


## Field value: bilinear blend of the 4 corner bits plus periodic noise (snow: its own,
## with finer lobes).
func _field(mask: int, x: int, y: int, salt: int) -> float:
	var u: float = clampf((float(x) + 0.5) / float(T), 0.0, 1.0)
	var v: float = clampf((float(y) + 0.5) / float(T), 0.0, 1.0)
	var tl: float = 1.0 if mask & 1 else 0.0
	var tr: float = 1.0 if mask & 2 else 0.0
	var bl: float = 1.0 if mask & 4 else 0.0
	var br: float = 1.0 if mask & 8 else 0.0
	var f: float = tl * (1.0 - u) * (1.0 - v) + tr * u * (1.0 - v) + bl * (1.0 - u) * v + br * u * v
	if salt == SNOW_SALT or salt == ASH_EDGE_SALT:
		return f + SNOW_AMP * pnoise(float(x), float(y), salt) + SNOW_LOBES * lobes(float(x), float(y), salt)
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
	for tr: Array in TRANSITIONS + WASTES_TRANSITIONS:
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
				if upper == "snow" and not (grid[p + Vector2i(0, 1)] and grid[p + Vector2i(1, 0)]):
					# The snow's thickness, on the sides facing away from the light.
					tile.px(x, y, c("SNOW_LO"))
				elif upper == "ash" and not (grid[p + Vector2i(0, 1)] and grid[p + Vector2i(1, 0)]):
					tile.px(x, y, c("CINDER_LO"))
				elif upper == "basalt" and not (grid[p + Vector2i(0, -1)] and grid[p + Vector2i(-1, 0)]):
					# The lit upper edge of the stone.
					tile.px(x, y, c("ASH_HI"))
				elif upper == "lava":
					# White-hot where it eats into the crust, pulsing along the edge.
					match _dist_to_other(grid, p):
						1:
							tile.px(x, y, c("EMBER_PALE" if Canvas.hash01(x >> 2, y >> 2, 211 + frame) < 0.6 else "EMBER_HI"))
						2:
							tile.px(x, y, c("EMBER_HI"))
						3:
							tile.px(x, y, c("EMBER_WARM"))
				continue
			var d: int = _dist_to_other(grid, p)
			if upper == "lava":
				# The crust glows next to the lava.
				if d <= 2 and parent_grid.get(p, false):
					tile.px(x, y, c("EMBER_LO" if d == 1 else "EMBER_DEEP"))
				continue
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
