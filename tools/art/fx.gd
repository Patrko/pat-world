extends "res://tools/art/art_module.gd"
## Projectiles and effects (fx/). Projectiles are outlined in INK; effects are not
## (they glow or dissolve). Bright palette accents: white cores, gold and orange sparks. Projectile direction order: E, SE, S, SW, W, NW, N, NE (index i points
## i*45 degrees clockwise from east, screen y down).

const DIRS: PackedStringArray = ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]

const ARROW_E: PackedStringArray = [
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	".rw........a....",
	".rdddddddddaab..",
	".rw........a....",
]
const ARROW_SE: PackedStringArray = [
	"................",
	"..r.............",
	".rd.............",
	"...d............",
	"....d...........",
	".....d..........",
	"......d.........",
	".......d........",
	"........d.......",
	".........d......",
	"..........d.a...",
	"...........ab...",
	"..........abb...",
	".............b..",
]
const SPEAR_E: PackedStringArray = [
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"...........a....",
	"dddddddddddaabb.",
	"........rr.a....",
	".........r......",
]
const SPEAR_SE: PackedStringArray = [
	"d...............",
	".d..............",
	"..d.............",
	"...d............",
	"....d...........",
	".....d..........",
	"......d.........",
	".......d........",
	"........d.......",
	".......rrd.a....",
	"........r.aa....",
	"..........abb...",
	"............bb..",
	".............b..",
]


func build() -> void:
	_projectile("arrow", ARROW_E, ARROW_SE, {"r": "RED", "w": "WHITE", "d": "WOOD", "a": "STONE_HI", "b": "STONE"}, "arrow projectile (bow)")
	_projectile("goblin_spear", SPEAR_E, SPEAR_SE, {"r": "RED", "d": "WOOD_LO", "a": "STONE", "b": "STONE_LO"}, "goblin's thrown spear projectile")
	_ice_boulder()
	_hit_spark()
	_dust_puff()
	_death_poof()
	_water_splash()
	_pickup_sparkle()
	_chips()


func _fx_meta(purpose: String, frames: int) -> Dictionary:
	return {"purpose": purpose, "cell": [16, 16], "frames": frames, "anchor": [8, 8]}


func _projectile(id: String, east: PackedStringArray, south_east: PackedStringArray, map: Dictionary[String, String], purpose: String) -> void:
	var lg: Dictionary[String, Color] = legend(map)
	var base_e: Canvas = canvas(16, 16)
	base_e.stamp(east, 0, 0, lg)
	var base_se: Canvas = canvas(16, 16)
	base_se.stamp(south_east, 0, 0, lg)
	var frames: Array[Canvas] = []
	for i: int in range(8):
		var src: Canvas = base_e if i % 2 == 0 else base_se
		var cv: Canvas = canvas(16, 16)
		cv.blit_image(src.img, 0, 0)
		for r: int in range(i / 2):
			cv.rotate_cw()
		cv.outline(c("INK"))
		frames.append(cv)
	var meta: Dictionary = _fx_meta(purpose + "; 8 directions", 8)
	meta["directions"] = Array(DIRS)
	meta["direction_rule"] = "frame i points i*45 degrees clockwise from east (screen y down)"
	add_png("fx/%s.png" % id, strip(frames), meta)


## The yeti's thrown ice boulder. Drawn per direction instead of turned, so its light stays
## top-left; ice chips trail behind it.
func _ice_boulder() -> void:
	var frames: Array[Canvas] = []
	for i: int in range(8):
		var dir: Vector2 = Vector2.from_angle(float(i) * PI / 4.0)
		var side: Vector2 = dir.orthogonal()
		var cv: Canvas = canvas(16, 16)
		var centre: Vector2 = Vector2(8.0, 8.0) + (dir * 1.5).round()
		ice_boulder(cv, centre.x, centre.y, 5.2)
		cv.outline(c("INK"))
		for chip: Vector2 in [Vector2(-7.0, 1.6), Vector2(-6.0, -3.6), Vector2(-7.4, -1.4), Vector2(-5.4, 4.6)]:
			var p: Vector2i = Vector2i((Vector2(7.5, 7.5) + dir * chip.x + side * chip.y).round())
			if not cv.solid(p.x, p.y):
				cv.px(p.x, p.y, c("BLUE" if chip.x < -6.5 else "BLUE_HI"))
		frames.append(cv)
	var meta: Dictionary = _fx_meta("ice boulder projectile (yeti's throw); 8 directions", 8)
	meta["directions"] = Array(DIRS)
	meta["direction_rule"] = "frame i flies i*45 degrees clockwise from east (screen y down)"
	add_png("fx/ice_boulder.png", strip(frames), meta)


