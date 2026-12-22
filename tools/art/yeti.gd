extends "res://tools/art/creatures.gd"
## The yeti, boss of the ice cave (SPEC 10.2): chars/yeti, 32x32 cells. A shaggy pale blue
## brute with a dark blue face and hands, curved horns, gold eyes and tusks: ape-like, long
## arms, a jagged fur edge all round (_shag()), so its silhouette is nothing like the smooth
## forest troll's. attack_a is the two-fisted ground slam, attack_b the ice boulder throw;
## each starts with its wind-up pose, fists or boulder held high over the head.

const COAT_LO: String = "BLUE_HI"
const COAT: String = "ICE"
const COAT_HI: String = "SNOW"
const HIDE_DARK: String = "WATER_DEEP"
const HIDE_MID: String = "BLUE"
const ACTIONS: Array[Array] = [["idle", 2], ["walk", 4], ["attack_a", 4], ["attack_b", 4], ["hurt", 1]]


func build() -> void:
	var frames: Array[Canvas] = []
	for dir: int in range(4):
		for a: Array in ACTIONS:
			for f: int in range(int(a[1])):
				var pose: Dictionary = _yeti_pose(str(a[0]), f)
				frames.append(_yeti_side(pose, dir == 2) if dir == 1 or dir == 2 else _yeti_front(pose, dir == 0))
	_add_sheet("yeti", frames, 15, Vector2i(32, 32), ["down", "left", "right", "up"], ACTIONS,
			"yeti boss (ice cave): attack_a = two-fisted ground slam, attack_b = ice boulder throw")


## by / hy: body and head offset down; lean: px backwards (side view); lift: raised leg
## (+ one, - the other); arms: "down", "swing_a", "swing_b", "up", "high", "slam", "rest",
## "hold" (boulder over the head), "fling" and "reach" (thrown), "flail"; boulder: its height
## above the resting place over the head, -1 = none.
func _yeti_pose(action: String, f: int) -> Dictionary:
	var p: Dictionary = {"by": 0, "hy": 0, "lean": 0, "lift": 0, "arms": "down", "mouth": false, "eyes": "open", "boulder": -1}
	match action:
		"idle":
			p["by"] = f
			p["hy"] = f
		"walk":
			p["by"] = [0, 1, 0, 1][f]
			p["hy"] = [0, 1, 0, 1][f]
			p["lift"] = [2, 0, -2, 0][f]
			p["arms"] = ["swing_a", "down", "swing_b", "down"][f]
		"attack_a":
			p["arms"] = ["up", "high", "slam", "rest"][f]
			p["by"] = [0, -1, 3, 2][f]
			p["hy"] = [0, -1, 5, 3][f]
			p["lean"] = [1, 2, -1, 0][f]
			p["mouth"] = f >= 1 and f <= 2
			p["eyes"] = "angry"
		"attack_b":
			# The boulder is gone from frame 1 on: the projectile flies from the strike.
			p["arms"] = ["hold", "fling", "reach", "rest"][f]
			p["by"] = [2, 0, 2, 1][f]
			p["hy"] = [4, 0, 2, 1][f]
			p["lean"] = [2, -2, -2, 0][f]
			p["boulder"] = 1 if f == 0 else -1
			p["mouth"] = f <= 2
			p["eyes"] = "angry"
		"hurt":
			p["arms"] = "flail"
			p["lean"] = 2
			p["hy"] = -1
			p["mouth"] = true
			p["eyes"] = "hurt"
	return p


# --- Parts -------------------------------------------------------------------------

## Draws a body part over `cv` with an INK line where it lies on other parts; its outer
## edge gets the sheet's own outline at the end (so no line is ever 2 px thick).
func _put(cv: Canvas, part: Canvas) -> void:
	var shape: Canvas = canvas(part.w, part.h)
	shape.blit_image(part.img, 0, 0)
	shape.outline(c("INK"))
	for y: int in range(part.h):
		for x: int in range(part.w):
			if part.solid(x, y):
				cv.px(x, y, part.get_c(x, y))
			elif shape.solid(x, y) and cv.solid(x, y):
				cv.px(x, y, c("INK"))


