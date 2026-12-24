extends "res://tools/art/art_module.gd"
## Building pieces of version 2.0 (structures/, docs/SPEC.md 11.5): walls, window walls,
## doors, the fence gate, floors, roofs and the damage overlays. Same sheet layouts as the
## wood pieces of structures.gd: 16-tile connection sets (mask N=1 E=2 S=4 W=8), doors as
## closed, open, closed_ns, open_ns. Walls share the wood wall's shape exactly
## (StructureArt._wall_regions), so different materials meet without a gap.
##
## Roof tiles are drawn as the dwellings' roofs: one slope towards the camera, a lit ridge
## where nothing continues to the north, dark eaves to the south, the left edge lit, the
## right one shaded. A view draws them ROOF_LIFT px above their tile, so the front face of
## the wall under the eaves stays visible.

const StructureArt := preload("res://tools/art/structures.gd")
const MASK_DOC: String = StructureArt.MASK_DOC
const WALL_X0: int = StructureArt.WALL_X0
const WALL_X1: int = StructureArt.WALL_X1
const ROOF_LIFT: int = 8
const CLEAR: Color = Color(0, 0, 0, 0)
const N: int = 1
const E: int = 2
const S: int = 4
const W: int = 8

## Wall materials; the windows are set in the wood and the brick wall.
const WALLS: Dictionary[String, String] = {
	"stone_wall": "stone wall", "brick_wall": "brick wall", "iron_wall": "iron wall", "hedge": "hedge (a living wall)",
	"window_wall": "wood wall with a window", "brick_window": "brick wall with a window",
}

var _st: StructureArt = null


func _init(palette: Dictionary[String, Color]) -> void:
	super(palette)
	_st = StructureArt.new(palette)


func build() -> void:
	for id: String in WALLS:
		var tiles: Array[Canvas] = []
		for mask: int in range(16):
			tiles.append(wall_tile(id, mask))
		add_png("structures/%s.png" % id, strip(tiles), _mask_meta("%s connection set (16 tiles), the wood wall's layout" % WALLS[id]))
	for id: String in ["stone_door", "iron_door"]:
		var frames: Array[Canvas] = [door_tile(id, false), door_tile(id, true), door_tile_ns(id, false), door_tile_ns(id, true)]
		add_png("structures/%s.png" % id, strip(frames), _door_meta("%s, the wood door's layout" % id.replace("_", " ")))
	add_png("structures/fence_gate.png", strip([gate_tile(false), gate_tile(true), gate_tile_ns(false), gate_tile_ns(true)]),
			_door_meta("gate in a wood fence, the wood door's layout"))
	for id: String in ["stone_floor", "brick_floor", "checker_floor"]:
		add_png("structures/%s.png" % id, floor_tile(id), {"purpose": "%s tile (seamless, no outline)" % id.replace("_", " "), "cell": [16, 16]})
	for id: String in ["gravel_path", "carpet_red", "carpet_blue"]:
		var tiles: Array[Canvas] = []
		for mask: int in range(16):
			tiles.append(edged_floor(id, mask))
		add_png("structures/%s.png" % id, strip(tiles), _mask_meta("%s connection set (16 tiles, floor layer, no outline); frame 0 is a single piece with all its edges" % id.replace("_", " ")))
	for id: String in ["thatch_roof", "tile_roof"]:
		var tiles: Array[Canvas] = []
		for mask: int in range(16):
			tiles.append(roof_tile(id, mask))
		var meta: Dictionary = _mask_meta("%s connection set (16 tiles, own layer over everything in the house)" % id.replace("_", " "))
		meta["draw_offset"] = [0, -ROOF_LIFT]
		add_png("structures/%s.png" % id, strip(tiles), meta)
	_cracks()


func _mask_meta(purpose: String) -> Dictionary:
	return {"purpose": purpose, "cell": [16, 16], "anchor": [8, 15], "frames": 16, "mask": MASK_DOC}


