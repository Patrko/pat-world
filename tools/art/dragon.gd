extends "res://tools/art/wastes_creatures.gd"
## The dragon, boss of the Ember Wastes (SPEC 11.6): chars/dragon, 48x48 cells. The baby
## dragon grown up: deep ember red with scorched patches on back, wing arms and legs, a belly
## of dark plates with embers glowing in the cracks between them, cream horns, claws and back
## spikes, wings whose edges glow, the same spade of horn at the end of its tail. The action names are the
## attack ids of its data (claw, tail, breath, shockwave, fireball); each starts with the
## wind-up pose. In the air (takeoff, fly, fireball, land) the body stays in the middle of
## the cell: lift the sprite in the view and put fx/dragon_shadow under it.

const SIZE: int = 48
const DRAGON: Array[Array] = [["idle", 2], ["walk", 4], ["claw", 4], ["tail", 4], ["breath", 4], ["takeoff", 3], ["fly", 4],
	["fireball", 2], ["land", 3], ["summon", 3], ["hurt", 1], ["death", 4]]
const ALIASES: Dictionary = {"attack_a": "claw", "attack_b": "tail", "shockwave": "land", "roar": "summon"}
const SKIN: Dictionary[String, String] = {"w": "CREAM", "t": "TAN", "e": "EMBER_DARK", "E": "EMBER_DEEP", "H": "EMBER_MID", "h": "EMBER_LO", "m": "EMBER_DARK",
	"l": "EMBER_DEEP", "k": "INK", "y": "GOLD", "Y": "EMBER_PALE", "W": "WHITE", "f": "EMBER_HI", "F": "EMBER_PALE", "o": "EMBER"}

## Left half of the head seen from the front, 11 px; the right half is its mirror image one
## shade darker.
const HEAD_FRONT: PackedStringArray = [
	"ww.........",
	".wwt.......",
	".wwwt......",
	"..wwwt.....",
	"..wwwwt....",
	"...wwwwt..t",
	"....wwwtHtw",
	".e...HHHHhh",
	".ee.HHHhhhh",
	"..eeHHhhhhh",
	"...eHkkhhhh",
	"..eeHYkkkhh",
	"...ehYYYkkh",
	"....hyyYYhh",
	"....mhyyhhh",
	"....hHHhhhh",
	"....HHhhhhH",
	"....HhhkkhH",
	"....hhhhkhh",
	"....kWkkkkW",
	"....mWmWkkk",
	".....mmmmmm",
]
const HEAD_SIDE: PackedStringArray = [
	"...................ww.",
	"................wwwt..",
	".............wwwwwt...",
	"...........wwwwwtt....",
	"........twwwwwtt......",
	".......HHHwwtt...wwt..",
	"..H...HHHHHhhwwwwwt...",
	".HHH.HkkkhhhhhwwtteE..",
	"HHhhHHhYYkkhhhhhmeeE..",
	"HhhhhhhYYkYhhhhhmee...",
	"HkkhhhhhyyyhhhhmmE....",
	"hhhhhhhhhhhhhhhmme....",
	"hWhhWhhWhhhhhhmmm.....",
	".kkkkkkkkkhhhmmmm.....",
	"..WmmWmmmmmhmmml......",
	"...mmmmmmmmmmml.......",
	".....mmmmmmmll........",
]
const HEAD_BACK: PackedStringArray = [
	"ww.........",
	".wwt.......",
	".wwwt......",
	"..wwwt.....",
	"..wwwwt....",
	"...wwwwt..t",
	"....wwwtHtw",
	".e...HHHHhw",
	".ee.HHHhhht",
	"..eeHHhhhhh",
	"...eHhhhhht",
	"..eeHhhhhtw",
	"...ehhhhhhw",
	"....hhhhhht",
	"....mhhhhhh",
	"....mmhhhht",
	".....mmhhtw",
	"......mmmhw",
	"........mmt",
]
## Spade of the tail, 7x7, pointing up and pointing up and to the left.
const SPADE_UP: PackedStringArray = [
	"...#...",
	"..###..",
	"..###..",
	".#####.",
	"#######",
	"##.#.##",
	"...#...",
]
const SPADE_UP_LEFT: PackedStringArray = [
	"##.....",
	"####...",
	"#####.#",
	".#####.",
	".####..",
	"..##.#.",
	"..#...#",
]
## Rows 15 up of the front head and rows 12 up of the side head with the jaws open.
const MAW_FRONT: PackedStringArray = [
	"....hHHhhhh",
	"....HHhkkhH",
	"....hhhhkhh",
	"....kWkkWkk",
	"....koffFFF",
	"....kofFFFF",
	"....kooffFF",
	"....mWkoooo",
	".....mmWkkW",
	"......mmmmm",
]
const MAW_SIDE: PackedStringArray = [
	"hWhhWhhWhhhhhhmmm.....",
	".WkkWkkWkkhhhmmmm.....",
	"..FFFFfffokhhmmm......",
	"..FFFffookkhmmml......",
	"..WFfWokkWkmmmml......",
	"..mWkmWkmWmmmml.......",
	"...mmmmmmmmmml........",
	".....mmmmmmll.........",
]


func build() -> void:
	_four_way("dragon", Vector2i(SIZE, SIZE), DRAGON, _dragon_frame,
			"dragon boss (dragon nest): breath = wind-up, two holding frames, closing; land = coming down (wind-up of the shock wave), impact, up again; death ends in embers",
			ALIASES)
	_flight_shadow()


