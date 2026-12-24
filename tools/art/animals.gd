extends "res://tools/art/art_module.gd"
## Farm and wild animals, their babies and the pets (chars/, docs/SPEC.md 11.3 and 11.11):
## chunky round bodies, big heads, big 2x2 eyes, a 1 px INK outline, lit from the top-left,
## no baked ground shadow (the views draw it). Sheet layout as the characters: rows down,
## left, right, up (right is the mirrored left row); columns idle 2, walk 4, hurt 1, eat 2.
##
## A species is one spec in Shapes.all(): ASCII templates per view ("side" faces left) for the
## body and the head, plus the leg places. _frame() composes them: far legs, body, tail, near
## legs, then the head on top with a shade line round it (_over()), INK outline last. The head
## moves on its own (breath, bob, grazing), so a template row must reach under it.
##
## Template letters (colours per species): H h d coat light, mid, dark; Q P p patch light, mid,
## dark; C c muzzle, its shade; N nostril; k K horn, shade; M m mane light, dark; r R red
## light, dark; a A beak or feet light, dark; w W white, its shade; f hoof; S s saddle parts.

const Shapes := preload("res://tools/art/animal_shapes.gd")
const DIRS: PackedStringArray = ["down", "left", "right", "up"]
const Creatures := preload("res://tools/art/creatures.gd")
const ACTIONS: Array[Array] = [["idle", 2], ["walk", 4], ["hurt", 1], ["eat", 2]]


func build() -> void:
	for s: Dictionary in Shapes.all():
		_sheet(s)
	_tame_wolf()
	_baby_dragon()


# --- Frame composition -------------------------------------------------------------

## Pose of one frame: body (by) and head (hx, hy) offsets, the walk phase of the legs
## ("stand", "a", "b"), eyes ("open", "shut", "hurt"), tail swing and grazing.
func _pose(action: String, f: int) -> Dictionary:
	var p: Dictionary = {"by": 0, "hx": 0, "hy": 0, "legs": "stand", "eyes": "open", "tail": 0, "eat": false}
	match action:
		"idle":
			p["hy"] = f
		"walk":
			p["legs"] = ["a", "stand", "b", "stand"][f]
			p["by"] = [0, -1, 0, -1][f]
			p["hy"] = p["by"]
			p["tail"] = [-1, 0, 1, 0][f]
		"hurt":
			p["by"] = -1
			p["hx"] = 1
			p["hy"] = -1
			p["eyes"] = "hurt"
			p["tail"] = 1
		"eat":
			p["eat"] = true
			p["hy"] = -f
			p["eyes"] = ["open", "shut"][f]
	return p


## Lays `part` over the canvas: where it touches art below it, the ring around it turns
## `shade`, so the head reads apart from the body without a hard INK line. `on` maps a colour
## below to its own shade instead (a dark line across a white belly would cut it in two).
func _over(cv: Canvas, part: Canvas, shade: Color, on: Dictionary = {}) -> void:
	for y: int in range(cv.h):
		for x: int in range(cv.w):
			if part.solid(x, y) or not cv.solid(x, y):
				continue
			if part.solid(x - 1, y) or part.solid(x + 1, y) or part.solid(x, y - 1) or part.solid(x, y + 1):
				cv.px(x, y, on.get(cv.get_c(x, y), shade))
	cv.blit_image(part.img, 0, 0)


## One leg, `w` px wide, straight from (x, top) to the ground row, its foot moved by `step`;
## far legs are all shade. The last row is the hoof.
func _leg(cv: Canvas, s: Dictionary, x: int, step: int, top: int, ground: int, far: bool, w: int) -> void:
	var colors: Array = s["leg_colors"]
	var sock: String = s.get("sock", "")
	var rows: int = maxi(ground - top, 1)
	for y: int in range(top, ground + 1):
		var ox: int = x + roundi(float(step) * float(y - top) / float(rows))
		for i: int in range(w):
			var col: String = colors[1] if far or i == w - 1 and w > 1 else colors[0]
			if y == ground:
				col = s["hoof"]
			elif not sock.is_empty() and y >= ground - 2:
				col = sock if i < w - 1 or w == 1 else "TAN"
			cv.px(ox + i, y, c(col))


