extends "res://tools/art/yeti.gd"
## Enemies of the Ember Wastes (SPEC 11.6), in the style of creatures.gd: chunky shapes, big
## eyes, INK outline, one silhouette each. Fire slime (and the small ones it splits into)
## with flames on its head; the ember imp, all head, horns and grin, that throws fire; the
## sand-coloured scorpion with a green sting; the lava golem, a heap of basalt with fire in
## its joints; the ash wraith, a hooded cloud whose hem dissolves (dithered, no outline
## there). The dragon has its own module (dragon.gd).

const FIRE_BODY: PackedStringArray = ["EMBER_LO", "EMBER", "EMBER_WARM"]
const FIGHT: Array[Array] = [["idle", 2], ["walk", 4], ["attack", 3], ["hurt", 1]]
const HOP: Array[Array] = [["idle", 2], ["move", 4], ["attack", 3], ["hurt", 1]]
const GOLEM: Array[Array] = [["idle", 2], ["walk", 4], ["attack_a", 4], ["attack_b", 4], ["hurt", 1]]


func build() -> void:
	_fire_slime()
	_four_way("ember_imp", Vector2i(16, 24), FIGHT, _imp_frame, "ember imp enemy: attack = throws fire held over its head in the wind-up (the projectile is fx/imp_fire)")
	_four_way("scorpion", Vector2i(24, 24), FIGHT, _scorpion_frame, "scorpion enemy (poison): the tail draws back in the wind-up, whips forward on the strike")
	_four_way("lava_golem", Vector2i(32, 32), GOLEM, _golem_frame, "lava golem enemy: attack_a (smash) = fist down in front, attack_b (quake) = both fists into the ground",
			{"smash": "attack_a", "quake": "attack_b"})
	_four_way("ash_wraith", Vector2i(16, 24), FIGHT, _wraith_frame, "ash wraith enemy (night, drifts through walls): dithered hem, draw it a little see-through while inside a wall")


## A sheet with rows down, left, right (the mirrored left row) and up. `draw` is called as
## draw.call(row, action, frame) for rows 0, 1 and 3 and returns the outlined frame.
func _four_way(id: String, cell: Vector2i, actions: Array[Array], draw: Callable, purpose: String, aliases: Dictionary = {}) -> void:
	var frames: Array[Canvas] = []
	var columns: int = 0
	for dir: int in range(4):
		columns = 0
		for a: Array in actions:
			for f: int in range(int(a[1])):
				var cv: Canvas = draw.call(1 if dir == 2 else dir, str(a[0]), f)
				if dir == 2:
					cv.flip_x()
				frames.append(cv)
				columns += 1
	_add_sheet(id, frames, columns, cell, ["down", "left", "right", "up"], actions, purpose)
	_alias_actions(aliases)


## Second names of actions (the attack ids of the enemy's data) in the sheet just added.
func _alias_actions(aliases: Dictionary) -> void:
	if aliases.is_empty():
		return
	var json: ArtFile = files[files.size() - 1]
	var info: Dictionary = JSON.parse_string(json.text)
	var actions: Dictionary = info["actions"]
	var image_actions: Dictionary = files[files.size() - 2].meta["actions"]
	for key: String in aliases:
		image_actions[key] = image_actions[aliases[key]]
	for key: String in actions:
		var at: Array = actions[key]
		actions[key] = [int(at[0]), int(at[1])]
	for key: String in aliases:
		actions[key] = actions[aliases[key]]
	for key: String in ["cell", "anchor"]:
		info[key] = [int(info[key][0]), int(info[key][1])]
	info["columns"] = int(info["columns"])
	info["aliases"] = aliases
	json.text = json_text(info)


## Like _put(), but the line where the part lies on others has the colour `line`.
func _put_line(cv: Canvas, part: Canvas, line: String) -> void:
	var shape: Canvas = canvas(part.w, part.h)
	shape.blit_image(part.img, 0, 0)
	shape.outline(c("INK"))
	for y: int in range(part.h):
		for x: int in range(part.w):
			if part.solid(x, y):
				cv.px(x, y, part.get_c(x, y))
			elif shape.solid(x, y) and cv.solid(x, y):
				cv.px(x, y, c(line))


## The frame number counted over the whole row (for flames that never stand still).
static func _beat(actions: Array[Array], action: String, f: int) -> int:
	var at: int = 0
	for a: Array in actions:
		if a[0] == action:
			return at + f
		at += int(a[1])
	return at


# --- Fire slime --------------------------------------------------------------------

## Flames of the big slime (11 px wide) and the small one, 4 frames each, bottom row = the
## slime's crown.
const CROWN: Array[Array] = [
	[".....r.....", ".r..rr..r..", ".rr.ror.rr.", ".ororoorror", "rohoohooohr", "rohhhphhhor", ".ohhpphhho."],
	["....r......", "....rr...r.", ".r..ror.rr.", ".rrroorroor", "roohohhooor", "rohhhphhhor", ".ohhpphhho."],
	["......r....", ".r...rr....", ".rr.rorr.r.", "roorohoorrr", "rohoohhohor", "rohhphhhhor", ".ohhpphhho."],
	["......r..r.", "....rrr..r.", ".r..roorrr.", ".rrrohooor.", "rohohhhohor", "rohhphhhhor", ".ohhpphhho."],
]
const WICK: Array[Array] = [
	["..r...", ".rr...", ".ror..", "roohr.", "rohpor", ".ohho."],
	["...r..", "..rr..", "..ror.", "rrohor", "rohpor", ".ohho."],
	["......", "..r.r.", ".rorr.", "roohr.", "rohpor", ".ohho."],
	[".r....", ".rr.r.", "..ror.", ".rohr.", "rohpor", ".ohho."],
]