## by: body down; hx, hy: head moved; mouth shut / glow / open; eyes angry / shut / hurt;
## wing, tail, arms, legs: names of the poses below; hot: the belly blazes; flat: lying.
func _dragon_pose(action: String, f: int) -> Dictionary:
	var p: Dictionary = {"by": 0, "hx": 0, "hy": 0, "mouth": "shut", "eyes": "angry", "wing": "fold", "tail": "rest", "arms": "down", "legs": 0,
			"hot": false, "air": false, "flat": false, "gone": 0.0}
	match action:
		"idle":
			p["by"] = f
			p["hy"] = f
			p["wing"] = ["fold", "fold_low"][f]
			p["tail"] = ["rest", "rest_up"][f]
		"walk":
			p["by"] = [0, 1, 0, 1][f]
			p["hy"] = [0, 1, 0, 1][f]
			p["legs"] = [2, 0, -2, 0][f]
			p["wing"] = ["fold", "fold_low", "fold", "fold_low"][f]
			p["tail"] = ["rest", "rest_up", "rest", "rest_low"][f]
		"claw":
			p["arms"] = ["raise", "strike", "through", "down"][f]
			p["by"] = [0, 2, 2, 1][f]
			p["hx"] = [2, -2, -1, 0][f]
			p["hy"] = [-1, 3, 2, 1][f]
			p["mouth"] = ["open", "open", "shut", "shut"][f]
			p["wing"] = ["half", "spread", "half", "fold"][f]
		"tail":
			p["tail"] = ["high", "sweep_a", "sweep_b", "rest_low"][f]
			p["by"] = [2, 1, 1, 0][f]
			p["hy"] = [2, 0, 0, 0][f]
			p["hx"] = [-1, 1, 2, 0][f]
			p["mouth"] = ["shut", "open", "open", "shut"][f]
			p["wing"] = ["half", "spread", "spread", "fold"][f]
		"breath":
			p["mouth"] = ["glow", "open", "open", "shut"][f]
			p["hot"] = f < 3
			p["by"] = [-1, 2, 2, 1][f]
			p["hy"] = [-2, 4, 5, 1][f]
			p["hx"] = [3, -2, -2, 0][f]
			p["wing"] = ["up", "spread", "half", "fold"][f]
			p["tail"] = ["rest_up", "rest", "rest_low", "rest"][f]
		"takeoff":
			p["by"] = [3, -1, -2][f]
			p["hy"] = [4, -1, -2][f]
			p["wing"] = ["up", "down", "up"][f]
			p["air"] = f > 0
			p["legs"] = 0
			p["tail"] = ["rest_low", "hang", "hang"][f]
		"fly":
			p["air"] = true
			p["wing"] = ["up", "spread", "down", "spread"][f]
			p["by"] = [-1, -2, -3, -2][f]
			p["hy"] = [-1, -2, -3, -2][f]
			p["tail"] = ["hang", "hang", "hang_b", "hang_b"][f]
		"fireball":
			p["air"] = true
			p["hot"] = true
			p["mouth"] = ["glow", "open"][f]
			p["wing"] = ["up", "down"][f]
			p["by"] = [-1, -2][f]
			p["hy"] = [-4, 2][f]
			p["hx"] = [3, -2][f]
			p["tail"] = "hang"
		"land":
			p["wing"] = ["up", "low", "half"][f]
			p["air"] = f == 0
			p["by"] = [-2, 5, 2][f]
			p["hy"] = [-1, 8, 3][f]
			p["mouth"] = ["open", "open", "shut"][f]
			p["arms"] = ["reach", "stamp", "down"][f]
			p["tail"] = ["hang", "high", "rest"][f]
		"summon":
			p["by"] = [2, 0, 0][f]
			p["hy"] = [4, -2, -3][f]
			p["hx"] = [-1, 3, 3][f]
			p["mouth"] = ["shut", "open", "open"][f]
			p["wing"] = ["fold_low", "up", "spread"][f]
			p["tail"] = ["rest_low", "rest_up", "high"][f]
			p["hot"] = f > 0
		"hurt":
			p["hx"] = 3
			p["hy"] = -1
			p["mouth"] = "open"
			p["eyes"] = "hurt"
			p["wing"] = "half"
			p["tail"] = "high"
		"death":
			p["by"] = [2, 6, 8, 8][f]
			p["hy"] = [4, 12, 18, 18][f]
			p["hx"] = [2, 0, 0, 0][f]
			p["eyes"] = ["hurt", "shut", "shut", "shut"][f]
			p["mouth"] = ["open", "shut", "shut", "shut"][f]
			p["wing"] = ["half", "low", "low", "low"][f]
			p["tail"] = "rest_low"
			p["flat"] = f > 1
			p["gone"] = [0.0, 0.0, 0.0, 0.6][f]
	return p


func _dragon_frame(dir: int, action: String, f: int) -> Canvas:
	var p: Dictionary = _dragon_pose(action, f)
	var cv: Canvas = canvas(SIZE, SIZE)
	match dir:
		0:
			_dragon_front(cv, p)
		1:
			_dragon_side(cv, p)
		_:
			_dragon_back(cv, p)
	cv.outline(c("INK"))
	if str(p["tail"]).begins_with("sweep") and not (dir == 3 and p["tail"] == "sweep_a"):
		_tail_streak(cv, [_tail_front(p["tail"]), _tail_side(p["tail"]), _tail_side(p["tail"]), _tail_back(p["tail"])][dir])
	if float(p["gone"]) > 0.0:
		return _to_embers(cv, p["gone"])
	return cv


## Burns away: `part` of the picture is left out in an ordered dither, embers rise from it.
func _to_embers(from: Canvas, part: float) -> Canvas:
	var cv: Canvas = canvas(SIZE, SIZE)
	for y: int in range(SIZE):
		for x: int in range(SIZE):
			if from.solid(x, y) and Canvas.bayer(x, y) >= part * (0.6 + 0.4 * Canvas.hash01(x / 3, y / 3, 5)):
				cv.px(x, y, from.get_c(x, y))
	for i: int in range(26):
		var x2: int = 4 + int(Canvas.hash01(i, 1, 7) * 40.0)
		var y2: int = 6 + int(Canvas.hash01(i, 2, 7) * 34.0)
		cv.px(x2, y2, c("EMBER_HI" if i % 3 else "EMBER_PALE"))
		if i % 4 == 0:
			cv.px(x2, y2 + 1, c("EMBER"))
	return cv


# --- Parts -------------------------------------------------------------------------

## A part of the dragon's skin, laid over the rest with an INK line.
func _limb(cv: Canvas, cx: float, cy: float, rx: float, ry: float, shade: bool = false) -> void:
	var part: Canvas = canvas(SIZE, SIZE)
	if shade:
		lump(part, cx, cy, rx, ry, "EMBER_DEEP", "EMBER_DARK", "EMBER_LO")
	else:
		lump(part, cx, cy, rx, ry, "EMBER_DARK", "EMBER_LO", "EMBER_MID")
	_scorch(part, cx + rx * 0.2, cy - ry * 0.35, rx * 0.5, ry * 0.4)
	_put(cv, part)