func _door_meta(purpose: String) -> Dictionary:
	return {"purpose": purpose + ": frames 0-1 closed/open in an east-west run, 2-3 closed/open in a north-south run", "cell": [16, 16], "anchor": [8, 15], "frames": 4,
		"frame_names": ["closed", "open", "closed_ns", "open_ns"]}


# --- Walls -------------------------------------------------------------------------

func wall_tile(id: String, mask: int) -> Canvas:
	match id:
		"window_wall":
			return _window_in(_st.wall_tile(mask), mask, ["WOOD_HI", "WOOD_LO", "UMBER"])
		"brick_window":
			return _window_in(wall_tile("brick_wall", mask), mask, ["CREAM", "PARCHMENT", "TAN"])
	var reg: Dictionary[Vector2i, int] = _st._wall_regions(mask)
	var cv: Canvas = canvas(16, 16)
	for y: int in range(16):
		for x: int in range(16):
			var p: Vector2i = Vector2i(x, y)
			if reg[p] == 0:
				continue
			var lit: bool = reg[p + Vector2i(-1, 0)] == 0 or reg[p] == 1 and reg[p + Vector2i(0, -1)] == 0
			var shaded: bool = reg[p + Vector2i(1, 0)] == 0 or reg[p] == 1 and reg[p + Vector2i(0, 1)] == 0
			cv.px(x, y, c(_wall_color(id, x, y, reg[p] == 1, lit, shaded)))
	if id == "hedge":
		_leafy_edge(cv, reg)
	cv.outline(c("INK"))
	return cv


## Colour of a wall pixel: `top` face or front face, on the `lit` (top, left) or `shaded`
## (right, bottom) rim or inside.
func _wall_color(id: String, x: int, y: int, top: bool, lit: bool, shaded: bool) -> String:
	match id:
		"stone_wall":
			if top:
				if lit:
					return "STONE_HI"
				if shaded:
					return "STONE_LO"
				# Cap slabs: 8 px long, joints staggered.
				var joint: bool = y % 8 == 0 or (x + (8 if y / 8 % 2 == 0 else 4)) % 8 == 0 and y % 8 > 2
				return "STONE_LO" if joint else "STONE"
			if y == 14:
				return "ROCK_LO"
			if y == 11:
				return "ROCK_LO"
			var course: int = 0 if y < 11 else 1
			var bx: int = (x + course * 4 + 1) % 8
			if bx == 0:
				return "ROCK_LO"
			if y in [8, 12]:
				return "STONE_HI" if bx < 5 else "STONE"
			return "STONE_LO" if bx == 7 else "STONE"
		"brick_wall":
			if top:
				if lit:
					return "BRICK_HI"
				if shaded:
					return "BRICK_LO"
				var row: int = y / 3
				if y % 3 == 2 or (x + (row % 2) * 4) % 8 == 3:
					return "BRICK_LO"
				return "BRICK"
			if y in [10, 13] or y == 14:
				return "BRICK_LO"
			var row2: int = (y - 8) / 3
			var bx2: int = (x + row2 * 2 + 1) % 4
			if bx2 == 0:
				return "BRICK_LO"
			if (y - 8) % 3 == 0:
				return "BRICK_HI" if (x + row2 * 2 + 1) / 4 % 3 != 2 else "BRICK"
			return "BRICK"
		"iron_wall":
			if top:
				if lit:
					return "WHITE"
				if shaded:
					return "STONE"
				if x in [4, 11] and y % 8 == 4:
					return "STONE_LO"
				if x in [4, 11] and y % 8 == 3:
					return "WHITE"
				return "STEEL"
			if y == 14:
				return "STONE_LO"
			if y == 8:
				return "WHITE"
			if x == 15:
				return "STONE_LO"
			if x == 0:
				return "STONE_HI"
			if x in [2, 13] and y in [10, 12]:
				return "STONE_LO"
			if (x + y) % 16 in [2, 3, 6]:
				return "STONE_HI"
			return "STONE" if y == 13 else "STEEL"
	# Hedge: soft clumps of leaves.
	if top:
		if lit:
			return "LEAF_HI"
		if shaded:
			return "LEAF_LO"
		var clump: String = [
			"mmhhmmmmlmmmhhml", "mhhmmlmmmmmhhmmm", "mmmmlmmmhhmmmmlm", "lmmmmmmhhmmmlmmm",
			"mmhhmmmmmmlmmmmm", "mhhmmmlmmmmmhhmm", "mmmmlmmmmmmhhmmm", "mlmmmmhhmmmmmmlm",
		][y % 8][x]
		return {"m": "LEAF", "h": "LEAF_HI", "l": "LEAF_LO"}[clump]
	if y == 14:
		return "PINE_LO"
	var leaf: String = ["mhmmlmmhhmmlmmhm", "mmlmmhmmmmlmmhhm", "lmmlmmmlmmlmmmml", "mlllmhllmlllmhll", "llllmllllmllllml", "lplllplllplllplp"][mini(y - 8, 5)][x]
	return {"m": "LEAF", "h": "LEAF_HI", "l": "LEAF_LO", "p": "PINE_LO"}[leaf]


