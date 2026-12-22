extends "res://tools/art/art_module.gd"
## Non-humanoid enemy sheets (chars/): slime, wolf, cave bat, forest troll, in the Pat
## World style (docs/SPEC.md 9.2): chunky round shapes lit from the top-left with clean
## colour bands (lump()), big 2x2 eyes, a 1 px INK outline, no baked ground shadow (the
## views draw shadows). Silhouettes and colours differ at a glance: pink blob, grey-blue
## wolf, purple bat, big grey-blue brute with moss and a wooden club. The ice slime and the
## frost wolf (SPEC 10.2) are the slime and the wolf in clear blue with ice shards on top;
## the yeti has its own module (yeti.gd).

const CLEAR: Color = Color(0, 0, 0, 0)
## Wolf colours (the wolf_pelt item uses the same).
const FUR_LO: String = "STONE_LO"
const FUR: String = "STONE"
const FUR_HI: String = "STONE_HI"
const PALE: String = "CREAM"
## Wolf coats: fur light / mid / dark, pale parts, eye glint, ice shards down the back.
const WOLF_COAT: Dictionary = {"hi": FUR_HI, "mid": FUR, "lo": FUR_LO, "pale": PALE, "glint": "GOLD", "ice": false}
const FROST_COAT: Dictionary = {"hi": "ICE", "mid": "BLUE_HI", "lo": "BLUE", "pale": "SNOW", "glint": "WHITE", "ice": true}


func build() -> void:
	_slime()
	_wolf()
	_bat()
	_troll()
	_ice_slime()
	_frost_wolf()


func _sheet_meta(id: String, cell: Vector2i, rows: PackedStringArray, actions: Array[Array]) -> void:
	var action_map: Dictionary = {}
	var first: int = 0
	for a: Array in actions:
		action_map[a[0]] = [first, a[1]]
		first += int(a[1])
	var info: Dictionary = {
		"image": "chars/%s.png" % id,
		"cell": [cell.x, cell.y],
		"rows": Array(rows),
		"columns": first,
		"actions": action_map,
		"anchor": [cell.x / 2, cell.y - 1],
	}
	for a2: Array in actions:
		if String(a2[0]).begins_with("attack"):
			info["windup_frame"] = "frame 0 of every attack action is the wind-up pose (hold it as the telegraph)"
	add_json("chars/%s.json" % id, info, "frame layout for chars/%s.png" % id)


func _add_sheet(id: String, frames: Array[Canvas], cols: int, cell: Vector2i, rows: PackedStringArray, actions: Array[Array], purpose: String) -> void:
	var action_map: Dictionary = {}
	var first: int = 0
	for a: Array in actions:
		action_map[a[0]] = [first, a[1]]
		first += int(a[1])
	add_png("chars/%s.png" % id, pack(frames, cols), {
		"purpose": purpose, "cell": [cell.x, cell.y], "rows": rows.size(), "columns": cols,
		"actions": action_map, "sidecar": "chars/%s.json" % id,
	})
	_sheet_meta(id, cell, rows, actions)


# --- Shared details ----------------------------------------------------------------

## 2x2 eye with its top-left at (x, y). kind: "open" (highlight top-left), "angry" (a
## slanted lid: the inner top pixel is skin), "hurt" (a > or < chevron, 3 rows),
## "shut" (a 2 px line). `left` is the eye on the screen's left (its chevron points
## right, its angry lid is on the left).
func _eye(cv: Canvas, x: int, y: int, kind: String, left: bool, glint: String = "WHITE") -> void:
	var ink: Color = c("INK")
	match kind:
		"open":
			cv.box(x, y, x + 1, y + 1, ink)
			cv.px(x, y, c(glint))
		"angry":
			# The inner top pixel is cut away: the lid slants down toward the nose.
			cv.box(x, y + 1, x + 1, y + 1, ink)
			cv.px(x if left else x + 1, y, ink)
		"hurt":
			var back: int = x if left else x + 1
			var tip: int = x + 1 if left else x
			cv.px(back, y, ink)
			cv.px(tip, y + 1, ink)
			cv.px(back, y + 2, ink)
		"shut":
			cv.hline(x, x + 1, y + 1, ink)


# --- Slime -------------------------------------------------------------------------

