extends "res://tools/art/fx_module.gd"
## Weapons and skills: what flies (named after the item, as ProjectileView looks it up), what
## happens where it hits, the grapple's chain, the hammer's ring, the skills' whirlwind and
## shadow step, healing, and the smoke enemies come out of.


func build() -> void:
	add_flying("ice_staff", _ice_shard, "ice shard of the ice staff")
	add_flying("star_sword", _star_shot, "star sent out by the star sword")
	add_flying("crossbow_bolt", _bolt, "crossbow bolt (the arrow is what the item uses; this is the heavier picture)")
	add_flying("grapple_hook", _hook, "flying grapple hook")
	_chain_link()
	_bomb()
	_boomerang()
	_ice_hit()
	_spark_hit()
	_chain_arc()
	_hammer_slam()
	_whirlwind()
	_shadow_step()
	_heal()
	_spawn_smoke()


## Turns `rows` (pointing east, 16x16) in steps of 45 degrees: the straight ones by turning,
## the slanted ones from `slant` (pointing south-east), like the arrow of fx.gd.
func _turned(cv: Canvas, dir: Vector2, east: PackedStringArray, slant: PackedStringArray, map: Dictionary[String, String]) -> void:
	var i: int = posmod(roundi(dir.angle() / (PI / 4.0)), 8)
	cv.stamp(east if i % 2 == 0 else slant, 0, 0, legend(map))
	for r: int in range(i / 2):
		cv.rotate_cw()
	cv.outline(c("INK"))


# --- What flies --------------------------------------------------------------------

func _ice_shard(cv: Canvas, dir: Vector2) -> void:
	var side: Vector2 = dir.orthogonal()
	var mid: Vector2 = Vector2(8, 8)
	for part: Array in [[7.0, 2.8, "BLUE_HI"], [6.0, 1.7, "ICE"]]:
		poly(cv, PackedVector2Array([mid + dir * float(part[0]), mid + side * float(part[1]) + dir, mid - dir * (float(part[0]) - 1.0), mid - side * float(part[1]) + dir]), c(str(part[2])))
	cv.line(floori(mid.x - dir.x * 3.0), floori(mid.y - dir.y * 3.0), floori(mid.x + dir.x * 5.0), floori(mid.y + dir.y * 5.0), c("WHITE"))
	cv.outline(c("WATER_DEEP"))
	for s: int in [-1, 1]:
		var chip: Vector2 = mid - dir * 6.0 + side * float(s) * 3.4
		if not cv.solid(floori(chip.x), floori(chip.y)):
			cv.px(floori(chip.x), floori(chip.y), c("SKY"))


func _star_shot(cv: Canvas, dir: Vector2) -> void:
	var head: Vector2 = Vector2(8, 8) + dir * 2.4
	for i: int in range(9):
		var at: Vector2 = head - dir * (2.0 + float(i))
		if i < 7:
			cv.ellipse(at.x, at.y, 2.2 - float(i) * 0.26, 2.2 - float(i) * 0.26, c("STAR" if i < 4 else "STAR_LO"))
		elif i % 2 == 0:
			cv.px(floori(at.x), floori(at.y), c("STAR_HI"))
	var x: int = floori(head.x)
	var y: int = floori(head.y)
	var star: Canvas = canvas(16, 16)
	star.box(x - 1, y - 1, x + 1, y + 1, c("STAR_HI"))
	sparkle(star, x, y, 3, "WHITE", "STAR_HI")
	star.px(x - 1, y, c("WHITE"))
	star.px(x + 1, y, c("WHITE"))
	star.px(x, y - 1, c("WHITE"))
	star.px(x, y + 1, c("WHITE"))
	star.outline(c("STAR_LO"))
	cv.blit_image(star.img, 0, 0)


const BOLT_E: PackedStringArray = [
	"", "", "", "", "",
	".r........",
	".rrr.....s....",
	"..WHHHHHwSSs..",
	"..wHHHHHwSSm..",
	".rrr.....m....",
	".r........",
]
const BOLT_SE: PackedStringArray = [
	"", "",
	"....r...........",
	"...rrr..........",
	"..rrHr..........",
	"...rwHH.........",
	"....rwHH........",
	"......wHH.......",
	".......wHH.s....",
	"........wHSs....",
	".........SSSs...",
	"........mSSSs...",
	"..........mSS...",
	"............m...",
]


func _bolt(cv: Canvas, dir: Vector2) -> void:
	_turned(cv, dir, BOLT_E, BOLT_SE, {"r": "RED", "W": "WHITE", "H": "WOOD_HI", "w": "WOOD", "S": "STONE_HI", "s": "WHITE", "m": "STONE"})


