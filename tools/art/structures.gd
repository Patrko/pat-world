extends "res://tools/art/art_module.gd"
## Placeable structures, the troll lair and NPC dwellings (structures/). Outlined in INK
## except the floor, which tiles like terrain. 3/4 view lit from the top-left: top faces
## lit, front faces (facing the camera) one step darker, clean colour bands (no noise).
## Things that stand on their own (chest, workbench, campfire, furnace, bed, torch, lair,
## dwellings) bake a soft INK shadow at their base (ArtModule.shadow(), added by the
## _<name>() builders so the *_tile() functions the item icons reuse stay shadowless);
## walls, fences, doors and floors connect to their neighbours and get none.

const MASK_DOC: String = "column = connection mask; N=1, E=2, S=4, W=8 (bit set when the neighbour in that direction is the same structure)"
## Columns of a wall's top face in a north-south run (outline on the columns outside), so
## a run fills its tile's width and floors next to it meet its outline without a gap.
const WALL_X0: int = 1
const WALL_X1: int = 14


func build() -> void:
	_walls()
	_fences()
	_floor()
	_doors()
	_chest()
	_workbench()
	_campfire()
	_furnace()
	_bed()
	_torch()
	_troll_lair()
	_hermit_cabin()
	_smith_camp()
	_farmer_homestead()
	_lantern()
	_ice_cave()
	_ranger_cabin()


func _meta(purpose: String, cell: Vector2i, frames: int, extra: Dictionary = {}) -> Dictionary:
	var m: Dictionary = {"purpose": purpose, "cell": [cell.x, cell.y], "anchor": [cell.x / 2, cell.y - 1]}
	if frames > 1:
		m["frames"] = frames
	m.merge(extra)
	return m


# --- Wood wall ---------------------------------------------------------------------

## Regions of a wall tile in a padded grid (-2..17): 1 = top face, 2 = front face. The
## core (top face of a lone post) spans columns WALL_X0..WALL_X1, rows 1..7; connections
## extend it to the tile edges; the front face hangs under south-facing top face.
func _wall_regions(mask: int) -> Dictionary[Vector2i, int]:
	var n: bool = mask & 1 != 0
	var e: bool = mask & 2 != 0
	var s: bool = mask & 4 != 0
	var wst: bool = mask & 8 != 0
	var reg: Dictionary[Vector2i, int] = {}
	for y: int in range(-2, 18):
		for x: int in range(-2, 18):
			var v: int = 0
			var in_core_x: bool = x >= WALL_X0 and x <= WALL_X1
			var in_core_y: bool = y >= 1 and y <= 7
			if in_core_x and in_core_y:
				v = 1
			if n and in_core_x and y <= 0:
				v = 1
			if s and in_core_x and y >= 8:
				v = 1
			if e and x > WALL_X1 and in_core_y:
				v = 1
			if wst and x < WALL_X0 and in_core_y:
				v = 1
			if v == 0 and y >= 8 and y <= 14:
				# Front face hangs under top-face parts that face south.
				if in_core_x and not s:
					v = 2
				if e and x > WALL_X1:
					v = 2
				if wst and x < WALL_X0:
					v = 2
			reg[Vector2i(x, y)] = v
	return reg


func wall_tile(mask: int) -> Canvas:
	var reg: Dictionary[Vector2i, int] = _wall_regions(mask)
	var cv: Canvas = canvas(16, 16)
	for y: int in range(16):
		for x: int in range(16):
			var p: Vector2i = Vector2i(x, y)
			var r: int = reg[p]
			if r == 1:
				# Top face (mid wood, darker than the lighter floor planks): lit top/left
				# rim, shaded right/bottom rim, a seam every 4 rows.
				var col: String = "WOOD"
				if reg[p + Vector2i(0, -1)] == 0 or reg[p + Vector2i(-1, 0)] == 0:
					col = "WOOD_HI"
				elif reg[p + Vector2i(1, 0)] == 0 or reg[p + Vector2i(0, 1)] == 0:
					col = "WOOD_LO"
				elif y % 4 == 0:
					col = "WOOD_LO"
				cv.px(x, y, c(col))
			elif r == 2:
				# Front face: stacked logs, each lit on top.
				var row: int = (y - 8) % 3
				var fcol: String = ["WOOD", "WOOD", "WOOD_LO"][row]
				if y == 14:
					fcol = "UMBER"
				elif reg[p + Vector2i(-1, 0)] == 0 and row != 2:
					fcol = "WOOD_HI"
				elif reg[p + Vector2i(1, 0)] == 0:
					fcol = "WOOD_LO" if row != 2 else "UMBER"
				cv.px(x, y, c(fcol))
	cv.outline(c("INK"))
	return cv


func _walls() -> void:
	var tiles: Array[Canvas] = []
	for mask: int in range(16):
		tiles.append(wall_tile(mask))
	add_png("structures/wood_wall.png", strip(tiles), _meta("wood wall connection set (16 tiles); top face lit, front face shown on south-facing sides", Vector2i(16, 16), 16, {"mask": MASK_DOC}))


# --- Fence -------------------------------------------------------------------------