## A bird's foot: toes to the front (side view) or a 3 px foot (front view).
func _bird_foot(cv: Canvas, s: Dictionary, x: int, ground: int, side: bool) -> void:
	cv.px(x - 1, ground, c(s["hoof"]))
	if not side:
		cv.px(x + 1, ground, c(s["hoof"]))


func _frame(s: Dictionary, dir: int, action: String, f: int) -> Canvas:
	var cell: Vector2i = s["cell"]
	var lg: Dictionary[String, Color] = legend(_strings(s["colors"]))
	lg["e"] = c("INK")
	var p: Dictionary = _pose(action, f)
	var view: String = ["front", "side", "side", "back"][dir]
	var v: Dictionary = s[view]
	var cv: Canvas = canvas(cell.x, cell.y)
	if s.get("hop", false) and action == "walk":
		# A leap: crouch, up, over, down; nothing touches the ground in the middle.
		p["by"] = [0, -1, -2, 0][f]
		p["hy"] = [1, -1, -2, 0][f]
	if s.get("sway", false) and action == "walk":
		p["sway"] = [-1, 0, 1, 0][f]
	var by: int = p["by"]
	var ground: int = cell.y - 2
	var w: int = s["leg_w"]
	var top: int = int(s["leg_top"]) + by
	var bird: bool = s.get("bird", false)
	var legs: Array = v["legs"]
	var walk: String = p["legs"]
	var shade: Color = c(s["shade"])
	var shade_on: Dictionary = {}
	for under: String in s.get("shade_on", {}):
		shade_on[c(under)] = c(s["shade_on"][under])
	top = int(v.get("leg_top", s["leg_top"])) + by
	var body_at: Vector2i = v["body_at"]
	var body: Canvas = canvas(cell.x, cell.y)
	body.stamp(PackedStringArray(v["body"]), body_at.x, body_at.y + by, lg)
	var tail: Canvas = canvas(cell.x, cell.y)
	if v.has("tail"):
		var tail_at: Vector2i = v["tail_at"]
		tail.stamp(PackedStringArray(v["tail"]), tail_at.x + (int(p["tail"]) if view == "back" else 0), tail_at.y + by, lg)
	var head: Canvas = _head(s, v, p, lg, view)
	if view == "side":
		var step: int = {"a": 1, "b": -1, "stand": 0}[walk]
		if legs.is_empty():
			step = 0
		elif bird:
			for i: int in 2:
				var bx: int = int(legs[2 + i]) + (step if i == 0 else -step)
				_leg(cv, s, bx, 0, top, ground, i == 1, w)
				_bird_foot(cv, s, bx, ground, true)
		else:
			# Far legs swing against the near ones.
			_leg(cv, s, int(legs[0]), step, top, ground, true, w)
			_leg(cv, s, int(legs[1]), -step, top, ground, true, w)
		cv.blit_image(tail.img, 0, 0)
		cv.blit_image(body.img, 0, 0)
		if not bird and not legs.is_empty():
			_leg(cv, s, int(legs[2]), -step, top, ground, false, w)
			_leg(cv, s, int(legs[3]), step, top, ground, false, w)
		_tack(cv, v, by, lg)
		_over(cv, head, shade, shade_on)
	else:
		var lift_l: int = 1 if walk == "a" else 0
		var lift_r: int = 1 if walk == "b" else 0
		if cell.y > 24:
			lift_l *= 2
			lift_r *= 2
		if not legs.is_empty():
			_leg(cv, s, int(legs[0]), 0, top, ground - lift_l, false, w)
			_leg(cv, s, int(legs[1]), 0, top, ground - lift_r, false, w)
		if bird:
			_bird_foot(cv, s, int(legs[0]), ground - lift_l, false)
			_bird_foot(cv, s, int(legs[1]), ground - lift_r, false)
		if view == "front":
			cv.blit_image(body.img, 0, 0)
			_tack(cv, v, by, lg)
			_over(cv, head, shade, shade_on)
		elif v.get("back_over", false):
			# Upright animals seen from behind: the head stands on the back.
			_over(cv, head, shade, shade_on)
			_over(cv, body, shade, shade_on)
		else:
			cv.blit_image(head.img, 0, 0)
			_over(cv, body, shade, shade_on)
			_tack(cv, v, by, lg)
			_over(cv, tail, shade)
	cv.outline(c("INK"))
	if dir == 2:
		cv.flip_x()
	return cv