## Round pink dome resting on `bottom`; eyes "open", "angry" or "hurt"; mouth "smile",
## "open" or "none". `ramp_names` = body dark, mid, light; `shards` ice shards stand on it.
func _slime_frame(rx: float, ry: float, bottom: int, eyes: String, mouth: String,
		ramp_names: PackedStringArray = ["PINK_LO", "PINK", "BLUSH"], shards: bool = false) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var cy: float = float(bottom) + 1.0 - ry
	if shards:
		_slime_shards(cv, rx, cy, ry)
	lump(cv, 8.0, cy, rx, ry, ramp_names[0], ramp_names[1], ramp_names[2])
	# Flat base: nothing below the resting row, a darker row on it.
	for y: int in range(bottom + 1, 16):
		cv.hline(0, 15, y, CLEAR)
	for x: int in range(16):
		if cv.solid(x, bottom):
			cv.px(x, bottom, c(ramp_names[0]))
	# Shine on the top-left.
	var top: int = roundi(cy - ry)
	var sx: int = roundi(8.0 - rx * 0.55)
	cv.px(sx + 1, top + 1, c("WHITE"))
	cv.px(sx, top + 2, c("WHITE"))
	cv.px(sx, top + 3, c(ramp_names[2]))
	# Big eyes and a small mouth.
	var ey: int = roundi(cy) - 1
	_eye(cv, 5, ey, eyes, true)
	_eye(cv, 9, ey, eyes, false)
	match mouth:
		"smile":
			cv.hline(7, 8, ey + 3, c(ramp_names[0]))
		"open":
			cv.hline(7, 8, ey + 2, c("INK"))
			cv.hline(6, 9, ey + 3, c("INK"))
			cv.hline(7, 8, ey + 3, c("RED_LO"))
	cv.outline(c("INK"))
	return cv


## Crown of three ice shards growing out of the top of a slime body (drawn before it):
## a tall one in the middle, the outer two leaning away.
func _slime_shards(cv: Canvas, rx: float, cy: float, ry: float) -> void:
	for side: int in [-1, 1, 0]:
		var off: float = 3.0 * float(side)
		var root: int = roundi(cy - ry * sqrt(maxf(1.0 - off * off / (rx * rx), 0.0))) + 1
		var x: int = 7 + 3 * side
		var tall: int = 4 if side == 0 else 3
		for i: int in range(tall + 1):
			var lean: int = side if i >= 2 else 0
			cv.px(x + lean, root - i, c("WHITE"))
			if i < tall:
				cv.px(x + 1 + lean, root - i, c("SKY" if i > 0 else "BLUE_HI"))


func _slime() -> void:
	var frames: Array[Canvas] = [
		_slime_frame(5.6, 4.6, 14, "open", "smile"),
		_slime_frame(6.1, 4.2, 14, "open", "smile"),
		# Hop: squash, stretch up, airborne, land.
		_slime_frame(6.6, 3.7, 14, "open", "smile"),
		_slime_frame(4.8, 5.6, 12, "open", "smile"),
		_slime_frame(5.2, 5.1, 10, "open", "smile"),
		_slime_frame(6.1, 4.2, 14, "open", "smile"),
		# Attack: deep squash with angry eyes (wind-up), tall lunge with an open mouth,
		# recover.
		_slime_frame(7.1, 3.4, 14, "angry", "none"),
		_slime_frame(4.9, 6.6, 13, "angry", "open"),
		_slime_frame(6.1, 4.6, 14, "open", "smile"),
		# Hurt: flattened, squinting.
		_slime_frame(6.8, 3.6, 14, "hurt", "open"),
	]
	var actions: Array[Array] = [["idle", 2], ["move", 4], ["attack", 3], ["hurt", 1]]
	_add_sheet("slime", frames, frames.size(), Vector2i(16, 16), ["any"], actions, "slime enemy (hops); no facing, one row")


## The slime of the snow: clear blue, a little lower (room for its shards).
func _ice_slime() -> void:
	var body: PackedStringArray = ["BLUE", "BLUE_HI", "SKY"]
	var frames: Array[Canvas] = [
		_slime_frame(5.6, 4.3, 14, "open", "smile", body, true),
		_slime_frame(6.1, 3.9, 14, "open", "smile", body, true),
		_slime_frame(6.6, 3.6, 14, "open", "smile", body, true),
		_slime_frame(5.0, 4.6, 13, "open", "smile", body, true),
		_slime_frame(5.3, 4.0, 12, "open", "smile", body, true),
		_slime_frame(6.1, 3.9, 14, "open", "smile", body, true),
		_slime_frame(7.1, 3.4, 14, "angry", "none", body, true),
		_slime_frame(5.2, 5.0, 14, "angry", "open", body, true),
		_slime_frame(6.1, 4.2, 14, "open", "smile", body, true),
		_slime_frame(6.8, 3.6, 14, "hurt", "open", body, true),
	]
	var actions: Array[Array] = [["idle", 2], ["move", 4], ["attack", 3], ["hurt", 1]]
	_add_sheet("ice_slime", frames, frames.size(), Vector2i(16, 16), ["any"], actions, "ice slime enemy of the snow (hops); no facing, one row")