const HOOK_E: PackedStringArray = [
	"", "", "",
	"......ss......",
	".....sSSs.....",
	"......mSSs....",
	".......mSS....",
	".GG.SSSSSSSs..",
	".GG.SSSSSSSm..",
	".......mSS....",
	"......mSSm....",
	".....sSSm.....",
	"......mm......",
]
const HOOK_SE: PackedStringArray = [
	"",
	".GG.............",
	".GGS............",
	"..SSS....ss.....",
	"...SSS...sSS....",
	"....SSS...SSs...",
	".....SSS..mSS...",
	"......SSS..SS...",
	"..ss...SSS.SS...",
	"..sSS...SSSSS...",
	"...SSm...SSSS...",
	"....SSSSSSSSs...",
	".....mmSSSSsSs..",
	"............s...",
]


func _hook(cv: Canvas, dir: Vector2) -> void:
	_turned(cv, dir, HOOK_E, HOOK_SE, {"G": "GOLD", "S": "STONE_HI", "s": "WHITE", "m": "STONE"})


func _chain_link() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(2):
		var cv: Canvas = canvas(8, 8)
		if f == 0:
			cv.stamp(PackedStringArray([".SS.", "S..m", "S..m", ".mm."]), 2, 2, legend({"S": "STONE_HI", "m": "STONE"}))
		else:
			cv.stamp(PackedStringArray(["SS", "Sm"]), 3, 3, legend({"S": "STONE_HI", "m": "STONE_LO"}))
		cv.outline(c("INK"))
		frames.append(cv)
	add_fx("chain_link", frames, Vector2i(4, 4), false, 0.0,
			"links of the grapple's chain: set them every 5 px from the hand to the hook, flat and edge-on by turns", ["flat", "edge"])


func _bomb() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(8):
		var cv: Canvas = canvas(16, 16)
		var a: float = float(f) * PI / 4.0 - PI / 2.0
		var up: Vector2 = Vector2.from_angle(a)
		var mid: Vector2 = Vector2(8.0, 8.4)
		var neck: Vector2 = mid + up * 4.4
		cv.ellipse(neck.x, neck.y, 1.7, 1.7, c("STONE"))
		lump(cv, mid.x, mid.y, 4.8, 4.6, "ASH_LO", "PURPLE_LO", "PURPLE")
		cv.px(6, 6, c("STAR_HI"))
		cv.outline(c("INK"))
		var fuse: Vector2 = mid + up * 6.6
		cv.px(floori(fuse.x), floori(fuse.y), c("TAN"))
		var tip: Vector2 = mid + up.rotated(0.22) * 7.4
		var tx: int = clampi(floori(tip.x), 1, 14)
		var ty: int = clampi(floori(tip.y), 1, 14)
		sparkle(cv, tx, ty, 1, "WHITE", "GOLD" if f % 2 == 0 else "ORANGE")
		frames.append(cv)
	add_fx("bomb", frames, Vector2i(8, 8), true, 12.0, "thrown bomb, tumbling once round; on the ground hold frame 0 and 1 by turns until it blows up")


const BOOMERANG: PackedStringArray = [
	"", "",
	".....HHHHP......",
	"...HHHHwwwP.....",
	"..HHrrwwwww.....",
	"..HrrwL.........",
	"..HwwL..........",
	".HHwL...........",
	".HwwL...........",
	".HbbL...........",
	".HbbL...........",
	".PwwL...........",
	"..PL............",
]


func _boomerang() -> void:
	var frames: Array[Canvas] = []
	var lg: Dictionary[String, String] = {"H": "WOOD_PALE", "P": "WHITE", "w": "WOOD_HI", "L": "WOOD_LO", "r": "RED", "b": "BLUE_HI"}
	var base: Canvas = canvas(16, 16)
	base.stamp(BOOMERANG, 1, 0, legend(lg))
	for f: int in range(8):
		var cv: Canvas = canvas(16, 16)
		# Turned pixel by pixel around the middle of the elbow, nearest pixel.
		var a: float = -float(f) * PI / 4.0
		for y: int in range(16):
			for x: int in range(16):
				var v: Vector2 = (Vector2(float(x) + 0.5, float(y) + 0.5) - Vector2(8, 8)).rotated(a) + Vector2(7.0, 7.0)
				if base.solid(floori(v.x), floori(v.y)):
					cv.px(x, y, base.get_c(floori(v.x), floori(v.y)))
		cv.outline(c("INK"))
		frames.append(cv)
	add_fx("boomerang", frames, Vector2i(8, 8), true, 20.0, "spinning boomerang: play the frames, do not choose one by its direction")