## What a rider hides behind (chars/<id>_over.png, the same cells as the mount): his legs in
## the stirrups, and the mount's head when it comes towards the camera. The rider's sheets
## share the legs' colours (characters.gd: trousers PURPLE_LO, boots WOOD_LO).
func _rider_over(s: Dictionary, dir: int, action: String, f: int) -> Canvas:
	var cell: Vector2i = s["cell"]
	var cv: Canvas = canvas(cell.x, cell.y)
	var p: Dictionary = _pose(action, f)
	var by: int = p["by"]
	var view: String = ["front", "side", "side", "back"][dir]
	var lg: Dictionary[String, Color] = legend({"p": "PURPLE_LO", "q": "UI_SELECT", "f": "WOOD_LO", "F": "UMBER", "g": "GOLD"})
	var legs: Array = s["rider_legs"][view]
	for leg: Array in legs:
		var at: Vector2i = leg[0]
		cv.stamp(PackedStringArray(leg[1]), at.x, at.y + by, lg)
	if view == "front":
		var coat: Dictionary[String, Color] = legend(_strings(s["colors"]))
		cv.outline(c("INK"))
		var head: Canvas = _head(s, s[view], p, coat, view)
		head.outline(c("INK"))
		cv.blit_image(head.img, 0, 0)
	else:
		cv.outline(c("INK"))
	if dir == 2:
		cv.flip_x()
	return cv


## Sidecar entry telling a view how to seat a player on mount `s`.
func _rider_info(s: Dictionary) -> Dictionary:
	var offsets: Dictionary = {}
	for dir: int in DIRS.size():
		var seat: Vector2i = s["rider_seat"][["front", "side", "side", "back"][dir]]
		if dir == 2:
			seat.x = -seat.x
		var per_frame: Array = []
		for a: Array in ACTIONS:
			for f: int in range(int(a[1])):
				per_frame.append([seat.x, seat.y + int(_pose(a[0], f)["by"])])
		offsets[DIRS[dir]] = per_frame
	return {
		"over": "chars/%s_over.png" % s["id"],
		"player_frame": "idle, in the mount's direction",
		"hide_bottom_rows": 3,
		"offset": offsets,
		"rule": "draw the mount, then the player's sheet frame without its lowest rows (his legs), its feet point at the mount's feet point + offset[direction][column], then the same cell of the 'over' sheet",
	}


## The saddle and blanket of view `v`, if it has any.
func _tack(cv: Canvas, v: Dictionary, by: int, lg: Dictionary[String, Color]) -> void:
	if v.has("tack"):
		var at: Vector2i = v["tack_at"]
		cv.stamp(PackedStringArray(v["tack"]), at.x, at.y + by, lg)


## The head layer of a frame (template, eyes), on its own canvas.
func _head(s: Dictionary, v: Dictionary, p: Dictionary, lg: Dictionary[String, Color], view: String) -> Canvas:
	var cell: Vector2i = s["cell"]
	var head: Canvas = canvas(cell.x, cell.y)
	var at: Vector2i = v["head_at"]
	var rows: Array = v["head"]
	var eyes: Array = v.get("eyes", [])
	if p["eat"] and v.has("eat_head"):
		at = v["eat_at"]
		rows = v["eat_head"]
		eyes = v["eat_eyes"]
	elif p["eat"]:
		at += v["eat"]
	at += Vector2i(int(p["hx"]) if view == "side" else int(p.get("sway", 0)), int(p["hy"]))
	head.stamp(PackedStringArray(rows), at.x, at.y, lg)
	var bridle: String = "eat_bridle" if p["eat"] and v.has("eat_head") else "bridle"
	if v.has(bridle):
		head.stamp(PackedStringArray(v[bridle]), at.x, at.y, lg)
	if not eyes.is_empty():
		for i: int in eyes.size():
			var e: Vector2i = eyes[i]
			_eye(head, at.x + e.x, at.y + e.y, p["eyes"], view == "front" and i == 0)
	return head