# --- Wolf --------------------------------------------------------------------------

## Wolf templates (16 px wide rows, '.' transparent): H h d fur light, mid, dark;
## C pale muzzle, chest and tail tip; e INK nose. Eyes are drawn on top (_eye()).
const WOLF_SIDE_HEAD: PackedStringArray = [
	"...H..d.........",
	"..HHh.dd........",
	"..HHHhhd........",
	".HHHhhhhd.......",
	".HHhhhhhhd......",
	"HHhhhhhhhd......",
	"eCCChhhhhd......",
	".CCCChhhd.......",
	"..CCChd.........",
]
const WOLF_SIDE_BODY: PackedStringArray = [
	".........HH.....",
	"....hHHHHHHHh...",
	"....hhhhhhhhhhH.",
	"....hhhhhhhhhhhH",
	"....dhhhhhhhdhhd",
	"....ddCCCCCddd..",
]
const WOLF_FRONT_HEAD: PackedStringArray = [
	"...H........d...",
	"...HH......dd...",
	"...HHhhhhhhdd...",
	"..HHHhhhhhhhdd..",
	"..HHhhhhhhhhhd..",
	"..HHhhhhhhhhhd..",
	"..HHhhhhhhhhhd..",
	"..HhhCCeeCChhd..",
	"...hhCCCCCChd...",
	"...dCCCCCCCCd...",
]
const WOLF_FRONT_BODY: PackedStringArray = [
	"...hhhhhhhhhd...",
	"....dhCCCChd....",
	".....d.CC.d.....",
]
const WOLF_BACK_HEAD: PackedStringArray = [
	"...H........d...",
	"...HH......dd...",
	"...HHhhhhhhdd...",
	"..HHhhhhhhhhdd..",
	"..HHhhhhhhhhhd..",
	"..Hhhhhhhhhhhd..",
	"..hhhhhhhhhhhd..",
]
const WOLF_BACK_BODY: PackedStringArray = [
	"...ddddddddddd..",
	"...hhhhhdhhhhd..",
	"..Hhhhhhdhhhhhd.",
	"..hhhhhhdhhhhhd.",
	"...hhhhhhhhhd...",
]


## Pose for the wolf: body and head offsets, legs ("stand", "a", "b", "lunge",
## "crouch", "lift_l", "lift_r"), mouth, eyes, tail lift.
func _wolf_pose(action: String, f: int) -> Dictionary:
	var p: Dictionary = {"bx": 0, "by": 0, "hx": 0, "hy": 0, "legs": "stand", "mouth": false, "eyes": "open", "tail": 0}
	match action:
		"idle":
			p["hy"] = f
		"walk":
			p["legs"] = ["a", "stand", "b", "stand"][f]
			p["by"] = [0, -1, 0, -1][f]
			p["hy"] = p["by"]
			p["tail"] = [0, 1, 0, 1][f]
		"attack":
			match f:
				0:
					# Wind-up: crouched low, head down and back, snarling, tail up.
					p["bx"] = 1
					p["by"] = 1
					p["hx"] = 1
					p["hy"] = 2
					p["legs"] = "crouch"
					p["mouth"] = true
					p["eyes"] = "angry"
					p["tail"] = -1
				1:
					# Lunge: stretched forward, jaws open.
					p["bx"] = -1
					p["hx"] = -1
					p["hy"] = -1
					p["legs"] = "lunge"
					p["mouth"] = true
					p["eyes"] = "angry"
				2:
					p["hy"] = 1
		"hurt":
			p["bx"] = 1
			p["hx"] = 2
			p["hy"] = -1
			p["eyes"] = "hurt"
			p["tail"] = 1
	return p


## One leg, 2 px wide, from (x_top, top) to (x_bottom, 14): near legs light then dark,
## far legs dark.
func _wolf_leg(cv: Canvas, coat: Dictionary, x_top: int, x_bottom: int, top: int, far: bool) -> void:
	var rows: int = maxi(14 - top, 1)
	for y: int in range(top, 15):
		var x: int = x_top + roundi(float(x_bottom - x_top) * float(y - top) / float(rows))
		cv.px(x, y, c(coat["lo"] if far else coat["mid"]))
		cv.px(x + 1, y, c(coat["lo"]))


