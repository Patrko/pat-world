extends "res://tools/art/animals.gd"
## The hatchling (chars/baby_dragon, 24x24 cells): the dragon of dragon.gd in baby
## proportions. The same deep ember red skin burnt black at the feet and along the back, cream
## horns that sweep outwards, cream spikes down the back, golden eyes with a slit under a heavy
## brow, dark belly plates with glowing cracks between the front legs, bat wings of dark skin
## with a glowing edge and a claw at the wrist. It stands on
## four legs as its parent does; its tail ends in a spade of horn. Big head, short snout,
## stubby wings.

const ACTION_LIST: Array[Array] = [["idle", 2], ["fly", 4], ["attack", 3], ["hurt", 1], ["sit", 2]]
const SKIN: Dictionary[String, String] = {
	"w": "CREAM", "t": "TAN", "H": "EMBER_MID", "h": "EMBER_LO", "m": "EMBER_DARK", "E": "EMBER_DEEP", "o": "EMBER_HI", "O": "EMBER",
	"N": "EMBER_DEEP", "e": "INK",
}
const FRONT_HEAD: PackedStringArray = [
	"ww............ww",
	".wwt........wwt.",
	"..wwt.t..t.wwt..",
	"...wwHwhhwhwt...",
	"...HHHHhhhhhm...",
	"..HHHHHhhhhhhm..",
	".EHHHHHhhhhhhmE.",
	"EEHHHHhhhhhhhmEE",
	".EHHHHhhhhhhhmE.",
	"...HHHHhhhhhm...",
	"....HNHhhhNm....",
	"....wmmmmmmw....",
]
const BACK_HEAD: PackedStringArray = [
	"ww............ww",
	".wwt........wwt.",
	"..wwt..ww..wwt..",
	"...wwHHwthhwt...",
	"...HHHhwthhhm...",
	"..HHHHhhhhhhhm..",
	".EHHHHhwthhhhmE.",
	"EEHHHhhwthhhhmEE",
	".EHHhhhhhhhhhmE.",
	"...hhhhwthhmm...",
	"....mhhwthmm....",
]
const FRONT_BODY: PackedStringArray = [
	"..HhhEEEEhhm..",
	".HHhEEEEEEhhm.",
	".HHhOooooOhhm.",
	".HhhEmEEmEhhm.",
	".Hhm.oooo.hhm.",
	".EmEm....mEmE.",
	".wwwE....wwwE.",
]
const BACK_BODY: PackedStringArray = [
	"..HHhhwthhhm..",
	".HEEhhwthhhhm.",
	".HEEEhhhhEEmE.",
	".HhEhhwthEEEE.",
	".Hhhm.wt.hEhm.",
	".EmEm....mEmE.",
	".wwwE....wwwE.",
]
const SIDE_HEAD: PackedStringArray = [
	"...........ww",
	".........wwt.",
	"......twwwt..",
	"....HHwwthw..",
	"...HHHhhhhtE.",
	"..HHHHhhhhmEE",
	"..HHHhhhhhmE.",
	".HHHHhhhhhhw.",
	"HNHHhhhhhhm..",
	"HHhhhhhhhmm..",
	"wmwmmhhhmm...",
	".mmmmmmm.....",
]
const SIDE_BODY: PackedStringArray = [
	"...hhhhhh.....",
	"..EhhhEEhh....",
	".ooohhhEEEEhm.",
	".EEEhhhHhEhhhm",
	".ooohhHHhhhEhm",
	"..EHhmEHhhhhhm",
	"..EmEmooEmEmm.",
	".wwwEm.wwwEm..",
]
## Tail of the side view from the end of the body, up to its spade.
const SIDE_TAIL: PackedStringArray = [
	"..w..",
	".wwt.",
	"wwwtt",
	"..t..",
	"..hm.",
	"t.hm.",
	"hhhm.",
	"hhm..",
]
const FRONT_TAIL: PackedStringArray = [
	".w..",
	"wwt.",
	"wtt.",
	".hm.",
	"hm..",
]
## Tail hanging down behind, seen from the back.
const BACK_TAIL: PackedStringArray = [
	".hm.",
	".hm.",
	".hm.",
	"wwtt",
	".wt.",
]
## Right-hand wing from the front or behind.
const WINGS: Dictionary[String, Array] = {
	"folded": [".w...", "Hhh..", "hEEh.", "hEEEh", ".oEEh", "..oEo", "...o."],
	"up": ["....w..", "...Hhh.", "..HEEEh", ".HEEEEo", ".HEEEo.", "HEEhEEo", "HEEEhEo", "hEEEoo.", "hEEo...", "hoo...."],
	"level": ["...w...", "HHhhhh.", "HEEEEEh", "hEEhEEE", ".oEEhEo", "..oo.oo"],
	"down": ["Hh.....", "HEhhw..", "hEEEhh.", ".hEEEEh", ".oEEhEE", "..oEEhE", "...oooo"],
}
## Near wing of the side view, its root at the bottom left.
const SIDE_WINGS: Dictionary[String, Array] = {
	"folded": ["..w.....", ".Hhhhh..", "HEEEEEhh", "hEEEEEEE", ".ohhEEoo", "...ooo.."],
	"up": ["....w....", "...Hhh...", "...HEEhh.", "..HEEEEEh", "..HEEEEo.", ".HEEhEEEo", ".HEEEhEo.", "HEEEEoo..", "HEEoo....", "hoo......"],
	"level": ["....w....", "HHhhhhhh.", "HEEEEEEEh", "hEEEhEEEE", ".oEEEhEEo", "..oooEoo.", ".....o..."],
	"down": ["HHh......", "HEEhhw...", "hEEEEhh..", ".hEEEEEh.", ".oEEhEEEh", "..oEEhEEo", "...oooEo.", "......o.."],
}
## Curled up asleep, facing left: the wing over its back like a blanket, the tail round it.
const ASLEEP: PackedStringArray = [
	".........w..w.....",
	"......HHHhEEhhw...",
	"ww...HHhhhhEEEhm..",
	".wwwtHhEEhEEEhEhm.",
	".HHwwthEEEhEEEhhhm",
	"HHHHhhhoEEhEEEohEm",
	"HeehhhhmoEoEEohEEm",
	"NHHhhhhmhwooowhhmm",
	"wmhhhhmmhhhhhhhhmm",
	".mmmmmhhhhmmmmmmm.",
	"..twwmmEmmmEmmm...",
]