## Fur tips hanging from row `y` between x0 and x1: pointed locks, 1-3 px long.
func _shag(cv: Canvas, x0: int, x1: int, y: int, col: String, phase: int = 0) -> void:
	var lengths: PackedInt32Array = [2, 3, 1, 0, 2, 1, 0]
	for x: int in range(x0, x1 + 1):
		var n: int = lengths[posmod(x + phase, lengths.size())]
		if n > 0:
			cv.vline(x, y, y + n - 1, c(col))


## Fur strokes (small hooks in the shade colour) at the given spots.
func _strokes(cv: Canvas, spots: Array[Vector2i], dy: int, col: String = COAT_LO) -> void:
	for s: Vector2i in spots:
		cv.px(s.x, s.y + dy, c(col))
		cv.px(s.x + 1, s.y + 1 + dy, c(col))
		cv.px(s.x + 2, s.y + dy, c(col))


## Long furry arm from the shoulder to a dark fist at (x1, y1) (its top-left), with locks of
## fur hanging from the forearm; `shade` for the arm turned from the light.
func _yeti_arm(cv: Canvas, x0: int, y0: int, x1: int, y1: int, shade: bool) -> void:
	var arm: Canvas = canvas(32, 32)
	arm.thick_line(x0, y0, x1, y1, 4, c(COAT_LO if shade else COAT))
	if not shade:
		arm.line(x0, y0, x1, y1, c(COAT_HI))
	var mid: Vector2i = Vector2i((x0 + x1) / 2, (y0 + y1) / 2)
	if y1 > y0 + 3:
		_shag(arm, mid.x - 1, mid.x + 4, mid.y + 3, COAT_LO, y1)
	_put(cv, arm)
	var fist: Canvas = canvas(32, 32)
	lump(fist, float(x1) + 2.0, float(y1) + 2.0, 2.7, 2.6, HIDE_DARK, HIDE_MID, "BLUE_HI")
	_put(cv, fist)


## Curved horn, 6x7 px with its top-left at (x, y): out from the head, then up and in to a
## pale point; `flip` for the one on the screen's left.
func _horn(cv: Canvas, x: int, y: int, flip: bool) -> void:
	var horn: Canvas = canvas(32, 32)
	horn.stamp(PackedStringArray([
		"..w...",
		"..pp..",
		"...pp.",
		"...ppt",
		".ppppt",
		"pppptt",
		".ttt..",
	]), x, y, legend({"w": "WHITE", "p": "PARCHMENT", "t": "TAN"}), flip)
	_put(cv, horn)


## Gold eye on the dark face: 2x2, an INK pupil toward the nose; angry = slanted lid.
func _yeti_eye(cv: Canvas, x: int, y: int, kind: String, left: bool) -> void:
	if kind == "hurt":
		for i: int in range(3):
			cv.px(x + (1 if (i == 1) == left else 0), y + i - 1, c("GOLD"))
		return
	cv.box(x, y, x + 1, y + 1, c("GOLD"))
	cv.px(x + 1 if left else x, y + 1, c("INK"))
	if kind == "angry":
		cv.px(x + 1 if left else x, y, c("INK"))
		cv.px(x + 2 if left else x - 1, y + 1, c("INK"))


## Dark foot with pale claws at the bottom of a leg, 6 px wide.
func _foot(cv: Canvas, x: int, y: int) -> void:
	cv.hline(x, x + 5, y - 1, c(HIDE_MID))
	cv.hline(x, x + 5, y, c(HIDE_DARK))
	for i: int in [0, 2, 4]:
		cv.px(x + i, y, c("SNOW_LO"))


## Boulder of the throw, its centre at (cx, cy).
func _held_boulder(cv: Canvas, cx: float, cy: float) -> void:
	var rock: Canvas = canvas(32, 32)
	ice_boulder(rock, cx, cy, 5.0)
	_put(cv, rock)


