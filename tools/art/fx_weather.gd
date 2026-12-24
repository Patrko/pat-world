extends "res://tools/art/fx_module.gd"
## Weather: lightning from the sky and its flash on the ground, rain, snow and ash that fall
## over the screen, drifting fog, puddles.

const FOG_SIZE: int = 128


func build() -> void:
	_lightning()
	_lightning_flash()
	_rain()
	_flakes()
	_fog()
	_puddles()


## Bolts from the top of the cell to its bottom middle: three shapes, bright and fading.
func _lightning() -> void:
	var frames: Array[Canvas] = []
	var names: Array = []
	for shape: int in range(3):
		var pts: Array[Vector2i] = []
		var x: float = 24.0 + [9.0, -10.0, 3.0][shape]
		for i: int in range(10):
			pts.append(Vector2i(roundi(x), i * 16))
			var home: float = 24.0 - x
			x += (Canvas.hash01(i, shape, 90) - 0.5) * 17.0 + home * (0.14 + 0.09 * float(i))
		pts.append(Vector2i(24, 159))
		for weak: int in range(2):
			var cv: Canvas = canvas(48, 160)
			var core: Canvas = canvas(48, 160)
			for i2: int in range(pts.size() - 1):
				core.line(pts[i2].x, pts[i2].y, pts[i2 + 1].x, pts[i2 + 1].y, c("WHITE"))
			# Side branches that run out downward.
			for b: int in range(3):
				var from: Vector2i = pts[2 + b * 2 + shape % 2]
				var way: int = 1 if (b + shape) % 2 == 0 else -1
				var mid: Vector2i = from + Vector2i(way * 7, 9)
				var end: Vector2i = mid + Vector2i(way * 3, 9)
				core.line(from.x, from.y, mid.x, mid.y, c("GOLD"))
				core.line(mid.x, mid.y, end.x, end.y, c("GOLD"))
			for y: int in range(160):
				for x2: int in range(48):
					if not core.solid(x2, y):
						continue
					var main: bool = core.get_c(x2, y) == c("WHITE")
					var wide: int = (3 if main else 1) - weak * (2 if main else 1)
					for dx: int in range(-wide, wide + 1):
						if not core.solid(x2 + dx, y) and (absi(dx) < wide or Canvas.bayer(x2 + dx, y) < 0.5):
							cv.px(x2 + dx, y, c("GOLD" if absi(dx) <= 1 else "PURPLE"))
			for y2: int in range(160):
				for x3: int in range(48):
					if core.solid(x3, y2) and (weak == 0 or Canvas.bayer(x3, y2) < 0.75):
						var bright: bool = core.get_c(x3, y2) == c("WHITE")
						cv.px(x3, y2, c(("WHITE" if weak == 0 else "EMBER_PALE") if bright else "EMBER_PALE"))
						if bright and weak == 0:
							cv.px(x3 + 1, y2, c("WHITE"))
			frames.append(cv)
			names.append("%s_%s" % ["abc"[shape], ["bright", "fading"][weak]])
	add_fx("lightning_bolt", frames, Vector2i(24, 159), false, 0.0,
			"lightning strike, three shapes: show one bright for 2 to 3 frames, then its fading twin; anchor = where it hits the ground; a longer bolt = the same frame again 160 px higher", names)