func _fire_slime_frame(rx: float, ry: float, bottom: int, eyes: String, mouth: String, beat: int, small: bool) -> Canvas:
	var body: Canvas = _slime_frame(rx, ry, bottom, eyes, mouth, FIRE_BODY)
	var top: float = float(bottom) + 1.0 - ry * 2.0
	var cv: Canvas = canvas(16, 16)
	var fire: PackedStringArray = PackedStringArray(WICK[beat % 4] if small else CROWN[beat % 4])
	cv.stamp(fire, 5 if small else 3, roundi(top) + 2 - fire.size(), legend({"r": "EMBER", "o": "EMBER_HI", "h": "EMBER_PALE", "p": "EMBER_PALE"}))
	cv.outline(c("INK"))
	cv.blit_image(body.img, 0, 0)
	return cv


func _fire_slime() -> void:
	# [rx, ry, bottom row, eyes, mouth]
	var poses: Array[Array] = [
		[5.6, 3.9, 14, "open", "smile"], [6.1, 3.6, 14, "open", "smile"],
		[6.6, 3.3, 14, "open", "smile"], [5.0, 4.4, 13, "open", "smile"], [5.3, 3.9, 12, "open", "smile"], [6.1, 3.6, 14, "open", "smile"],
		[7.1, 3.1, 14, "angry", "none"], [5.2, 4.8, 14, "angry", "open"], [6.1, 3.8, 14, "open", "smile"],
		[6.8, 3.4, 14, "hurt", "open"],
	]
	var big: Array[Canvas] = []
	var small: Array[Canvas] = []
	for i: int in range(poses.size()):
		var p: Array = poses[i]
		big.append(_fire_slime_frame(p[0], p[1], p[2], p[3], p[4], i, false))
		small.append(_fire_slime_frame(float(p[0]) * 0.78, float(p[1]) * 0.84, p[2], p[3], "none" if p[4] == "smile" else p[4], i, true))
	_add_sheet("fire_slime", big, big.size(), Vector2i(16, 16), ["any"], HOP, "fire slime enemy of the wastes (hops, splits in two); no facing, one row")
	_add_sheet("fire_slime_small", small, small.size(), Vector2i(16, 16), ["any"], HOP, "small fire slime (what a fire slime splits into); no facing, one row")


# --- Ember imp ---------------------------------------------------------------------

const IMP: Dictionary[String, String] = {"l": "EMBER_DEEP", "m": "EMBER_LO", "h": "EMBER_MID", "H": "EMBER", "w": "CREAM", "t": "TAN",
	"y": "GOLD", "Y": "EMBER_PALE", "k": "INK", "W": "WHITE", "o": "EMBER_HI"}
const IMP_HEAD_FRONT: PackedStringArray = [
	".w..........w.",
	".wt.......twt.",
	".wwt.oY..twwt.",
	"..wwhoohhwwt..",
	"..HHHhhhhhmm..",
	".HHhhhhhhhhmm.",
	"HhkkhhhhhhkkmH",
	"mHyykhhhhkyylm",
	".hYkyhhhhykYm.",
	".mhyyhmmhyyml.",
	"..hkWkWkWkml..",
	"..mhkkkkkkml..",
	"....mmmmml....",
]
const IMP_HEAD_SIDE: PackedStringArray = [
	"........www...",
	"........wwtt..",
	"...oY...wwt...",
	"..HHoohwwtt...",
	".HHhhhhhhmm...",
	".HkkhhhhhhmmH.",
	".hykkhhhhHHHm.",
	"HhkyyhhhhhHml.",
	"HhkYyhhhhhmml.",
	".hyyhhhhhhml..",
	".kWkWkhhhhml..",
	"..kkkkhhhml...",
	"...mmmmml.....",
]
const IMP_HEAD_BACK: PackedStringArray = [
	".w..........w.",
	".wt.......twt.",
	".wwt.oY..twwt.",
	"..wwhoohhwwt..",
	"..HHHhhhhhmm..",
	".HHhhhmmhhhmm.",
	"HhhhhhHmhhhhmH",
	"mHhhhhmmhhhmlm",
	".mhhhhHmhhhml.",
	".mhhhhmmhhmml.",
	"..mhhhhhhmml..",
	"..mmhhhhmmll..",
	"....mmmmml....",
]