## Scorched scales: a ragged patch burnt black-red, laid over what is there already.
func _scorch(part: Canvas, cx: float, cy: float, rx: float, ry: float) -> void:
	for y: int in range(floori(cy - ry) - 1, ceili(cy + ry) + 1):
		for x: int in range(floori(cx - rx) - 1, ceili(cx + rx) + 1):
			if not part.solid(x, y):
				continue
			var v: Vector2 = Vector2((float(x) + 0.5 - cx) / rx, (float(y) + 0.5 - cy) / ry)
			var edge: float = 0.86 + 0.24 * sin(v.angle() * 5.0 + rx)
			if v.length() <= edge * 0.72:
				part.px(x, y, c("EMBER_DEEP"))
			elif v.length() <= edge and part.get_c(x, y) != c("EMBER_DEEP"):
				part.px(x, y, c("EMBER_DARK"))


func _claws(cv: Canvas, x: int, y: int, count: int = 3) -> void:
	for i: int in range(count):
		cv.px(x + i * 2, y, c("CREAM"))
		cv.px(x + i * 2, y - 1, c("CREAM"))


## Leg from (x0, y0) to a broad foot whose sole is at `y1`, with three claws.
func _leg(cv: Canvas, x0: float, y0: float, x1: float, y1: float, shade: bool) -> void:
	var part: Canvas = canvas(SIZE, SIZE)
	var steps: int = 5
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var r: float = lerpf(3.4, 2.6, t)
		part.ellipse(lerpf(x0, x1, t), lerpf(y0, y1 - 2.5, t), r, r, c("EMBER_DARK" if shade else "EMBER_LO"))
	if not shade:
		part.line(int(x0) - 2, int(y0), int(x1) - 2, int(y1) - 4, c("EMBER_MID"))
	part.ellipse(x1 - 0.5, y1 - 1.4, 3.8, 2.4, c("EMBER_DARK" if shade else "EMBER_LO"))
	# Burnt black up to the ankle, with a ragged edge.
	for y: int in range(int(y1) - 6, int(y1) + 1):
		for x: int in range(int(x1) - 6, int(x1) + 6):
			if part.solid(x, y) and y >= int(y1) - 4 - [0, 1, 2, 0, 1][posmod(x - int(x1), 5)]:
				var lit: bool = not shade and (x <= int(x1) - 2 or not part.solid(x - 1, y - 1))
				part.px(x, y, c("EMBER_DARK" if lit else "EMBER_DEEP"))
	_claws(part, int(x1) - 3, int(y1))
	_put(cv, part)


## Wing: arm from `s` to the wrist `w`, fingers to `tips`, membrane back to `root`. The skin
## darkens toward the wrist and glows along its trailing edge.
func _wing(cv: Canvas, s: Vector2, w: Vector2, tips: Array[Vector2], root: Vector2, shade: bool) -> void:
	var edge: PackedVector2Array = PackedVector2Array([s, w])
	var ends: Array[Vector2] = []
	for tip: Vector2 in tips:
		ends.append(tip.clamp(Vector2(1, 1), Vector2(SIZE - 2, SIZE - 2)))
	tips = ends.duplicate()
	ends.append(root)
	edge.append(ends[0])
	for i: int in range(ends.size() - 1):
		var a: Vector2 = ends[i]
		var b: Vector2 = ends[i + 1]
		var pull: Vector2 = a.lerp(b, 0.5).lerp(w, 0.34)
		for k: int in range(1, 5):
			var t: float = float(k) / 4.0
			edge.append(a.lerp(pull, t).lerp(pull.lerp(b, t), t))
	var skin: Canvas = canvas(SIZE, SIZE)
	poly(skin, edge, c("EMBER_DARK"))
	var reach: float = 0.0
	for tip: Vector2 in tips:
		reach = maxf(reach, w.distance_to(tip))
	var part: Canvas = canvas(SIZE, SIZE)
	for y: int in range(SIZE):
		for x: int in range(SIZE):
			if not skin.solid(x, y):
				continue
			var at: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5)
			var d: float = w.distance_to(at) / reach
			var col: String = "EMBER_DEEP" if d < (0.7 if shade else 0.56) else "EMBER_DARK"
			# Trailing edge: open on the side away from the wrist.
			var out: Vector2 = at + (at - w).normalized() * 1.3
			if not skin.solid(floori(out.x), floori(out.y)) and s.distance_to(at) > 6.0:
				col = "EMBER" if shade else "EMBER_HI"
			part.px(x, y, c(col))
	for tip: Vector2 in tips:
		part.line(floori(w.x), floori(w.y), floori(tip.x), floori(tip.y), c("EMBER_LO" if shade else "EMBER_MID"))
		part.px(floori(tip.x), floori(tip.y), c("CREAM"))
	part.thick_line(floori(s.x), floori(s.y), floori(w.x), floori(w.y), 3, c("EMBER_DARK" if shade else "EMBER_LO"))
	part.line(floori(s.x), floori(s.y), floori(w.x), floori(w.y), c("EMBER_LO" if shade else "EMBER_MID"))
	# The arm is burnt from the elbow up.
	var elbow: Vector2 = s.lerp(w, 0.52)
	part.thick_line(floori(elbow.x), floori(elbow.y), floori(w.x), floori(w.y), 3, c("EMBER_DEEP"))
	part.line(floori(elbow.x), floori(elbow.y), floori(w.x), floori(w.y), c("EMBER_DARK"))
	_put(cv, part)
	var claw: Canvas = canvas(SIZE, SIZE)
	claw.box(floori(w.x), floori(w.y) - 2, floori(w.x) + 1, floori(w.y), c("CREAM"))
	claw.px(floori(w.x) + 1, floori(w.y), c("TAN"))
	_put(cv, claw)