func build() -> void:
	var frames: Array[Canvas] = []
	for dir: int in range(4):
		for a: Array in ACTION_LIST:
			for f: int in range(int(a[1])):
				frames.append(_baby_asleep(dir, f) if a[0] == "sit" else _baby_frame(dir, a[0], f))
	_add_sheet("baby_dragon", frames, Vector2i(24, 24), ACTION_LIST, "baby dragon (pet, hatches from the dragon egg); flies when it moves, sit = asleep, it stays", {
		"windup_frame": "frame 0 of attack is the wind-up pose",
	})


func _baby_asleep(dir: int, f: int) -> Canvas:
	var cv: Canvas = canvas(24, 24)
	var lg: Dictionary[String, Color] = legend(SKIN)
	cv.stamp(ASLEEP, 3, 12, lg)
	if f == 1:
		# Breathing: the back rises a row.
		cv.stamp(ASLEEP.slice(0, 6), 3, 11, lg)
	cv.outline(c("INK"))
	for p: Vector2i in ([Vector2i(2, 17), Vector2i(1, 16)] if f == 0 else [Vector2i(1, 15), Vector2i(2, 14), Vector2i(1, 13)]):
		cv.px(p.x, p.y, c("STONE_HI"))
	if dir >= 2:
		cv.flip_x()
	return cv


func _baby_pose(action: String, f: int) -> Dictionary:
	match action:
		"idle":
			return {"y": 0, "hx": 0, "hy": f, "wing": "folded", "eyes": "open", "fire": 0}
		"fly":
			return {"y": [-2, -3, -4, -3][f], "hx": 0, "hy": [1, 0, 0, 0][f], "wing": ["up", "level", "down", "level"][f], "eyes": "open", "fire": 0}
		"attack":
			return {"y": 0, "hx": [1, -1, 0][f], "hy": [-1, 2, 0][f], "wing": ["up", "level", "folded"][f], "eyes": ["shut", "open", "open"][f], "fire": [0, 2, 1][f]}
	return {"y": -1, "hx": 1, "hy": -1, "wing": "level", "eyes": "hurt", "fire": 0}