## Nibbles the hedge's straight rims, and hides a few pink blossoms in it.
func _leafy_edge(cv: Canvas, reg: Dictionary[Vector2i, int]) -> void:
	for y: int in range(16):
		for x: int in range(16):
			if reg[Vector2i(x, y)] == 0:
				continue
			var up: bool = reg[Vector2i(x, y - 1)] == 0
			var side: bool = reg[Vector2i(x - 1, y)] == 0 or reg[Vector2i(x + 1, y)] == 0
			if up and x % 5 == 3 or side and y % 5 == 2:
				cv.px(x, y, CLEAR)
	for b: Vector2i in [Vector2i(10, 4), Vector2i(5, 11)]:
		if reg[b] != 0:
			cv.px(b.x, b.y, c("BLUSH"))
			cv.px(b.x + 1, b.y, c("PINK"))


## Sets a window into wall `cv`: in the front face where the wall shows one, else (a wall
## running north) a strip of glass in the top face. `frame` = light, mid, dark.
func _window_in(cv: Canvas, mask: int, frame: PackedStringArray) -> Canvas:
	if mask & S == 0:
		cv.box(3, 7, 12, 13, c(frame[1]))
		cv.hline(3, 12, 7, c(frame[0]))
		cv.vline(3, 7, 13, c(frame[0]))
		cv.box(4, 8, 11, 12, c("SKY"))
		cv.box(4, 11, 11, 12, c("WATER_MID"))
		cv.vline(8, 8, 12, c(frame[1]))
		cv.vline(7, 8, 12, c(frame[1]))
		for g: Vector2i in [Vector2i(4, 9), Vector2i(5, 8), Vector2i(9, 9), Vector2i(10, 8)]:
			cv.px(g.x, g.y, c("WHITE"))
		cv.hline(2, 13, 13, c(frame[0]))
		cv.hline(2, 13, 14, c(frame[2]))
		return cv
	cv.box(5, 3, 10, 13, c(frame[1]))
	cv.vline(5, 3, 13, c(frame[0]))
	cv.hline(5, 10, 3, c(frame[0]))
	cv.box(6, 4, 9, 12, c("SKY"))
	cv.vline(9, 4, 12, c("WATER_MID"))
	cv.hline(6, 9, 8, c(frame[1]))
	for g: Vector2i in [Vector2i(6, 6), Vector2i(7, 5), Vector2i(6, 11), Vector2i(7, 10)]:
		cv.px(g.x, g.y, c("WHITE"))
	return cv


# --- Doors -------------------------------------------------------------------------

## Colours of a door: [light, mid, dark, darkest], handle.
const DOOR_COLORS: Dictionary[String, Array] = {
	"stone_door": ["STONE_HI", "STONE", "STONE_LO", "ROCK_LO", "COPPER"],
	"iron_door": ["WHITE", "STEEL", "STONE", "STONE_LO", "GOLD"],
}