func _star(cv: Canvas, cx: int, cy: int, arm: int, core: String, ray: String) -> void:
	for i: int in range(1, arm + 1):
		var col: Color = c(ray if i > 1 else core)
		cv.px(cx + i, cy, col)
		cv.px(cx - i, cy, col)
		cv.px(cx, cy + i, col)
		cv.px(cx, cy - i, col)
	cv.px(cx, cy, c(core))


func _hit_spark() -> void:
	var f0: Canvas = canvas(16, 16)
	f0.box(7, 7, 8, 8, c("WHITE"))
	for d: Vector2i in [Vector2i(0, -2), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(2, 0)]:
		f0.box(7 + d.x, 7 + d.y, 8 + d.x, 8 + d.y, c("GOLD"))
	var f1: Canvas = canvas(16, 16)
	for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for i: int in range(1, 7):
			var p: Vector2i = Vector2i(7, 7) + dir * i
			if dir.x > 0 or dir.y > 0:
				p += dir
			f1.px(p.x, p.y, c("GOLD" if i < 4 else "ORANGE"))
	for dg: Vector2i in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		for j: int in range(2, 5):
			var q: Vector2 = Vector2(7.5, 7.5) + Vector2(dg) * float(j)
			f1.px(floori(q.x), floori(q.y), c("AMBER" if j > 2 else "GOLD"))
	f1.box(6, 6, 9, 9, c("GOLD"))
	f1.box(7, 7, 8, 8, c("WHITE"))
	var f2: Canvas = canvas(16, 16)
	for s: Vector2i in [Vector2i(2, 7), Vector2i(13, 8), Vector2i(7, 1), Vector2i(8, 14), Vector2i(3, 3), Vector2i(12, 12), Vector2i(12, 3), Vector2i(3, 12)]:
		f2.px(s.x, s.y, c("ORANGE"))
	f2.box(7, 7, 8, 8, c("GOLD"))
	add_png("fx/hit_spark.png", strip([f0, f1, f2]), _fx_meta("hit spark on a successful hit", 3))


## Soft puff cluster: overlapping discs of radius r, lit from the top-left.
## Fading is shown by shrinking and separating the discs, never by dithering holes.
func _puff(cv: Canvas, centers: Array[Vector2], r: float, hi: String, mid: String, lo: String) -> void:
	for ctr: Vector2 in centers:
		cv.ellipse(ctr.x, ctr.y, r, r, c(lo))
	for ctr2: Vector2 in centers:
		cv.ellipse(ctr2.x - 0.4, ctr2.y - 0.5, maxf(r - 0.6, 0.5), maxf(r - 0.6, 0.5), c(mid))
	if r >= 2.0:
		for ctr3: Vector2 in centers:
			cv.ellipse(ctr3.x - 1.0, ctr3.y - 1.2, r - 1.8, r - 1.8, c(hi))


func _puff_frames(specs: Array[Array], hi: String, mid: String, lo: String) -> Array[Canvas]:
	var frames: Array[Canvas] = []
	for s: Array in specs:
		var cv: Canvas = canvas(16, 16)
		var centers: Array[Vector2] = []
		centers.assign(s[0])
		_puff(cv, centers, s[1], hi, mid, lo)
		frames.append(cv)
	return frames


func _dust_puff() -> void:
	var specs: Array[Array] = [
		[[Vector2(6.5, 12.5), Vector2(9.5, 12.5)], 1.6],
		[[Vector2(5.0, 11.5), Vector2(11.0, 11.5), Vector2(8.0, 10.0)], 2.4],
		[[Vector2(4.0, 10.5), Vector2(12.0, 10.5), Vector2(8.0, 8.0)], 1.8],
		[[Vector2(3.0, 9.5), Vector2(13.0, 9.5), Vector2(8.0, 6.0)], 1.0],
	]
	var frames: Array[Canvas] = _puff_frames(specs, "CREAM", "PARCHMENT", "TAN")
	add_png("fx/dust_puff.png", strip(frames), _fx_meta("dust puff (footsteps, dodge, placing a structure)", 4))


