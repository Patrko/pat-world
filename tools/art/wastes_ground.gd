extends "res://tools/art/art_module.gd"
## Ground materials of the Ember Wastes (SPEC 11.6) for the terrain atlas; terrain.gd packs
## them (atlas rows, transitions). Same rules as the other terrain (SPEC 9.2): flat fills,
## clean 1 px marks, rare details.
## - Ash: warm grey with low drifts, wind ripples, dry cracks that glow here and there, small
##   bones and embers: one seamless block like the snow pattern.
## - Basalt: the tops of dark stone columns, fitted like a honeycomb, a few of them standing
##   a little higher or lower; thin glowing seams in some joints. Also a seamless block.
## - Lava: orange with slow dark skins and bright veins, 16x16 with 4 frames.

const T: int = 16
const LAVA_FRAMES: int = 4
const LAVA_VARIANTS: int = 6
const ASH_SALT: int = 409
const BASALT_SALT: int = 457
## Details of the ash pattern: [kind, how many, reach around its centre in px], the largest
## first; they keep ASH_GAP px apart.
const ASH_DETAILS: Array[Array] = [
	["scorch", 5, 24.0], ["crack", 5, 12.0], ["drift", 13, 12.0], ["ripple", 11, 8.0], ["bone", 4, 7.0], ["skull", 2, 5.0], ["ember", 12, 3.0], ["pebble", 8, 3.0],
]
const ASH_GAP: float = 7.0
## Basalt columns: grid step in px (they must divide the block), how far a centre strays.
const COLUMN: Vector2i = Vector2i(16, 12)
const COLUMN_JITTER: float = 3.4
## Columns show in patches where a slow field is above this (-1..1); smooth rock between.
const COLUMN_FIELD: float = -0.12
## Share of joints left out (columns grown together) and of joints that glow.
const BASALT_OPEN: float = 0.1
const BASALT_HOT: float = 0.055

const RIPPLES: Array[PackedStringArray] = [
	["..hhhhh........", "hhlllllhh..hhhh", "ll.....llllllll"],
	["hhhhh....", "llllhhh..", "....lllll"],
	[".hhhhh....", "hllllhhh..", "l....lllll"],
]
const CRACKS: Array[PackedStringArray] = [
	["......................c...", "..c..................c....", "...cc.....cc........c.....", ".....eoeec..cc..c..cc.....", ".........c....eoooec......",
		"........c......e....cc....", ".......c......c.......c..", ".............c............"],
	["...c....................", "....c.........c.........", ".....ccc....cc.ccc......", "........eooe......cc...c", ".........e..........ccc.",
		"........c...............", ".......cc...............", "......c................."],
]
## Bones: a rib cage half sunk in the ash, a loose bone, a small horned skull.
const BONES: Array[PackedStringArray] = [
	["w..w..w....", ".w..w..w...", ".b..b..b..w", "bbbbbbbbbbb", ".s.ss.s.ss."],
	["w.....w", "bwwwwwb", "b.sss.b"],
]
const SKULL: PackedStringArray = ["w....w", "bwwwwb", ".wkwk.", ".bwwb.", "..bs.."]

## Lava marks per variant: [x, y, rows]; m, l dark skin, o warmer orange, h, p, q veins.
const SKIN_A: PackedStringArray = ["....mmmmm....", ".mmmllllmmmm.", "mlllllllllllm", "mmllllmmllllm", ".hmmmmhhmmmmh", "..hhhh..hhhh."]
const SKIN_B: PackedStringArray = ["..mmmm...", ".mllllmm.", "mmlllllmm", ".hmmllmh.", "...hmmh..", "....hh..."]
const SKIN_C: PackedStringArray = [".mmm.", "mmllm", ".hmmh", "..hh."]
const VEIN_A: PackedStringArray = ["h..........", ".hh....hh..", "...hpph..hh", "......h....", "......qh..."]
const VEIN_B: PackedStringArray = ["....hh.", ".hpp..h", "h......"]
const VEIN_C: PackedStringArray = ["hh....", "..qqh.", ".....h"]
const VEIN_D: PackedStringArray = ["oo...", "..ooo"]
const LAVA_MARKS: Array[Array] = [
	[[2, 3, VEIN_C], [8, 10, VEIN_D]],
	[[1, 1, SKIN_A], [7, 10, VEIN_B]],
	[[2, 8, VEIN_A], [8, 2, SKIN_B]],
	[[2, 9, SKIN_B], [6, 3, VEIN_A]],
	[[4, 6, VEIN_B]],
	[[1, 11, VEIN_C]],
]
const LAVA_BUBBLE: Array[PackedStringArray] = [
	["..", "pp"],
	[".pp.", "phhp", "dhhd", ".dd."],
	[".ppp.", "phwhp", "phhhd", ".ddd."],
	["p...p", ".....", "d...d"],
]