func door_tile(id: String, open: bool) -> Canvas:
	var k: Array = DOOR_COLORS[id]
	var cv: Canvas = canvas(16, 16)
	# Wall stubs on both sides, as the wood door's.
	for x0: int in [0, 13]:
		cv.box(x0, 1, x0 + 2, 7, c(k[1]))
		cv.hline(x0, x0 + 2, 1, c(k[0]))
		cv.box(x0, 8, x0 + 2, 14, c(k[2]))
		cv.hline(x0, x0 + 2, 11, c(k[3]))
		cv.hline(x0, x0 + 2, 14, c(k[3]))
	cv.box(3, 1, 3, 14, c(k[2]))
	cv.box(12, 1, 12, 14, c(k[3]))
	cv.hline(3, 12, 1, c(k[0]))
	cv.hline(3, 12, 2, c(k[3]))
	if open:
		cv.box(4, 3, 5, 14, c(k[1]))
		cv.vline(4, 3, 14, c(k[0]))
		cv.px(5, 8, c(k[4]))
		cv.outline(c("INK"))
		return cv
	cv.box(4, 3, 11, 14, c(k[1]))
	cv.vline(4, 3, 14, c(k[0]))
	cv.hline(4, 11, 3, c(k[0]))
	cv.vline(11, 4, 14, c(k[2]))
	cv.hline(5, 11, 14, c(k[2]))
	if id == "iron_door":
		# Riveted bands and a barred peephole.
		for y: int in [6, 12]:
			cv.hline(5, 10, y, c(k[2]))
			cv.px(5, y - 1, c(k[3]))
			cv.px(10, y - 1, c(k[3]))
		cv.box(6, 4, 9, 4, c("INK"))
		cv.px(8, 4, c(k[1]))
	else:
		# A carved arch with a ring.
		cv.hline(6, 9, 5, c(k[2]))
		cv.vline(5, 6, 12, c(k[2]))
		cv.vline(10, 6, 12, c(k[2]))
		cv.hline(6, 9, 12, c(k[0]))
	cv.box(9, 8, 9, 9, c(k[4]))
	cv.px(9, 8, c("AMBER_HI"))
	cv.outline(c("INK"))
	return cv


func door_tile_ns(id: String, open: bool) -> Canvas:
	var k: Array = DOOR_COLORS[id]
	var cv: Canvas = canvas(16, 16)
	for stub: Vector2i in [Vector2i(0, 2), Vector2i(13, 15)]:
		cv.box(WALL_X0, stub.x, WALL_X1, stub.y, c(k[1]))
		cv.vline(WALL_X0, stub.x, stub.y, c(k[0]))
		cv.vline(WALL_X1, stub.x, stub.y, c(k[2]))
	cv.hline(WALL_X0, WALL_X1, 3, c(k[2]))
	cv.hline(WALL_X0, WALL_X1, 12, c(k[3]))
	if open:
		cv.box(WALL_X0, 4, WALL_X0 + 1, 11, c(k[1]))
		cv.vline(WALL_X0, 4, 11, c(k[0]))
		cv.px(WALL_X0 + 1, 7, c(k[4]))
	else:
		cv.box(WALL_X0, 4, WALL_X1, 11, c(k[1]))
		cv.vline(WALL_X0, 4, 11, c(k[0]))
		cv.vline(WALL_X1, 4, 11, c(k[2]))
		cv.vline(5, 4, 11, c(k[2]))
		cv.vline(10, 4, 11, c(k[2]))
		if id == "iron_door":
			for y: int in [5, 10]:
				for x: int in [3, 7, 12]:
					cv.px(x, y, c(k[3]))
		cv.px(WALL_X1 - 2, 7, c(k[4]))
	cv.outline(c("INK"))
	return cv