## Tail along a Bezier curve, thick at the root, spikes along its upper side, a spade of horn at the end.
func _dragon_tail(cv: Canvas, pts: Array[Vector2]) -> void:
	var part: Canvas = canvas(SIZE, SIZE)
	var steps: int = 26
	var spikes: Array[Vector2] = []
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		var at: Vector2 = pts[0].bezier_interpolate(pts[1], pts[2], pts[3], t)
		var r: float = lerpf(3.9, 1.3, t)
		at.x = clampf(at.x, r + 1.0, float(SIZE) - 1.5 - r)
		at.y = minf(at.y, float(SIZE) - 1.5 - r)
		part.ellipse(at.x, at.y, r, r, c("EMBER_LO"))
		if i % 5 == 2 and i > 4:
			spikes.append(at + Vector2(0, -r - 0.6))
	var lit: Canvas = canvas(SIZE, SIZE)
	for y: int in range(SIZE):
		for x: int in range(SIZE):
			if part.solid(x, y):
				var col: String = "EMBER_LO"
				if not part.solid(x + 1, y + 1) or not part.solid(x, y + 2):
					col = "EMBER_DARK"
				elif not part.solid(x - 1, y - 1):
					col = "EMBER_MID"
				lit.px(x, y, c(col))
	for s: Vector2 in spikes:
		_scorch(lit, s.x + 0.5, s.y + 1.4, 2.4, 2.4)
	for s: Vector2 in spikes:
		lit.px(floori(s.x), floori(s.y), c("CREAM"))
		lit.px(floori(s.x), floori(s.y) + 1, c("TAN"))
	_put(cv, lit)
	_spade(cv, pts)


## The horn at the end of the tail: a spade pointing where the tail points.
func _spade(cv: Canvas, pts: Array[Vector2]) -> void:
	var at: Vector2 = pts[3]
	var turn: int = posmod(roundi((at - pts[2]).angle() / (PI / 4.0)), 8)
	var slanted: bool = turn % 2 == 1
	var rows: PackedStringArray = SPADE_UP_LEFT if slanted else SPADE_UP
	var mask: Canvas = canvas(7, 7)
	for y: int in range(7):
		for x: int in range(7):
			# Turned back to the drawn direction: up (6) or up and to the left (5).
			var from: Vector2i = Vector2i(x, y)
			for _n: int in range(posmod(turn - (5 if slanted else 6), 8) / 2):
				from = Vector2i(from.y, 6 - from.x)
			if rows[from.y][from.x] == "#":
				mask.px(x, y, c("CREAM"))
	var step: Vector2 = Vector2.from_angle(float(turn) * PI / 4.0)
	var corner: Vector2 = at + step * 2.6 - Vector2(3.0, 3.0)
	var part: Canvas = canvas(SIZE, SIZE)
	var ox: int = clampi(roundi(corner.x), 1, SIZE - 8)
	var oy: int = clampi(roundi(corner.y), 1, SIZE - 9)
	for y2: int in range(7):
		for x2: int in range(7):
			if mask.solid(x2, y2):
				var shaded: bool = not mask.solid(x2 + 1, y2) or not mask.solid(x2, y2 + 1)
				part.px(ox + x2, oy + y2, c("TAN" if shaded else "CREAM"))
	_put(cv, part)


## The blow of the tail: a short streak of embers behind the spade, along the way it came.
func _tail_streak(cv: Canvas, pts: Array[Vector2]) -> void:
	var steps: int = 40
	for i: int in range(steps + 1):
		var k: float = float(i) / float(steps)
		var t: float = 1.0 - 0.42 * k
		var at: Vector2 = pts[0].bezier_interpolate(pts[1], pts[2], pts[3], t)
		var way: Vector2 = pts[0].bezier_derivative(pts[1], pts[2], pts[3], t).normalized()
		var up: Vector2 = way.orthogonal()
		if up.y > 0.0:
			up = -up
		at += up * lerpf(5.6, 7.4, k)
		var thick: int = 1 if k > 0.45 else 2
		if k > 0.75 and i % 4 > 1:
			continue
		for j: int in range(thick):
			cv.px(floori(at.x), floori(at.y) - j, c("EMBER_PALE" if k < 0.2 else ("EMBER_HI" if k < 0.5 else "EMBER")))


## Head made of a left half (front and back view): the right half is mirrored, darker.
func _half_head(rows: PackedStringArray, x: int, y: int) -> Canvas:
	var head: Canvas = canvas(SIZE, SIZE)
	head.stamp(rows, x, y, legend(SKIN))
	var dark: Dictionary[String, String] = SKIN.duplicate()
	dark["H"] = "EMBER_LO"
	dark["w"] = "CREAM"
	dark["m"] = "EMBER_DARK"
	dark["e"] = "EMBER_DEEP"
	head.stamp(rows, x + 11, y, legend(dark), true)
	# The far cheek falls into shade.
	for row: int in range(7, rows.size()):
		for col: int in range(18, 22):
			if head.solid(x + col, y + row) and head.get_c(x + col, y + row) == c("EMBER_LO"):
				head.px(x + col, y + row, c("EMBER_DARK"))
	return head


func _with_eyes(rows: PackedStringArray, eyes: String) -> PackedStringArray:
	if eyes == "angry":
		return rows
	var out: PackedStringArray = rows.duplicate()
	for i: int in range(out.size()):
		var row: String = out[i]
		if row.contains("Y") or row.contains("y") or (row.contains("kk") and i < 13):
			if eyes == "hurt":
				row = row.replace("Y", "k").replace("y", "h")
			else:
				row = row.replace("kkk", "hhh").replace("kk", "hh").replace("k", "h").replace("YYY", "kkk").replace("YY", "kk").replace("Y", "h").replace("y", "h")
		out[i] = row
	return out


func _head(cv: Canvas, view: int, x: int, y: int, p: Dictionary) -> void:
	var mouth: String = p["mouth"]
	var rows: PackedStringArray = [HEAD_FRONT, HEAD_SIDE, HEAD_FRONT, HEAD_BACK][view]
	var eyes: String = p["eyes"]
	if view != 3 and mouth == "open":
		var cut: int = 15 if view == 0 else 12
		rows = rows.slice(0, cut)
		rows.append_array(MAW_FRONT if view == 0 else MAW_SIDE)
	if view != 3:
		var top: PackedStringArray = _with_eyes(rows.slice(0, 15 if view == 0 else 11), eyes)
		top.append_array(rows.slice(15 if view == 0 else 11))
		rows = top
	if mouth == "glow":
		# Fire shows between the teeth before it breaks out.
		var out: PackedStringArray = rows.duplicate()
		for i: int in range(13 if view == 1 else 19, out.size()):
			out[i] = out[i].replace("k", "f").replace("W", "F")
		rows = out
	var head: Canvas
	if view == 1:
		head = canvas(SIZE, SIZE)
		head.stamp(rows, x, y, legend(SKIN))
	else:
		head = _half_head(rows, x, y)
	_put(cv, head)