# --- Hits --------------------------------------------------------------------------

func _ice_hit() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(5):
		var cv: Canvas = canvas(24, 24)
		if f == 0:
			blob(cv, 12.0, 12.0, 5.0, ["SKY", "ICE", "WHITE", "WHITE"], 3, 0.2)
		else:
			for i: int in range(8):
				var way: Vector2 = Vector2.from_angle(TAU * float(i) / 8.0 + 0.2)
				var at: Vector2 = Vector2(12, 12) + way * (3.0 + 2.2 * float(f))
				if f < 4:
					var tip: Vector2 = at + way * (4.2 - float(f))
					cv.line(floori(at.x), floori(at.y), floori(tip.x), floori(tip.y), c("ICE" if i % 2 else "WHITE"))
					cv.px(floori(at.x), floori(at.y), c("BLUE_HI"))
				elif i % 2 == 0:
					cv.px(floori(at.x), floori(at.y), c("SKY"))
			if f == 1:
				blob(cv, 12.0, 12.0, 3.6, ["SKY", "WHITE"], 4, 0.2)
		frames.append(cv)
	add_fx("ice_hit", frames, Vector2i(12, 12), false, 15.0, "an ice shard bursts")


func _spark_hit() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(4):
		var cv: Canvas = canvas(24, 24)
		if f < 3:
			for i: int in range(6):
				var way: float = TAU * (float(i) + 0.3 * float(f)) / 6.0
				var p: Vector2 = Vector2(12, 12) + Vector2.from_angle(way) * [1.0, 3.0, 6.0][f]
				for k: int in range(3 if f < 2 else 2):
					var q: Vector2 = p + Vector2.from_angle(way + (0.9 if (k + i) % 2 else -0.9)) * 3.4
					cv.line(floori(p.x), floori(p.y), floori(q.x), floori(q.y), c("WHITE" if f == 0 else ("EMBER_PALE" if k == 0 else "GOLD")))
					p = q
			blob(cv, 12.0, 12.0, [5.0, 3.4, 1.6][f], ["GOLD", "EMBER_PALE", "WHITE"], f, 0.2)
		else:
			for p2: Vector2 in around(7, 12.0, 12.0, 8.6, 4):
				cv.px(floori(p2.x), floori(p2.y), c("GOLD" if int(p2.x) % 2 else "PURPLE"))
		frames.append(cv)
	add_fx("lightning_hit", frames, Vector2i(12, 12), false, 15.0, "the lightning staff hits a body")


## Pieces of an arc that join edge to edge: east, south-east, south, south-west (the other
## directions are the same pieces), two shapes each.
func _chain_arc() -> void:
	var frames: Array[Canvas] = []
	var names: Array = []
	for d: int in range(4):
		for f: int in range(2):
			var cv: Canvas = canvas(16, 16)
			var dir: Vector2 = [Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1)][d]
			var side: Vector2 = Vector2(-dir.y, dir.x)
			var from: Vector2 = Vector2(7.5, 7.5) - dir * 8.0
			var pts: Array[Vector2] = []
			var off: Array = [[0.0, 2.0, -2.0, 1.0, 0.0], [0.0, -2.0, 1.0, -2.0, 0.0]][f]
			for i: int in range(5):
				pts.append(from + dir * float(i) * 4.0 + side * float(off[i]) * (0.7 if d % 2 else 1.0))
			for pass_no: int in range(2):
				for i2: int in range(4):
					var a: Vector2 = pts[i2]
					var b: Vector2 = pts[i2 + 1]
					if pass_no == 0:
						for w: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
							cv.line(floori(a.x) + w.x, floori(a.y) + w.y, floori(b.x) + w.x, floori(b.y) + w.y, c("GOLD"))
					else:
						cv.line(floori(a.x), floori(a.y), floori(b.x), floori(b.y), c("WHITE"))
			frames.append(cv)
			names.append("%s_%d" % [["E", "SE", "S", "SW"][d], f])
	add_fx("chain_arc", frames, Vector2i(8, 8), false, 0.0,
			"arc of the lightning staff in pieces of 16 px that join: walk from body to body in steps of (16, 0), (16, 16), (0, 16) or (-16, 16) and swap the two shapes every other frame", names)