## Gate in an east-west fence run: two posts, a braced leaf between them; open, the leaf
## stands back against the left post.
func gate_tile(open: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	if open:
		cv.box(3, 3, 5, 12, c("WOOD_LO"))
		cv.vline(3, 3, 12, c("WOOD"))
		cv.hline(3, 5, 5, c("WOOD_HI"))
		cv.hline(3, 5, 9, c("WOOD_HI"))
	else:
		# The classic farm gate: a frame with a brace across.
		cv.stamp(PackedStringArray([
			"PPPPPPPPPP", "HHHHHHHHHH", "Hwuuuuu#Hw", "Hwuuuu#wHw", "Hwuuu#wuHw", "Hwu#wwuuHw", "H##wuuuuHw", "PPPPPPPPPP", "wwwwwwwwww",
		]), 3, 4, legend({"P": "WOOD_PALE", "H": "WOOD_HI", "w": "WOOD_LO", "u": "UMBER", "#": "WOOD_HI"}))
		cv.box(11, 8, 12, 8, c("STEEL"))
	for px0: int in [0, 13]:
		cv.box(px0, 3, px0 + 2, 4, c("WOOD_PALE"))
		cv.box(px0, 5, px0 + 2, 13, c("WOOD"))
		cv.vline(px0, 5, 13, c("WOOD_HI"))
		cv.vline(px0 + 2, 5, 13, c("WOOD_LO"))
	cv.outline(c("INK"))
	return cv


## Gate in a north-south fence run, seen from above; open, the leaf points to the east.
func gate_tile_ns(open: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	if open:
		cv.box(9, 2, 15, 3, c("WOOD_PALE"))
		cv.box(9, 4, 15, 7, c("WOOD"))
		cv.hline(9, 15, 5, c("WOOD_LO"))
		cv.vline(12, 2, 7, c("WOOD_HI"))
		cv.vline(15, 2, 7, c("WOOD_LO"))
	else:
		cv.box(7, 3, 9, 12, c("WOOD"))
		cv.vline(7, 3, 12, c("WOOD_PALE"))
		cv.vline(9, 3, 12, c("WOOD_LO"))
		for y: int in [6, 9]:
			cv.hline(7, 9, y, c("WOOD_HI"))
		cv.px(8, 10, c("STEEL"))
	for y0: int in [0, 11]:
		cv.box(6, y0, 9, y0 + 1, c("WOOD_PALE"))
		cv.box(6, y0 + 2, 9, y0 + 4, c("WOOD"))
		cv.vline(6, y0 + 2, y0 + 4, c("WOOD_HI"))
		cv.vline(9, y0 + 1, y0 + 4, c("WOOD_LO"))
	cv.outline(c("INK"))
	return cv


# --- Floors ------------------------------------------------------------------------

func floor_tile(id: String) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	match id:
		"stone_floor":
			cv.rect(0, 0, 16, 16, c("ROCK_HI"))
			# Flagstones [x, y, w, h] with a joint on the right and below, wrapping round.
			for r: Rect2i in [Rect2i(0, 0, 9, 6), Rect2i(9, 0, 7, 9), Rect2i(0, 6, 5, 10), Rect2i(5, 6, 4, 10), Rect2i(9, 9, 7, 7)]:
				cv.hline(r.position.x, r.end.x - 1, r.position.y, c("STONE_HI"))
				cv.hline(r.position.x, r.end.x - 1, r.end.y - 1, c("ROCK"))
				cv.vline(r.end.x - 1, r.position.y, r.end.y - 1, c("ROCK"))
			for p: Vector2i in [Vector2i(3, 3), Vector2i(12, 4), Vector2i(11, 12)]:
				cv.px(p.x, p.y, c("ROCK"))
				cv.px(p.x + 1, p.y, c("ROCK"))
		"brick_floor":
			# Basket weave: pairs of bricks, lying and standing in turn.
			for cy: int in 2:
				for cx: int in 2:
					for i: int in 2:
						var lying: bool = (cx + cy) % 2 == 0
						var r: Rect2i = Rect2i(cx * 8, cy * 8 + i * 4, 8, 4) if lying else Rect2i(cx * 8 + i * 4, cy * 8, 4, 8)
						cv.rect(r.position.x, r.position.y, r.size.x, r.size.y, c("BRICK"))
						cv.hline(r.position.x, r.position.x + (3 if lying else 1), r.position.y, c("BRICK_HI"))
						cv.hline(r.position.x, r.end.x - 1, r.end.y - 1, c("BRICK_LO"))
						cv.vline(r.end.x - 1, r.position.y, r.end.y - 1, c("BRICK_LO"))
		"checker_floor":
			for y: int in range(16):
				for x: int in range(16):
					var light: bool = (x / 8 + y / 8) % 2 == 0
					var edge: bool = x % 8 == 0 or y % 8 == 0
					var low: bool = x % 8 == 7 or y % 8 == 7
					cv.px(x, y, c(("PARCHMENT" if low else ("WHITE" if edge else "CREAM")) if light else ("UI_SELECT" if low else ("PURPLE" if edge else "PURPLE_LO"))))
	return cv


## Floors with an edge of their own where nothing of the same kind continues.
func edged_floor(id: String, mask: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	if id == "gravel_path":
		_path_tile(cv, mask)
	else:
		_carpet_tile(cv, mask, ["RED_LO", "RED", "RED_HI"] if id == "carpet_red" else ["WATER_DEEP", "BLUE", "BLUE_HI"])
	return cv


func _path_tile(cv: Canvas, mask: int) -> void:
	# Uneven rim: how far the grass bites into an open side, per pixel along it.
	var bite: PackedInt32Array = [2, 1, 1, 1, 2, 2, 1, 1, 1, 2, 2, 1, 1, 2, 1, 1]
	var inside: Dictionary[Vector2i, bool] = {}
	for y: int in range(16):
		for x: int in range(16):
			var from_n: int = y if mask & N == 0 else 99
			var from_s: int = 15 - y if mask & S == 0 else 99
			var from_w: int = x if mask & W == 0 else 99
			var from_e: int = 15 - x if mask & E == 0 else 99
			if from_n < bite[x] or from_s < bite[(x + 5) % 16] or from_w < bite[(y + 3) % 16] or from_e < bite[(y + 9) % 16]:
				continue
			# Rounded corners.
			if mini(from_n, from_s) + mini(from_w, from_e) < 5:
				continue
			inside[Vector2i(x, y)] = true
	for p: Vector2i in inside:
		var rim: bool = false
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var q: Vector2i = p + d
			rim = rim or q.x >= 0 and q.y >= 0 and q.x < 16 and q.y < 16 and not inside.has(q)
		cv.px(p.x, p.y, c("DIRT_LO" if rim else "TAN"))
	# Pebbles: light on top, a dark pixel below.
	for s: Array in [[2, 2, "STONE_HI", 2], [9, 1, "CREAM", 2], [13, 4, "ROCK_HI", 2], [5, 6, "CREAM", 1], [10, 7, "STONE_HI", 2], [1, 10, "ROCK_HI", 2],
			[7, 11, "STONE_HI", 2], [13, 11, "CREAM", 1], [4, 14, "CREAM", 2], [11, 14, "ROCK_HI", 2], [6, 3, "WOOD_PALE", 1], [14, 8, "WOOD_PALE", 1], [3, 7, "WOOD_PALE", 1]]:
		for i: int in range(int(s[3])):
			var q: Vector2i = Vector2i(int(s[0]) + i, int(s[1]))
			if cv.get_c(q.x, q.y) == c("TAN"):
				cv.px(q.x, q.y, c(s[2]))
				if cv.get_c(q.x, q.y + 1) == c("TAN"):
					cv.px(q.x, q.y + 1, c("SAND_LO"))


## Carpet: `k` = dark, mid, light; a gold band inside every open edge, tassels on the
## short sides (north and south), a diamond in the middle of each tile.
## Fills the whole tile: a cell holds one floor, so the ground would show through any gap.
func _carpet_tile(cv: Canvas, mask: int, k: PackedStringArray) -> void:
	var y0: int = 0 if mask & N else 1
	var y1: int = 15 if mask & S else 14
	var x0: int = 0
	var x1: int = 15
	cv.box(x0, y0, x1, y1, c(k[1]))
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var d: int = absi(x * 2 - 15) + absi(y * 2 - 15)
			if d in [8, 10]:
				cv.px(x, y, c(k[2]))
			elif d <= 4:
				cv.px(x, y, c("GOLD"))
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(15, 0), Vector2i(0, 15), Vector2i(15, 15)]:
		if corner.x >= x0 and corner.x <= x1 and corner.y >= y0 and corner.y <= y1:
			cv.px(corner.x, corner.y, c(k[2]))
	if mask & N == 0:
		cv.hline(x0, x1, y0, c(k[0]))
		cv.hline(x0, x1, y0 + 2, c("GOLD"))
	if mask & S == 0:
		cv.hline(x0, x1, y1, c(k[0]))
		cv.hline(x0, x1, y1 - 2, c("GOLD"))
	if mask & W == 0:
		cv.vline(x0, y0, y1, c(k[0]))
		cv.vline(x0 + 2, y0 if mask & N else y0 + 2, y1 if mask & S else y1 - 2, c("GOLD"))
	if mask & E == 0:
		cv.vline(x1, y0, y1, c(k[0]))
		cv.vline(x1 - 2, y0 if mask & N else y0 + 2, y1 if mask & S else y1 - 2, c("GOLD"))
	for x: int in range(x0, x1 + 1):
		if mask & N == 0:
			cv.px(x, y0 - 1, c("CREAM" if x % 2 == 0 else "SAND_LO"))
		if mask & S == 0:
			cv.px(x, y1 + 1, c("CREAM" if x % 2 == 0 else "SAND_LO"))


# --- Roofs -------------------------------------------------------------------------

func roof_tile(id: String, mask: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var thatch: bool = id == "thatch_roof"
	var hi: String = "SAND" if thatch else "RED_HI"
	var mid: String = "SAND_LO" if thatch else "RED"
	var lo: String = "AMBER_LO" if thatch else "RED_LO"
	var eave: String = "WOOD_LO" if thatch else "BRICK_LO"
	var y0: int = 0 if mask & N else 1
	var y1: int = 15 if mask & S else 14
	var x0: int = 0 if mask & W else 1
	var x1: int = 15 if mask & E else 14
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var row: int = y / 4
			var col: String = mid
			if thatch:
				# Bundles of straw: hanging stalks, a shaded lower rim, tips of uneven length.
				var stalk: int = (x + row * 3) % 4
				if y % 4 == 3:
					col = lo if stalk != 1 else mid
				elif y % 4 == 0:
					col = hi if stalk != 3 else mid
				elif stalk == 3:
					col = lo if y % 4 == 2 else mid
				elif stalk == 1 and y % 4 == 1:
					col = hi
			else:
				# Rows of round tiles, half a tile apart.
				var t: int = (x + (row % 2) * 2) % 4
				if y % 4 == 3:
					col = lo
				elif t == 3:
					col = lo if y % 4 != 0 else mid
				elif y % 4 == 0 and t < 2:
					col = hi
			cv.px(x, y, c(col))
	if mask & W == 0:
		cv.vline(x0, y0, y1, c(hi))
		cv.vline(x0 + 1, y0, y1, c("SAND_HI" if thatch else hi))
	if mask & E == 0:
		cv.vline(x1, y0, y1, c(lo))
		cv.vline(x1 - 1, y0, y1, c(lo))
	if mask & N == 0:
		# Ridge.
		cv.hline(x0, x1, 1, c("SAND_HI" if thatch else "ROSE_HI"))
		cv.hline(x0, x1, 2, c(hi))
		cv.hline(x0, x1, 3, c(lo))
		for x: int in range(x0, x1 + 1):
			if x % 5 == 2:
				cv.box(x, 1, x, 3, c("WOOD_LO" if thatch else lo))
	if mask & S == 0:
		# Eaves.
		cv.hline(x0, x1, 13, c(lo))
		cv.hline(x0, x1, 14, c(eave))
		for x: int in range(x0, x1 + 1):
			if x % 3 == 1:
				cv.px(x, 13, c(mid if thatch else lo))
				if thatch:
					cv.px(x, 14, c(lo))
	cv.outline(c("INK"))
	for corner: Array in [[N | W, 0, 0], [N | E, 15, 0], [S | W, 0, 15], [S | E, 15, 15]]:
		if mask & int(corner[0]) == 0:
			cv.px(corner[1], corner[2], CLEAR)
	return cv


# --- Damage ------------------------------------------------------------------------

## Cracks as polylines in a 16x16 tile; the heavy set comes on top of the light one.
const CRACKS_LIGHT: Array[Array] = [
	[Vector2i(4, 1), Vector2i(6, 4), Vector2i(5, 7), Vector2i(8, 10), Vector2i(7, 12)],
	[Vector2i(6, 4), Vector2i(9, 5)],
]
const CRACKS_HEAVY: Array[Array] = [
	[Vector2i(13, 0), Vector2i(11, 4), Vector2i(12, 7), Vector2i(10, 9), Vector2i(12, 14)],
	[Vector2i(11, 4), Vector2i(8, 5)],
	[Vector2i(12, 7), Vector2i(15, 8)],
	[Vector2i(1, 9), Vector2i(4, 11), Vector2i(3, 14)],
	[Vector2i(4, 11), Vector2i(7, 12)],
	[Vector2i(1, 5), Vector2i(3, 3)],
]
const HOLES: Array[Rect2i] = [Rect2i(5, 6, 2, 2), Rect2i(10, 9, 2, 2), Rect2i(3, 11, 2, 1)]


## structures/wall_cracks.png and door_cracks.png: overlays drawn over a damaged piece, cut to
## its shape: first the light set, then the heavy one.
func _cracks() -> void:
	var walls: Array[Canvas] = []
	var doors: Array[Canvas] = []
	for heavy: bool in [false, true]:
		for mask: int in range(16):
			walls.append(_cracked(_st.wall_tile(mask), heavy))
		for shape: Canvas in [_st.door_tile(false), _st.door_tile(true), _st.door_tile_ns(false), _st.door_tile_ns(true)]:
			doors.append(_cracked(shape, heavy))
	add_png("structures/wall_cracks.png", strip(walls), {
		"purpose": "damage over any wall: frames 0-15 light (below 2/3 health), 16-31 heavy (below 1/3); frame = mask or 16 + mask",
		"cell": [16, 16], "anchor": [8, 15], "frames": 32, "mask": MASK_DOC})
	add_png("structures/door_cracks.png", strip(doors), {
		"purpose": "damage over any door: frames 0-3 light, 4-7 heavy, each as the door's own frames",
		"cell": [16, 16], "anchor": [8, 15], "frames": 8})


func _cracked(shape: Canvas, heavy: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var ink: Color = c("INK")
	var glint: Color = c("CREAM")
	glint.a = 0.45
	var lines: Array[Array] = CRACKS_LIGHT.duplicate()
	if heavy:
		lines.append_array(CRACKS_HEAVY)
	for l: Array in lines:
		for i: int in range(l.size() - 1):
			var a: Vector2i = l[i]
			var b: Vector2i = l[i + 1]
			cv.line(a.x, a.y, b.x, b.y, ink)
	if heavy:
		for h: Rect2i in HOLES:
			cv.rect(h.position.x, h.position.y, h.size.x, h.size.y, ink)
	# The far rim of every crack catches the light.
	var src: Image = cv.img.duplicate() as Image
	for y: int in range(16):
		for x: int in range(16):
			if src.get_pixel(x, y).a > 0.0 and y < 15 and src.get_pixel(x, y + 1).a == 0.0:
				cv.px(x, y + 1, glint)
	for y: int in range(16):
		for x: int in range(16):
			if not shape.solid(x, y) or shape.get_c(x, y) == ink:
				cv.px(x, y, CLEAR)
	return cv