func _baby_frame(dir: int, action: String, f: int) -> Canvas:
	var cv: Canvas = canvas(24, 24)
	var lg: Dictionary[String, Color] = legend(SKIN)
	var p: Dictionary = _baby_pose(action, f)
	var y: int = p["y"]
	var hy: int = y + int(p["hy"])
	var fire: int = p["fire"]
	var line: Color = c("EMBER_DEEP")
	if dir == 1 or dir == 2:
		_baby_side(cv, p, f if action == "fly" else 0)
	else:
		var front: bool = dir == 0
		var rows: PackedStringArray = PackedStringArray(WINGS[p["wing"]])
		var wing_y: int = {"folded": 13, "up": 7, "level": 12, "down": 14}[p["wing"]] + y
		var wings: Canvas = canvas(24, 24)
		wings.stamp(rows, 17, wing_y, lg)
		wings.stamp(rows, 7 - rows[0].length(), wing_y, lg, true)
		if front:
			cv.blit_image(wings.img, 0, 0)
			cv.stamp(FRONT_TAIL, 19, 18 + y, lg)
			cv.stamp(FRONT_BODY, 5, 16 + y, lg)
		else:
			cv.stamp(BACK_BODY, 5, 16 + y, lg)
		var head: Canvas = canvas(24, 24)
		head.stamp(FRONT_HEAD if front else BACK_HEAD, 4, 5 + hy, lg)
		if front:
			_baby_eye(head, 7, 11 + hy, p["eyes"], false)
			_baby_eye(head, 14, 11 + hy, p["eyes"], true)
		_over(cv, head, line)
		if not front:
			_over(cv, wings, line)
			cv.stamp(BACK_TAIL, 10 + f % 2, 18 + y, lg)
		cv.outline(c("INK"))
		if fire > 0 and front:
			_puff(cv, Vector2i(11, 16 + hy), Vector2i(0, 1), fire)
		elif fire == 2:
			_puff(cv, Vector2i(11, 4 + hy), Vector2i(0, -1), 1)
	if dir == 2:
		cv.flip_x()
	return cv


func _baby_side(cv: Canvas, p: Dictionary, beat: int) -> void:
	var lg: Dictionary[String, Color] = legend(SKIN)
	var y: int = p["y"]
	var hy: int = y + int(p["hy"])
	var hx: int = p["hx"]
	var line: Color = c("EMBER_DEEP")
	var rows: PackedStringArray = PackedStringArray(SIDE_WINGS[p["wing"]])
	var wing_at: Vector2i = Vector2i(13, {"folded": 13, "up": 6, "level": 12, "down": 14}[p["wing"]] + y)
	if p["wing"] != "folded":
		# The far wing peeks out behind.
		var far: Canvas = canvas(24, 24)
		far.stamp(rows, wing_at.x + 2, wing_at.y - 1, legend({"H": "EMBER_DARK", "h": "EMBER_DARK", "E": "EMBER_DEEP", "o": "EMBER", "w": "TAN"}))
		cv.blit_image(far.img, 0, 0)
	cv.stamp(SIDE_TAIL, 19, 13 + y - beat % 2, lg)
	cv.stamp(SIDE_BODY, 6, 15 + y, lg)
	var head: Canvas = canvas(24, 24)
	head.stamp(SIDE_HEAD, 2 + hx, 6 + hy, lg)
	_baby_eye(head, 5 + hx, 11 + hy, p["eyes"], false)
	_over(cv, head, line)
	var near: Canvas = canvas(24, 24)
	near.stamp(rows, wing_at.x, wing_at.y, lg)
	_over(cv, near, line)
	cv.outline(c("INK"))
	if int(p["fire"]) > 0:
		_puff(cv, Vector2i(1 + hx, 16 + hy), Vector2i(-1, 0), p["fire"])


## Eye of 3x3 px at (x, y): gold with a slit under a dark brow; `mirror` for the right eye.
func _baby_eye(cv: Canvas, x: int, y: int, kind: String, mirror: bool) -> void:
	var rows: PackedStringArray = PackedStringArray(["kk.", "Wky", "Yky"])
	if kind == "shut":
		rows = PackedStringArray(["...", "k.k", ".k."])
	elif kind == "hurt":
		rows = PackedStringArray(["kk.", "..k", "kk."])
	var lg: Dictionary[String, Color] = legend({"k": "INK", "W": "WHITE", "y": "GOLD", "Y": "EMBER_PALE"})
	cv.stamp(rows, x, y, lg, mirror)