func _death_poof() -> void:
	var f0: Canvas = canvas(16, 16)
	f0.ellipse(8.0, 8.0, 3.5, 3.5, c("WHITE"))
	f0.ellipse(8.0, 8.0, 1.8, 1.8, c("CREAM"))
	var specs: Array[Array] = [
		[[Vector2(5.5, 8.5), Vector2(10.5, 8.5), Vector2(8.0, 5.5), Vector2(8.0, 10.5)], 3.0],
		[[Vector2(4.5, 9.0), Vector2(11.5, 9.0), Vector2(8.0, 4.5), Vector2(8.0, 11.5)], 3.5],
		[[Vector2(3.5, 9.5), Vector2(12.5, 9.5), Vector2(8.0, 3.5), Vector2(8.0, 12.5)], 2.2],
		[[Vector2(2.5, 9.5), Vector2(13.5, 9.5), Vector2(8.0, 2.5), Vector2(8.0, 13.5)], 1.1],
	]
	var frames: Array[Canvas] = [f0]
	frames.append_array(_puff_frames(specs, "WHITE", "CREAM", "STONE_HI"))
	frames[3].px(2, 3, c("GOLD"))
	frames[3].px(13, 4, c("GOLD"))
	frames[4].px(4, 5, c("GOLD"))
	frames[4].px(12, 13, c("GOLD"))
	add_png("fx/death_poof.png", strip(frames), _fx_meta("death poof when an enemy dies", 5))


func _water_splash() -> void:
	# Ring spreading on the surface plus a crown of droplets that rises and falls.
	var f0: Canvas = canvas(16, 16)
	_ring(f0, 8.0, 12.0, 3.5, 1.6, "WATER_HI", false)
	for d: Vector2i in [Vector2i(6, 9), Vector2i(10, 9), Vector2i(8, 7)]:
		f0.px(d.x, d.y, c("WHITE"))
		f0.px(d.x, d.y + 1, c("WATER_HI"))
	var f1: Canvas = canvas(16, 16)
	_ring(f1, 8.0, 12.5, 5.0, 2.0, "WATER_HI", false)
	for d2: Vector2i in [Vector2i(3, 8), Vector2i(5, 5), Vector2i(8, 3), Vector2i(11, 5), Vector2i(13, 8)]:
		f1.px(d2.x, d2.y, c("WHITE"))
		f1.px(d2.x, d2.y + 1, c("WATER_HI"))
	var f2: Canvas = canvas(16, 16)
	_ring(f2, 8.0, 12.5, 6.5, 2.5, "WATER_HI", true)
	for d3: Vector2i in [Vector2i(2, 10), Vector2i(14, 10), Vector2i(4, 8), Vector2i(12, 8)]:
		f2.px(d3.x, d3.y, c("WATER_HI"))
	add_png("fx/water_splash.png", strip([f0, f1, f2]), _fx_meta("water splash (entering water, watering can, fish)", 3))


## Ellipse outline; `broken` drops every other pixel (a fading ring).
func _ring(cv: Canvas, cx: float, cy: float, rx: float, ry: float, col: String, broken: bool) -> void:
	for y: int in range(16):
		for x: int in range(16):
			var inside: bool = Canvas.in_ellipse(x, y, cx, cy, rx, ry)
			var inner: bool = Canvas.in_ellipse(x, y, cx, cy, rx - 1.2, ry - 1.0)
			if inside and not inner and (not broken or (x % 2) == 0):
				cv.px(x, y, c(col))


func _pickup_sparkle() -> void:
	var f0: Canvas = canvas(16, 16)
	_star(f0, 8, 8, 2, "WHITE", "GOLD")
	var f1: Canvas = canvas(16, 16)
	_star(f1, 8, 8, 4, "WHITE", "GOLD")
	f1.px(7, 7, c("GOLD"))
	f1.px(9, 9, c("GOLD"))
	f1.px(9, 7, c("GOLD"))
	f1.px(7, 9, c("GOLD"))
	_star(f1, 3, 4, 1, "WHITE", "GOLD")
	_star(f1, 12, 12, 1, "GOLD", "AMBER")
	var f2: Canvas = canvas(16, 16)
	_star(f2, 8, 8, 1, "GOLD", "AMBER")
	f2.px(3, 3, c("GOLD"))
	f2.px(13, 12, c("AMBER"))
	f2.px(12, 4, c("AMBER"))
	add_png("fx/pickup_sparkle.png", strip([f0, f1, f2]), _fx_meta("pickup sparkle when an item is collected", 3))


func _chips() -> void:
	var chips: Array[Array] = [
		["wood", "WOOD_HI", "WOOD", "WOOD_LO"],
		["stone", "STONE_HI", "STONE", "STONE_LO"],
		["leaf", "LEAF_HI", "LEAF", "LEAF_LO"],
		["hit", "WHITE", "CREAM", "PARCHMENT"],
	]
	for ch: Array in chips:
		var cv: Canvas = canvas(2, 2)
		cv.px(0, 0, c(ch[1]))
		cv.px(1, 0, c(ch[2]))
		cv.px(0, 1, c(ch[2]))
		cv.px(1, 1, c(ch[3]))
		add_png("fx/chip_%s.png" % ch[0], cv, {"purpose": "2x2 particle chip: %s (gathering / hit particles)" % ch[0], "cell": [2, 2]})