func _lightning_flash() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(5):
		var cv: Canvas = canvas(56, 56)
		if f == 0:
			blob(cv, 28.0, 28.0, 12.0, ["GOLD", "EMBER_PALE", "WHITE", "WHITE"], 7, 0.2)
		elif f < 4:
			var r: float = [0.0, 17.0, 23.0, 25.0][f]
			for i: int in range(9):
				var way: float = TAU * (float(i) + 0.5 * Canvas.hash01(i, 6, 8)) / 9.0
				var p: Vector2 = Vector2(28, 28) + Vector2.from_angle(way) * r * (0.2 if f == 1 else 0.5)
				for k: int in range(3):
					var q: Vector2 = p + Vector2.from_angle(way + (Canvas.hash01(i, k + f, 3) - 0.5) * 1.9) * r * 0.2
					cv.line(floori(p.x), floori(p.y), floori(q.x), floori(q.y), c("WHITE" if k == 0 and f < 3 else ("EMBER_PALE" if f < 3 else "GOLD")))
					p = q
			if f == 1:
				blob(cv, 28.0, 28.0, 8.0, ["GOLD", "EMBER_PALE", "WHITE"], 8, 0.2)
			ring(cv, 28.0, 28.0, r, 1.0, "PURPLE", 0.8 - 0.2 * float(f), f)
		else:
			for p2: Vector2 in around(9, 28.0, 26.0, 18.0, 5):
				cv.px(floori(p2.x), floori(p2.y), c("GOLD"))
		if f in [1, 2, 3]:
			cv.ellipse(28.0, 28.0, 4.6 - float(f), 3.0 - 0.5 * float(f), c("EMBER_PALE" if f == 1 else "ASH_LO"))
		frames.append(cv)
	add_fx("lightning_flash", frames, Vector2i(28, 28), false, 15.0, "where lightning hits the ground (radius 24 px)", [], {"radius": 24})


func _rain() -> void:
	var drops: Array[Canvas] = []
	for f: int in range(3):
		var cv: Canvas = canvas(8, 16)
		var n: int = [11, 8, 5][f]
		for i: int in range(n):
			# Two px down for every px to the left... steep, like the wind of a storm.
			var x: int = 5 - i / 4
			cv.px(x, 2 + i, see_through("SKY" if i < n - 3 else "WHITE", 0.45 + 0.5 * float(i) / float(n)))
		drops.append(cv)
	add_fx("rain_drop", drops, Vector2i(3, 12), false, 0.0,
			"falling rain: long and near, middle, short and far; it falls 4 px down for every px to the left", ["near", "middle", "far"])
	var splash: Array[Canvas] = []
	for f2: int in range(4):
		var cv2: Canvas = canvas(10, 8)
		match f2:
			0:
				cv2.hline(4, 5, 5, c("WHITE"))
				cv2.px(4, 4, c("SKY"))
			1:
				cv2.hline(3, 6, 6, c("SKY"))
				cv2.px(2, 4, c("WHITE"))
				cv2.px(7, 3, c("WHITE"))
			2:
				cv2.hline(3, 6, 6, see_through("SKY", 0.7))
				cv2.px(1, 5, c("SKY"))
				cv2.px(8, 5, c("SKY"))
				cv2.px(2, 2, c("WHITE"))
				cv2.px(7, 1, c("WHITE"))
			3:
				cv2.px(1, 6, see_through("SKY", 0.6))
				cv2.px(8, 6, see_through("SKY", 0.6))
				cv2.hline(3, 6, 7, see_through("SKY", 0.4))
		splash.append(cv2)
	add_fx("rain_splash", splash, Vector2i(5, 6), false, 12.0, "a rain drop hits the ground")


func _flakes() -> void:
	var snow: Array[Canvas] = []
	for f: int in range(4):
		var cv: Canvas = canvas(8, 8)
		match f:
			0:
				sparkle(cv, 3, 3, 2, "WHITE", "WHITE")
				for d: Vector2i in [Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1)]:
					cv.px(3 + d.x, 3 + d.y, c("SNOW"))
			1:
				cv.box(2, 2, 4, 4, c("WHITE"))
				cv.px(4, 4, c("SNOW_LO"))
				cv.px(2, 2, c("SNOW"))
			2:
				cv.box(3, 3, 4, 4, c("WHITE"))
				cv.px(4, 4, c("SNOW_LO"))
			3:
				cv.px(3, 3, c("SNOW"))
		snow.append(cv)
	add_fx("snow_flake", snow, Vector2i(4, 4), false, 0.0, "falling snow: near to far; let it sway", ["star", "big", "middle", "far"])
	var ash: Array[Canvas] = []
	for f2: int in range(4):
		var cv2: Canvas = canvas(8, 8)
		match f2:
			0:
				cv2.stamp(PackedStringArray([".aa.", "aabb", "abb.", ".b.."]), 2, 2, legend({"a": "CINDER_HI", "b": "ASH"}))
			1:
				cv2.stamp(PackedStringArray(["aa.", ".ab"]), 2, 3, legend({"a": "ASH_HI", "b": "ASH"}))
			2:
				cv2.px(3, 3, c("CINDER_HI"))
				cv2.px(4, 4, c("ASH"))
			3:
				cv2.px(3, 3, c("EMBER_HI"))
				cv2.px(3, 4, c("EMBER"))
		ash.append(cv2)
	add_fx("ash_flake", ash, Vector2i(4, 4), false, 0.0, "falling ash: near to far, the last one still glows (1 of 8)", ["big", "middle", "far", "glowing"])