func fence_tile(mask: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Rails first (behind the post).
	if mask & 8:
		_rail_h(cv, 0, 6)
	if mask & 2:
		_rail_h(cv, 9, 15)
	if mask & 1:
		_rail_v(cv, 0, 5)
	if mask & 4:
		_rail_v(cv, 12, 15)
	# Post: top face then front.
	cv.box(6, 4, 9, 5, c("WOOD_PALE"))
	cv.px(9, 5, c("WOOD_HI"))
	cv.box(6, 6, 9, 12, c("WOOD"))
	cv.vline(6, 6, 12, c("WOOD_HI"))
	cv.vline(9, 6, 12, c("WOOD_LO"))
	cv.hline(6, 9, 12, c("WOOD_LO"))
	cv.outline(c("INK"))
	return cv


func _rail_h(cv: Canvas, x0: int, x1: int) -> void:
	for ry: int in [6, 9]:
		cv.hline(x0, x1, ry, c("WOOD_HI"))
		cv.hline(x0, x1, ry + 1, c("WOOD_LO"))


func _rail_v(cv: Canvas, y0: int, y1: int) -> void:
	cv.box(7, y0, 8, y1, c("WOOD"))
	cv.vline(7, y0, y1, c("WOOD_PALE"))


func _fences() -> void:
	var tiles: Array[Canvas] = []
	for mask: int in range(16):
		tiles.append(fence_tile(mask))
	add_png("structures/wood_fence.png", strip(tiles), _meta("wood fence connection set (16 tiles): post plus rails toward connected neighbours", Vector2i(16, 16), 16, {"mask": MASK_DOC}))


# --- Floor -------------------------------------------------------------------------

func _floor() -> void:
	add_png("structures/wood_floor.png", floor_tile(), {"purpose": "wood floor tile (seamless, no outline)", "cell": [16, 16]})


func floor_tile() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	for y: int in range(16):
		var plank: int = y / 4
		var seam_x: int = (plank * 7 + 3) % 16
		for x: int in range(16):
			var col: String = "WOOD_HI"
			if y % 4 == 3:
				col = "WOOD_LO"
			elif y % 4 == 0:
				col = "WOOD_PALE"
			if x == seam_x and y % 4 != 3:
				col = "WOOD"
			cv.px(x, y, c(col))
	return cv


# --- Door --------------------------------------------------------------------------

func door_tile(open: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Wall stubs on both sides (match E-W wall tiles: top face y1-7, front y8-14).
	for side: int in [0, 1]:
		var x0: int = 0 if side == 0 else 13
		cv.box(x0, 1, x0 + 2, 7, c("WOOD"))
		cv.hline(x0, x0 + 2, 1, c("WOOD_HI"))
		cv.box(x0, 8, x0 + 2, 14, c("WOOD_LO"))
		cv.hline(x0, x0 + 2, 10, c("UMBER"))
		cv.hline(x0, x0 + 2, 13, c("UMBER"))
		cv.hline(x0, x0 + 2, 14, c("UMBER"))
	# Door frame posts.
	cv.box(3, 1, 3, 14, c("WOOD_LO"))
	cv.box(12, 1, 12, 14, c("UMBER"))
	cv.hline(3, 12, 1, c("WOOD_HI"))
	cv.hline(3, 12, 2, c("WOOD_LO"))
	if not open:
		cv.box(4, 3, 11, 14, c("WOOD"))
		for x: int in [6, 9]:
			cv.vline(x, 3, 14, c("WOOD_LO"))
		cv.vline(4, 3, 14, c("WOOD_HI"))
		cv.hline(4, 11, 5, c("WOOD_LO"))
		cv.hline(4, 11, 11, c("WOOD_LO"))
		cv.box(10, 8, 10, 9, c("GOLD"))
		cv.px(10, 9, c("AMBER"))
	else:
		# Door swung inward against the left post; the doorway is open.
		cv.box(4, 3, 5, 14, c("WOOD"))
		cv.vline(4, 3, 14, c("WOOD_HI"))
		cv.px(5, 8, c("GOLD"))
	cv.outline(c("INK"))
	return cv


## Door in a north-south wall run, seen from above: wall top-face stubs at the top and
## bottom of the tile (matching the N-S wall tiles), the leaf filling the gap between
## them when closed; open, the leaf is folded against the west side and the doorway
## shows the ground.
func door_tile_ns(open: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	for stub: Vector2i in [Vector2i(0, 2), Vector2i(13, 15)]:
		cv.box(WALL_X0, stub.x, WALL_X1, stub.y, c("WOOD"))
		cv.vline(WALL_X0, stub.x, stub.y, c("WOOD_HI"))
		cv.vline(WALL_X1, stub.x, stub.y, c("WOOD_LO"))
	# Frame: the stubs' faces toward the doorway.
	cv.hline(WALL_X0, WALL_X1, 3, c("WOOD_LO"))
	cv.hline(WALL_X0, WALL_X1, 12, c("UMBER"))
	if not open:
		# The leaf fills the wall's width (no gap to a floor beside it), planks along the run.
		cv.box(WALL_X0, 4, WALL_X1, 11, c("WOOD"))
		for x: int in [5, 10]:
			cv.vline(x, 4, 11, c("WOOD_LO"))
		cv.vline(WALL_X0, 4, 11, c("WOOD_HI"))
		cv.vline(WALL_X1, 4, 11, c("WOOD_LO"))
		cv.px(WALL_X0 + 1, 5, c("STONE_HI"))
		cv.px(WALL_X0 + 1, 10, c("STONE_HI"))
	else:
		cv.box(WALL_X0, 4, WALL_X0 + 1, 11, c("WOOD"))
		cv.vline(WALL_X0, 4, 11, c("WOOD_HI"))
		cv.px(WALL_X0 + 1, 7, c("GOLD"))
	cv.outline(c("INK"))
	return cv


func _doors() -> void:
	var frames: Array[Canvas] = [door_tile(false), door_tile(true), door_tile_ns(false), door_tile_ns(true)]
	add_png("structures/wood_door.png", strip(frames), _meta("wood door: frames 0-1 closed/open in an east-west wall run, frames 2-3 closed/open in a north-south run", Vector2i(16, 16), 4, {"frame_names": ["closed", "open", "closed_ns", "open_ns"]}))


# --- Chest -------------------------------------------------------------------------

func chest_tile(open: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Front face.
	cv.box(2, 8, 13, 13, c("WOOD"))
	cv.hline(2, 13, 13, c("WOOD_LO"))
	cv.vline(13, 8, 13, c("WOOD_LO"))
	cv.vline(2, 8, 12, c("WOOD_HI"))
	cv.hline(3, 12, 10, c("WOOD_LO"))
	for bx: int in [4, 11]:
		cv.vline(bx, 8, 13, c("STONE"))
	if not open:
		# Lid (top face), rounded.
		cv.box(2, 4, 13, 7, c("WOOD_HI"))
		cv.hline(3, 12, 3, c("WOOD_PALE"))
		cv.hline(2, 13, 7, c("WOOD_LO"))
		cv.hline(4, 11, 5, c("WOOD"))
		for bx2: int in [4, 11]:
			cv.vline(bx2, 3, 7, c("STEEL"))
		cv.box(7, 7, 8, 9, c("GOLD"))
		cv.px(8, 9, c("AMBER"))
	else:
		# Lid standing up behind, open box showing a dark inside.
		cv.box(2, 1, 13, 4, c("WOOD_LO"))
		cv.hline(3, 12, 1, c("WOOD"))
		cv.box(3, 2, 12, 3, c("UMBER"))
		for bx3: int in [4, 11]:
			cv.vline(bx3, 1, 4, c("STONE"))
		cv.box(2, 5, 13, 7, c("WOOD_HI"))
		cv.box(3, 6, 12, 7, c("INK"))
		cv.px(6, 6, c("GOLD"))
		cv.px(9, 7, c("STONE_HI"))
		cv.px(7, 8, c("GOLD"))
	cv.outline(c("INK"))
	return cv


func _chest() -> void:
	add_png("structures/chest.png", strip([_shadowed(chest_tile(false), 6.5), _shadowed(chest_tile(true), 6.5)]), _meta("chest (16 slots): frame 0 closed, frame 1 open", Vector2i(16, 16), 2, {"frame_names": ["closed", "open"]}))


# --- Workbench ---------------------------------------------------------------------

## `cv` with a ground shadow `rx` px wide either side, centred under the tile.
func _shadowed(cv: Canvas, rx: float, cy: float = 14.5, ry: float = 1.8) -> Canvas:
	shadow(cv, 8.0, cy, rx, ry)
	return cv


func _workbench() -> void:
	add_png("structures/workbench.png", _shadowed(workbench_tile(), 7.5), _meta("workbench crafting station", Vector2i(16, 16), 1))


func workbench_tile() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Legs.
	cv.box(2, 10, 3, 14, c("WOOD_LO"))
	cv.box(12, 10, 13, 14, c("UMBER"))
	cv.box(4, 12, 11, 12, c("UMBER"))
	# Top face with planks.
	cv.box(1, 3, 14, 8, c("WOOD_HI"))
	cv.hline(1, 14, 3, c("WOOD_PALE"))
	cv.hline(1, 14, 5, c("WOOD"))
	cv.hline(1, 14, 8, c("WOOD"))
	# Front apron.
	cv.box(1, 9, 14, 10, c("WOOD"))
	cv.hline(1, 14, 10, c("WOOD_LO"))
	# Tools on top: a saw and a hammer.
	cv.box(3, 4, 7, 5, c("STEEL"))
	cv.hline(3, 7, 4, c("WHITE"))
	cv.hline(3, 7, 6, c("STONE"))
	cv.box(8, 4, 9, 5, c("WOOD_LO"))
	cv.line(11, 7, 13, 4, c("WOOD_LO"))
	cv.box(12, 3, 14, 4, c("STONE_LO"))
	cv.px(12, 3, c("STONE_HI"))
	cv.outline(c("INK"))
	return cv


# --- Fire --------------------------------------------------------------------------

## Flame shape: frame 0..2 changes the tips. Drawn without outline (it glows).
func _flame(cv: Canvas, cx: int, base_y: int, height: int, frame: int) -> void:
	var sway: Array[int] = [0, 1, -1]
	var s: int = sway[frame % 3]
	var hgt: int = height + [0, -1, 1][frame % 3]
	for y: int in range(base_y - hgt, base_y + 1):
		var t: float = float(base_y - y) / float(hgt)
		var half: float = 3.2 * sin(clampf(1.0 - t, 0.0, 1.0) * PI * 0.62 + 0.25) * (1.0 - t * 0.35)
		var ox: int = roundi(float(s) * t * 1.5)
		for x: int in range(cx - 4, cx + 5):
			var dx: float = float(x - cx - ox) + 0.5
			if absf(dx) > half:
				continue
			var inner: float = absf(dx) / maxf(half, 0.01)
			var col: String = "ORANGE" if t < 0.6 else "RED"
			if inner < 0.75 and t < 0.8:
				col = "AMBER"
			if inner < 0.45 and t < 0.55:
				col = "GOLD"
			if inner < 0.3 and t < 0.25:
				col = "CREAM"
			cv.px(x, y, c(col))
	# A loose spark above the tip.
	cv.px(cx + [2, -2, 1][frame % 3], base_y - hgt - [1, 2, 1][frame % 3], c("GOLD"))


func campfire_tile(lit: bool, frame: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Stone ring.
	var stones: Array[Vector2i] = [Vector2i(2, 11), Vector2i(4, 13), Vector2i(7, 14), Vector2i(10, 14), Vector2i(13, 12), Vector2i(12, 9), Vector2i(3, 8)]
	for s: Vector2i in stones:
		cv.box(s.x - 1, s.y - 1, s.x, s.y, c("STONE"))
		cv.px(s.x - 1, s.y - 1, c("STONE_HI"))
		cv.px(s.x, s.y, c("STONE_LO"))
	# Crossed logs, cut ends pale.
	cv.thick_line(4, 12, 11, 9, 2, c("WOOD_LO"))
	cv.thick_line(4, 9, 11, 12, 2, c("WOOD"))
	cv.px(4, 9, c("WOOD_PALE"))
	cv.px(11, 9, c("WOOD_PALE"))
	if not lit:
		cv.box(6, 10, 9, 11, c("STONE_LO"))
		cv.px(7, 10, c("STONE"))
	cv.outline(c("INK"))
	if lit:
		cv.box(6, 10, 9, 11, c("AMBER"))
		_flame(cv, 8, 11, 9, frame)
	return cv


func _campfire() -> void:
	var frames: Array[Canvas] = [_shadowed(campfire_tile(false, 0), 7.0)]
	for f: int in range(3):
		frames.append(_shadowed(campfire_tile(true, f), 7.0))
	add_png("structures/campfire.png", strip(frames), _meta("campfire (cooking station, light source): frame 0 unlit, frames 1-3 flame loop", Vector2i(16, 16), 4, {"frame_names": ["unlit", "lit_0", "lit_1", "lit_2"]}))


func furnace_tile(lit: bool, frame: int) -> Canvas:
	var cv: Canvas = canvas(16, 24)
	# Chimney.
	cv.box(9, 1, 12, 8, c("STONE"))
	cv.vline(9, 1, 8, c("STONE_HI"))
	cv.vline(12, 1, 8, c("STONE_LO"))
	cv.hline(9, 12, 1, c("STONE_HI"))
	cv.hline(10, 11, 2, c("INK"))
	cv.hline(9, 12, 5, c("STONE_LO"))
	# Body top face.
	cv.box(2, 8, 13, 11, c("STONE_HI"))
	cv.box(9, 8, 12, 9, c("STONE"))
	# Front face with bricks.
	cv.box(2, 12, 13, 22, c("STONE"))
	for y: int in range(12, 23):
		if (y - 12) % 3 == 2:
			cv.hline(2, 13, y, c("STONE_LO"))
		else:
			var off: int = 0 if ((y - 12) / 3) % 2 == 0 else 2
			for x: int in range(2 + off, 14, 4):
				cv.px(x, y, c("STONE_LO"))
	cv.vline(2, 12, 22, c("STONE_HI"))
	cv.vline(13, 12, 22, c("STONE_LO"))
	# Arched mouth.
	cv.box(5, 16, 10, 21, c("INK"))
	cv.hline(6, 9, 15, c("INK"))
	if lit:
		var glow: PackedStringArray = PackedStringArray(["AMBER", "GOLD"]) if frame == 0 else PackedStringArray(["GOLD", "AMBER"])
		cv.box(6, 18, 9, 21, c("ORANGE"))
		cv.box(6, 19, 9, 20, c(glow[0]))
		cv.px(7 + frame, 18, c(glow[1]))
		cv.px(7, 17 - frame, c("AMBER"))
		cv.hline(6, 9, 21, c("AMBER"))
	else:
		cv.hline(6, 9, 21, c("STONE_LO"))
		cv.px(7, 20, c("STONE"))
	cv.outline(c("INK"))
	return cv


func _furnace() -> void:
	var frames: Array[Canvas] = []
	for f: Canvas in [furnace_tile(false, 0), furnace_tile(true, 0), furnace_tile(true, 1)]:
		shadow(f, 8.0, 22.5, 7.5, 1.8)
		frames.append(f)
	add_png("structures/furnace.png", strip(frames), _meta("furnace (smelting station): frame 0 off, frames 1-2 lit loop; 16x24, bottom 16x16 is its tile", Vector2i(16, 24), 3, {"frame_names": ["off", "lit_0", "lit_1"]}))


# --- Bed and torch -----------------------------------------------------------------

func _bed() -> void:
	add_png("structures/bed.png", _shadowed(bed_tile(), 7.5, 15.0, 1.5), _meta("bed: sleep at night, sets respawn point", Vector2i(16, 16), 1))


func bed_tile() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Frame and headboard.
	cv.box(2, 1, 13, 14, c("WOOD_LO"))
	cv.box(2, 1, 13, 2, c("WOOD"))
	cv.hline(2, 13, 1, c("WOOD_HI"))
	# Pillow.
	cv.box(4, 3, 11, 5, c("CREAM"))
	cv.hline(4, 11, 5, c("PARCHMENT"))
	cv.px(11, 4, c("PARCHMENT"))
	# Blanket with a folded cream edge.
	cv.box(3, 6, 12, 13, c("RED"))
	cv.hline(3, 12, 6, c("CREAM"))
	cv.hline(3, 12, 7, c("PARCHMENT"))
	cv.vline(12, 8, 13, c("RED_LO"))
	cv.hline(3, 12, 13, c("RED_LO"))
	cv.vline(3, 8, 12, c("RED_HI"))
	cv.hline(4, 11, 10, c("RED_LO"))
	# Foot of the bed (front face).
	cv.hline(2, 13, 14, c("UMBER"))
	cv.outline(c("INK"))
	return cv


func torch_tile(frame: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.box(7, 7, 8, 14, c("WOOD_LO"))
	cv.vline(7, 7, 13, c("WOOD"))
	cv.box(6, 14, 9, 14, c("UMBER"))
	cv.box(6, 6, 9, 7, c("TAN"))
	cv.px(9, 7, c("WOOD"))
	cv.outline(c("INK"))
	_small_flame(cv, 7, 5, frame)
	return cv


## Small torch flame (no outline), 3 frames.
func _small_flame(cv: Canvas, x: int, base_y: int, frame: int) -> void:
	var shapes: Array[PackedStringArray] = [
		["..r..", ".rar.", ".agr.", "raggr", ".rgr."],
		[".r...", "..ra.", ".rag.", "ragar", ".rgr."],
		["...r.", ".ar..", ".gar.", "ragar", ".rgr."],
	]
	var lg: Dictionary[String, Color] = legend({"r": "ORANGE", "a": "AMBER", "g": "GOLD"})
	var rows: PackedStringArray = shapes[frame % 3]
	cv.stamp(rows, x - 1, base_y - rows.size() + 1, lg)
	cv.px(x + 1, base_y - 1, c("CREAM"))


func _torch() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(3):
		frames.append(_shadowed(torch_tile(f), 3.5, 14.5, 1.5))
	add_png("structures/torch.png", strip(frames), _meta("standing torch (light source): 3-frame flame loop", Vector2i(16, 16), 3))


# --- Troll lair --------------------------------------------------------------------

func _troll_lair() -> void:
	var cv: Canvas = canvas(32, 32)
	# Rock mound: lumps back to front.
	lump(cv, 16.0, 8.5, 6.0, 5.5, "STONE_LO", "STONE", "STONE_HI")
	lump(cv, 9.0, 13.0, 7.0, 7.0, "STONE_LO", "STONE", "STONE_HI")
	lump(cv, 23.0, 12.0, 7.5, 7.0, "STONE_LO", "STONE", "STONE_HI")
	lump(cv, 16.0, 19.0, 14.5, 11.0, "STONE_LO", "STONE", "STONE_HI")
	# Moss on the top.
	for m: Vector2i in [Vector2i(12, 4), Vector2i(13, 4), Vector2i(14, 3), Vector2i(15, 3), Vector2i(19, 5), Vector2i(20, 5),
			Vector2i(5, 8), Vector2i(6, 7), Vector2i(7, 7), Vector2i(25, 6), Vector2i(26, 6), Vector2i(27, 7)]:
		cv.px(m.x, m.y, c("LEAF"))
	for m2: Vector2i in [Vector2i(14, 3), Vector2i(6, 7), Vector2i(26, 6)]:
		cv.px(m2.x, m2.y - 1, c("LEAF_HI"))
	# Cave mouth: dark arch with a shaded rim.
	cv.ellipse(16.0, 23.5, 7.5, 7.0, c("STONE_LO"))
	cv.ellipse(16.0, 24.5, 6.0, 6.0, c("INK"))
	cv.rect(8, 29, 16, 3, CLEAR_C)
	cv.hline(9, 23, 29, c("UMBER"))
	cv.hline(10, 22, 30, c("UMBER"))
	cv.px(9, 19, c("STONE_HI"))
	cv.px(10, 18, c("STONE_HI"))
	# Glowing eyes deep inside.
	cv.px(14, 24, c("RED"))
	cv.px(17, 24, c("RED"))
	# Bones and a skull by the entrance.
	cv.hline(3, 7, 28, c("PARCHMENT"))
	cv.px(3, 27, c("CREAM"))
	cv.px(7, 27, c("CREAM"))
	cv.px(3, 29, c("TAN"))
	cv.px(7, 29, c("TAN"))
	cv.box(25, 25, 28, 28, c("PARCHMENT"))
	cv.hline(25, 28, 25, c("CREAM"))
	cv.px(26, 26, c("INK"))
	cv.px(28, 26, c("INK"))
	cv.hline(26, 27, 29, c("TAN"))
	cv.outline(c("INK"))
	shadow(cv, 16.0, 30.0, 15.5, 2.0)
	add_png("structures/troll_lair.png", cv, _meta("forest troll lair entrance (2x2 tiles); the cave mouth is the bottom center", Vector2i(32, 32), 1, {"footprint_tiles": [2, 2], "footprint_offset_tiles": [0, 0]}))


const CLEAR_C: Color = Color(0, 0, 0, 0)


# --- NPC dwellings -----------------------------------------------------------------

## Horizontal log wall rows (cabin front face): each 3-row log lit on top.
func _logs(cv: Canvas, x0: int, y0: int, x1: int, y1: int) -> void:
	for y: int in range(y0, y1 + 1):
		var row: int = (y - y0) % 3
		var col: String = ["WOOD_HI", "WOOD", "WOOD_LO"][row]
		cv.hline(x0, x1, y, c(col))
	cv.vline(x0, y0, y1, c("WOOD_HI"))
	cv.vline(x1, y0, y1, c("WOOD_LO"))


func _window(cv: Canvas, x: int, y: int, lit: bool) -> void:
	cv.box(x, y, x + 6, y + 5, c("WOOD_LO"))
	cv.box(x + 1, y + 1, x + 5, y + 4, c("GOLD" if lit else "SKY"))
	cv.box(x + 1, y + 3, x + 5, y + 4, c("AMBER" if lit else "WATER_MID"))
	cv.px(x + 1, y + 1, c("CREAM" if lit else "WHITE"))
	cv.vline(x + 3, y + 1, y + 4, c("WOOD_LO"))
	cv.hline(x + 1, x + 5, y + 2, c("WOOD_LO"))
	cv.hline(x, x + 6, y, c("WOOD"))


func _hermit_cabin() -> void:
	var cv: Canvas = canvas(48, 48)
	# Stone chimney behind the roof.
	cv.box(33, 2, 38, 14, c("STONE"))
	cv.vline(33, 2, 14, c("STONE_HI"))
	cv.vline(38, 2, 14, c("STONE_LO"))
	for y: int in [5, 8, 11]:
		cv.hline(34, 37, y, c("STONE_LO"))
	cv.hline(33, 38, 2, c("STONE_HI"))
	cv.hline(34, 37, 3, c("INK"))
	# Log walls.
	_logs(cv, 5, 24, 42, 44)
	# Mossy roof: overhanging, ridge at the top, rows of moss, lit on the left.
	for y: int in range(7, 27):
		var t: int = y - 7
		var x0: int = 9 - mini(t, 7)
		var x1: int = 38 + mini(t, 7)
		for x: int in range(x0, x1 + 1):
			var col: String = "LEAF"
			if (y - 7) % 4 == 3:
				col = "LEAF_LO"
			elif (y - 7) % 4 == 0 and x < 24:
				col = "LEAF_HI"
			if x <= x0 + 1:
				col = "LEAF_HI"
			if x >= x1 - 1:
				col = "LEAF_LO"
			if y == 26:
				col = "PINE_LO"
			cv.px(x, y, c(col))
	cv.hline(9, 38, 6, c("LIME"))
	cv.hline(9, 38, 7, c("LEAF_HI"))
	# Door and windows.
	cv.box(20, 31, 27, 44, c("WOOD_LO"))
	cv.box(21, 32, 26, 44, c("UMBER"))
	cv.vline(21, 32, 44, c("WOOD"))
	cv.vline(23, 32, 44, c("WOOD_LO"))
	cv.px(25, 38, c("GOLD"))
	_window(cv, 8, 30, true)
	_window(cv, 32, 30, true)
	# Log ends at the corners.
	for y: int in range(25, 44, 3):
		cv.box(4, y, 5, y + 1, c("WOOD_PALE"))
		cv.px(5, y + 1, c("WOOD_HI"))
		cv.box(42, y, 43, y + 1, c("WOOD_HI"))
		cv.px(43, y + 1, c("WOOD"))
	# Doorstep and a firewood pile.
	cv.box(19, 45, 28, 46, c("STONE"))
	cv.hline(19, 28, 45, c("STONE_HI"))
	for lx: int in [36, 39]:
		cv.box(lx, 41, lx + 2, 43, c("WOOD"))
		cv.px(lx + 1, 42, c("WOOD_PALE"))
	cv.outline(c("INK"))
	shadow(cv, 24.0, 46.0, 22.0, 2.0)
	add_png("structures/hermit_cabin.png", cv, _dwelling_meta("hermit's forest cabin (NPC dwelling)"))


func _smith_camp() -> void:
	var cv: Canvas = canvas(48, 48)
	# Canvas tent (A-frame) on the left, lit side on the left.
	for y: int in range(10, 41):
		var t: int = y - 10
		var half: int = (t * 11) / 30
		for x: int in range(14 - half, 14 + half + 1):
			var col: String = "CREAM" if x < 14 else "TAN"
			if x == 14:
				col = "PARCHMENT"
			cv.px(x, y, c(col))
	cv.hline(3, 25, 40, c("SAND_LO"))
	# Tent entrance.
	for y2: int in range(26, 41):
		var half2: int = (y2 - 26) / 3
		cv.hline(14 - half2, 14 + half2, y2, c("UMBER"))
	cv.line(14, 8, 14, 10, c("WOOD_LO"))
	# Forge: stone ring with glowing coals.
	lump(cv, 36.0, 20.0, 8.0, 5.0, "STONE_LO", "STONE", "STONE_HI")
	cv.ellipse(36.0, 19.5, 5.0, 2.6, c("ORANGE"))
	cv.ellipse(36.0, 19.5, 3.5, 1.6, c("AMBER"))
	cv.px(35, 19, c("GOLD"))
	cv.px(37, 20, c("GOLD"))
	cv.px(34, 19, c("CREAM"))
	# Anvil on a stump.
	cv.box(31, 37, 37, 42, c("WOOD"))
	cv.hline(31, 37, 37, c("WOOD_PALE"))
	cv.vline(31, 38, 42, c("WOOD_HI"))
	cv.vline(37, 37, 42, c("WOOD_LO"))
	cv.box(29, 32, 40, 34, c("STEEL"))
	cv.hline(29, 40, 32, c("WHITE"))
	cv.hline(29, 40, 34, c("STONE"))
	cv.box(32, 35, 36, 36, c("STONE"))
	cv.px(40, 33, c("STONE"))
	# A crate and an ore pile.
	cv.box(41, 38, 46, 43, c("WOOD"))
	cv.frame_rect(41, 38, 6, 6, c("WOOD_LO"))
	cv.line(41, 38, 46, 43, c("WOOD_LO"))
	cv.hline(41, 46, 38, c("WOOD_HI"))
	for o: Vector2i in [Vector2i(24, 42), Vector2i(26, 41), Vector2i(27, 43)]:
		cv.box(o.x, o.y, o.x + 1, o.y + 1, c("STONE"))
		cv.px(o.x, o.y, c("COPPER"))
	cv.outline(c("INK"))
	shadow(cv, 25.0, 43.5, 22.0, 2.5)
	add_png("structures/smith_camp.png", cv, _dwelling_meta("smith's camp in the rocky hills: tent, forge and anvil (NPC dwelling)"))


func _farmer_homestead() -> void:
	var cv: Canvas = canvas(48, 48)
	# Plaster walls.
	cv.box(6, 25, 41, 44, c("CREAM"))
	cv.vline(6, 25, 44, c("WHITE"))
	cv.box(36, 25, 41, 44, c("PARCHMENT"))
	cv.hline(6, 41, 44, c("TAN"))
	# Timber frame.
	for x: int in [6, 23, 41]:
		cv.vline(x, 25, 44, c("WOOD_LO"))
	cv.hline(6, 41, 25, c("WOOD_LO"))
	# Red tiled roof with rows of shingles, lit on the left.
	for y: int in range(5, 27):
		var t: int = y - 5
		var x0: int = 10 - mini(t, 8)
		var x1: int = 37 + mini(t, 8)
		for x: int in range(x0, x1 + 1):
			var col: String = "RED"
			if (y - 5) % 4 == 3:
				col = "RED_LO"
			elif (y - 5) % 4 == 0 and x < 24:
				col = "RED_HI"
			if x <= x0 + 1:
				col = "RED_HI"
			if x >= x1 - 2:
				col = "RED_LO"
			if y == 26:
				col = "UMBER"
			cv.px(x, y, c(col))
	cv.hline(10, 37, 4, c("RED_HI"))
	# Door and windows.
	cv.box(26, 31, 33, 44, c("WOOD"))
	cv.vline(26, 31, 44, c("WOOD_HI"))
	cv.vline(29, 32, 44, c("WOOD_LO"))
	cv.vline(33, 31, 44, c("WOOD_LO"))
	cv.px(31, 38, c("GOLD"))
	_window(cv, 10, 30, false)
	_window(cv, 34, 29, false)
	# Hay bale and a sack.
	cv.box(1, 38, 6, 44, c("GOLD"))
	cv.hline(1, 6, 38, c("CREAM"))
	cv.vline(6, 38, 44, c("AMBER"))
	cv.hline(1, 6, 41, c("AMBER"))
	cv.box(42, 40, 46, 45, c("TAN"))
	cv.hline(43, 45, 39, c("TAN"))
	cv.vline(42, 40, 45, c("PARCHMENT"))
	cv.px(44, 38, c("WOOD_LO"))
	cv.vline(46, 40, 45, c("SAND_LO"))
	cv.outline(c("INK"))
	shadow(cv, 24.0, 46.0, 23.0, 2.0)
	add_png("structures/farmer_homestead.png", cv, _dwelling_meta("farmer's homestead on the far grassland (NPC dwelling)"))


# --- The Frozen North (SPEC 10.2) ----------------------------------------------------

## Iron lantern standing on the ground: ring handle, cap, glass with a steady flame
## (`frame` 0-2 only shifts its tip and glow), base.
func lantern_tile(frame: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Handle ring and cap.
	cv.hline(7, 8, 1, c("STONE"))
	cv.px(6, 2, c("STONE_HI"))
	cv.px(9, 2, c("STONE_LO"))
	cv.box(6, 3, 9, 3, c("STONE"))
	cv.box(5, 4, 10, 5, c("STONE"))
	cv.hline(5, 8, 4, c("STONE_HI"))
	cv.hline(6, 10, 5, c("STONE_LO"))
	# Glass and flame.
	cv.box(5, 6, 10, 11, c("AMBER"))
	cv.box(6, 6, 9, 11, c("GOLD"))
	cv.box(7, 8, 8, 10, c("CREAM"))
	cv.px([7, 8, 7][frame % 3], 7, c("CREAM"))
	cv.px([9, 6, 6][frame % 3], [9, 10, 8][frame % 3], c("CREAM"))
	cv.px(5, 6, c("CREAM"))
	# Corner bars and base.
	cv.vline(4, 6, 11, c("STONE"))
	cv.vline(11, 6, 11, c("STONE_LO"))
	cv.box(4, 12, 11, 13, c("STONE"))
	cv.hline(4, 9, 12, c("STONE_HI"))
	cv.hline(5, 11, 13, c("STONE_LO"))
	cv.outline(c("INK"))
	return cv


func _lantern() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(3):
		frames.append(_shadowed(lantern_tile(f), 5.5, 14.5, 1.5))
	add_png("structures/lantern.png", strip(frames), _meta("standing lantern (light source, brighter and steadier than the torch): 3-frame loop", Vector2i(16, 16), 3))


## Ice crystal column `w` px wide from row `top` (its point) down to `bottom`, outlined on
## its own: left edge at column `x` at the bottom, leaning `lean` px over its height; lit
## left facet, shaded right one.
func _crystal(cv: Canvas, x: int, w: int, top: int, bottom: int, lean: int) -> void:
	var shard: Canvas = canvas(cv.w, cv.h)
	for y: int in range(top, bottom + 1):
		var width: int = mini(w, 1 + (y - top))
		var left: int = x + (w - width) / 2 + roundi(float(lean) * float(bottom - y) / float(bottom - top))
		for i: int in range(width):
			var col: String = "SKY" if i * 2 < width else "BLUE_HI"
			if i == width - 1 and width > 2:
				col = "BLUE"
			elif i == 0 and y < top + w + 3:
				col = "WHITE"
			shard.px(left + i, y, c(col))
	shard.outline(c("INK"))
	cv.blit_image(shard.img, 0, 0)


## Hanging icicles along row `y`: [x, length] pairs.
func _icicles(cv: Canvas, y: int, spikes: Array[Vector2i]) -> void:
	for s: Vector2i in spikes:
		cv.vline(s.x, y, y + s.y - 1, c("SKY"))
		cv.px(s.x, y, c("WHITE"))
		if s.y > 2:
			cv.vline(s.x + 1, y, y + s.y - 3, c("BLUE_HI"))


func _ice_cave() -> void:
	var cv: Canvas = canvas(32, 32)
	# Crystals behind the mound.
	_crystal(cv, 3, 7, 3, 20, -1)
	_crystal(cv, 18, 8, 1, 16, 2)
	_crystal(cv, 24, 6, 8, 20, 1)
	# Blue ice mound.
	var mound: Canvas = canvas(32, 32)
	lump(mound, 12.5, 14.0, 7.0, 6.5, "BLUE", "BLUE_HI", "SKY")
	lump(mound, 20.0, 15.5, 6.5, 6.0, "BLUE", "BLUE_HI", "SKY")
	lump(mound, 16.0, 20.5, 13.5, 9.0, "BLUE", "BLUE_HI", "SKY")
	mound.outline(c("INK"))
	# Facet lines in the ice.
	mound.line(4, 21, 6, 25, c("BLUE"))
	mound.line(27, 20, 25, 24, c("WATER_DEEP"))
	mound.line(5, 20, 7, 18, c("WHITE"))
	# Snow cap with uneven tongues.
	var hang: PackedInt32Array = [2, 3, 3, 2, 1, 1, 2, 4, 4, 3, 1, 0, 1, 3, 4, 3]
	for x: int in range(3, 29):
		var top: int = -1
		for y: int in range(3, 20):
			if mound.solid(x, y) and mound.get_c(x, y) != c("INK"):
				top = y
				break
		if top < 0:
			continue
		var bottom: int = top + 2 + hang[x % hang.size()]
		for y2: int in range(top, bottom + 1):
			var col: String = "SNOW" if x < 20 else "SNOW_LO"
			if y2 == top and x < 18:
				col = "WHITE"
			elif y2 == bottom:
				col = "SNOW_LO"
			mound.px(x, y2, c(col))
	cv.blit_image(mound.img, 0, 0)
	# Cave mouth: dark arch, a darker ice rim, icicle teeth.
	cv.ellipse(16.0, 24.0, 8.0, 7.5, c("WATER_DEEP"))
	cv.ellipse(16.0, 25.0, 6.6, 6.6, c("INK"))
	cv.rect(7, 30, 18, 2, CLEAR_C)
	cv.hline(10, 22, 29, c("PURPLE_LO"))
	_icicles(cv, 18, [Vector2i(12, 5), Vector2i(15, 3), Vector2i(18, 6), Vector2i(20, 3)])
	# Cold eyes deep inside.
	cv.px(14, 25, c("SKY"))
	cv.px(17, 25, c("SKY"))
	# Snow heaped at the foot, small crystals by the entrance.
	var heaps: Canvas = canvas(32, 32)
	lump(heaps, 5.0, 28.0, 4.2, 2.4, "SNOW_LO", "SNOW", "WHITE")
	lump(heaps, 27.0, 28.2, 4.0, 2.2, "SNOW_LO", "SNOW", "WHITE")
	heaps.outline(c("INK"))
	cv.blit_image(heaps.img, 0, 0)
	cv.hline(9, 23, 30, c("INK"))
	_crystal(cv, 24, 4, 21, 29, 1)
	shadow(cv, 16.0, 30.0, 15.5, 2.0)
	add_png("structures/ice_cave.png", cv, _meta("yeti's ice cave entrance (2x2 tiles); the cave mouth is the bottom center", Vector2i(32, 32), 1, {"footprint_tiles": [2, 2], "footprint_offset_tiles": [0, 0]}))


## Log cabin under a thick snow roof (same roof, walls and door places as the hermit's):
## dark boards and icicles under the eaves, warm windows, antlers over the door, a lit
## lantern on the wall and snow at the foot.
func _ranger_cabin() -> void:
	var cv: Canvas = canvas(48, 48)
	# Stone chimney with its own snow cap.
	cv.box(9, 2, 14, 14, c("STONE"))
	cv.vline(9, 2, 14, c("STONE_HI"))
	cv.vline(14, 2, 14, c("STONE_LO"))
	for y: int in [6, 9]:
		cv.hline(10, 13, y, c("STONE_LO"))
	cv.box(8, 1, 15, 2, c("SNOW"))
	cv.hline(8, 12, 1, c("WHITE"))
	cv.hline(11, 15, 3, c("SNOW_LO"))
	# Log walls, darker than the hermit's.
	for y: int in range(24, 45):
		cv.hline(5, 42, y, c(["WOOD", "WOOD_LO", "UMBER"][(y - 24) % 3]))
	cv.vline(5, 24, 44, c("WOOD_HI"))
	# Roof boards seen under the snow.
	for y: int in range(20, 27):
		cv.hline(2, 45, y, c("CLOAK" if y % 3 != 2 else "CLOAK_LO"))
	cv.hline(2, 45, 26, c("CLOAK_LO"))
	# Snow blanket: ridge at the top, soft lit left, shaded right, uneven lower edge.
	var hang: PackedInt32Array = [0, 1, 2, 2, 1, 0, 0, 1, 1, 2, 3, 3, 2, 1, 1, 0]
	for y: int in range(5, 26):
		var t: int = y - 5
		var x0: int = 9 - mini(t, 7)
		var x1: int = 38 + mini(t, 7)
		for x: int in range(x0, x1 + 1):
			var edge: int = 20 + hang[(x * 5 / 7) % hang.size()]
			if y > edge:
				continue
			var col: String = "SNOW"
			if x >= x1 - 5 + (y % 5) / 2 or y >= edge - 1:
				col = "SNOW_LO"
			if t <= 1 and x < 34 or x <= x0 + 1:
				col = "WHITE"
			cv.px(x, y, c(col))
	# Two soft folds in the blanket.
	cv.line(12, 12, 20, 13, c("SNOW_LO"))
	cv.line(21, 13, 25, 12, c("SNOW_LO"))
	cv.line(27, 16, 35, 17, c("SNOW_LO"))
	_icicles(cv, 27, [Vector2i(4, 3), Vector2i(7, 4), Vector2i(16, 3), Vector2i(30, 4), Vector2i(41, 3), Vector2i(44, 4)])
	# Door and windows.
	cv.box(20, 31, 27, 44, c("UMBER"))
	cv.box(21, 32, 26, 44, c("WOOD"))
	cv.vline(21, 32, 44, c("WOOD_HI"))
	cv.vline(23, 32, 44, c("WOOD_LO"))
	cv.vline(26, 32, 44, c("WOOD_LO"))
	cv.px(25, 38, c("GOLD"))
	_window(cv, 8, 31, true)
	_window(cv, 33, 31, true)
	for wx: int in [8, 33]:
		cv.hline(wx, wx + 6, 37, c("SNOW"))
	# Antlers over the door.
	cv.stamp(PackedStringArray(["p..p..p..p", "pp.p..p.pp", ".ppptpppp.", "...pttp..."]), 19, 27, legend({"p": "PARCHMENT", "t": "TAN"}))
	# Lantern on the wall right of the door.
	cv.box(29, 34, 30, 34, c("STONE"))
	cv.box(29, 35, 30, 37, c("GOLD"))
	cv.px(29, 35, c("CREAM"))
	cv.hline(29, 30, 38, c("STONE_LO"))
	# Log ends at the corners.
	for y: int in range(28, 44, 3):
		cv.box(4, y, 5, y + 1, c("WOOD_PALE"))
		cv.px(5, y + 1, c("WOOD_HI"))
		cv.box(42, y, 43, y + 1, c("WOOD_HI"))
		cv.px(43, y + 1, c("WOOD"))
	# Doorstep, split firewood and snow heaped against the walls.
	cv.box(19, 45, 28, 46, c("STONE"))
	cv.hline(19, 28, 45, c("STONE_HI"))
	for lp: Vector2i in [Vector2i(33, 41), Vector2i(36, 41), Vector2i(39, 41)]:
		cv.box(lp.x, lp.y, lp.x + 2, lp.y + 2, c("WOOD"))
		cv.px(lp.x + 1, lp.y + 1, c("WOOD_PALE"))
		cv.hline(lp.x, lp.x + 2, lp.y - 1, c("SNOW"))
	lump(cv, 8.0, 45.0, 6.5, 2.4, "SNOW_LO", "SNOW", "WHITE")
	lump(cv, 14.5, 45.6, 4.0, 1.6, "SNOW_LO", "SNOW", "WHITE")
	lump(cv, 39.0, 45.4, 6.5, 2.0, "SNOW_LO", "SNOW", "WHITE")
	cv.outline(c("INK"))
	shadow(cv, 24.0, 46.0, 22.0, 2.0)
	add_png("structures/ranger_cabin.png", cv, _dwelling_meta("Ranger's snowed-in cabin in the far north (NPC dwelling)"))


func _dwelling_meta(purpose: String) -> Dictionary:
	return {
		"purpose": purpose,
		"cell": [48, 48],
		"anchor": [24, 47],
		"footprint_tiles": [3, 2],
		"footprint_offset_tiles": [0, 1],
		"door_tile": [1, 2],
		"note": "3x3 tile sprite; the bottom 3x2 tiles block movement, the top row is roof overhang; door_tile is where the NPC/entrance is (tile coords within the sprite)",
	}