# --- Views -------------------------------------------------------------------------

func _yeti_front(p: Dictionary, front: bool) -> Canvas:
	var cv: Canvas = canvas(32, 32)
	var by: int = p["by"]
	var hy: int = p["hy"]
	var arms: String = p["arms"]
	var lift: int = p["lift"]
	var held: int = p["boulder"]
	# Legs.
	var ll: int = maxi(0, lift)
	var rl: int = maxi(0, -lift)
	cv.box(8, 24, 14, 29 - ll, c(COAT))
	cv.box(18, 24, 24, 29 - rl, c(COAT_LO))
	cv.vline(14, 24, 29 - ll, c(COAT_LO))
	_foot(cv, 8, 30 - ll)
	_foot(cv, 19, 30 - rl)
	_front_arms(cv, arms, by, front, held, false)
	# Body: wide shoulders, jagged hem.
	lump(cv, 16.0, 18.0 + float(by), 11.0, 7.6, COAT_LO, COAT, COAT_HI)
	_shag(cv, 7, 25, 25 + by, COAT, by)
	_shag(cv, 17, 25, 25 + by, COAT_LO, by)
	if front:
		# Pale chest.
		cv.ellipse(16.0, 19.5 + float(by), 5.0, 4.2, c(COAT_HI))
		_shag(cv, 12, 19, 23 + by, COAT_HI, 1)
		_strokes(cv, [Vector2i(13, 20), Vector2i(17, 21)], by, "SNOW_LO")
	else:
		_strokes(cv, [Vector2i(10, 16), Vector2i(15, 18), Vector2i(19, 16), Vector2i(12, 21), Vector2i(17, 22), Vector2i(21, 20)], by)
	if held >= 0:
		_held_boulder(cv, 16.0, 6.0 - float(held))
	# Head and horns.
	var hcy: float = 10.5 + float(hy)
	var head_top: int = roundi(hcy - 5.5)
	_horn(cv, 5, maxi(head_top - 4, 1), true)
	_horn(cv, 21, maxi(head_top - 4, 1), false)
	var head: Canvas = canvas(32, 32)
	lump(head, 16.0, hcy, 6.8, 5.6, COAT_LO, COAT, COAT_HI)
	# Cheek fur, a pointed tuft on the crown.
	for side: int in [-1, 1]:
		var hx: int = 9 if side < 0 else 22
		head.px(hx, roundi(hcy) + 1, c(COAT if side < 0 else COAT_LO))
		head.hline(hx - (1 if side < 0 else 0), hx + (0 if side < 0 else 1), roundi(hcy) + 3, c(COAT if side < 0 else COAT_LO))
	_shag(head, 10, 21, roundi(hcy) + 5, COAT, 2)
	head.vline(15, head_top - 2, head_top, c(COAT_HI))
	head.vline(17, head_top - 1, head_top, c(COAT))
	head.vline(13, head_top - 1, head_top, c(COAT_HI))
	if front:
		_face(head, 16, roundi(hcy), p)
	else:
		_strokes(head, [Vector2i(12, 9), Vector2i(17, 8), Vector2i(14, 12), Vector2i(18, 12)], hy)
	_put(cv, head)
	_front_arms(cv, arms, by, front, held, true)
	cv.outline(c("INK"))
	return cv