## 2x2 eye with its top-left at (x, y): "open" (WHITE glint), "shut" (a line) or "hurt" (a
## chevron: > on the left eye of a front face, < otherwise).
func _eye(cv: Canvas, x: int, y: int, kind: String, left: bool) -> void:
	var ink: Color = c("INK")
	match kind:
		"open":
			cv.box(x, y, x + 1, y + 1, ink)
			cv.px(x, y, c("WHITE"))
		"shut":
			cv.hline(x, x + 1, y + 1, ink)
		"hurt":
			cv.px(x if left else x + 1, y - 1, ink)
			cv.px(x + 1 if left else x, y, ink)
			cv.px(x if left else x + 1, y + 1, ink)


func _strings(d: Dictionary) -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for k: String in d:
		out[k] = str(d[k])
	return out


# --- Sheets ------------------------------------------------------------------------

func _action_map(actions: Array[Array]) -> Dictionary:
	var out: Dictionary = {}
	var first: int = 0
	for a: Array in actions:
		out[a[0]] = [first, a[1]]
		first += int(a[1])
	return out


## Writes chars/<id>.png and its sidecar; `extra` is merged into the sidecar.
func _add_sheet(id: String, frames: Array[Canvas], cell: Vector2i, actions: Array[Array], purpose: String, extra: Dictionary = {}) -> void:
	@warning_ignore("integer_division")
	var cols: int = frames.size() / DIRS.size()
	var action_map: Dictionary = _action_map(actions)
	add_png("chars/%s.png" % id, pack(frames, cols), {
		"purpose": purpose, "cell": [cell.x, cell.y], "rows": DIRS.size(), "columns": cols,
		"actions": action_map, "sidecar": "chars/%s.json" % id,
	})
	@warning_ignore("integer_division")
	var info: Dictionary = {
		"image": "chars/%s.png" % id,
		"cell": [cell.x, cell.y],
		"rows": Array(DIRS),
		"columns": cols,
		"actions": action_map,
		"anchor": [cell.x / 2, cell.y - 1],
	}
	info.merge(extra)
	add_json("chars/%s.json" % id, info, "frame layout for chars/%s.png" % id)


func _sheet(s: Dictionary) -> void:
	var frames: Array[Canvas] = []
	for dir: int in range(4):
		for a: Array in ACTIONS:
			for f: int in range(int(a[1])):
				frames.append(_frame(s, dir, a[0], f))
	if not s.has("rider_seat"):
		_add_sheet(s["id"], frames, s["cell"], ACTIONS, s["purpose"])
		return
	_add_sheet(s["id"], frames, s["cell"], ACTIONS, s["purpose"], {"rider": _rider_info(s)})
	var over: Array[Canvas] = []
	for dir: int in range(4):
		for a: Array in ACTIONS:
			for f: int in range(int(a[1])):
				over.append(_rider_over(s, dir, a[0], f))
	@warning_ignore("integer_division")
	add_png("chars/%s_over.png" % s["id"], pack(over, over.size() / DIRS.size()), {
		"purpose": "drawn over a player riding %s: his legs, the mount's head from the front (same cells; see 'rider' in the sidecar)" % s["id"],
		"cell": [s["cell"].x, s["cell"].y], "rows": DIRS.size(), "sidecar": "chars/%s.json" % s["id"],
	})


# --- Tamed wolf --------------------------------------------------------------------

## Wolf sitting: "side" (facing left), "front", "back": body and head place.
const SIT: Dictionary[String, Array] = {
	"side": [
		"...hhhhhh.......",
		"...hhhhhhhh.....",
		"...CCHhhhhhh....",
		"...CChhhhhhhd...",
		"....hhdhhhhhd.H.",
		"....hhdhhhhhdHHh",
		"....HhdHHHhddCC.",
	],
	"front": [
		"....hhhhhhhd....",
		"...hhCCCCChhd...",
		"..HhhCCCCChhdd..",
		"..HhhhCCChhhdd..",
		"..hhhhhdhhhhdd..",
		"..HHhHhdHhHhdd..",
	],
	"back": [
		"....hhhhhhhd....",
		"...Hhhhdhhhhd...",
		"..HHhhhdhhhhdd..",
		"..Hhhhhdhhhhhd..",
		"..hhhhhhhhhhdd..",
		"..hhhhhhhhhhdd..",
	],
}