func _imp_frame(dir: int, action: String, f: int) -> Canvas:
	var hop: int = 0
	var arms: String = "down"
	var step: int = 0
	match action:
		"idle":
			hop = -f
		"walk":
			hop = [0, 2, 0, 2][f]
			step = [1, 0, -1, 0][f]
			arms = "out"
		"attack":
			arms = ["up", "throw", "down"][f]
			hop = [0, 1, 0][f]
		"hurt":
			arms = "out"
			hop = 1
	var windup: bool = action == "attack" and f == 0
	var head: Canvas = canvas(16, 24)
	var rows: PackedStringArray = ([IMP_HEAD_FRONT, IMP_HEAD_SIDE, IMP_HEAD_FRONT, IMP_HEAD_BACK][dir] as PackedStringArray).duplicate()
	if action == "hurt":
		# Squinting: only the slanted lids are left of the eyes.
		for i: int in range(5, 10):
			rows[i] = rows[i].replace("Y", "h").replace("yy", "hh").replace("y", "h")
	head.stamp(rows, 1, 9 if windup else 5 - hop, legend(IMP))
	head.outline(c("INK"))
	var body: Canvas = _imp_body(dir, hop, step, [0, 1, 1, 0][_beat(FIGHT, action, f) % 4])
	var hands: Canvas = _imp_arms(dir, arms, 18 - hop, step)
	var cv: Canvas = canvas(16, 24)
	var parts: Array[Canvas] = [body, head, hands]
	if arms == "up" or dir == 3:
		parts = [body, hands, head]
	for part: Canvas in parts:
		cv.blit_image(part.img, 0, 0)
	if windup:
		# The fire it is about to throw, held over the horns.
		var fire: Canvas = canvas(16, 24)
		fire.ellipse(8.0, 4.6, 4.2, 3.8, c("EMBER"))
		fire.ellipse(8.0, 4.8, 3.1, 2.8, c("EMBER_HI"))
		fire.ellipse(7.6, 4.6, 1.8, 1.7, c("EMBER_PALE"))
		for p: Vector2i in [Vector2i(8, 0), Vector2i(5, 1), Vector2i(11, 1)]:
			fire.px(p.x, p.y, c("EMBER"))
		fire.outline(c("INK"))
		cv.blit_image(fire.img, 0, 0)
	return cv


## Tail with a little flame, two short legs, a round belly with a glow in it.
func _imp_body(dir: int, hop: int, step: int, wag: int) -> Canvas:
	var body: Canvas = canvas(16, 24)
	var ground: int = 22 - maxi(hop, 0)
	var top: int = 20 - hop
	if dir == 1:
		body.line(10, top, 13, top + 1, c("EMBER_LO"))
		body.line(13, top + 1, 14, top - 2 - wag, c("EMBER_LO"))
		body.vline(14, top - 4 - wag, top - 3 - wag, c("EMBER_HI"))
		body.px(13, top - 4 - wag, c("EMBER_PALE"))
	elif dir == 0:
		body.line(10, top + 1, 13, top, c("EMBER_LO"))
		body.vline(14, top - 2 - wag, top - 1 - wag, c("EMBER_HI"))
	var feet: Array[int] = [6, 9]
	if dir == 1:
		feet = [6 - step, 8 + step]
	for i: int in range(2):
		var lift: int = 1 if dir != 1 and step != 0 and (step > 0) == (i == 0) else 0
		body.vline(feet[i], top, ground - lift, c("EMBER_LO"))
		body.vline(feet[i] + 1, top, ground - lift, c("EMBER_DEEP"))
	lump(body, 8.0, 18.8 - float(hop), 3.6, 2.7, "EMBER_LO", "EMBER_MID", "EMBER")
	if dir == 0:
		body.box(7, 19 - hop, 8, 19 - hop, c("EMBER_HI"))
	if dir == 3:
		body.line(8, top, 10 - wag, top + 2, c("EMBER_DEEP"))
		body.px(11 - wag, top + 2, c("EMBER_HI"))
	body.outline(c("INK"))
	return body


func _imp_arms(dir: int, pose: String, y: int, step: int) -> Canvas:
	var hands: Canvas = canvas(16, 24)
	# [x0, y0, x1, y1, on the shaded side]
	var arms: Array[Array] = []
	match pose:
		"down":
			arms.assign([[7, y, 6, y + 2, false]] if dir == 1 else [[3, y, 2, y + 2, false], [12, y, 13, y + 2, true]])
		"out":
			arms.assign([[7, y, 4 if step >= 0 else 9, y + 1, false]] if dir == 1 else [[3, y, 1, y - 1, false], [12, y, 14, y - 1, true]])
		"up":
			arms.assign([[10, y, 12, 8, false], [4, y, 4, 8, true]] if dir == 1 else [[2, y, 2, 8, false], [13, y, 13, 8, true]])
		"throw":
			match dir:
				0:
					arms = [[4, y, 5, y + 4, false], [11, y, 10, y + 4, true]]
				1:
					arms = [[6, y, 1, y - 1, false]]
				3:
					arms = [[2, y, 2, y - 6, false], [13, y, 13, y - 6, true]]
	for a: Array in arms:
		hands.thick_line(a[0], a[1], a[2], a[3], 2, c("EMBER_LO" if a[4] else "EMBER_MID"))
		hands.px(a[2], a[3], c("EMBER_MID" if a[4] else "EMBER"))
	hands.outline(c("INK"))
	return hands


# --- Scorpion ----------------------------------------------------------------------

const SHELL: PackedStringArray = ["DIRT_LO", "SAND_LO", "SAND"]