func _wolf_frame(coat: Dictionary, dir: int, action: String, f: int) -> Canvas:
	var p: Dictionary = _wolf_pose(action, f)
	var cv: Canvas = canvas(16, 16)
	var bx: int = p["bx"]
	var by: int = p["by"]
	var hx: int = p["hx"]
	var hy: int = p["hy"]
	var legs: String = p["legs"]
	var eyes: String = p["eyes"]
	var tail: int = p["tail"]
	var lg: Dictionary[String, Color] = legend({"H": coat["hi"], "h": coat["mid"], "d": coat["lo"], "C": coat["pale"], "e": "INK"})
	var shard: Dictionary[String, Color] = legend({"w": "WHITE", "s": "SKY"})
	var ice: bool = coat["ice"]
	var glint: String = coat["glint"]
	var top: int = 12 + by + (1 if legs == "crouch" else 0)
	if dir == 1 or dir == 2:
		# Side view, facing left. Legs [top x, bottom x]: far front, far back, near front,
		# near back.
		var lx: Array[Array] = [[6, 6], [11, 11], [3, 3], [12, 12]]
		match legs:
			"a":
				lx = [[6, 7], [11, 10], [3, 2], [12, 13]]
			"b":
				lx = [[6, 5], [11, 12], [3, 4], [12, 11]]
			"lunge":
				lx = [[6, 4], [11, 13], [3, 1], [12, 13]]
		for i: int in 2:
			_wolf_leg(cv, coat, int(lx[i][0]) + bx, int(lx[i][1]) + bx, top, true)
		cv.stamp(WOLF_SIDE_BODY, bx, 6 + by, lg)
		if tail != 0:
			# Tail raised (or tucked): the tip moves a row.
			cv.px(15 + bx, 8 + by - tail, c(coat["hi"]))
		if ice:
			# Ice shards along the back, leaning to the tail.
			cv.stamp(PackedStringArray(["..w...w..", ".ws..ws..", ".ws..ws.w"]), 6 + bx, 4 + by, shard)
		for i2: int in range(2, 4):
			_wolf_leg(cv, coat, int(lx[i2][0]) + bx, int(lx[i2][1]) + bx, top, false)
		cv.stamp(WOLF_SIDE_HEAD, hx, 2 + hy, lg)
		if p["mouth"]:
			cv.hline(1 + hx, 3 + hx, 9 + hy, c("INK"))
			cv.px(1 + hx, 10 + hy, c("WHITE"))
			cv.px(2 + hx, 10 + hy, c("RED_LO"))
		_eye(cv, 2 + hx, 6 + hy, eyes, false, glint)
		cv.outline(c("INK"))
		if dir == 2:
			cv.flip_x()
		return cv
	if dir == 0:
		# Facing the camera: big head over a pale chest and two front legs.
		var l_lift: int = 1 if legs == "b" else 0
		var r_lift: int = 1 if legs == "a" else 0
		cv.stamp(WOLF_FRONT_BODY, 0, 10 + by, lg)
		_wolf_leg(cv, coat, 4, 4, top + l_lift, false)
		_wolf_leg(cv, coat, 10, 10, top + r_lift, false)
		if l_lift > 0:
			cv.hline(4, 5, 14, CLEAR)
		if r_lift > 0:
			cv.hline(10, 11, 14, CLEAR)
		cv.stamp(WOLF_FRONT_HEAD, 0, 1 + hy, lg)
		if p["mouth"]:
			cv.hline(6, 9, 10 + hy, c("INK"))
			cv.px(6, 11 + hy, c("WHITE"))
			cv.px(9, 11 + hy, c("WHITE"))
			cv.hline(7, 8, 11 + hy, c("RED_LO"))
		if ice:
			cv.stamp(PackedStringArray(["w..", "ws.", "wsw", "ws."]), 7, 1 + hy, shard)
		_eye(cv, 4, 6 + hy, eyes, true, glint)
		_eye(cv, 10, 6 + hy, eyes, false, glint)
		cv.outline(c("INK"))
		return cv
	# Facing away: ears and the back of the head, a dark stripe down the back, a bushy
	# wagging tail with a pale tip, hind legs.
	var l2: int = 1 if legs == "a" else 0
	var r2: int = 1 if legs == "b" else 0
	_wolf_leg(cv, coat, 4, 4, top + l2, false)
	_wolf_leg(cv, coat, 10, 10, top + r2, false)
	if l2 > 0:
		cv.hline(4, 5, 14, CLEAR)
	if r2 > 0:
		cv.hline(10, 11, 14, CLEAR)
	cv.stamp(WOLF_BACK_BODY, 0, 8 + by, lg)
	cv.stamp(WOLF_BACK_HEAD, 0, 1 + hy, lg)
	var wag: int = [0, -1, 0, 1][f % 4] if action == "walk" else 0
	cv.stamp(PackedStringArray(["hd", "hd", "CC", "CC"]), 7 + wag, 11 + by - tail, lg)
	if ice:
		cv.stamp(PackedStringArray(["w..", "ws.", "wsw", "ws.", "...", "w..", "ws.", "ws."]), 7, 1 + hy, shard)
	cv.outline(c("INK"))
	return cv