func _hammer_slam() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(6):
		var cv: Canvas = canvas(72, 72)
		var t: float = float(f + 1) / 6.0
		var r: float = 32.0 * (1.0 - pow(1.0 - t, 2.0))
		if f == 0:
			blob(cv, 36.0, 36.0, 11.0, ["GOLD", "EMBER_PALE", "WHITE"], 2, 0.24)
		if f < 5:
			for i: int in range(7):
				var way: Vector2 = Vector2.from_angle(TAU * (float(i) + 0.4 * Canvas.hash01(i, 2, 9)) / 7.0)
				var p: Vector2 = Vector2(36, 36) + way * 4.0
				var q: Vector2 = p + way.rotated(0.4 if i % 2 else -0.4) * r * 0.3
				var e: Vector2 = q + way.rotated(-0.3 if i % 2 else 0.3) * r * 0.3
				cv.line(floori(p.x), floori(p.y), floori(q.x), floori(q.y), c("UMBER"))
				cv.line(floori(q.x), floori(q.y), floori(e.x), floori(e.y), c("UMBER"))
		var left: float = [1.0, 1.0, 1.0, 0.9, 0.7, 0.4][f]
		ring(cv, 36.0, 36.0, r - 2.0, 2.0, "DIRT", left * 0.8, f)
		ring(cv, 36.0, 36.0, r, 2.0, "GOLD" if f < 3 else "SAND", left, f + 2)
		ring(cv, 36.0, 36.0, r, 1.0, "WHITE" if f < 4 else "SAND_HI", left, f + 2)
		if f >= 1:
			var puffs: Array[Vector3] = []
			for p2: Vector2 in around(9, 36.0, 36.0, r - 1.0, 31):
				puffs.append(Vector3(p2.x, p2.y - float(f) * 0.8, [0.0, 3.2, 3.8, 3.4, 2.4, 1.3][f]))
			cloud(cv, puffs, ["TAN", "PARCHMENT", "WHITE"])
		frames.append(cv)
	add_fx("hammer_slam", frames, Vector2i(36, 36), false, 15.0, "ground ring of the war hammer (radius 32 px)", [], {"radius": 32})


# --- Skills ------------------------------------------------------------------------

func _whirlwind() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(6):
		var cv: Canvas = canvas(72, 56)
		var turn: float = float(f) / 6.0 * TAU / 3.0
		# Three blades of wind, each a fading arc, seen from a little above.
		for blade: int in range(3):
			for step: int in range(64):
				var t: float = float(step) / 63.0
				var a: float = turn + float(blade) * TAU / 3.0 + t * 1.9
				var thick: float = 4.6 * sin(PI * pow(t, 0.7))
				for w: int in range(int(thick) + 1):
					var r: float = 31.0 - float(w)
					var p: Vector2 = Vector2(36, 28) + Vector2(cos(a) * r, sin(a) * r * 0.78)
					var col: String = "WHITE" if w == 0 and t > 0.3 else ("SNOW" if float(w) < thick * 0.5 else "ICE")
					if t < 0.35 and Canvas.bayer(floori(p.x), floori(p.y)) > t * 2.6:
						continue
					cv.px(floori(p.x), floori(p.y), c(col))
		for i: int in range(6):
			var a2: float = turn * 1.0 + TAU * float(i) / 6.0 + 0.5
			var r2: float = 19.0 + 3.0 * float(i % 3)
			var q: Vector2 = Vector2(36, 28) + Vector2(cos(a2) * r2, sin(a2) * r2 * 0.78)
			var q2: Vector2 = Vector2(36, 28) + Vector2(cos(a2 - 0.35) * r2, sin(a2 - 0.35) * r2 * 0.78)
			cv.line(floori(q.x), floori(q.y), floori(q2.x), floori(q2.y), c("SNOW_LO"))
			cv.px(floori(q.x), floori(q.y), c("WHITE"))
		frames.append(cv)
	add_fx("whirlwind", frames, Vector2i(36, 34), true, 18.0, "whirlwind skill around the player (radius 31 px); anchor = the player's feet", [], {"radius": 31})