## A beaded tail through `pts` (Bezier control points), thick at the root, with the sting at
## its end pointing to `sting`.
func _scorpion_tail(cv: Canvas, pts: PackedVector2Array, sting: Vector2) -> void:
	var beads: int = 6
	var tail: Canvas = canvas(24, 24)
	for i: int in range(beads):
		var t: float = float(i) / float(beads - 1)
		var p: Vector2 = pts[0].bezier_interpolate(pts[1], pts[2], pts[3], t)
		var bead: Canvas = canvas(24, 24)
		var r: float = lerpf(2.3, 1.7, t)
		lump(bead, p.x, p.y, r, r, SHELL[0], SHELL[1], SHELL[2])
		_put_line(tail, bead, SHELL[0])
	_put(cv, tail)
	# The sting: a drop of green venom on a dark barb.
	var tip: Canvas = canvas(24, 24)
	lump(tip, pts[3].x, pts[3].y, 2.0, 2.0, "PINE_LO", "LEAF", "LIME")
	var barb: Vector2i = Vector2i((pts[3] + sting * 2.4).floor())
	tip.px(barb.x, barb.y, c("LIME"))
	_put(cv, tip)
	cv.px(barb.x, barb.y, c("LIME"))


## Claw at (x, y): a fist of shell with two fingers toward `dir`; `open` spreads them.
func _claw(cv: Canvas, x: float, y: float, toward: Vector2, open: bool) -> void:
	var claw: Canvas = canvas(24, 24)
	lump(claw, x, y, 2.5, 2.3, SHELL[0], SHELL[1], SHELL[2])
	var side: Vector2 = toward.orthogonal()
	for s: int in [-1, 1]:
		var root: Vector2 = Vector2(x, y) + toward * 1.6 + side * float(s) * 1.5
		var end: Vector2 = root + toward * 2.4 + side * float(s) * (0.6 if open else -0.5)
		claw.line(floori(root.x), floori(root.y), floori(end.x), floori(end.y), c(SHELL[2] if s < 0 else SHELL[1]))
	_put(cv, claw)


func _scorpion_frame(dir: int, action: String, f: int) -> Canvas:
	var cv: Canvas = canvas(24, 24)
	var by: float = 0.0
	var step: int = 0
	var claws: Vector2 = Vector2.ZERO
	var open: bool = false
	var tail: int = 0 # 0 resting, 1 drawn back, 2 struck, 3 half way
	match action:
		"idle":
			by = float(f) * 0.6
			open = f == 1
		"walk":
			step = [1, 0, -1, 0][f]
			by = [0.0, -0.6, 0.0, -0.6][f]
			claws = Vector2(0, [0.0, -1.0, 0.0, -1.0][f])
		"attack":
			tail = [1, 2, 3][f]
			open = f < 2
			by = [0.8, -0.4, 0.0][f]
			claws = [Vector2(1, -3), Vector2(-1, 1), Vector2.ZERO][f]
		"hurt":
			tail = 1
			by = -0.8
			open = true
			claws = Vector2(1, -2)
	if dir == 1:
		_scorpion_side(cv, by, step, claws, open, tail, action == "hurt")
	else:
		_scorpion_front(cv, dir == 0, by, step, claws, open, tail, action == "hurt")
	cv.outline(c("INK"))
	return cv


func _scorpion_side(cv: Canvas, by: float, step: int, claws: Vector2, open: bool, tail: int, hurt: bool) -> void:
	# Far legs, near legs: four bent pairs.
	for i: int in range(4):
		var x: int = 9 + i * 3
		var swing: int = step if i % 2 == 0 else -step
		cv.line(x, 19, x + 1 + swing, 22, c(SHELL[0]))
	var curves: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(19, 18), Vector2(25, 14), Vector2(22, 4), Vector2(14.5, 6.5)]),
		PackedVector2Array([Vector2(19, 18), Vector2(22, 13), Vector2(23, 7), Vector2(19.5, 3.0)]),
		PackedVector2Array([Vector2(19, 17), Vector2(20, 6), Vector2(9, 3), Vector2(3.6, 11.5)]),
		PackedVector2Array([Vector2(19, 18), Vector2(23, 10), Vector2(16, 3), Vector2(10.0, 6.5)]),
	]
	var aims: Array[Vector2] = [Vector2(-0.8, 0.6), Vector2(-0.9, 0.2), Vector2(-0.4, 0.9), Vector2(-0.8, 0.6)]
	_claw(cv, 5.4 + claws.x, 13.6 + claws.y + by, Vector2(-1, -0.2), open)
	_scorpion_tail(cv, curves[tail], aims[tail])
	# Body: ringed plates and the head in front, all one mass.
	var body: Canvas = canvas(24, 24)
	for plate: Array in [[18.6, 17.8, 2.8, 2.6], [16.0, 17.4, 3.6, 3.1], [13.0, 17.0, 3.9, 3.5]]:
		var shell: Canvas = canvas(24, 24)
		lump(shell, plate[0], float(plate[1]) + by, plate[2], plate[3], SHELL[0], SHELL[1], SHELL[2])
		_put_line(body, shell, SHELL[0])
	_put(cv, body)
	var head: Canvas = canvas(24, 24)
	lump(head, 9.6, 16.8 + by, 3.4, 3.2, SHELL[0], SHELL[1], SHELL[2])
	_put_line(cv, head, SHELL[0])
	_eye(cv, 7, roundi(15.6 + by), "hurt" if hurt else ("angry" if tail in [1, 2] else "open"), false)
	cv.line(8, roundi(20 + by), 6, roundi(20 + by), c(SHELL[0]))
	_claw(cv, 4.6 + claws.x, 20.0 + claws.y + by, Vector2(-1, -0.1), open)