func _wolf() -> void:
	_wolf_sheet("wolf", WOLF_COAT, "wolf enemy (fast, packs of 2-3)")


func _frost_wolf() -> void:
	_wolf_sheet("frost_wolf", FROST_COAT, "frost wolf enemy of the snow (packs of 2-3): blue coat, ice shards down the back")


func _wolf_sheet(id: String, coat: Dictionary, purpose: String) -> void:
	var actions: Array[Array] = [["idle", 2], ["walk", 4], ["attack", 3], ["hurt", 1]]
	var frames: Array[Canvas] = []
	for dir: int in range(4):
		for a: Array in actions:
			for f: int in range(int(a[1])):
				frames.append(_wolf_frame(coat, dir, a[0], f))
	_add_sheet(id, frames, 10, Vector2i(16, 16), ["down", "left", "right", "up"], actions, purpose)


# --- Cave bat ----------------------------------------------------------------------

## wing: -2 raised high, -1 up, 0 level, 1 down; body_dy moves the body; eyes "open",
## "angry" or "hurt"; fangs bared or not.
func _bat_frame(wing: int, body_dy: int, fangs: bool, eyes: String) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var cy: int = 8 + body_dy
	var tip_y: int = cy + [-6, -4, 0, 4][wing + 2]
	var mid_y: int = cy + [-3, -2, 0, 2][wing + 2]
	for side: int in [-1, 1]:
		var sx: float = 8.0 + float(side) * 1.5
		var pts: PackedVector2Array = [
			Vector2(sx, float(cy - 1)),
			Vector2(sx + float(side) * 3.5, float(mid_y - 1)),
			Vector2(sx + float(side) * 6.5, float(tip_y)),
			Vector2(sx + float(side) * 5.0, float(mid_y + 2)),
			Vector2(sx + float(side) * 3.0, float(mid_y + 1)),
			Vector2(sx, float(cy + 2)),
		]
		poly(cv, pts, c("PURPLE_LO"))
		# Wing bone along the top edge.
		var bx0: int = roundi(sx)
		cv.line(bx0, cy - 1, bx0 + side * 3, mid_y - 1, c("PURPLE"))
		cv.line(bx0 + side * 3, mid_y - 1, roundi(sx + float(side) * 6.5) - (1 if side > 0 else 0), tip_y, c("PURPLE"))
	# Round body with big ears (pink inside).
	cv.stamp(PackedStringArray(["H......d", "HP....Pd"]), 4, cy - 5, legend({"H": "PURPLE", "d": "PURPLE_LO", "P": "PINK"}))
	lump(cv, 8.0, float(cy), 3.6, 3.4, "PURPLE_LO", "PURPLE", "PURPLE")
	cv.px(5, cy - 2, c("PINK"))
	_eye(cv, 5, cy - 1, eyes, true)
	_eye(cv, 9, cy - 1, eyes, false)
	if fangs:
		cv.hline(7, 8, cy + 2, c("INK"))
		cv.px(7, cy + 3, c("WHITE"))
		cv.px(8, cy + 3, c("WHITE"))
	else:
		cv.px(7, cy + 2, c("WHITE"))
		cv.px(8, cy + 2, c("WHITE"))
	cv.outline(c("INK"))
	return cv