## The tamed wolf: the wolf's own frames (creatures.gd) with friendly eyes and a red collar
## with a gold tag, plus eating and sitting (stay).
func _tame_wolf() -> void:
	var wolf: Creatures = Creatures.new(pal)
	var coat: Dictionary = Creatures.WOLF_COAT.duplicate()
	coat["glint"] = "WHITE"
	var actions: Array[Array] = [["idle", 2], ["walk", 4], ["attack", 3], ["hurt", 1], ["eat", 2], ["sit", 2]]
	var frames: Array[Canvas] = []
	for dir: int in range(4):
		for a: Array in actions:
			for f: int in range(int(a[1])):
				var action: String = a[0]
				if action in ["eat", "sit"]:
					frames.append(_tame_pose(coat, dir, action, f))
					continue
				var pose: Dictionary = wolf._wolf_pose(action, f)
				var cv: Canvas = wolf._wolf_frame(coat, dir, action, f)
				_collar(cv, dir, Vector2i(int(pose["hx"]), int(pose["hy"])))
				frames.append(cv)
	_add_sheet("wolf_tame", frames, Vector2i(16, 16), actions, "tamed wolf (pet): red collar with a gold tag; sit = it stays", {
		"windup_frame": "frame 0 of attack is the wind-up pose",
	})


## Collar on a finished wolf frame, under the head moved by `at`.
func _collar(cv: Canvas, dir: int, at: Vector2i) -> void:
	var lg: Dictionary[String, Color] = legend({"r": "RED", "R": "RED_LO", "g": "GOLD", "a": "AMBER"})
	match dir:
		0:
			cv.stamp(PackedStringArray(["rrrrrrrR", "...ga..."]), 4 + at.x, 11 + at.y, lg)
		3:
			cv.stamp(PackedStringArray(["rrrrrrrR"]), 4, 8 + at.y, lg)
		_:
			var part: Canvas = canvas(16, 16)
			part.stamp(PackedStringArray([".....R", "....rR", "...rr.", "grrr..", "a....."]), 4 + at.x, 7 + at.y, lg)
			if dir == 2:
				part.flip_x()
			for y: int in 16:
				for x: int in 16:
					if part.solid(x, y) and cv.solid(x, y) and cv.get_c(x, y) != c("INK"):
						cv.px(x, y, part.get_c(x, y))