## The belly, rows y0..y1 around `cx`, `half` px wide on each side: dark plates that overlap
## like roof tiles, embers glowing in the bent cracks between them. `hot`: the fire shows
## through.
func _belly(cv: Canvas, cx: int, y0: int, y1: int, half: int, hot: bool) -> void:
	for y: int in range(y0, y1 + 1):
		var t: float = float(y - y0) / float(maxi(y1 - y0, 1))
		var w: int = roundi(float(half) * (0.62 + 0.38 * sin(PI * clampf(t * 1.1, 0.0, 1.0))))
		for x: int in range(cx - w, cx + w):
			var out: int = cx - 1 - x if x < cx else x - cx
			@warning_ignore("integer_division")
			var row: int = y - y0 + (out + 1) / 3
			# A plate here and there is split down to its middle.
			@warning_ignore("integer_division")
			var split: bool = x == cx + [-3, 2, -1, 3][posmod(row / 4, 4)] and row % 4 == 0
			var crack: bool = row % 4 == 3 or split
			cv.px(x, y, c(_plate(crack, out < w - 2, row % 4 == 0, hot)))


## Colour of a pixel of the belly plates: in a crack, near the middle, on a plate's lit edge.
func _plate(crack: bool, middle: bool, lit: bool, hot: bool) -> String:
	if hot:
		return ("EMBER_PALE" if middle else "EMBER_HI") if crack else ("EMBER_WARM" if middle else "EMBER")
	if crack:
		return "EMBER_HI" if middle else "EMBER"
	return "EMBER_DARK" if lit else "EMBER_DEEP"


# --- Views -------------------------------------------------------------------------

## Wing poses of the front and the back view for the wing on the screen's left:
## [shoulder, wrist, tips, root].
func _wing_front(pose: String) -> Array:
	match pose:
		"fold":
			return [Vector2(17, 27), Vector2(8, 11), [Vector2(1, 25), Vector2(2, 34), Vector2(7, 40)], Vector2(15, 37)]
		"fold_low":
			return [Vector2(17, 28), Vector2(7, 13), [Vector2(0, 27), Vector2(2, 36), Vector2(7, 41)], Vector2(15, 38)]
		"half":
			return [Vector2(17, 26), Vector2(8, 8), [Vector2(0, 18), Vector2(0, 28), Vector2(5, 36)], Vector2(15, 35)]
		"up":
			return [Vector2(18, 25), Vector2(10, 9), [Vector2(5, 0), Vector2(0, 7), Vector2(0, 18), Vector2(5, 27)], Vector2(15, 31)]
		"spread":
			return [Vector2(18, 26), Vector2(9, 14), [Vector2(0, 11), Vector2(0, 22), Vector2(3, 31), Vector2(9, 36)], Vector2(16, 34)]
		"down":
			return [Vector2(18, 25), Vector2(8, 23), [Vector2(0, 32), Vector2(3, 41), Vector2(10, 44)], Vector2(17, 35)]
		"low":
			return [Vector2(17, 32), Vector2(8, 23), [Vector2(0, 34), Vector2(0, 43), Vector2(7, 46)], Vector2(16, 42)]
	return []


func _wings_front(cv: Canvas, pose: String, by: float) -> void:
	var g: Array = _wing_front(pose)
	for side: int in [0, 1]:
		var at: Callable = func(v: Vector2) -> Vector2:
			var moved: Vector2 = v + Vector2(0, by * 0.5)
			return moved if side == 0 else Vector2(float(SIZE) - 1.0 - moved.x, moved.y)
		var tips: Array[Vector2] = []
		for t: Vector2 in g[2]:
			tips.append(at.call(t))
		_wing(cv, at.call(g[0]), at.call(g[1]), tips, at.call(g[3]), side == 1)


func _tail_front(pose: String) -> Array[Vector2]:
	match pose:
		"rest":
			return [Vector2(30, 40), Vector2(40, 46), Vector2(46, 42), Vector2(43, 34)]
		"rest_up":
			return [Vector2(30, 40), Vector2(41, 46), Vector2(47, 40), Vector2(43, 32)]
		"rest_low":
			return [Vector2(30, 40), Vector2(39, 47), Vector2(45, 44), Vector2(43, 37)]
		"high":
			return [Vector2(30, 38), Vector2(46, 46), Vector2(48, 28), Vector2(42, 20)]
		"hang":
			return [Vector2(24, 34), Vector2(26, 42), Vector2(32, 45), Vector2(37, 41)]
		"hang_b":
			return [Vector2(24, 34), Vector2(24, 43), Vector2(29, 46), Vector2(34, 43)]
		"sweep_a":
			return [Vector2(34, 34), Vector2(50, 44), Vector2(36, 46), Vector2(20, 43)]
		"sweep_b":
			return [Vector2(34, 36), Vector2(44, 48), Vector2(20, 46), Vector2(5, 40)]
	return []