func _scorpion_front(cv: Canvas, front: bool, by: float, step: int, claws: Vector2, open: bool, tail: int, hurt: bool) -> void:
	for i: int in range(3):
		for s: int in [-1, 1]:
			var y: int = 14 + i * 2
			var swing: int = step * s if i % 2 == 0 else -step * s
			var x0: int = 11 + s * 4 + (1 if s > 0 else 0)
			cv.line(x0, y, x0 + s * 3, y + 2 + swing, c(SHELL[0]))
	var up: float = -1.0 if front else 1.0
	var reach: float = 19.2 if front else 10.0
	var toward: Vector2 = Vector2(0, -up)
	if not front:
		for s: int in [-1, 1]:
			_claw(cv, 12.0 + float(s) * 7.2, reach + claws.y * 0.5 + by, toward + Vector2(-0.35 * float(s), 0), open)
	# The tail behind (front view: it rises over the back and hangs above the head).
	var curves: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(12, 12), Vector2(17, 9), Vector2(16, 2), Vector2(11.5, 3.6)]),
		PackedVector2Array([Vector2(12, 12), Vector2(16, 9), Vector2(20, 7), Vector2(17.5, 2.6)]),
		PackedVector2Array([Vector2(12, 10), Vector2(18, 4), Vector2(12, 0), Vector2(12.0, 9.0)]),
		PackedVector2Array([Vector2(12, 12), Vector2(17, 9), Vector2(15, 1), Vector2(10.5, 5.0)]),
	]
	if front and tail != 2:
		_scorpion_tail(cv, curves[tail], Vector2(-0.6, 0.8))
	var body: Canvas = canvas(24, 24)
	for plate: Array in [[12.0, 12.4, 3.8, 3.0], [12.0, 14.6, 4.8, 3.6], [12.0, 17.2, 5.2, 3.9]] if front \
			else [[12.0, 11.6, 4.8, 3.4], [12.0, 14.6, 5.0, 3.7], [12.0, 17.6, 4.2, 3.2]]:
		var shell: Canvas = canvas(24, 24)
		lump(shell, plate[0], float(plate[1]) + by, plate[2], plate[3], SHELL[0], SHELL[1], SHELL[2])
		_put_line(body, shell, SHELL[0])
	_put(cv, body)
	if front:
		var ey: int = roundi(16.0 + by)
		var look: String = "hurt" if hurt else ("angry" if tail in [1, 2] else "open")
		_eye(cv, 9, ey, look, true)
		_eye(cv, 13, ey, look, false)
		cv.hline(11, 12, ey + 3, c(SHELL[0]))
		for s: int in [-1, 1]:
			_claw(cv, 12.0 + float(s) * (7.6 + claws.x * 0.3), reach + claws.y + by, toward + Vector2(-0.35 * float(s), 0), open)
		if tail == 2:
			_scorpion_tail(cv, PackedVector2Array([Vector2(12, 9), Vector2(18, 0), Vector2(12, 2), Vector2(12.0, 21.0)]), Vector2(0, 0.6))
	else:
		_scorpion_tail(cv, [PackedVector2Array([Vector2(12, 19), Vector2(18, 20), Vector2(17, 7), Vector2(12, 8)]),
				PackedVector2Array([Vector2(12, 19), Vector2(16, 21), Vector2(20, 18), Vector2(18, 13)]),
				PackedVector2Array([Vector2(12, 18), Vector2(17, 14), Vector2(12, 8), Vector2(12, 2.6)]),
				PackedVector2Array([Vector2(12, 19), Vector2(17, 18), Vector2(15, 7), Vector2(12, 6)])][tail], Vector2(0, -0.8))


# --- Lava golem --------------------------------------------------------------------

## A basalt boulder; `joint` is the colour of the line where it lies on other stones (fire
## in the torso, INK where an arm or the head passes in front).
func _boulder(cv: Canvas, cx: float, cy: float, rx: float, ry: float, dark: bool = false, joint: String = "INK") -> void:
	var rock: Canvas = canvas(32, 32)
	if dark:
		lump(rock, cx, cy, rx, ry, "ASH_LO", "BASALT_LO", "ASH")
	else:
		lump(rock, cx, cy, rx, ry, "ASH_LO", "ASH", "ASH_HI")
	_put_line(cv, rock, joint)


## Fire between the stones, drawn before the boulders that leave gaps over it.
func _core(cv: Canvas, cx: float, cy: float, rx: float, ry: float, hot: bool) -> void:
	cv.ellipse(cx, cy, rx, ry, c("EMBER_LO"))
	cv.ellipse(cx, cy, rx - 1.0, ry - 1.0, c("EMBER"))
	cv.ellipse(cx, cy, rx - 2.4, ry - 2.4, c("EMBER_HI"))
	if hot:
		cv.ellipse(cx, cy, rx - 3.8, ry - 3.8, c("EMBER_PALE"))


## Crack of fire in the stone: a bent line with a bright middle.
func _hot_crack(cv: Canvas, pts: Array[Vector2i], hot: bool) -> void:
	for i: int in range(pts.size() - 1):
		cv.line(pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y, c("EMBER"))
	for i: int in range(1, pts.size() - 1):
		cv.px(pts[i].x, pts[i].y, c("EMBER_PALE" if hot else "EMBER_HI"))