## Position of block pixel (x, y): wraps like the tiles do, each repeat of the block below
## shifted by `shift` tiles.
static func wrap_at(x: int, y: int, tiles: Vector2i, shift: int) -> Vector2i:
	var h: int = tiles.y * T
	return Vector2i(posmod(x - floori(float(y) / float(h)) * shift * T, tiles.x * T), posmod(y, h))


static func _wraps(tiles: Vector2i, shift: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for n: int in range(-1, 2):
		for m: int in range(-2, 3):
			out.append(Vector2((m * tiles.x + n * shift) * T, n * tiles.y * T))
	return out


# --- Ash ---------------------------------------------------------------------------

func ash_pattern(tiles: Vector2i, shift: int) -> Canvas:
	var out: Canvas = canvas(tiles.x * T, tiles.y * T)
	out.img.fill(c("CINDER"))
	var wraps: Array[Vector2] = _wraps(tiles, shift)
	var taken: Array[Vector3] = []
	var k: int = 0
	for kind: Array in ASH_DETAILS:
		var left: int = kind[1]
		var reach: float = kind[2]
		for _try: int in range(6000):
			if left == 0:
				break
			k += 1
			var p: Vector2 = Vector2(floorf(Canvas.hash01(k, 1, ASH_SALT) * float(out.w)), floorf(Canvas.hash01(k, 2, ASH_SALT) * float(out.h)))
			var free: bool = true
			for q: Vector3 in taken:
				for wrap: Vector2 in wraps:
					if p.distance_to(Vector2(q.x, q.y) + wrap) < reach + q.z + ASH_GAP:
						free = false
			if not free:
				continue
			taken.append(Vector3(p.x, p.y, reach))
			left -= 1
			var art: Canvas = _ash_detail(str(kind[0]), k)
			for y: int in range(art.h):
				for x: int in range(art.w):
					if art.solid(x, y):
						var at: Vector2i = wrap_at(int(p.x) + x - art.w / 2, int(p.y) + y - art.h / 2, tiles, shift)
						out.px(at.x, at.y, art.get_c(x, y))
		if left > 0:
			errors.append("no room for %d ash %ss" % [left, kind[0]])
	return out


## One detail in a box around its centre: 32x16, scorched ground 80x40.
func _ash_detail(kind: String, k: int) -> Canvas:
	var art: Canvas = canvas(80, 40) if kind == "scorch" else canvas(32, 16)
	match kind:
		"scorch":
			for i: int in range(4):
				var off: Vector2 = Vector2(Canvas.hash01(k, 11 + i, ASH_SALT) - 0.5, Canvas.hash01(k, 21 + i, ASH_SALT) - 0.5) * Vector2(34.0, 14.0)
				art.ellipse(40.0 + off.x, 20.0 + off.y, 10.0 + 9.0 * Canvas.hash01(k, 31 + i, ASH_SALT), 5.0 + 4.0 * Canvas.hash01(k, 41 + i, ASH_SALT), c("CINDER_MID"))
		"drift":
			var rx: float = 6.0 + 4.5 * Canvas.hash01(k, 3, ASH_SALT)
			_drift(art, 15.0, 8.0, rx, rx * 0.36)
			if k % 2 == 0:
				_drift(art, 15.0 + rx * 0.8, 10.0, rx * 0.6, rx * 0.24)
		"ripple":
			var rows: PackedStringArray = RIPPLES[k % RIPPLES.size()]
			art.stamp(rows, 16 - rows[0].length() / 2, 7, legend({"h": "CINDER_HI", "l": "CINDER_LO"}))
		"crack":
			var crack: PackedStringArray = CRACKS[k % CRACKS.size()]
			art.stamp(crack, 3, 4, legend({"c": "ASH", "e": "EMBER_LO", "o": "EMBER"}), k % 3 == 0)
		"bone":
			var bone: PackedStringArray = BONES[k % BONES.size()]
			art.stamp(bone, 16 - bone[0].length() / 2, 6, legend({"w": "CREAM", "b": "TAN", "s": "CINDER_LO"}))
		"skull":
			art.stamp(SKULL, 13, 6, legend({"w": "CREAM", "b": "TAN", "k": "INK", "s": "CINDER_LO"}))
		"ember":
			art.px(16, 8, c("EMBER_HI"))
			art.px(17, 8, c("EMBER"))
			art.px(16, 9, c("EMBER_LO"))
		"pebble":
			art.hline(15, 16 + k % 2, 8, c("CINDER_HI"))
			art.hline(15, 16 + k % 2, 9, c("ASH"))
	return art


## A low mound: lit from the top-left, its shade on the lower right.
func _drift(art: Canvas, cx: float, cy: float, rx: float, ry: float) -> void:
	for y: int in range(art.h):
		for x: int in range(art.w):
			if not Canvas.in_ellipse(x, y, cx, cy, rx, ry):
				continue
			var col: String = "CINDER"
			if not Canvas.in_ellipse(x, y, cx - 1.4, cy - 1.1, rx, ry):
				col = "CINDER_LO"
			elif not Canvas.in_ellipse(x, y, cx + 1.0, cy + 0.9, rx, ry):
				col = "CINDER_HI"
			art.px(x, y, c(col))


## Details of ash base tile `variant` (used next to borders).
func ash_details(tile: Canvas, variant: int) -> void:
	match variant:
		1:
			tile.stamp(RIPPLES[1], 3, 6, legend({"h": "CINDER_HI", "l": "CINDER_LO"}))
		2:
			tile.px(9, 6, c("EMBER_HI"))
			tile.px(10, 6, c("EMBER"))
			tile.px(9, 7, c("EMBER_LO"))


# --- Basalt ------------------------------------------------------------------------

func basalt_pattern(tiles: Vector2i, shift: int) -> Canvas:
	var out: Canvas = canvas(tiles.x * T, tiles.y * T)
	var cols: int = out.w / COLUMN.x
	var rows: int = out.h / COLUMN.y
	var owner: PackedInt32Array = PackedInt32Array()
	owner.resize(out.w * out.h)
	for y: int in range(out.h):
		for x: int in range(out.w):
			var gy: int = floori(float(y) / float(COLUMN.y))
			var best: float = INF
			for j: int in range(gy - 1, gy + 3):
				var half: int = (posmod(j, 2) * COLUMN.x) / 2
				var gx: int = floori(float(x - half) / float(COLUMN.x))
				for i: int in range(gx - 1, gx + 3):
					# The block below is shifted: so is the grid it repeats.
					var cell: Vector2i = wrap_at(i * COLUMN.x + half, j * COLUMN.y, tiles, shift)
					var id: int = cell.y / COLUMN.y * cols + (cell.x - posmod(j, 2) * COLUMN.x / 2) / COLUMN.x
					var at: Vector2 = Vector2(i * COLUMN.x + half, j * COLUMN.y) \
							+ (Vector2(Canvas.hash01(id, 1, BASALT_SALT), Canvas.hash01(id, 2, BASALT_SALT)) - Vector2(0.5, 0.5)) * 2.0 * COLUMN_JITTER
					var d: float = Vector2(float(x) - at.x, (float(y) - at.y) * 1.25).length_squared()
					if d < best:
						best = d
						owner[y * out.w + x] = id
	assert(rows % 2 == 0)
	var fills: PackedStringArray = ["ASH", "ASH", "ASH", "BASALT_HI", "ASH", "BASALT_LO", "ASH", "ASH"]
	for y: int in range(out.h):
		for x: int in range(out.w):
			var me: int = owner[y * out.w + x]
			var fill: String = fills[int(Canvas.hash01(me, 3, BASALT_SALT) * float(fills.size()))] if _column_field(me, cols, rows) > COLUMN_FIELD + 0.15 else "ASH"
			var joint: int = -1
			for n: Vector2i in [Vector2i(x + 1, y), Vector2i(x, y + 1)]:
				var q: Vector2i = wrap_at(n.x, n.y, tiles, shift)
				var other: int = owner[q.y * out.w + q.x]
				if other != me:
					joint = maxi(joint, _joint(me, other, cols, rows))
			var col: String = fill
			if joint >= 0:
				col = ["", "ASH_LO", "EMBER_LO"][joint]
			else:
				# The rim of a column that faces the light.
				var up: Vector2i = wrap_at(x, y - 1, tiles, shift)
				var left: Vector2i = wrap_at(x - 1, y, tiles, shift)
				for q2: Vector2i in [up, left]:
					var other2: int = owner[q2.y * out.w + q2.x]
					if other2 != me and _joint(me, other2, cols, rows) > 0 and Canvas.hash01(me, 4, BASALT_SALT) < 0.5:
						col = "ASH_HI"
			if col == "":
				col = fill
			out.px(x, y, c(col))
	return out


## What lies between two columns: 0 nothing, 1 a dark joint, 2 a glowing one.
func _joint(a: int, b: int, cols: int, rows: int) -> int:
	if minf(_column_field(a, cols, rows), _column_field(b, cols, rows)) < COLUMN_FIELD:
		return 0
	var r: float = Canvas.hash01(mini(a, b), maxi(a, b), BASALT_SALT + 5)
	if r < BASALT_OPEN:
		return 0
	return 2 if r > 1.0 - BASALT_HOT else 1


## Slow wave over the columns (by their grid place, so it wraps with the block).
func _column_field(id: int, cols: int, rows: int) -> float:
	var u: float = TAU * (float(id % cols) + 0.5) / float(cols)
	var v: float = TAU * float(id / cols) / float(rows)
	return 0.5 * sin(2.0 * u + v + 1.0) + 0.4 * sin(2.0 * v - 2.0 * u + 0.6) + 0.3 * sin(4.0 * u + 3.0 * v) + 0.25 * (Canvas.hash01(id, 9, BASALT_SALT) - 0.5)


func basalt_details(tile: Canvas, variant: int) -> void:
	if variant == 1:
		tile.line(3, 9, 7, 7, c("ASH_LO"))
		tile.line(7, 7, 12, 9, c("ASH_LO"))
		tile.line(4, 9, 7, 8, c("ASH_HI"))


# --- Lava --------------------------------------------------------------------------

## Marks of lava base tile `variant` in `frame`: dark skins, bright veins, a bubble. They
## drift in a small circle and the veins pulse; nothing touches the tile's edge, so all
## variants mix. The body colour is flat (terrain.gd), as on the water.
func lava_details(tile: Canvas, variant: int, frame: int) -> void:
	var pulse: bool = frame % 2 == 1
	var marks: Dictionary[String, Color] = legend({"m": "EMBER_MID", "l": "EMBER_LO", "o": "EMBER_WARM",
			"h": "EMBER_HI", "p": "EMBER_HI" if pulse else "EMBER_PALE", "q": "EMBER_PALE" if pulse else "EMBER_HI"})
	for i: int in range(LAVA_MARKS[variant].size()):
		var mark: Array = LAVA_MARKS[variant][i]
		var rows: PackedStringArray = mark[2]
		var step: int = (frame + i * 2) % LAVA_FRAMES
		tile.stamp(rows, int(mark[0]) + [0, 1, 1, 0][step], int(mark[1]) + [0, 0, 1, 1][step], marks)
	if variant == LAVA_VARIANTS - 1:
		var rows2: PackedStringArray = LAVA_BUBBLE[frame]
		tile.stamp(rows2, 9 - rows2[0].length() / 2, 8 - rows2.size() / 2, legend({"p": "EMBER_PALE", "h": "EMBER_HI", "w": "WHITE", "d": "EMBER_LO"}))