func _dragon_front(cv: Canvas, p: Dictionary) -> void:
	var by: float = p["by"]
	var tail: String = p["tail"]
	var arms: String = p["arms"]
	var air: bool = p["air"]
	var flat: bool = p["flat"]
	var hot: bool = p["hot"]
	var step: int = p["legs"]
	var sweeping: bool = tail.begins_with("sweep")
	if not sweeping:
		_dragon_tail(cv, _tail_front(tail))
	_wings_front(cv, p["wing"], by)
	var sole: float = 46.0
	if air:
		# Hind legs hang, drawn up under the body.
		_leg(cv, 18.0, 36.0 + by, 17.0, 43.0 + by, false)
		_leg(cv, 30.0, 36.0 + by, 31.0, 43.0 + by, true)
	else:
		_limb(cv, 13.5, 37.5 + by * 0.5, 5.6, 6.4 - by * 0.3)
		_limb(cv, 34.5, 37.5 + by * 0.5, 5.6, 6.4 - by * 0.3, true)
		_leg(cv, 12.0, 41.0, 10.5, sole - float(maxi(0, -step)) * 0.5, false)
		_leg(cv, 36.0, 41.0, 37.5, sole - float(maxi(0, step)) * 0.5, true)
	var trunk: Canvas = canvas(SIZE, SIZE)
	if flat:
		lump(trunk, 24.0, 37.0, 12.0, 7.4, "EMBER_DARK", "EMBER_LO", "EMBER_MID")
	else:
		lump(trunk, 24.0, 31.0 + by, 10.4, 10.6, "EMBER_DARK", "EMBER_LO", "EMBER_MID")
		_belly(trunk, 24, int(27 + by), mini(int(41 + by), 44), 7, hot)
	_put(cv, trunk)
	if not flat:
		match arms:
			"raise":
				_leg(cv, 16.0, 33.0 + by, 15.0, sole, false)
			"strike":
				_leg(cv, 16.0, 33.0 + by, 14.0, sole, false)
			"through":
				_leg(cv, 16.0, 33.0 + by, 14.0, sole, false)
			"reach":
				_leg(cv, 15.0, 31.0 + by, 12.0, 39.0, false)
				_leg(cv, 33.0, 31.0 + by, 36.0, 39.0, true)
			_:
				if air:
					_leg(cv, 17.0, 32.0 + by, 19.0, 39.0 + by, false)
					_leg(cv, 31.0, 32.0 + by, 29.0, 39.0 + by, true)
				else:
					var wide: float = 2.0 if arms == "stamp" else 0.0
					_leg(cv, 15.5 - wide, 33.0 + by, 15.5 - wide, sole - float(maxi(0, step)), false)
					_leg(cv, 32.5 + wide, 33.0 + by, 32.5 + wide, sole - float(maxi(0, -step)), true)
	if sweeping:
		_dragon_tail(cv, _tail_front(tail))
	else:
		# Its tip curls round before the wing.
		_spade(cv, _tail_front(tail))
	_head(cv, 0, 13 + int(p["hx"]) / 2, mini(3 + int(p["hy"]), 25), p)
	match arms:
		"raise":
			_big_claw(cv, Vector2(34, 32 + by), Vector2(41, 13), Vector2(0, -1), true)
		"strike":
			_big_claw(cv, Vector2(34, 32 + by), Vector2(27, 40), Vector2(-0.4, 1), true)
		"through":
			_big_claw(cv, Vector2(33, 32 + by), Vector2(17, 42), Vector2(-1, 0.5), true)


## Arm with spread claws, for the blow: from the shoulder to the paw, claws toward `aim`.
func _big_claw(cv: Canvas, from: Vector2, to: Vector2, aim: Vector2, shade: bool) -> void:
	var arm: Canvas = canvas(SIZE, SIZE)
	for i: int in range(7):
		var at: Vector2 = from.lerp(to, float(i) / 6.0)
		arm.ellipse(at.x, at.y, 3.2, 3.2, c("EMBER_DARK" if shade else "EMBER_LO"))
	_put(cv, arm)
	var paw: Canvas = canvas(SIZE, SIZE)
	lump(paw, to.x, to.y, 4.6, 4.4, "EMBER_DARK", "EMBER_LO", "EMBER_MID")
	var way: Vector2 = aim.normalized()
	var side: Vector2 = way.orthogonal()
	for s: int in [-1, 0, 1]:
		var root: Vector2 = to + way * 3.6 + side * float(s) * 3.0
		var end: Vector2 = root + way * (3.4 if s == 0 else 2.6) + side * float(s) * 0.8
		paw.thick_line(floori(root.x), floori(root.y), floori(end.x), floori(end.y), 2, c("CREAM"))
		paw.px(floori(end.x), floori(end.y), c("WHITE"))
	_put(cv, paw)


func _wing_side(pose: String) -> Array:
	match pose:
		"fold":
			return [Vector2(26, 27), Vector2(29, 11), [Vector2(43, 16), Vector2(46, 25), Vector2(43, 33)], Vector2(33, 33)]
		"fold_low":
			return [Vector2(26, 28), Vector2(29, 13), [Vector2(44, 18), Vector2(46, 27), Vector2(43, 35)], Vector2(33, 34)]
		"half":
			return [Vector2(26, 27), Vector2(28, 9), [Vector2(43, 9), Vector2(47, 19), Vector2(44, 29)], Vector2(33, 32)]
		"up":
			return [Vector2(26, 26), Vector2(26, 10), [Vector2(31, 0), Vector2(41, 2), Vector2(46, 11), Vector2(45, 22)], Vector2(33, 30)]
		"spread":
			return [Vector2(26, 26), Vector2(30, 12), [Vector2(42, 5), Vector2(47, 14), Vector2(47, 24), Vector2(42, 31)], Vector2(33, 31)]
		"down":
			return [Vector2(24, 29), Vector2(20, 36), [Vector2(21, 46), Vector2(32, 47), Vector2(42, 43)], Vector2(37, 32)]
		"low":
			return [Vector2(27, 33), Vector2(30, 24), [Vector2(45, 31), Vector2(47, 39), Vector2(44, 46)], Vector2(34, 43)]
	return []


func _tail_side(pose: String) -> Array[Vector2]:
	match pose:
		"rest":
			return [Vector2(36, 37), Vector2(45, 44), Vector2(48, 40), Vector2(44, 35)]
		"rest_up":
			return [Vector2(36, 37), Vector2(45, 43), Vector2(49, 38), Vector2(44, 33)]
		"rest_low":
			return [Vector2(36, 37), Vector2(43, 45), Vector2(47, 43), Vector2(44, 38)]
		"high":
			return [Vector2(36, 37), Vector2(50, 42), Vector2(48, 24), Vector2(40, 17)]
		"hang":
			return [Vector2(36, 32), Vector2(42, 40), Vector2(49, 38), Vector2(44, 31)]
		"hang_b":
			return [Vector2(36, 32), Vector2(43, 36), Vector2(49, 33), Vector2(44, 27)]
		"sweep_a":
			return [Vector2(36, 36), Vector2(50, 46), Vector2(36, 47), Vector2(22, 43)]
		"sweep_b":
			return [Vector2(36, 36), Vector2(42, 49), Vector2(16, 47), Vector2(5, 41)]
	return []