func _golem_pose(action: String, f: int) -> Dictionary:
	var p: Dictionary = {"by": 0, "hy": 0, "lift": 0, "l": Vector2(4, 22), "r": Vector2(28, 22), "hot": false, "mouth": false, "eyes": "open", "lean": 0, "behind": false}
	match action:
		"idle":
			p["by"] = f
			p["hy"] = f
		"walk":
			p["by"] = [0, 1, 0, 1][f]
			p["hy"] = p["by"]
			p["lift"] = [2, 0, -2, 0][f]
			p["l"] = Vector2(4, [20.0, 22.0, 24.0, 22.0][f])
			p["r"] = Vector2(28, [24.0, 22.0, 20.0, 22.0][f])
		"attack_a":
			# One fist high (wind-up), higher, down in front, rest.
			p["r"] = [Vector2(26, 6), Vector2(23, 4), Vector2(18, 27), Vector2(22, 26)][f]
			p["l"] = Vector2(4, 23)
			p["by"] = [0, -1, 2, 1][f]
			p["hy"] = [0, -1, 3, 1][f]
			p["lean"] = [1, 1, -2, -1][f]
			p["hot"] = f <= 2
			p["mouth"] = f in [1, 2]
			p["eyes"] = "angry"
		"attack_b":
			# Both fists high (wind-up), higher still, down, rest.
			p["l"] = [Vector2(5, 6), Vector2(8, 4), Vector2(5, 27), Vector2(5, 26)][f]
			p["r"] = [Vector2(27, 6), Vector2(24, 4), Vector2(27, 27), Vector2(27, 26)][f]
			p["by"] = [-1, -2, 3, 2][f]
			p["hy"] = [-1, -2, 4, 2][f]
			p["lean"] = [1, 1, 0, 0][f]
			p["hot"] = f <= 2
			p["mouth"] = f in [0, 1, 2]
			p["eyes"] = "angry"
		"hurt":
			p["l"] = Vector2(3, 14)
			p["r"] = Vector2(29, 14)
			p["hy"] = -1
			p["lean"] = 2
			p["mouth"] = true
			p["eyes"] = "hurt"
	return p


func _golem_arm(cv: Canvas, shoulder: Vector2, fist: Vector2, shade: bool, hot: bool) -> void:
	var mid: Vector2 = shoulder.lerp(fist, 0.5) + Vector2(1.5 if fist.x > shoulder.x else -1.5, 0)
	_core(cv, mid.x, mid.y, 2.6, 2.6, false)
	_boulder(cv, mid.x, mid.y, 2.7, 2.9, true)
	_boulder(cv, fist.x, fist.y, 3.9, 3.7, shade)
	_hot_crack(cv, [Vector2i(floori(fist.x) - 2, floori(fist.y)), Vector2i(floori(fist.x), floori(fist.y) + 1), Vector2i(floori(fist.x) + 1, floori(fist.y) - 1)], hot)


func _golem_frame(dir: int, action: String, f: int) -> Canvas:
	var p: Dictionary = _golem_pose(action, f)
	var cv: Canvas = canvas(32, 32)
	if dir == 1:
		_golem_side(cv, p)
	else:
		_golem_front(cv, p, dir == 0)
	cv.outline(c("INK"))
	return cv


func _golem_head(cv: Canvas, cx: float, cy: float, p: Dictionary, view: int) -> void:
	_boulder(cv, cx, cy, 5.4, 4.6)
	# Flames where hair would be.
	if view == 3:
		_hot_crack(cv, [Vector2i(roundi(cx) - 3, roundi(cy) - 1), Vector2i(roundi(cx), roundi(cy) + 1), Vector2i(roundi(cx) + 2, roundi(cy) - 1)], p["hot"])
		return
	var eyes: String = p["eyes"]
	var x: int = roundi(cx)
	var y: int = roundi(cy)
	var spots: Array[int] = [x - 4, x + 1]
	if view == 1:
		spots = [x - 4]
	for i: int in range(spots.size()):
		var ex: int = spots[i]
		if eyes == "hurt":
			cv.line(ex, y - 1, ex + 2, y, c("EMBER_HI"))
		else:
			cv.box(ex, y - 1, ex + 2, y, c("EMBER_PALE"))
			if eyes == "angry":
				cv.px(ex if i == 0 and view == 0 else ex + 2, y - 1, c("ASH_LO"))
			cv.px(ex + (1 if view == 0 else 0), y, c("EMBER"))
	if p["mouth"]:
		cv.box(x - 3, y + 2, x + (2 if view == 0 else 0), y + 3, c("EMBER_HI"))
		for tooth: int in range(x - 2, x + (2 if view == 0 else 0), 2):
			cv.px(tooth, y + 2, c("ASH_LO"))
			cv.px(tooth + 1, y + 3, c("EMBER"))
	else:
		cv.hline(x - 3, x + (2 if view == 0 else 0), y + 2, c("EMBER_LO"))