## Dark face plate with eyes, nose, mouth and tusks; `x` is the face's centre line, `y` the
## middle row of the head.
func _face(cv: Canvas, x: int, y: int, p: Dictionary) -> void:
	cv.ellipse(float(x), float(y) + 1.2, 5.0, 3.9, c(HIDE_DARK))
	cv.hline(x - 3, x + 1, y - 2, c(HIDE_MID))
	# Fur fringe over the brow.
	for i: int in [-4, -2, 0, 2]:
		cv.px(x + i, y - 2, c(COAT))
	_yeti_eye(cv, x - 4, y, str(p["eyes"]), true)
	_yeti_eye(cv, x + 2, y, str(p["eyes"]), false)
	cv.hline(x - 1, x, y + 1, c("BLUE_HI"))
	cv.hline(x - 1, x, y + 2, c(HIDE_MID))
	if p["mouth"]:
		cv.box(x - 3, y + 3, x + 2, y + 5, c("INK"))
		cv.hline(x - 2, x + 1, y + 5, c("RED_LO"))
		cv.px(x - 2, y + 3, c("WHITE"))
		cv.px(x + 1, y + 3, c("WHITE"))
	else:
		cv.hline(x - 3, x + 2, y + 4, c("INK"))
	# Tusks.
	cv.vline(x - 3, y + 3, y + 4, c("WHITE"))
	cv.vline(x + 2, y + 3, y + 4, c("WHITE"))


## The arms of the front and back views, drawn in two passes: `over` false = those the body
## hides (stretched away from the viewer), true = the others, over body and head.
func _front_arms(cv: Canvas, arms: String, by: int, front: bool, held: int, over: bool) -> void:
	var l: Vector2i = Vector2i(2, 24)
	var r: Vector2i = Vector2i(25, 24)
	var in_front: bool = true
	match arms:
		"swing_a":
			l = Vector2i(3, 22)
			r = Vector2i(24, 26)
		"swing_b":
			l = Vector2i(3, 26)
			r = Vector2i(24, 22)
		"up":
			l = Vector2i(1, 4)
			r = Vector2i(26, 4)
		"high":
			l = Vector2i(4, 1)
			r = Vector2i(23, 1)
		"slam":
			# Seen from behind the fists land to the sides of the body.
			l = Vector2i(9 if front else 1, 25)
			r = Vector2i(18 if front else 26, 25)
			in_front = front
		"rest":
			l = Vector2i(5, 25)
			r = Vector2i(22, 25)
		"hold":
			l = Vector2i(6, 6 - held)
			r = Vector2i(21, 6 - held)
		"fling":
			l = Vector2i(5 if front else 2, 16)
			r = Vector2i(22 if front else 25, 16)
			in_front = front
		"reach":
			l = Vector2i(6 if front else 2, 23)
			r = Vector2i(21 if front else 25, 23)
			in_front = front
		"flail":
			l = Vector2i(1, 9)
			r = Vector2i(26, 9)
	if over != in_front:
		return
	_yeti_arm(cv, 5, 13 + by, l.x, mini(l.y + (by if l.y > 12 and arms != "slam" else 0), 27), false)
	_yeti_arm(cv, 23, 13 + by, r.x, mini(r.y + (by if r.y > 12 and arms != "slam" else 0), 27), true)