func _wing_at(cv: Canvas, g: Array, by: float, move: Vector2, shade: bool) -> void:
	var tips: Array[Vector2] = []
	var shift: Vector2 = Vector2(0, by * 0.5) + move
	for t: Vector2 in g[2]:
		tips.append(t + shift)
	_wing(cv, g[0] + shift, g[1] + shift, tips, g[3] + shift, shade)


func _dragon_side(cv: Canvas, p: Dictionary) -> void:
	var by: float = p["by"]
	var hx: float = p["hx"]
	var tail: String = p["tail"]
	var arms: String = p["arms"]
	var air: bool = p["air"]
	var flat: bool = p["flat"]
	var hot: bool = p["hot"]
	var step: float = p["legs"]
	var wing: Array = _wing_side(p["wing"])
	var sweeping: bool = tail.begins_with("sweep")
	var sole: float = 46.0
	_wing_at(cv, wing, by, Vector2(-5, -1), true)
	if not sweeping:
		_dragon_tail(cv, _tail_side(tail))
	# Far legs.
	if air:
		_leg(cv, 31.0, 34.0 + by, 36.0, 42.0 + by, true)
		_leg(cv, 18.0, 32.0 + by, 20.0, 40.0 + by, true)
	elif not flat:
		_leg(cv, 31.0, 38.0 + by * 0.5, 30.0 - step, sole - 1.0 - maxf(0.0, -step) * 0.5, true)
		_leg(cv, 18.0, 36.0 + by * 0.5, 15.0 + step, sole - 1.0 - maxf(0.0, step) * 0.5, true)
	# Trunk, then the neck rising to the head.
	var trunk: Canvas = canvas(SIZE, SIZE)
	if flat:
		lump(trunk, 28.0, 38.0, 12.0, 7.0, "EMBER_DARK", "EMBER_LO", "EMBER_MID")
	elif air:
		lump(trunk, 28.0, 31.0 + by, 12.4, 7.0, "EMBER_DARK", "EMBER_LO", "EMBER_MID")
	else:
		lump(trunk, 28.0, 33.0 + by, 11.0, 8.2, "EMBER_DARK", "EMBER_LO", "EMBER_MID")
		for x: int in range(18, 33):
			for y: int in range(int(37 + by), int(42 + by)):
				if trunk.solid(x, y):
					trunk.px(x, y, c(_plate(x % 5 == 3 or y == int(37 + by), y > int(37 + by), y == int(38 + by), hot)))
	_put(cv, trunk)
	var head_at: Vector2 = Vector2(1.0 + hx, minf((8.0 if air else 4.0) + float(p["hy"]), 28.0))
	var throat: Vector2 = head_at + Vector2(14.0, 12.0)
	var chest: Vector2 = Vector2(20.0, 32.0 + by)
	if flat:
		chest = Vector2(20.0, 39.0)
	elif air:
		chest = Vector2(20.0, 30.0 + by)
	var neck: Canvas = canvas(SIZE, SIZE)
	for i: int in range(9):
		var t: float = float(i) / 8.0
		var at: Vector2 = chest.bezier_interpolate(chest + Vector2(-3, -6), throat + Vector2(4, 4), throat, t)
		var r: float = lerpf(6.4, 4.4, t)
		neck.ellipse(at.x, at.y, r, r, c("EMBER_LO"))
	for y2: int in range(SIZE):
		var first: int = -1
		var last: int = -1
		for x2: int in range(SIZE):
			if neck.solid(x2, y2):
				first = x2 if first < 0 else first
				last = x2
		if first >= 0 and not flat:
			# Belly plates along the front of the neck, shade along its back.
			for k: int in range(4):
				var row: int = posmod(y2 - int(by), 4)
				neck.px(first + k, y2, c(_plate(row == 3, k > 0, row == 0, hot)))
			neck.vline(last, y2, y2, c("EMBER_DEEP"))
			neck.vline(last - 1, y2, y2, c("EMBER_DEEP" if posmod(y2 - int(by), 5) < 3 else "EMBER_DARK"))
	_put(cv, neck)
	# Spikes along the back of the neck.
	if not flat:
		for i2: int in range(3):
			var on: Vector2 = chest.bezier_interpolate(chest + Vector2(-3, -6), throat + Vector2(4, 4), throat, 0.25 + 0.22 * float(i2))
			var sx: int = floori(on.x + 5.6)
			var sy: int = floori(on.y - 2.0)
			cv.hline(sx, sx + 1, sy, c("CREAM"))
			cv.px(sx, sy + 1, c("TAN"))
	# Near hind leg, near front leg.
	if air:
		_limb(cv, 35.0, 33.0 + by, 4.8, 4.6)
		_leg(cv, 35.0, 35.0 + by, 39.0, 43.0 + by, false)
		if arms == "reach":
			_leg(cv, 20.0, 33.0 + by, 15.0, 41.0 + by, false)
		else:
			_leg(cv, 20.0, 33.0 + by, 23.0, 41.0 + by, false)
	else:
		_limb(cv, 34.5, 37.0 + by * 0.5, 5.6, 5.8 - by * 0.2)
		_leg(cv, 35.0, 41.0, 34.0 + step, sole - maxf(0.0, step) * 0.5, false)
		if arms in ["down", "stamp"]:
			_leg(cv, 21.0, minf(35.0 + by, 41.0), 19.0 - step - (3.0 if arms == "stamp" or flat else 0.0), sole - maxf(0.0, -step) * 0.5, false)
	_wing_at(cv, wing, by, Vector2.ZERO, false)
	if sweeping:
		_dragon_tail(cv, _tail_side(tail))
	else:
		_spade(cv, _tail_side(tail))
	_head(cv, 1, floori(head_at.x), floori(head_at.y), p)
	match arms:
		"raise":
			_big_claw(cv, Vector2(21, 34 + by), Vector2(25, 17), Vector2(-0.6, -1), false)
		"strike":
			_big_claw(cv, Vector2(20, 35 + by), Vector2(8, 34), Vector2(-1, 0.4), false)
		"through":
			_big_claw(cv, Vector2(20, 36 + by), Vector2(10, 41), Vector2(-1, 0.8), false)