func _golem_front(cv: Canvas, p: Dictionary, front: bool) -> void:
	var by: float = p["by"]
	var lift: int = p["lift"]
	var l: Vector2 = p["l"]
	var r: Vector2 = p["r"]
	var hot: bool = p["hot"]
	for side: int in [-1, 1]:
		var up: int = maxi(0, lift * -side)
		_boulder(cv, 16.0 + 5.0 * float(side), 28.0 - float(up), 3.9, 3.0, side > 0)
	var fists_back: bool = not front
	if fists_back:
		_golem_arm(cv, Vector2(7, 14 + by), l, false, hot)
		_golem_arm(cv, Vector2(25, 14 + by), r, true, hot)
	_core(cv, 16.0, 19.0 + by, 9.0, 7.6, hot)
	var fire: String = "EMBER_HI" if hot else "EMBER"
	_boulder(cv, 11.2, 21.6 + by, 4.4, 3.6, false, fire)
	_boulder(cv, 20.8, 21.6 + by, 4.4, 3.6, true, fire)
	_boulder(cv, 16.0, 24.4 + by, 4.2, 2.6, true, fire)
	_boulder(cv, 16.0, 14.8 + by, 6.6, 4.0, false, fire)
	# Shoulders.
	_boulder(cv, 7.6, 13.4 + by, 4.9, 4.4, false, fire)
	_boulder(cv, 24.4, 13.4 + by, 4.9, 4.4, true, fire)
	_hot_crack(cv, [Vector2i(5, int(12 + by)), Vector2i(7, int(14 + by)), Vector2i(9, int(13 + by))], hot)
	_hot_crack(cv, [Vector2i(23, int(15 + by)), Vector2i(25, int(13 + by)), Vector2i(26, int(15 + by))], hot)
	if front:
		cv.stamp(PackedStringArray([".oo.", "oppo", "oppo", ".oo."] if hot else ["....", ".pp.", ".pp.", "...."]), 14, int(18 + by), legend({"o": "EMBER_HI", "p": "EMBER_PALE"}))
	_golem_head(cv, 16.0, 9.4 + float(p["hy"]), p, 0 if front else 3)
	if not fists_back:
		_golem_arm(cv, Vector2(7, 14 + by), l, false, hot)
		_golem_arm(cv, Vector2(25, 14 + by), r, true, hot)


func _golem_side(cv: Canvas, p: Dictionary) -> void:
	var by: float = p["by"]
	var lean: float = p["lean"]
	var lift: int = p["lift"]
	var hot: bool = p["hot"]
	var l: Vector2 = p["l"]
	var r: Vector2 = p["r"]
	# The arms seen from the side: the raised fist goes back over the head, the struck one in front.
	var near: Vector2 = Vector2(9.0, 23.0)
	var far: Vector2 = Vector2(6.0, 22.0)
	if r.y < 10.0:
		near = Vector2(20.0 if r.y > 5.0 else 15.0, r.y)
	elif r.y > 25.0:
		near = Vector2(5.0, r.y)
	elif r.y < 20.0:
		near = Vector2(18.0, 12.0)
	else:
		near = Vector2(12.0 - (r.y - 22.0) * 2.0, 23.0)
	if l.y < 10.0:
		far = Vector2(12.0 if l.y > 5.0 else 8.0, l.y)
	elif l.y > 25.0:
		far = Vector2(4.4, l.y - 1.0)
	else:
		far = Vector2(12.0 - (l.y - 22.0) * 2.0, 22.0)
	_golem_arm(cv, Vector2(13 + lean, 14 + by), far, true, hot)
	_boulder(cv, 20.5 + lean * 0.5, 28.0 - float(maxi(0, -lift)), 3.9, 3.0, true)
	_boulder(cv, 13.5 + lean * 0.5, 28.0 - float(maxi(0, lift)), 3.9, 3.0)
	_core(cv, 17.0 + lean, 19.0 + by, 7.6, 7.4, hot)
	var fire: String = "EMBER_HI" if hot else "EMBER"
	_boulder(cv, 20.8 + lean, 21.2 + by, 4.2, 3.8, true, fire)
	_boulder(cv, 13.8 + lean, 22.4 + by, 4.4, 3.4, false, fire)
	_boulder(cv, 19.6 + lean, 13.6 + by, 6.4, 5.2, false, fire)
	_hot_crack(cv, [Vector2i(int(19 + lean), int(10 + by)), Vector2i(int(21 + lean), int(12 + by)), Vector2i(int(23 + lean), int(12 + by)), Vector2i(int(24 + lean), int(15 + by))], hot)
	_golem_head(cv, 10.4 + lean, 11.6 + float(p["hy"]), p, 1)
	_boulder(cv, 15.6 + lean, 14.6 + by, 3.6, 3.6)
	_golem_arm(cv, Vector2(15 + lean, 15 + by), near, false, hot)


# --- Ash wraith --------------------------------------------------------------------

const CLOAK: PackedStringArray = ["ASH", "CINDER_HI", "ROCK_HI"]