func _tame_pose(coat: Dictionary, dir: int, action: String, f: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var lg: Dictionary[String, Color] = legend({"H": coat["hi"], "h": coat["mid"], "d": coat["lo"], "C": coat["pale"], "e": "INK"})
	var view: String = ["front", "side", "side", "back"][dir]
	var eat: bool = action == "eat"
	var body: PackedStringArray = PackedStringArray(SIT[view])
	var head: PackedStringArray = {"front": Creatures.WOLF_FRONT_HEAD, "side": Creatures.WOLF_SIDE_HEAD, "back": Creatures.WOLF_BACK_HEAD}[view]
	var at: Vector2i = Vector2i(0, 1 + f)
	var eyes: String = "open"
	if view == "side" and not eat:
		at.y = f
	if eat:
		eyes = "shut" if f == 1 else "open"
		at = Vector2i(0, 5 - f) if view != "back" else Vector2i(0, 3 - f)
		match view:
			"side":
				body = Creatures.WOLF_SIDE_BODY
			"front":
				body = Creatures.WOLF_FRONT_BODY
			_:
				body = Creatures.WOLF_BACK_BODY
		for x: int in ([3, 6, 11, 12] if view == "side" else [4, 10]):
			for y: int in range(11, 15):
				cv.px(x, y, c(coat["mid"]))
				cv.px(x + 1, y, c(coat["lo"]))
	var body_y: int = 15 - body.size()
	if eat:
		body_y = {"front": 9, "side": 6, "back": 8}[view]
	if view == "back":
		cv.stamp(head, at.x, at.y, lg)
		cv.stamp(PackedStringArray(["rrrrrrrR"]), 4, maxi(at.y + 6, 7), legend({"r": "RED", "R": "RED_LO"}))
		cv.stamp(body, 0, body_y, lg)
		var wag: int = f * 2 - 1
		cv.stamp(PackedStringArray(["hd", "hd", "CC", "CC"]), 7 + wag, 11, lg)
		cv.outline(c("INK"))
		return cv
	cv.stamp(body, 0, body_y, lg)
	if eat and view == "side":
		at.y += 1
	cv.stamp(head, at.x, at.y, lg)
	if view == "side":
		_eye(cv, 2 + at.x, 4 + at.y, eyes, false)
	else:
		_eye(cv, 4, 5 + at.y, eyes, true)
		_eye(cv, 10, 5 + at.y, eyes, false)
		if not eat and f == 1:
			# Happy panting: the tongue out.
			cv.box(7, 9 + at.y, 8, 10 + at.y, c("ROSE"))
	cv.outline(c("INK"))
	if dir == 2:
		cv.flip_x()
	if not eat or view == "front":
		_collar(cv, dir, at - Vector2i(0, 1 if view == "front" else 2))
	return cv


# --- Baby dragon -------------------------------------------------------------------

const DRAGON_COLORS: Dictionary[String, String] = {
	"H": "ORANGE", "h": "EMBER", "d": "EMBER_LO", "b": "EMBER_PALE", "B": "EMBER_HI", "k": "CREAM", "K": "TAN", "N": "EMBER_DEEP",
	"l": "EMBER_LO", "m": "EMBER_HI", "M": "AMBER_LO", "P": "BLUSH", "e": "INK",
}
const DRAGON_FRONT_HEAD: PackedStringArray = [
	"..k........k..",
	"..kK......kK..",
	"...HHHHHHhh...",
	"..HHHHHHhhhh..",
	".HHHHHHHhhhhd.",
	".HHHHHHHhhhhd.",
	".HHHHHHHhhhhd.",
	".HHHHHHhhhhhd.",
	".PPHHHHHHhhPP.",
	"..hHNHHHNHhd..",
	"...dddddddd...",
]
const DRAGON_FRONT_BODY: PackedStringArray = [
	"..hbbbbbh..",
	".hhBBBBBhd.",
	".hbbbbbbbd.",
	".hhBBBBBhd.",
	".hhbbbbbhd.",
	"HHhhBBBhhHd",
	"kHh.ddd.hHk",
]
const DRAGON_BACK_HEAD: PackedStringArray = [
	"..k........k..",
	"..kK......kK..",
	"...HHHkKHhh...",
	"..HHHHHhhhhh..",
	".HHHHHkKhhhhd.",
	".HHHHhhhhhhhd.",
	".HHHhhkKhhhhd.",
	".Hhhhhhhhhhhd.",
	".hhhhhkKhhhdd.",
	"..dhhhhhhhdd..",
]
const DRAGON_BACK_BODY: PackedStringArray = [
	"..hhhkKhhd.",
	".Hhhhhhhhd.",
	".HhhhkKhhd.",
	".hhhhhhhhd.",
	".hhhhkKhdd.",
	"HHhhhhhhdHd",
	".Hd.....dH.",
]
const DRAGON_SIDE_HEAD: PackedStringArray = [
	".......kk...",
	"......kK.kk.",
	"..HHHHhhkK..",
	".HHHHHhhhhd.",
	".HHHHHhhhhd.",
	"HHHHHHhhhhd.",
	"HHHHHhhhhhd.",
	"NHHHhhPPhd..",
	"HHHhhhhhhd..",
	".ddddddd....",
]
const DRAGON_SIDE_BODY: PackedStringArray = [
	"..hhhhhh....",
	".bbhhhhhhh..",
	"BBbhhhhhhhd.",
	"bbbhhhhhhhhd",
	"BBbhhhhhhhdd",
	".bbHHhhhhdd.",
	".HHHhdHHHd..",
	"kHHd.kHHd...",
]
## Tail of the side view, from the body's end, its spade tip up; and swung a pixel lower.
const DRAGON_TAIL: PackedStringArray = [
	"..BB.",
	".BBBB",
	"..Bh.",
	"...h.",
	"h.hh.",
	"hhhd.",
	"hhd..",
]
## Right-hand wing seen from the front or behind: folded, up, level, down.
const DRAGON_WINGS: Dictionary[String, Array] = {
	"folded": ["ll..", "lmll", ".mml", ".mM.", "..M."],
	"up": ["....l..", "...lmll", "..lmmml", ".lmmmmM", "lmmmmM.", "lmM.M..", "l......"],
	"level": [".llll..", "lmmmmll", "lmmmmmm", ".mmMmMm", "..M...M"],
	"down": ["ll.....", "lmll...", ".mmmll.", ".mmmmml", "..MmmMm", "....M.M"],
}
## Near wing of the side view, its root at the bottom left.
const DRAGON_SIDE_WINGS: Dictionary[String, Array] = {
	"folded": ["lll...", "lmmll.", ".mmmml", "..MmMM"],
	"up": ["...ll..", "..lmml.", "..lmmml", ".lmmmmM", ".lmmmM.", "lmmMM..", "lmM...."],
	"level": ["lllll..", "lmmmmll", ".mmmmmm", "..MmMmM", "....M.."],
	"down": ["ll....", "lmml..", "lmmmm.", ".mmmmm", "..mMmM", "...M.."],
}
## Curled up asleep (sit), facing left.
const DRAGON_ASLEEP: PackedStringArray = [
	"......dhhhhhd.....",
	"..k.dHHhhhhhhhd...",
	"..KkHHhhhlllhhhd..",
	".HHHHHhhlmmmlhhhd.",
	"HHHHHHhhmmmmmhhhd.",
	"HHHHHHhhhMmMhhhhd.",
	"HeeHHHhhhhhhhhhdd.",
	"NHHPPhhhhhhhhhddhB",
	".HHHhdhhhhhhddhhBB",
	"..dddhhhhhhhhhhdB.",
]


## The hatchling: big head, stubby wings. Rows as the others; actions idle (on the ground),
## fly (also how it follows), attack (breathes in, puffs a little fire, rests), hurt, sit
## (asleep, curled up).
func _baby_dragon() -> void:
	var actions: Array[Array] = [["idle", 2], ["fly", 4], ["attack", 3], ["hurt", 1], ["sit", 2]]
	var frames: Array[Canvas] = []
	for dir: int in range(4):
		for a: Array in actions:
			for f: int in range(int(a[1])):
				frames.append(_dragon_asleep(dir, f) if a[0] == "sit" else _dragon_frame(dir, a[0], f))
	_add_sheet("baby_dragon", frames, Vector2i(24, 24), actions, "baby dragon (pet, hatches from the dragon egg); flies when it moves, sit = asleep, it stays", {
		"windup_frame": "frame 0 of attack is the wind-up pose",
	})


func _dragon_asleep(dir: int, f: int) -> Canvas:
	var cv: Canvas = canvas(24, 24)
	var lg: Dictionary[String, Color] = legend(DRAGON_COLORS)
	cv.stamp(DRAGON_ASLEEP, 3, 13, lg)
	if f == 1:
		# Breathing: the back rises a row.
		cv.stamp(DRAGON_ASLEEP.slice(0, 6), 3, 12, lg)
	cv.outline(c("INK"))
	# A curl of smoke from the nose.
	for p: Vector2i in ([Vector2i(2, 17), Vector2i(1, 16)] if f == 0 else [Vector2i(1, 15), Vector2i(2, 14), Vector2i(1, 13)]):
		cv.px(p.x, p.y, c("STONE_HI"))
	if dir >= 2:
		cv.flip_x()
	return cv


func _dragon_frame(dir: int, action: String, f: int) -> Canvas:
	var cv: Canvas = canvas(24, 24)
	var lg: Dictionary[String, Color] = legend(DRAGON_COLORS)
	var y: int = 0
	var hy: int = 0
	var wing: String = "folded"
	var eyes: String = "open"
	var fire: int = 0
	match action:
		"idle":
			hy = f
		"fly":
			wing = ["up", "level", "down", "level"][f]
			y = [-3, -4, -5, -4][f]
			hy = [1, 0, 0, 0][f]
		"attack":
			wing = ["up", "down", "folded"][f]
			hy = [-1, 1, 0][f]
			eyes = ["shut", "open", "open"][f]
			fire = [0, 2, 1][f]
		"hurt":
			wing = "level"
			hy = -1
			y = -1
			eyes = "hurt"
	var shade: Color = c("EMBER_LO")
	if dir == 1 or dir == 2:
		var side_wing: PackedStringArray = PackedStringArray(DRAGON_SIDE_WINGS[wing])
		var wing_at: Vector2i = Vector2i(12, {"folded": 13, "up": 7, "level": 11, "down": 13}[wing] + y)
		if wing != "folded":
			# The far wing peeks out behind.
			var far: Canvas = canvas(24, 24)
			far.stamp(side_wing, wing_at.x + 2, wing_at.y - 1, legend({"l": "EMBER_LO", "m": "AMBER_LO", "M": "AMBER_LO"}))
			cv.blit_image(far.img, 0, 0)
		cv.stamp(DRAGON_TAIL, 18, 13 + y - (f % 2 if action == "fly" else 0), lg)
		cv.stamp(DRAGON_SIDE_BODY, 8, 15 + y, lg)
		var head: Canvas = canvas(24, 24)
		var hx: int = -1 if fire == 2 else (1 if action == "hurt" else 0)
		head.stamp(DRAGON_SIDE_HEAD, 4 + hx, 6 + y + hy, lg)
		_eye(head, 7 + hx, 10 + y + hy, eyes, false)
		_over(cv, head, shade)
		var near: Canvas = canvas(24, 24)
		near.stamp(side_wing, wing_at.x, wing_at.y, lg)
		_over(cv, near, shade)
		cv.outline(c("INK"))
		if fire > 0:
			_puff(cv, Vector2i(3 + hx, 14 + y + hy), Vector2i(-1, 0), fire)
		if dir == 2:
			cv.flip_x()
		return cv
	var front: bool = dir == 0
	var rows: PackedStringArray = PackedStringArray(DRAGON_WINGS[wing])
	var wing_y: int = {"folded": 15, "up": 8, "level": 12, "down": 14}[wing] + y
	var wings: Canvas = canvas(24, 24)
	wings.stamp(rows, 16, wing_y, lg)
	wings.stamp(rows, 8 - rows[0].length(), wing_y, lg, true)
	if front:
		cv.blit_image(wings.img, 0, 0)
		cv.stamp(PackedStringArray(["..B.", ".BBB", "..h.", ".hd.", "hd.."]), 17, 17 + y, lg)
		cv.stamp(DRAGON_FRONT_BODY, 6, 16 + y, lg)
	else:
		cv.stamp(DRAGON_BACK_BODY, 6, 16 + y, lg)
	var head2: Canvas = canvas(24, 24)
	head2.stamp(DRAGON_FRONT_HEAD if front else DRAGON_BACK_HEAD, 5, 6 + y + hy, lg)
	if front:
		_eye(head2, 8, 11 + y + hy, eyes, true)
		_eye(head2, 14, 11 + y + hy, eyes, false)
	_over(cv, head2, shade)
	if not front:
		_over(cv, wings, shade)
		cv.stamp(PackedStringArray(["hd.", "hhd", ".hd", "BB.", "BBB", ".B."]), 11 + (f % 2), 18 + y - (1 if y < 0 else 0), lg)
	cv.outline(c("INK"))
	if fire > 0 and front:
		_puff(cv, Vector2i(11, 17 + y + hy), Vector2i(0, 1), fire)
	elif fire == 2:
		_puff(cv, Vector2i(11, 5 + y + hy), Vector2i(0, -1), 1)
	return cv


## A little puff of fire from `at` towards `dir`, `size` 1 or 2.
func _puff(cv: Canvas, at: Vector2i, dir: Vector2i, size: int) -> void:
	var side: Vector2i = Vector2i(dir.y, dir.x).abs()
	var n: int = 3 if size == 2 else 1
	for i: int in range(n + 1):
		var half: int = [0, 1, 1, 0][i] if size == 2 else 0
		for j: int in range(-half, half + 1):
			var q: Vector2i = at + dir * i + side * j
			cv.px(q.x, q.y, c("EMBER_HI" if absi(j) == 1 or i == n else ("EMBER_PALE" if i < 2 else "GOLD")))