func _tail_back(pose: String) -> Array[Vector2]:
	match pose:
		"rest":
			return [Vector2(24, 36), Vector2(24, 45), Vector2(34, 46), Vector2(40, 41)]
		"rest_up":
			return [Vector2(24, 36), Vector2(24, 45), Vector2(35, 46), Vector2(41, 39)]
		"rest_low":
			return [Vector2(24, 36), Vector2(23, 45), Vector2(32, 47), Vector2(39, 43)]
		"high":
			return [Vector2(24, 36), Vector2(34, 46), Vector2(46, 38), Vector2(42, 24)]
		"hang":
			return [Vector2(24, 34), Vector2(24, 41), Vector2(27, 44), Vector2(32, 43)]
		"hang_b":
			return [Vector2(24, 34), Vector2(24, 42), Vector2(22, 45), Vector2(17, 44)]
		"sweep_a":
			return [Vector2(24, 35), Vector2(34, 46), Vector2(44, 40), Vector2(42, 28)]
		"sweep_b":
			return [Vector2(24, 35), Vector2(24, 47), Vector2(10, 46), Vector2(5, 36)]
	return []


func _dragon_back(cv: Canvas, p: Dictionary) -> void:
	var by: float = p["by"]
	var arms: String = p["arms"]
	var air: bool = p["air"]
	var flat: bool = p["flat"]
	var step: int = p["legs"]
	var sole: float = 46.0
	var tail: String = p["tail"]
	match arms:
		"raise":
			_big_claw(cv, Vector2(33, 30 + by), Vector2(41, 13), Vector2(0, -1), true)
		"strike", "through":
			_big_claw(cv, Vector2(32, 28 + by), Vector2(36 if arms == "strike" else 30, 7), Vector2(-0.4, -1), true)
	if not air and not flat:
		_leg(cv, 15.0, 34.0 + by, 14.0, 42.0, false)
		_leg(cv, 33.0, 34.0 + by, 34.0, 42.0, true)
	# Head first: it is the farthest away.
	var head_y: int = 3 + int(p["hy"])
	if arms == "strike" or p["mouth"] == "open":
		head_y -= 2
	_head(cv, 3, 13 + int(p["hx"]) / 2, clampi(head_y, 0, 14), p)
	if p["mouth"] == "open" and not flat:
		# Fire light on the horns' inner side: it breathes away from us.
		cv.hline(22, 25, clampi(head_y, 0, 14) + 5, c("EMBER_PALE"))
	if air:
		_leg(cv, 18.0, 36.0 + by, 17.0, 43.0 + by, false)
		_leg(cv, 30.0, 36.0 + by, 31.0, 43.0 + by, true)
	var trunk: Canvas = canvas(SIZE, SIZE)
	if flat:
		lump(trunk, 24.0, 36.0, 12.0, 8.0, "EMBER_DARK", "EMBER_LO", "EMBER_MID")
	else:
		lump(trunk, 24.0, 31.0 + by, 10.4, 10.4, "EMBER_DARK", "EMBER_LO", "EMBER_MID")
	var back: float = 34.0 if flat else 29.0 + by
	_scorch(trunk, 19.6, back - 2.0, 3.6, 4.0)
	_scorch(trunk, 28.6, back + 4.0, 4.0, 3.4)
	_scorch(trunk, 19.0, back + 7.0, 2.6, 2.4)
	_put(cv, trunk)
	if not air:
		_limb(cv, 14.0, 38.0 + by * 0.5, 5.6, 6.0 - by * 0.2)
		_limb(cv, 34.0, 38.0 + by * 0.5, 5.6, 6.0 - by * 0.2, true)
		_leg(cv, 12.5, 41.0, 11.0, sole - float(maxi(0, -step)) * 0.5, false)
		_leg(cv, 35.5, 41.0, 37.0, sole - float(maxi(0, step)) * 0.5, true)
	_wings_front(cv, p["wing"], by)
	# The ridge of spikes down the back.
	for i: int in range(4):
		var sy: int = int(30.0 if flat else 24.0 + by) + i * 3
		cv.stamp(PackedStringArray([".w.", "wwt"] if i % 2 == 0 else ["wt"]), 22 + i % 2, sy, legend(SKIN))
	_dragon_tail(cv, _tail_back(tail))


# --- Flying shadow -----------------------------------------------------------------

## fx/dragon_shadow: the shadow on the ground, three sizes (small = high up), each with two
## wing beats; INK at the alpha of the other baked shadows.
func _flight_shadow() -> void:
	var frames: Array[Canvas] = []
	for size: int in range(3):
		for beat: int in range(2):
			var cv: Canvas = canvas(SIZE, 32)
			var k: float = [0.5, 0.74, 1.0][size]
			var mid: Vector2 = Vector2(24.0, 15.0)
			var span: float = 23.0 if beat == 0 else 18.0
			var body: Canvas = canvas(SIZE, 32)
			for side: float in [-1.0, 1.0]:
				var pts: PackedVector2Array = PackedVector2Array()
				for v: Vector2 in [Vector2(0, -4), Vector2(span * 0.55, -9), Vector2(span, -3), Vector2(span * 0.86, 0), Vector2(span * 0.8, 5),
						Vector2(span * 0.56, 3), Vector2(span * 0.42, 8), Vector2(span * 0.24, 5), Vector2(0, 7)]:
					pts.append(mid + Vector2(v.x * side, v.y) * k)
				poly(body, pts, c("INK"))
			body.ellipse(mid.x, mid.y, 5.0 * k, 9.0 * k, c("INK"))
			body.ellipse(mid.x, mid.y - 10.4 * k, maxf(2.5, 3.6 * k), maxf(2.5, 3.8 * k), c("INK"))
			body.thick_line(floori(mid.x) - 1, floori(mid.y + 6.0 * k), floori(mid.x) - 1, floori(mid.y + 14.0 * k), 2, c("INK"))
			var col: Color = c("INK")
			col.a = SHADOW_ALPHA
			for y: int in range(32):
				for x: int in range(SIZE):
					if body.solid(x, y):
						cv.px(x, y, col)
			frames.append(cv)
	add_png("fx/dragon_shadow.png", strip(frames), {
		"purpose": "shadow of the flying dragon on the ground: small = high up, large = about to land; two wing beats each",
		"cell": [SIZE, 32], "frames": 6, "frame_names": ["small_a", "small_b", "middle_a", "middle_b", "large_a", "large_b"], "anchor": [24, 16],
	})