## A hooded cloak of ash that thins out toward its hem: fewer and fewer pixels of an ordered
## dither, no outline there.
func _wraith_frame(dir: int, action: String, f: int) -> Canvas:
	var beat: int = _beat(FIGHT, action, f)
	var bob: float = [0.0, -1.0][f] if action == "idle" else [0.0, -1.0, -1.0, 0.0][beat % 4]
	var lean: float = 0.0
	var arms: String = "down"
	var stretch: float = 0.0
	match action:
		"walk":
			lean = 1.5
		"attack":
			arms = ["up", "grab", "down"][f]
			lean = [-1.5, 2.5, 0.0][f]
			bob = [-2.0, 1.0, 0.0][f]
			stretch = [1.0, 0.0, 0.0][f]
		"hurt":
			lean = -2.0
	var solid: Canvas = canvas(16, 24)
	var cx: float = 8.0
	var drift: float = lean if dir == 1 else 0.0
	var top: float = 4.0 + bob - stretch
	# Cloak: rows widening from the shoulders, trailing away from where it is going.
	for y: int in range(int(top) + 8, 24):
		var t: float = (float(y) - top - 8.0) / 12.0
		var half: float = 4.2 + 1.8 * t + 0.7 * sin(float(y) * 1.1 + float(beat) * 1.57)
		var mid: float = cx + drift * t * 1.4 + 0.6 * t * sin(float(beat) * 1.57 + float(y) * 0.5)
		for x: int in range(roundi(mid - half), roundi(mid + half)):
			var side: float = (float(x) + 0.5 - mid) / half
			solid.px(x, y, c(CLOAK[0] if side > 0.45 else (CLOAK[2] if side < -0.55 else CLOAK[1])))
	# Folds.
	for x2: int in [6, 9]:
		for y2: int in range(int(top) + 11, 22):
			if solid.solid(x2, y2):
				solid.px(x2 + int(drift * 0.6), y2, c(CLOAK[0]))
	lump(solid, cx - drift * 0.4, top + 5.0, 5.6, 5.2, CLOAK[0], CLOAK[1], CLOAK[2])
	# The point of the hood.
	solid.px(roundi(cx - drift * 0.4) + (2 if dir == 1 else 0), roundi(top) - 1, c(CLOAK[1]))
	solid.px(roundi(cx - drift * 0.4) + (3 if dir == 1 else 1), roundi(top) - 1, c(CLOAK[0]))
	var hx: float = cx - drift * 0.4
	var ey: int = roundi(top) + 5
	if dir == 0:
		solid.ellipse(hx, top + 5.8, 4.2, 3.8, c("INK"))
		_wraith_eyes(solid, [roundi(hx) - 3, roundi(hx) + 1], ey, action)
	elif dir == 1:
		solid.ellipse(hx - 2.0, top + 5.8, 3.4, 3.8, c("INK"))
		_wraith_eyes(solid, [roundi(hx) - 4], ey, action)
	_wraith_arms(solid, dir, arms, roundi(top), action == "attack")
	solid.outline(c("INK"))
	# Dissolve the hem.
	var cv: Canvas = canvas(16, 24)
	for y3: int in range(24):
		var keep: float = 1.0 - clampf((float(y3) - top - 11.0) / 9.0, 0.0, 1.0) * 1.05
		for x3: int in range(16):
			if solid.solid(x3, y3) and Canvas.bayer(x3 + beat, y3) < keep:
				cv.px(x3, y3, solid.get_c(x3, y3))
	# Embers rise out of it.
	for i: int in range(3):
		var e: Vector2i = Vector2i(3 + i * 4 + (beat + i) % 3, 22 - posmod(beat * 2 + i * 5, 12))
		cv.px(e.x, e.y, c("EMBER_HI" if i != 1 else "EMBER"))
	return cv


func _wraith_eyes(cv: Canvas, xs: Array, y: int, action: String) -> void:
	for i: int in range(xs.size()):
		var x: int = xs[i]
		if action == "hurt":
			cv.hline(x, x + 1, y + 1, c("EMBER"))
			continue
		cv.box(x, y, x + 1, y + 1, c("EMBER_HI"))
		cv.px(x + (0 if xs.size() == 1 or i == 1 else 1), y + 1, c("EMBER_PALE"))
		if action == "attack":
			cv.px(x + (1 if i == 0 and xs.size() == 2 else 0), y - 1, c("EMBER"))


## Smoky sleeves with bony claws: hanging, thrown up in the wind-up, reaching for you.
func _wraith_arms(cv: Canvas, dir: int, pose: String, top: int, long_claws: bool) -> void:
	var arms: Array[Array] = []
	match pose:
		"down":
			arms.assign([[7, top + 11, 5, top + 14]] if dir == 1 else [[4, top + 11, 2, top + 14], [11, top + 11, 12, top + 14]])
		"up":
			arms.assign([[9, top + 11, 13, top + 3], [6, top + 11, 2, top + 3]] if dir == 1 else [[3, top + 11, 1, top + 2], [12, top + 11, 13, top + 2]])
		"grab":
			match dir:
				0:
					arms = [[4, top + 11, 4, top + 16], [11, top + 11, 10, top + 16]]
				1:
					arms = [[7, top + 10, 1, top + 10], [7, top + 13, 2, top + 14]]
				3:
					arms = [[3, top + 10, 2, top + 1], [12, top + 10, 12, top + 1]]
	for a: Array in arms:
		var sleeve: Canvas = canvas(16, 24)
		sleeve.thick_line(a[0], a[1], a[2], a[3], 2, c(CLOAK[1]))
		sleeve.line(a[0], a[1], a[2], a[3], c(CLOAK[2]))
		_put(cv, sleeve)
		cv.px(a[2], a[3], c("CREAM"))
		cv.px(a[2] + 1, a[3], c("CREAM"))
		if long_claws:
			var tip: int = 1 if pose == "grab" and dir != 3 else -1
			cv.px(a[2], a[3] + tip * (2 if tip > 0 else 1), c("CREAM"))
			cv.px(a[2] + 1, a[3] + tip * (2 if tip > 0 else 1), c("CREAM"))