func _yeti_side(p: Dictionary, flip: bool) -> Canvas:
	var cv: Canvas = canvas(32, 32)
	var by: int = p["by"]
	var hy: int = p["hy"]
	var lx: int = p["lean"]
	var arms: String = p["arms"]
	var lift: int = p["lift"]
	var held: int = p["boulder"]
	var near: Vector2i = Vector2i(8, 24)
	var far: Vector2i = Vector2i(4, 24)
	match arms:
		"swing_a":
			near = Vector2i(5, 23)
			far = Vector2i(11, 25)
		"swing_b":
			near = Vector2i(12, 24)
			far = Vector2i(2, 23)
		"up":
			near = Vector2i(19, 2)
			far = Vector2i(5, 3)
		"high":
			near = Vector2i(18, 1)
			far = Vector2i(6, 1)
		"slam":
			near = Vector2i(4, 26)
			far = Vector2i(1, 25)
		"rest":
			near = Vector2i(5, 25)
			far = Vector2i(2, 25)
		"hold":
			near = Vector2i(16 + lx, 6 - held)
			far = Vector2i(5 + lx, 6 - held)
		"fling":
			near = Vector2i(1, 18)
			far = Vector2i(1, 14)
		"reach":
			near = Vector2i(1, 22)
			far = Vector2i(1, 19)
		"flail":
			near = Vector2i(18, 3)
			far = Vector2i(2, 22)
	var shoulder: Vector2i = Vector2i(14 + lx, 14 + by)
	# Far arm, legs.
	_yeti_arm(cv, shoulder.x - 4, shoulder.y, far.x, mini(far.y, 27), true)
	var back_lift: int = maxi(0, -lift)
	var front_lift: int = maxi(0, lift)
	cv.box(19 + lx, 24, 24 + lx, 29 - back_lift, c(COAT_LO))
	_foot(cv, 18 + lx, 30 - back_lift)
	cv.box(12 + lx, 24, 17 + lx, 29 - front_lift, c(COAT))
	cv.vline(17 + lx, 24, 29 - front_lift, c(COAT_LO))
	_foot(cv, 11 + lx, 30 - front_lift)
	# Hunched back, highest behind the head.
	lump(cv, 18.0 + float(lx), 16.5 + float(by), 9.2, 8.6, COAT_LO, COAT, COAT_HI)
	_shag(cv, 11 + lx, 26 + lx, 24 + by, COAT, by)
	_shag(cv, 19 + lx, 26 + lx, 24 + by, COAT_LO, by)
	# Locks standing out along the back.
	for s: Vector2i in [Vector2i(20, 7), Vector2i(23, 9), Vector2i(25, 12), Vector2i(26, 16), Vector2i(26, 20)]:
		cv.box(s.x + lx, s.y + by, s.x + 1 + lx, s.y + 1 + by, c(COAT if s.y < 10 else COAT_LO))
		cv.px(s.x + 2 + lx, s.y + by, c(COAT if s.y < 10 else COAT_LO))
	_strokes(cv, [Vector2i(19, 12), Vector2i(22, 16), Vector2i(17, 20), Vector2i(21, 21)], by)
	if held >= 0:
		_held_boulder(cv, 13.0 + float(lx), 6.0 - float(held))
	# Head, low and forward.
	var hcx: float = 9.5 + float(lx)
	var hcy: float = 13.0 + float(hy)
	var head: Canvas = canvas(32, 32)
	lump(head, hcx, hcy, 6.0, 5.6, COAT_LO, COAT, COAT_HI)
	var ix: int = roundi(hcx)
	var iy: int = roundi(hcy)
	_shag(head, ix - 3, ix + 5, iy + 5, COAT, 2)
	head.vline(ix - 1, iy - 7, iy - 5, c(COAT_HI))
	head.vline(ix + 1, iy - 6, iy - 5, c(COAT))
	# Face toward the left.
	head.ellipse(hcx - 3.0, hcy + 1.2, 3.6, 3.8, c(HIDE_DARK))
	head.hline(ix - 5, ix - 2, iy - 2, c(HIDE_MID))
	head.px(ix - 4, iy - 2, c(COAT))
	head.px(ix - 2, iy - 2, c(COAT))
	_yeti_eye(head, ix - 4, iy, str(p["eyes"]), true)
	head.box(ix - 7, iy + 1, ix - 6, iy + 2, c("BLUE_HI"))
	head.px(ix - 6, iy + 2, c(HIDE_MID))
	if p["mouth"]:
		head.box(ix - 6, iy + 3, ix - 2, iy + 5, c("INK"))
		head.hline(ix - 5, ix - 3, iy + 5, c("RED_LO"))
		head.px(ix - 4, iy + 3, c("WHITE"))
	else:
		head.hline(ix - 6, ix - 2, iy + 4, c("INK"))
	head.vline(ix - 5, iy + 3, iy + 4, c("WHITE"))
	_put(cv, head)
	_horn(cv, ix + 1, maxi(iy - 10, 1), false)
	# Near arm.
	_yeti_arm(cv, shoulder.x, shoulder.y, near.x, mini(near.y + (by if near.y > 12 and arms in ["down", "swing_a", "swing_b"] else 0), 27), false)
	cv.outline(c("INK"))
	if flip:
		cv.flip_x()
	return cv