func _bat() -> void:
	var frames: Array[Canvas] = [
		_bat_frame(-1, 0, false, "open"),
		_bat_frame(0, 1, false, "open"),
		_bat_frame(1, 1, false, "open"),
		_bat_frame(0, 0, false, "open"),
		# Attack: wings raised high and fangs bared (wind-up), dive, recover.
		_bat_frame(-2, -1, true, "angry"),
		_bat_frame(1, 2, true, "angry"),
		_bat_frame(0, 0, false, "open"),
		_bat_frame(1, 2, false, "hurt"),
	]
	var actions: Array[Array] = [["fly", 4], ["attack", 3], ["hurt", 1]]
	_add_sheet("cave_bat", frames, frames.size(), Vector2i(16, 16), ["any"], actions, "cave bat enemy (rocky hills, erratic flight); no facing, one row")


# --- Forest troll ------------------------------------------------------------------

const HIDE_LO: String = "STONE_LO"
const HIDE: String = "STONE"
const HIDE_HI: String = "STONE_HI"


func _troll_pose(action: String, f: int) -> Dictionary:
	# club: "carry", "raised", "high", "smash", "low", "none"; lift: raised leg (stomp).
	var p: Dictionary = {"by": 0, "hy": 0, "club": "carry", "arms": "down", "lift": 0, "mouth": false, "eyes": "open", "lean": 0}
	match action:
		"idle":
			p["by"] = f
			p["hy"] = f
		"walk":
			p["by"] = [0, 1, 0, 1][f]
			p["hy"] = p["by"]
			p["lift"] = [1, 0, -1, 0][f]
		"attack_a":
			# Overhead club smash: raised high behind the head (wind-up), top, smash, low.
			p["club"] = ["raised", "high", "smash", "low"][f]
			p["lean"] = [1, 1, -1, 0][f]
			p["by"] = [0, -1, 2, 1][f]
			p["hy"] = [-1, -1, 2, 1][f]
			p["mouth"] = f >= 1 and f <= 2
			p["eyes"] = "angry"
		"attack_b":
			# Stomp: both arms up and a leg raised (wind-up), higher, slam down roaring,
			# recover.
			p["arms"] = ["up", "up", "wide", "down"][f]
			p["lift"] = [2, 3, 0, 0][f]
			p["by"] = [-1, -2, 2, 1][f]
			p["hy"] = [-1, -2, 2, 1][f]
			p["club"] = "none" if f < 3 else "carry"
			p["mouth"] = f >= 1 and f <= 2
			p["eyes"] = "angry"
		"hurt":
			p["lean"] = 2
			p["hy"] = -1
			p["eyes"] = "hurt"
			p["mouth"] = true
	return p


## Wooden club from the fist at (x0, y0) to the knob at (x1, y1).
func _club(cv: Canvas, x0: int, y0: int, x1: int, y1: int) -> void:
	cv.thick_line(x0, y0, x1, y1, 2, c("WOOD"))
	cv.line(x0 + 1, y0 + 1, x1 + 1, y1 + 1, c("WOOD_LO"))
	lump(cv, float(x1) + 1.0, float(y1) + 1.0, 3.1, 3.1, "WOOD_LO", "WOOD", "WOOD_HI")
	cv.px(x1 + 2, y1 + 2, c("WOOD_LO"))
	cv.px(x1, y1 + 3, c("WOOD_LO"))


## Moss tuft (LEAF with a light tip) with its top-left at (x, y).
func _moss(cv: Canvas, x: int, y: int, wide: bool) -> void:
	var rows: PackedStringArray = [".l.l.", "lLLLl"] if wide else [".l.", "lLl"]
	cv.stamp(rows, x, y, legend({"l": "LEAF", "L": "LEAF_HI"}))


## Thick arm (3 px) from the shoulder to a round fist.
func _troll_arm(cv: Canvas, x0: int, y0: int, x1: int, y1: int, shade: bool) -> void:
	cv.thick_line(x0, y0, x1, y1, 3, c(HIDE_LO if shade else HIDE))
	lump(cv, float(x1) + 1.5, float(y1) + 1.5, 2.3, 2.3, HIDE_LO, HIDE, HIDE_HI)