## Seamless fog: banks of whole-period waves, each step of the alpha dithered into the next.
func _fog() -> void:
	var levels: Array[float] = [0.0, 0.16, 0.3, 0.44]
	var frames: Array[Canvas] = []
	for layer: int in range(2):
		var cv: Canvas = canvas(FOG_SIZE, FOG_SIZE)
		for y: int in range(FOG_SIZE):
			for x: int in range(FOG_SIZE):
				var u: float = float(x) / float(FOG_SIZE) * TAU
				var v: float = float(y) / float(FOG_SIZE) * TAU
				var s: float = float(layer) * 2.1
				var h: float = 0.5 + 0.2 * sin(u + sin(v + s) * 1.4 + s) * cos(2.0 * v + 0.8 * sin(u + s)) \
						+ 0.16 * sin(2.0 * u - v + 1.3 + s + sin(2.0 * v)) + 0.1 * cos(3.0 * v + 2.0 * u + s) + 0.06 * sin(5.0 * u + 3.0 * v)
				var at: float = clampf((h - 0.24) / 0.58, 0.0, 0.999) * float(levels.size() - 1)
				var step: int = int(at)
				# Pairs of pixels, so the dither reads as soft bands and not as a screen door.
				if at - float(step) > Canvas.bayer(x / 2, y):
					step += 1
				if step > 0:
					cv.px(x, y, see_through("SNOW", levels[mini(step, levels.size() - 1)]))
		frames.append(cv)
	add_fx("fog", frames, Vector2i(0, 0), false, 0.0,
			"seamless fog, two layers: repeat each over the screen and let them drift at different speeds", ["low", "high"])


func _puddles() -> void:
	var shapes: Array[Array] = [
		[Vector3(11, 9, 8), Vector3(19, 8, 7), Vector3(15, 11, 8)],
		[Vector3(9, 9, 6), Vector3(16, 9, 5), Vector3(22, 10, 5)],
		[Vector3(15, 9, 7), Vector3(20, 10, 4)],
	]
	var frames: Array[Canvas] = []
	var names: Array = []
	for shape: int in range(3):
		for f: int in range(2):
			var cv: Canvas = canvas(32, 18)
			for p: Vector3 in shapes[shape]:
				cv.ellipse(p.x, p.y, p.z, p.z * 0.56, see_through("WATER", 0.78))
			var full: Canvas = canvas(32, 18)
			full.blit_image(cv.img, 0, 0)
			for y: int in range(18):
				for x: int in range(32):
					if not full.solid(x, y) and full.get_c(x, y).a == 0.0:
						continue
					if full.get_c(x, y - 1).a == 0.0:
						cv.px(x, y, see_through("WATER_DEEP", 0.85))
					elif full.get_c(x, y + 1).a == 0.0:
						cv.px(x, y, see_through("WATER_HI", 0.85))
			var first: Vector3 = shapes[shape][0]
			var gx: int = int(first.x) - 3 + f * 2
			cv.hline(gx, gx + 3, int(first.y) - 1, c("WATER_HI"))
			cv.hline(gx + 7 - f, gx + 9 - f, int(first.y) + 1, c("RIPPLE"))
			cv.px(gx + 1, int(first.y) - 1, c("WHITE"))
			frames.append(cv)
			names.append("%s_%d" % ["abc"[shape], f])
	add_fx("puddle", frames, Vector2i(15, 9), true, 2.0, "puddle on the ground after rain: three shapes of two frames; fade it in and out", names)