## What stays behind for a moment when the player steps through the shadows.
func _shadow_step() -> void:
	var characters: GDScript = load("res://tools/art/characters.gd")
	var who: RefCounted = characters.new(pal)
	var spec: Dictionary = {}
	for s: Dictionary in who.call("_specs"):
		if str(s["id"]) == "player":
			spec = s
	var frames: Array[Canvas] = []
	var names: Array = []
	if spec.is_empty():
		errors.append("shadow_step: no player in characters.gd")
		return
	var lg: Dictionary[String, Color] = who.call("_legend_for", spec)
	for dir: int in range(4):
		var body: Canvas = who.call("_frame", spec, lg, dir, "walk", 0)
		for f: int in range(3):
			var cv: Canvas = canvas(16, 24)
			for y: int in range(24):
				for x: int in range(16):
					if not body.solid(x, y):
						continue
					var keep: float = [1.0, 0.62, 0.3][f] * (0.7 + 0.5 * float(y) / 24.0)
					if Canvas.bayer(x, y + f) >= keep:
						continue
					var dark: Color = body.get_c(x, y)
					var edge: bool = not (body.solid(x - 1, y) and body.solid(x + 1, y) and body.solid(x, y - 1) and body.solid(x, y + 1))
					cv.px(x, y, c("STAR" if edge else ("PURPLE" if dark.get_luminance() > 0.45 else "PURPLE_LO")))
			frames.append(cv)
			names.append("%s_%d" % [["down", "left", "right", "up"][dir], f])
	add_fx("shadow_step", frames, Vector2i(8, 23), false, 10.0, "shadow the player leaves behind, three fading frames for each facing", names)
	var smoke_frames: Array[Canvas] = []
	for f2: int in range(5):
		var cv2: Canvas = canvas(24, 24)
		var puffs: Array[Vector3] = []
		for p: Vector2 in around(7, 12.0, 14.0 - float(f2), 2.5 + float(f2) * 1.5, 14):
			puffs.append(Vector3(p.x, p.y, [4.4, 4.6, 3.6, 2.4, 1.2][f2]))
		cloud(cv2, puffs, ["PURPLE_LO", "PURPLE", "STAR"])
		smoke_frames.append(cv2)
	add_fx("shadow_smoke", smoke_frames, Vector2i(12, 18), false, 15.0, "purple smoke at both ends of a shadow step")


func _heal() -> void:
	var frames: Array[Canvas] = []
	var plus: PackedStringArray = [".L.", "LWL", ".L."]
	for f: int in range(6):
		var cv: Canvas = canvas(16, 24)
		for i: int in range(4):
			var x: int = [2, 10, 6, 12][i]
			var y: int = [19, 21, 14, 12][i] - f * 2 - (i % 2)
			var age: int = f + i % 3
			if age >= 6:
				continue
			if age == 0 or age == 5:
				cv.px(x + 1, y + 1, c("LEAF_HI"))
			elif i == 2:
				cv.stamp(PackedStringArray([".LL.", "LWWL", "LWWL", ".LL."]), x, y, legend({"L": "LEAF_HI", "W": "WHITE"}))
				cv.hline(x - 1, x + 4, y + 1, c("LEAF_HI"))
				cv.hline(x - 1, x + 4, y + 2, c("LEAF_HI"))
				cv.box(x + 1, y - 1, x + 2, y + 4, c("LEAF_HI"))
				cv.box(x, y + 1, x + 3, y + 2, c("WHITE"))
				cv.box(x + 1, y, x + 2, y + 3, c("WHITE"))
			else:
				cv.stamp(plus, x, y, legend({"L": "LEAF_HI", "W": "WHITE"}))
		frames.append(cv)
	add_fx("heal_sparkle", frames, Vector2i(8, 23), false, 12.0, "healing: plus signs rise around a body; anchor = its feet")


func _spawn_smoke() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(7):
		var cv: Canvas = canvas(32, 32)
		var spread: float = [2.0, 5.0, 7.0, 8.4, 9.6, 10.6, 11.4][f]
		var r: float = [4.0, 6.0, 6.6, 5.6, 4.0, 2.6, 1.3][f]
		var puffs: Array[Vector3] = []
		for p: Vector2 in around(8, 16.0, 22.0 - float(f) * 1.1, spread, 18):
			puffs.append(Vector3(p.x, 22.0 + (p.y - 22.0) * 0.8, r * (0.8 + 0.4 * Canvas.hash01(int(p.x), 7, 2))))
		if f < 4:
			puffs.append(Vector3(16.0, 20.0 - float(f), r * 1.2))
		cloud(cv, puffs, ["ASH_LO", "PURPLE_LO", "PURPLE"])
		if f in [1, 2, 3]:
			for x: int in [11, 18]:
				cv.box(x, 19 - f, x + 2, 20 - f, c("EMBER_HI"))
				cv.px(x + (2 if x == 11 else 0), 19 - f, c("ASH_LO"))
		frames.append(cv)
	add_fx("spawn_smoke", frames, Vector2i(16, 28), false, 12.0, "smoke an enemy steps out of (blood moon waves, summoned imps); eyes glow in it for a moment")