func _troll_frame(dir: int, action: String, f: int) -> Canvas:
	var p: Dictionary = _troll_pose(action, f)
	var cv: Canvas = canvas(32, 32)
	var by: int = p["by"]
	var hy: int = p["hy"]
	var lean: int = p["lean"]
	var lift: int = p["lift"]
	var club: String = p["club"]
	var arms: String = p["arms"]
	var eyes: String = p["eyes"]
	if dir == 1 or dir == 2:
		# Facing left: hunched, the head low and forward, the hump mossy.
		var lx: int = lean
		var back_lift: int = maxi(0, -lift)
		var front_lift: int = maxi(0, lift)
		cv.box(18 + lx, 24 + by, 21 + lx, 30 - back_lift, c(HIDE_LO))
		cv.hline(17 + lx, 22 + lx, 30 - back_lift, c(HIDE_LO))
		if club == "carry":
			_club(cv, 9 + lx, 24 + by, 3 + lx, 26 + by)
		lump(cv, 17.0 + float(lx), 17.5 + float(by), 8.6, 8.0, HIDE_LO, HIDE, HIDE_HI)
		# Stone plates and moss on the hump.
		lump(cv, 20.0 + float(lx), 12.0 + float(by), 3.2, 2.2, "ROCK_LO", "ROCK", "ROCK_HI")
		_moss(cv, 17 + lx, 9 + by, true)
		_moss(cv, 22 + lx, 13 + by, false)
		# Loincloth.
		cv.box(11 + lx, 22 + by, 23 + lx, 24 + by, c("WOOD_LO"))
		cv.hline(11 + lx, 23 + lx, 22 + by, c("WOOD"))
		cv.box(12 + lx, 24 + by, 15 + lx, 30 - front_lift, c(HIDE))
		cv.box(14 + lx, 24 + by, 15 + lx, 30 - front_lift, c(HIDE_LO))
		cv.hline(11 + lx, 16 + lx, 30 - front_lift, c(HIDE_LO))
		# Head.
		var hx: int = lean
		var hcx: float = 9.5 + float(hx)
		var hcy: float = 13.0 + float(hy)
		# Jaw shadow on the body, so the head reads apart from it.
		cv.ellipse(hcx + 1.0, hcy + 1.0, 5.6, 5.0, c(HIDE_LO))
		lump(cv, hcx, hcy, 5.6, 5.0, HIDE_LO, HIDE, HIDE_HI)
		_moss(cv, 8 + hx, 7 + hy, false)
		var ex: int = 6 + hx
		var ey: int = 11 + hy
		cv.hline(ex - 1, ex + 3, ey - 1, c(HIDE_LO))
		_eye(cv, ex, ey, eyes, true, "GOLD")
		# Big nose, tusk, mouth.
		lump(cv, 4.0 + float(hx), 14.5 + float(hy), 1.8, 1.5, HIDE, HIDE_HI, HIDE_HI)
		cv.box(5 + hx, 16 + hy, 5 + hx, 17 + hy, c("CREAM"))
		if p["mouth"]:
			cv.hline(5 + hx, 9 + hx, 18 + hy, c("INK"))
			cv.hline(6 + hx, 8 + hx, 19 + hy, c("RED_LO"))
		else:
			cv.hline(6 + hx, 9 + hx, 18 + hy, c(HIDE_LO))
		# Near arm and club.
		match club:
			"raised":
				_troll_arm(cv, 16 + lx, 14 + by, 19 + lx, 6 + by, false)
				_club(cv, 20 + lx, 6 + by, 25 + lx, 1)
			"high":
				_troll_arm(cv, 16 + lx, 14 + by, 16 + lx, 4 + by, false)
				_club(cv, 17 + lx, 4 + by, 11 + lx, 0)
			"smash":
				_troll_arm(cv, 14 + lx, 16 + by, 8 + lx, 22 + by, false)
				_club(cv, 8 + lx, 23 + by, 1, 26)
			"low":
				_troll_arm(cv, 15 + lx, 16 + by, 11 + lx, 23 + by, false)
				_club(cv, 10 + lx, 24 + by, 4 + lx, 27)
			"carry":
				_troll_arm(cv, 15 + lx, 15 + by, 10 + lx, 22 + by, false)
			"none":
				if arms == "up":
					_troll_arm(cv, 15 + lx, 14 + by, 13 + lx, 3 + by, false)
				elif arms == "wide":
					_troll_arm(cv, 15 + lx, 16 + by, 5 + lx, 19 + by, false)
				else:
					_troll_arm(cv, 15 + lx, 15 + by, 10 + lx, 22 + by, false)
		cv.outline(c("INK"))
		if dir == 2:
			cv.flip_x()
		return cv

	var front: bool = dir == 0
	# Legs (short, thick).
	var ll: int = maxi(0, lift)
	var rl: int = maxi(0, -lift)
	cv.box(9, 24 + by, 14, 30 - ll, c(HIDE_LO))
	cv.box(18, 24 + by, 23, 30 - rl, c(HIDE_LO))
	cv.box(9, 24 + by, 10, 30 - ll, c(HIDE))
	cv.box(18, 24 + by, 19, 30 - rl, c(HIDE))
	if not front and club != "none":
		_club(cv, 26, 20 + by, 27, 6 + by)
	# Body.
	lump(cv, 16.0, 18.5 + float(by), 10.2, 7.8, HIDE_LO, HIDE, HIDE_HI)
	cv.box(8, 23 + by, 24, 25 + by, c("WOOD_LO"))
	cv.hline(8, 24, 23 + by, c("WOOD"))
	if front:
		cv.box(14, 25 + by, 18, 27 + by, c("WOOD_LO"))
	# Stone shoulder plates with moss.
	lump(cv, 8.0, 13.5 + float(by), 3.2, 2.3, "ROCK_LO", "ROCK", "ROCK_HI")
	lump(cv, 24.0, 13.5 + float(by), 3.2, 2.3, "ROCK_LO", "ROCK", "ROCK_HI")
	_moss(cv, 5, 10 + by, true)
	_moss(cv, 23, 10 + by, false)
	if not front:
		_moss(cv, 13, 15 + by, true)
		_moss(cv, 18, 19 + by, false)
	# Arms.
	var left_hand: Vector2i = Vector2i(4, 23)
	var right_hand: Vector2i = Vector2i(25, 23)
	match arms:
		"up":
			left_hand = Vector2i(5, 3)
			right_hand = Vector2i(24, 3)
		"wide":
			left_hand = Vector2i(1, 19)
			right_hand = Vector2i(28, 19)
	if club in ["raised", "high"]:
		right_hand = Vector2i(23, 4) if club == "raised" else Vector2i(19, 2)
	elif club == "smash":
		right_hand = Vector2i(19, 26)
	_troll_arm(cv, 7, 14 + by, left_hand.x, left_hand.y + by, false)
	_troll_arm(cv, 23, 14 + by, right_hand.x, right_hand.y + by, not front)
	if front:
		match club:
			"carry":
				_club(cv, right_hand.x + 1, right_hand.y + by - 1, 27, 9 + by)
			"raised":
				_club(cv, right_hand.x + 1, right_hand.y + by, 26, 0)
			"high":
				_club(cv, right_hand.x, right_hand.y + by, 12, 0)
			"smash":
				_club(cv, right_hand.x + 1, right_hand.y + by, 13, 27)
			"low":
				_club(cv, right_hand.x + 1, right_hand.y + by - 1, 27, 26)
	# Head: big and round, a moss cap.
	var hcy2: float = 10.5 + float(hy)
	cv.ellipse(16.0, hcy2 + 1.2, 6.8, 5.6, c(HIDE_LO))
	lump(cv, 16.0, hcy2, 6.6, 5.6, HIDE_LO, HIDE, HIDE_HI)
	var top: int = roundi(hcy2 - 5.6)
	_moss(cv, 11, top - 1, true)
	_moss(cv, 17, top, false)
	if front:
		var ey2: int = roundi(hcy2) - 1
		cv.hline(11, 21, ey2 - 1, c(HIDE_LO))
		_eye(cv, 12, ey2, eyes, true, "GOLD")
		_eye(cv, 19, ey2, eyes, false, "GOLD")
		lump(cv, 16.0, float(ey2) + 3.0, 2.1, 1.6, HIDE, HIDE_HI, HIDE_HI)
		# Underbite with tusks.
		var my: int = ey2 + 5
		if p["mouth"]:
			cv.hline(13, 19, my, c("INK"))
			cv.hline(14, 18, my + 1, c("RED_LO"))
		else:
			cv.hline(13, 19, my, c(HIDE_LO))
		cv.box(12, my - 1, 12, my, c("CREAM"))
		cv.box(20, my - 1, 20, my, c("CREAM"))
	cv.outline(c("INK"))
	return cv


func _troll() -> void:
	var actions: Array[Array] = [["idle", 2], ["walk", 4], ["attack_a", 4], ["attack_b", 4], ["hurt", 1]]
	var frames: Array[Canvas] = []
	for dir: int in range(4):
		for a: Array in actions:
			for f: int in range(int(a[1])):
				frames.append(_troll_frame(dir, a[0], f))
	_add_sheet("forest_troll", frames, 15, Vector2i(32, 32), ["down", "left", "right", "up"], actions, "forest troll mini-boss: attack_a = overhead club smash, attack_b = stomp")
