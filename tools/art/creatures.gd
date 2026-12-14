extends "res://tools/art/art_module.gd"
## Non-humanoid enemy sheets (chars/): slime, wolf, cave bat, forest troll.
## Drawn from shaded shapes with per-frame pose offsets, outlined in INK.
## Silhouettes and colors are distinct at a glance: blue blob, grey quadruped,
## purple winged, big grey-green brute with a club.

const FUR: PackedStringArray = ["STONE_LO", "STONE", "STONE_HI"]
const GEL: PackedStringArray = ["WATER_DEEP", "WATER", "WATER_HI"]
const BAT: PackedStringArray = ["PURPLE_LO", "PURPLE", "PURPLE"]
const TROLL: PackedStringArray = ["STONE_LO", "STONE", "STONE_HI"]


func build() -> void:
	_slime()
	_wolf()
	_bat()
	_troll()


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


# --- Slime -------------------------------------------------------------------------

## Dome with a flat bottom resting on `bottom`; eyes: "open", "angry", "x".
func _slime_frame(rx: float, ry: float, bottom: int, eyes: String, mouth: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var cy: float = float(bottom) + 1.0 - ry
	ball(cv, 8.0, cy, rx, ry, GEL, 0.05)
	# Flatten everything below the resting line.
	for y: int in range(bottom + 1, 16):
		cv.hline(0, 15, y, Canvas.CLEAR)
	cv.hline(roundi(8.0 - rx + 1.0), roundi(8.0 + rx - 2.0), bottom, c("WATER_DEEP"))
	# Shine.
	var top: int = roundi(cy - ry)
	cv.px(roundi(8.0 - rx * 0.45), top + 2, c("CREAM"))
	cv.px(roundi(8.0 - rx * 0.45) + 1, top + 1, c("CREAM"))
	var ey: int = roundi(cy) - 1
	match eyes:
		"open":
			for ex: int in [6, 10]:
				cv.vline(ex, ey, ey + 1, c("INK"))
		"angry":
			for ex2: int in [6, 10]:
				cv.px(ex2, ey + 1, c("INK"))
				cv.px(ex2, ey, c("INK"))
			cv.px(5, ey - 1, c("INK"))
			cv.px(11, ey - 1, c("INK"))
		"x":
			for ex3: int in [6, 10]:
				cv.px(ex3 - 1, ey - 1, c("INK"))
				cv.px(ex3 + 1, ey - 1, c("INK"))
				cv.px(ex3, ey, c("INK"))
				cv.px(ex3 - 1, ey + 1, c("INK"))
				cv.px(ex3 + 1, ey + 1, c("INK"))
	if mouth:
		cv.hline(7, 9, ey + 3, c("INK"))
		cv.px(8, ey + 4, c("INK"))
	cv.outline(c("INK"))
	return cv


func _slime() -> void:
	var frames: Array[Canvas] = [
		_slime_frame(5.5, 4.5, 14, "open", false),
		_slime_frame(6.0, 4.0, 14, "open", false),
		# Hop: squash, stretch up, airborne, land.
		_slime_frame(6.5, 3.5, 14, "open", false),
		_slime_frame(4.5, 5.5, 12, "open", false),
		_slime_frame(5.0, 5.0, 10, "open", false),
		_slime_frame(6.0, 4.0, 14, "open", false),
		# Attack: deep squash wind-up, tall lunge with open mouth, recover.
		_slime_frame(7.0, 3.0, 14, "angry", false),
		_slime_frame(4.5, 6.5, 13, "angry", true),
		_slime_frame(6.0, 4.5, 14, "open", false),
		# Hurt: flattened, crossed eyes.
		_slime_frame(6.5, 3.5, 14, "x", false),
	]
	var actions: Array[Array] = [["idle", 2], ["move", 4], ["attack", 3], ["hurt", 1]]
	_add_sheet("slime", frames, frames.size(), Vector2i(16, 16), ["any"], actions, "slime enemy (hops); no facing, one row")


# --- Wolf --------------------------------------------------------------------------

## Pose for the wolf: body offset, head offset, leg phase, mouth, eyes.
func _wolf_pose(action: String, f: int) -> Dictionary:
	var p: Dictionary = {"bx": 0, "by": 0, "hx": 0, "hy": 0, "legs": 0, "mouth": false, "eyes": "open", "crouch": false}
	match action:
		"idle":
			p["by"] = f
			p["hy"] = f
		"walk":
			p["legs"] = [1, 0, 2, 0][f]
			p["by"] = [0, 1, 0, 1][f]
			p["hy"] = p["by"]
		"attack":
			match f:
				0:
					p["bx"] = 1
					p["by"] = 1
					p["hx"] = 1
					p["hy"] = 2
					p["crouch"] = true
					p["mouth"] = true
				1:
					p["bx"] = -1
					p["hx"] = -2
					p["hy"] = -1
					p["legs"] = 3
					p["mouth"] = true
				2:
					p["hy"] = 1
		"hurt":
			p["bx"] = 1
			p["hx"] = 2
			p["hy"] = -1
			p["eyes"] = "closed"
	return p


func _wolf_frame(dir: int, action: String, f: int) -> Canvas:
	var p: Dictionary = _wolf_pose(action, f)
	var cv: Canvas = canvas(16, 16)
	var bx: int = p["bx"]
	var by: int = p["by"]
	var hx: int = p["hx"]
	var hy: int = p["hy"]
	var legs: int = p["legs"]
	var fur: Color = c("STONE")
	var fur_lo: Color = c("STONE_LO")
	var fur_hi: Color = c("STONE_HI")
	var eye: Color = c("GOLD")
	if dir == 1 or dir == 2:
		# Side view, facing left. Legs: phase 0 stand, 1/2 stride, 3 stretched lunge.
		var front: Array[int] = [5, 6]
		var back: Array[int] = [11, 12]
		var spread: Array[int] = [0, 0]
		match legs:
			1:
				spread = [-1, 1]
			2:
				spread = [1, -1]
			3:
				spread = [-2, 2]
		var leg_top: int = 11 + by
		var ground: int = 14
		if p["crouch"]:
			ground = 14
		cv.line(front[0] + spread[0] + bx, ground, front[0] + bx, leg_top, fur_lo)
		cv.line(back[1] + spread[1] + bx, ground, back[1] + bx, leg_top, fur_lo)
		cv.line(front[1] - spread[0] + bx, ground, front[1] + bx, leg_top, fur)
		cv.line(back[0] - spread[1] + bx, ground, back[0] + bx, leg_top, fur)
		# Tail.
		cv.thick_line(12 + bx, 8 + by, 14 + bx, 6 + by - (1 if action == "attack" and f == 0 else 0), 1, fur_lo)
		cv.px(14 + bx, 6 + by, fur_hi)
		# Body.
		ball(cv, 9.0 + float(bx), 9.5 + float(by), 4.6, 2.6, FUR, 0.0)
		cv.hline(6 + bx, 11 + bx, 11 + by, c("TAN"))
		# Head, ears, snout.
		var hcx: float = 4.5 + float(hx)
		var hcy: float = 7.0 + float(hy)
		ball(cv, hcx, hcy, 2.7, 2.5, FUR, 0.15)
		cv.px(4 + hx, 4 + hy, fur)
		cv.px(5 + hx, 4 + hy, fur_lo)
		cv.px(5 + hx, 3 + hy, fur_lo)
		cv.box(1 + hx, 7 + hy, 3 + hx, 8 + hy, fur_hi)
		cv.px(1 + hx, 7 + hy, c("INK"))
		if p["mouth"]:
			cv.hline(1 + hx, 3 + hx, 9 + hy, c("RED_LO"))
			cv.px(2 + hx, 9 + hy, c("CREAM"))
		if p["eyes"] == "open":
			cv.px(4 + hx, 6 + hy, eye)
		else:
			cv.hline(3 + hx, 4 + hx, 6 + hy, c("INK"))
		cv.outline(c("INK"))
		if dir == 2:
			cv.flip_x()
		return cv
	if dir == 0:
		# Facing the camera: long muzzle toward the viewer, chest, two front legs.
		var l_lift: int = 1 if legs == 2 else 0
		var r_lift: int = 1 if legs == 1 else 0
		ball(cv, 8.0, 10.0 + float(by), 4.6, 3.0, FUR, -0.1)
		cv.box(4, 11 + by, 5, 14 - l_lift, fur)
		cv.box(10, 11 + by, 11, 14 - r_lift, fur_lo)
		cv.px(4, 14 - l_lift, fur_hi)
		cv.px(10, 14 - r_lift, fur)
		var hy0: int = 5 + hy
		ball(cv, 8.0, float(hy0) + 0.5, 3.4, 2.6, FUR, 0.15)
		# Pointed ears.
		cv.box(4, hy0 - 3, 5, hy0 - 2, fur)
		cv.px(4, hy0 - 4, fur)
		cv.box(10, hy0 - 3, 11, hy0 - 2, fur_lo)
		cv.px(11, hy0 - 4, fur_lo)
		# Muzzle with nose at the tip, light chest below.
		cv.box(6, hy0 + 2, 9, hy0 + 4, fur_hi)
		cv.box(7, hy0 + 5, 8, hy0 + 5, fur_hi)
		cv.hline(7, 8, hy0 + 5, c("INK"))
		cv.box(6, hy0 + 6, 9, hy0 + 7, c("TAN"))
		if p["mouth"]:
			cv.hline(6, 9, hy0 + 6, c("RED_LO"))
			cv.px(6, hy0 + 6, c("CREAM"))
			cv.px(9, hy0 + 6, c("CREAM"))
		if p["eyes"] == "open":
			cv.px(6, hy0, eye)
			cv.px(9, hy0, eye)
		else:
			cv.px(6, hy0, c("INK"))
			cv.px(9, hy0, c("INK"))
		cv.outline(c("INK"))
		return cv
	# Facing away: narrow back with a dark saddle, ears, bushy tail toward the viewer.
	var l2: int = 1 if legs == 1 else 0
	var r2: int = 1 if legs == 2 else 0
	cv.box(4, 10 + by, 5, 14 - l2, fur)
	cv.box(10, 10 + by, 11, 14 - r2, fur_lo)
	ball(cv, 8.0, 8.5 + float(by), 3.4, 4.2, FUR, 0.0)
	cv.box(7, 5 + by, 8, 11 + by, fur_lo)
	var hy1: int = 3 + hy
	ball(cv, 8.0, float(hy1) + 0.5, 2.6, 2.1, FUR, 0.1)
	cv.box(7, hy1, 8, hy1 + 1, fur_lo)
	cv.px(5, hy1 - 2, fur)
	cv.box(5, hy1 - 1, 6, hy1 - 1, fur)
	cv.px(10, hy1 - 2, fur_lo)
	cv.box(9, hy1 - 1, 10, hy1 - 1, fur_lo)
	var tail_dx: int = [0, -1, 0, 1][f % 4] if action == "walk" else 0
	cv.box(7 + tail_dx, 12 + by, 8 + tail_dx, 14, fur)
	cv.hline(7 + tail_dx, 8 + tail_dx, 14, fur_hi)
	cv.outline(c("INK"))
	return cv


func _wolf() -> void:
	var actions: Array[Array] = [["idle", 2], ["walk", 4], ["attack", 3], ["hurt", 1]]
	var frames: Array[Canvas] = []
	for dir: int in range(4):
		for a: Array in actions:
			for f: int in range(int(a[1])):
				frames.append(_wolf_frame(dir, a[0], f))
	_add_sheet("wolf", frames, 10, Vector2i(16, 16), ["down", "left", "right", "up"], actions, "wolf enemy (fast, packs of 2-3)")


# --- Cave bat ----------------------------------------------------------------------

## wing: -2 raised high, -1 up, 0 level, 1 down; body_dy moves the body.
func _bat_frame(wing: int, body_dy: int, mouth: bool, eyes: String) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var cy: int = 8 + body_dy
	var tip_y: int = cy + [-6, -4, 0, 4][wing + 2]
	var mid_y: int = cy + [-3, -2, 0, 2][wing + 2]
	for side: int in [-1, 1]:
		var sx: int = 8 if side > 0 else 7
		var pts: PackedVector2Array = [
			Vector2(float(sx), float(cy - 1)),
			Vector2(float(sx + side * 4) + 0.5, float(mid_y - 1)),
			Vector2(float(sx + side * 7) + 0.5, float(tip_y)),
			Vector2(float(sx + side * 5) + 0.5, float(mid_y + 2)),
			Vector2(float(sx + side * 3) + 0.5, float(mid_y + 1)),
			Vector2(float(sx), float(cy + 2)),
		]
		poly(cv, pts, c("PURPLE_LO"))
		# Wing bone along the top edge.
		cv.line(sx, cy - 1, sx + side * 4, mid_y - 1, c("PURPLE"))
		cv.line(sx + side * 4, mid_y - 1, sx + side * 7, tip_y, c("PURPLE"))
	ball(cv, 7.5, float(cy) + 0.5, 2.6, 3.0, BAT, 0.0)
	# Ears.
	cv.px(6, cy - 3, c("PURPLE"))
	cv.px(9, cy - 3, c("PURPLE_LO"))
	cv.px(6, cy - 2, c("PURPLE"))
	cv.px(9, cy - 2, c("PURPLE"))
	if eyes == "open":
		cv.px(6, cy, c("RED"))
		cv.px(9, cy, c("RED"))
	else:
		cv.px(6, cy, c("INK"))
		cv.px(9, cy, c("INK"))
	if mouth:
		cv.hline(7, 8, cy + 2, c("INK"))
		cv.px(7, cy + 3, c("CREAM"))
		cv.px(8, cy + 3, c("CREAM"))
	else:
		cv.px(7, cy + 2, c("CREAM"))
		cv.px(8, cy + 2, c("CREAM"))
	cv.outline(c("INK"))
	return cv




func _bat() -> void:
	var frames: Array[Canvas] = [
		_bat_frame(-1, 0, false, "open"),
		_bat_frame(0, 1, false, "open"),
		_bat_frame(1, 1, false, "open"),
		_bat_frame(0, 0, false, "open"),
		# Attack: wings raised high and fangs bared (wind-up), dive, recover.
		_bat_frame(-2, -1, true, "open"),
		_bat_frame(1, 2, true, "open"),
		_bat_frame(0, 0, false, "open"),
		_bat_frame(1, 2, false, "closed"),
	]
	var actions: Array[Array] = [["fly", 4], ["attack", 3], ["hurt", 1]]
	_add_sheet("cave_bat", frames, frames.size(), Vector2i(16, 16), ["any"], actions, "cave bat enemy (rocky hills, erratic flight); no facing, one row")


# --- Forest troll ------------------------------------------------------------------

func _troll_pose(action: String, f: int) -> Dictionary:
	# club: "carry", "raised", "high", "smash", "low", "none"; lift: raised leg (stomp).
	var p: Dictionary = {"by": 0, "hy": 0, "hx": 0, "club": "carry", "arms": "down", "lift": 0, "mouth": false, "eyes": "open", "lean": 0}
	match action:
		"idle":
			p["by"] = f
			p["hy"] = f
		"walk":
			p["by"] = [0, 1, 0, 1][f]
			p["hy"] = p["by"]
			p["lift"] = [1, 0, -1, 0][f]
		"attack_a":
			# Overhead club smash.
			p["club"] = ["raised", "high", "smash", "low"][f]
			p["lean"] = [1, 1, -1, 0][f]
			p["by"] = [0, -1, 2, 1][f]
			p["hy"] = [-1, -1, 2, 1][f]
			p["mouth"] = f == 2
		"attack_b":
			# Stomp: arms up and leg raised (wind-up), slam down, roar, recover.
			p["arms"] = ["up", "up", "wide", "down"][f]
			p["lift"] = [2, 3, 0, 0][f]
			p["by"] = [-1, -2, 2, 1][f]
			p["hy"] = [-1, -2, 2, 1][f]
			p["club"] = "none" if f < 3 else "carry"
			p["mouth"] = f >= 1 and f <= 2
		"hurt":
			p["lean"] = 2
			p["hy"] = -1
			p["eyes"] = "closed"
			p["mouth"] = true
	return p


func _club(cv: Canvas, x0: int, y0: int, x1: int, y1: int) -> void:
	# Thick knobbed end at (x1, y1).
	cv.thick_line(x0, y0, x1, y1, 3, c("WOOD"))
	cv.ellipse(float(x1) + 1.5, float(y1) + 1.5, 3.0, 3.0, c("WOOD"))
	cv.bevel(c("WOOD"), c("WOOD_HI"), c("WOOD_LO"))
	cv.px(x1, y1 + 1, c("WOOD_LO"))
	cv.px(x1 + 2, y1, c("WOOD_LO"))


func _troll_frame(dir: int, action: String, f: int) -> Canvas:
	var p: Dictionary = _troll_pose(action, f)
	var cv: Canvas = canvas(32, 32)
	var by: int = p["by"]
	var hy: int = p["hy"]
	var lean: int = p["lean"]
	var lift: int = p["lift"]
	var club: String = p["club"]
	var arms: String = p["arms"]
	var skin: Color = c("STONE")
	var skin_lo: Color = c("STONE_LO")
	var moss: Color = c("GRASS_LO")
	var side: bool = dir == 1 or dir == 2
	if side:
		# Facing left: hunched back, head low and forward.
		var lx: int = lean
		# Legs.
		var back_lift: int = maxi(0, -lift)
		var front_lift: int = maxi(0, lift)
		cv.box(18 + lx, 23 + by, 21 + lx, 30 - back_lift, skin_lo)
		cv.box(12 + lx, 23 + by, 15 + lx, 30 - front_lift, skin)
		cv.box(11 + lx, 30 - front_lift, 15 + lx, 30 - front_lift, skin_lo)
		cv.box(18 + lx, 30 - back_lift, 22 + lx, 30 - back_lift, c("INK") if back_lift > 0 else skin_lo)
		# Club behind for carry/low states.
		if club == "carry":
			_club(cv, 9 + lx, 24 + by, 4 + lx, 28 + by)
		# Body.
		ball(cv, 17.0 + float(lx), 17.0 + float(by), 8.0, 8.0, TROLL, 0.0)
		cv.box(12 + lx, 22 + by, 22 + lx, 24 + by, c("WOOD_LO"))
		cv.hline(12 + lx, 22 + lx, 22 + by, c("WOOD"))
		for m: Vector2i in [Vector2i(19, 10), Vector2i(20, 10), Vector2i(21, 11), Vector2i(17, 9), Vector2i(23, 13)]:
			cv.px(m.x + lx, m.y + by, moss)
		# Head.
		var hx: int = lean
		ball(cv, 10.0 + float(hx), 14.0 + float(hy), 4.5, 4.2, TROLL, 0.15)
		cv.hline(7 + hx, 11 + hx, 12 + hy, skin_lo)
		cv.px(8 + hx, 13 + hy, c("RED") if p["eyes"] == "open" else c("INK"))
		cv.px(6 + hx, 14 + hy, skin)
		cv.px(5 + hx, 15 + hy, skin_lo)
		cv.box(7 + hx, 16 + hy, 8 + hx, 17 + hy, c("CREAM"))
		cv.px(7 + hx, 15 + hy, c("CREAM"))
		if p["mouth"]:
			cv.hline(5 + hx, 9 + hx, 17 + hy, c("INK"))
		# Near arm + club.
		match club:
			"raised":
				cv.thick_line(16 + lx, 14 + by, 18 + lx, 7 + by, 2, skin)
				_club(cv, 18 + lx, 7 + by, 24 + lx, 1)
			"high":
				cv.thick_line(16 + lx, 14 + by, 19 + lx, 6 + by, 2, skin)
				_club(cv, 19 + lx, 6 + by, 26 + lx, 2)
			"smash":
				cv.thick_line(14 + lx, 16 + by, 8 + lx, 22 + by, 2, skin)
				_club(cv, 8 + lx, 23 + by, 1, 26)
			"low":
				cv.thick_line(15 + lx, 16 + by, 11 + lx, 23 + by, 2, skin)
				_club(cv, 10 + lx, 24 + by, 4 + lx, 27)
			"carry":
				cv.thick_line(15 + lx, 15 + by, 11 + lx, 23 + by, 2, skin)
			"none":
				if arms == "up":
					cv.thick_line(15 + lx, 14 + by, 13 + lx, 5 + by, 2, skin)
					cv.box(12 + lx, 3 + by, 14 + lx, 5 + by, skin)
				elif arms == "wide":
					cv.thick_line(15 + lx, 16 + by, 6 + lx, 20 + by, 2, skin)
					cv.box(4 + lx, 19 + by, 6 + lx, 21 + by, skin)
		cv.outline(c("INK"))
		if dir == 2:
			cv.flip_x()
		return cv

	var front: bool = dir == 0
	# Legs (short, thick).
	var ll: int = maxi(0, lift)
	var rl: int = maxi(0, -lift)
	cv.box(10, 24 + by, 14, 30 - ll, skin_lo)
	cv.box(18, 24 + by, 22, 30 - rl, skin_lo)
	cv.box(9, 30 - ll, 14, 30 - ll, c("INK") if ll > 1 else skin_lo)
	cv.box(18, 30 - rl, 23, 30 - rl, skin_lo)
	if not front and club != "none":
		_club(cv, 26, 20 + by, 27, 7 + by)
	# Body.
	ball(cv, 16.0, 18.0 + float(by), 9.0, 8.0, TROLL, -0.05)
	cv.box(10, 23 + by, 22, 25 + by, c("WOOD_LO"))
	cv.hline(10, 22, 23 + by, c("WOOD"))
	for m2: Vector2i in [Vector2i(10, 14), Vector2i(11, 13), Vector2i(21, 12), Vector2i(22, 13), Vector2i(15, 11), Vector2i(16, 11)]:
		cv.px(m2.x, m2.y + by, moss)
	# Arms.
	var left_hand: Vector2i = Vector2i(5, 24)
	var right_hand: Vector2i = Vector2i(27, 24)
	match arms:
		"up":
			left_hand = Vector2i(6, 4)
			right_hand = Vector2i(26, 4)
		"wide":
			left_hand = Vector2i(2, 20)
			right_hand = Vector2i(30, 20)
	if club in ["raised", "high"]:
		right_hand = Vector2i(23, 5) if club == "raised" else Vector2i(19, 3)
	elif club == "smash":
		right_hand = Vector2i(20, 28)
	cv.thick_line(9, 14 + by, left_hand.x, left_hand.y + by, 3, skin)
	cv.thick_line(21, 14 + by, right_hand.x, right_hand.y + by, 3, skin_lo if not front else skin)
	cv.ellipse(float(left_hand.x) + 1.5, float(left_hand.y + by) + 1.5, 2.2, 2.2, skin)
	cv.ellipse(float(right_hand.x) + 1.5, float(right_hand.y + by) + 1.5, 2.2, 2.2, skin)
	# Club in front.
	if front:
		match club:
			"carry":
				_club(cv, right_hand.x + 1, right_hand.y + by - 1, 26, 10 + by)
			"raised":
				_club(cv, right_hand.x + 1, right_hand.y + by, 26, 0)
			"high":
				_club(cv, right_hand.x, right_hand.y + by, 12, 0)
			"smash":
				_club(cv, right_hand.x + 1, right_hand.y + by, 14, 28)
			"low":
				_club(cv, right_hand.x + 1, right_hand.y + by - 1, 27, 27)
	# Head.
	var hcy: float = 11.0 + float(hy)
	if front:
		ball(cv, 16.0, hcy, 5.5, 4.8, TROLL, 0.15)
		cv.hline(12, 20, roundi(hcy) - 2, skin_lo)
		var eye: Color = c("RED") if p["eyes"] == "open" else c("INK")
		cv.px(13, roundi(hcy) - 1, eye)
		cv.px(19, roundi(hcy) - 1, eye)
		cv.box(15, roundi(hcy), 17, roundi(hcy) + 1, c("STONE"))
		cv.px(16, roundi(hcy) + 1, skin_lo)
		# Tusks.
		cv.box(12, roundi(hcy) + 2, 12, roundi(hcy) + 4, c("CREAM"))
		cv.box(20, roundi(hcy) + 2, 20, roundi(hcy) + 4, c("CREAM"))
		cv.px(13, roundi(hcy) + 3, c("PARCHMENT"))
		cv.px(19, roundi(hcy) + 3, c("PARCHMENT"))
		if p["mouth"]:
			cv.hline(14, 18, roundi(hcy) + 3, c("INK"))
			cv.hline(14, 18, roundi(hcy) + 4, c("RED_LO"))
	else:
		ball(cv, 16.0, hcy, 5.0, 4.4, TROLL, 0.1)
		for m3: Vector2i in [Vector2i(14, 8), Vector2i(15, 7), Vector2i(17, 8)]:
			cv.px(m3.x, m3.y + hy, moss)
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
