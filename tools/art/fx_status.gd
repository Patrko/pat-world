extends "res://tools/art/fx_module.gd"
## What clings to a body: the five status effects (SPEC 11.7) and the auras of the seven
## elite powers. Every picture in two sizes: the plain id for a 16 px body (player, goblin,
## slime), <id>_big for a 32 px one (troll, golem, yeti; the dragon too). Anchor = the
## middle of the body's soles; only the stunned stars belong on the top of the body.

const STATUS_CELL: Array[Vector2i] = [Vector2i(24, 32), Vector2i(48, 48)]
const STATUS_ANCHOR: Array[Vector2i] = [Vector2i(12, 29), Vector2i(24, 44)]
const AURA_CELL: Array[Vector2i] = [Vector2i(40, 44), Vector2i(72, 72)]
const AURA_ANCHOR: Array[Vector2i] = [Vector2i(20, 33), Vector2i(36, 56)]
const SUFFIX: Array[String] = ["", "_big"]
## Half axes of the aura's ring on the ground.
const RING: Array[Vector2] = [Vector2(14, 7), Vector2(27, 13)]


func build() -> void:
	for size: int in range(2):
		_burning(size)
		_poisoned(size)
		_frozen(size)
		_stunned(size)
		_wet(size)
	for size2: int in range(2):
		_aura("giant", size2, "LEAF", "LEAF_HI", _stones)
		_aura("swift", size2, "WATER_MID", "SNOW", _wind)
		_aura("burning", size2, "EMBER_LO", "EMBER_HI", _flames)
		_aura("frozen", size2, "BLUE", "ICE", _spikes)
		_aura("vampire", size2, "RED_LO", "BERRY", _bats)
		_aura("explosive", size2, "RED", "GOLD", _fuses)
		_aura("golden", size2, "AMBER", "GOLD", _glitter)


# --- Status effects ----------------------------------------------------------------

func _status(id: String, size: int, frames: Array[Canvas], fps: float, purpose: String) -> void:
	add_fx("status_%s%s" % [id, SUFFIX[size]], frames, STATUS_ANCHOR[size], true, fps, "%s, over a %d px body" % [purpose, [16, 32][size]], [], {"body": [16, 32][size]})


func _status_canvas(size: int) -> Canvas:
	return canvas(STATUS_CELL[size].x, STATUS_CELL[size].y)


func _burning(size: int) -> void:
	# [x from the middle, base above the soles, height, half width]
	var spots: Array = [
		[[-6.0, 2, 9.0, 2.0], [5.6, 3, 10.0, 2.1], [0.0, 0, 7.0, 2.0], [-3.0, 0, 5.0, 1.5], [3.4, 0, 6.0, 1.6]],
		[[-13.0, 4, 16.0, 3.4], [12.4, 5, 18.0, 3.6], [-7.0, 1, 11.0, 3.0], [6.0, 1, 12.0, 3.0], [0.0, 0, 9.0, 3.0], [-16.0, 12, 9.0, 2.0], [15.6, 14, 9.0, 2.0]],
	][size]
	var frames: Array[Canvas] = []
	for f: int in range(4):
		var cv: Canvas = _status_canvas(size)
		var at: Vector2i = STATUS_ANCHOR[size]
		for i: int in range(spots.size()):
			var s: Array = spots[i]
			var phase: float = float(f) * PI / 2.0 + float(i) * 1.9
			tongue(cv, float(at.x) + float(s[0]), at.y - int(s[1]), float(s[2]) + 1.6 * sin(phase), s[3], phase)
		for k: int in range(3 + size * 2):
			var x: int = at.x - 7 * (size + 1) + (k * 11 + size * 5) % (14 * (size + 1))
			var y: int = at.y - 12 * (size + 1) - (f * 3 + k * 5) % (9 + size * 4)
			cv.px(x, y, c("EMBER_HI" if k % 2 else "EMBER_WARM"))
		frames.append(cv)
	_status("burning", size, frames, 10.0, "on fire: flames lick up the lower half")


func _bubble(cv: Canvas, x: int, y: int, r: int) -> void:
	if r <= 1:
		cv.box(x, y, x + 1, y + 1, c("LIME"))
		cv.px(x + 1, y + 1, c("LEAF"))
		return
	var rows: PackedStringArray = PackedStringArray([".dd.", "dWgd", "dggd", ".dd."]) if r == 2 else PackedStringArray([".ddd.", "dWWgd", "dWggd", "dgggd", ".ddd."])
	cv.stamp(rows, x - 2, y - 2, legend({"d": "LEAF_LO", "g": "LEAF_HI", "W": "WHITE"}))


func _poisoned(size: int) -> void:
	var frames: Array[Canvas] = []
	var k: int = size + 1
	for f: int in range(4):
		var cv: Canvas = _status_canvas(size)
		var at: Vector2i = STATUS_ANCHOR[size]
		for i: int in range(6 + size * 3):
			var age: int = (f + i * 3) % 4
			var way: int = (i * 7 + 3) % (14 * k) - 7 * k + 1
			var y: int = at.y - 6 * k - (i * 5) % (10 * k) - age * 2
			var r: int = [1, 2, 2 + size, 0][age]
			if age == 3:
				# It pops.
				for d: Vector2i in [Vector2i(-2, -1), Vector2i(2, -1), Vector2i(0, -3), Vector2i(-2, 2), Vector2i(2, 2)]:
					cv.px(at.x + way + d.x, y + d.y, c("LIME"))
			else:
				_bubble(cv, at.x + way, y, r)
		frames.append(cv)
	_status("poisoned", size, frames, 6.0, "poisoned: green bubbles rise and pop")


func _frozen(size: int) -> void:
	var frames: Array[Canvas] = []
	var half: float = [9.5, 18.5][size]
	var high: float = [23.0, 36.0][size]
	for f: int in range(4):
		var cv: Canvas = _status_canvas(size)
		var at: Vector2 = Vector2(STATUS_ANCHOR[size])
		# A rough block: wider at the foot, corners cut off.
		var block: PackedVector2Array = PackedVector2Array([
			at + Vector2(-half, 2), at + Vector2(-half - 1.0, -high * 0.35), at + Vector2(-half + 2.0, -high * 0.8), at + Vector2(-half * 0.4, -high),
			at + Vector2(half * 0.45, -high + 1.0), at + Vector2(half - 1.0, -high * 0.76), at + Vector2(half + 1.0, -high * 0.3), at + Vector2(half, 2)])
		poly(cv, block, see_through("SKY", 0.42))
		var inner: Canvas = canvas(cv.w, cv.h)
		inner.blit_image(cv.img, 0, 0)
		for y: int in range(cv.h):
			for x: int in range(cv.w):
				if inner.get_c(x, y).a == 0.0:
					continue
				var lit: bool = inner.get_c(x - 1, y).a == 0.0 or inner.get_c(x, y - 1).a == 0.0
				var dark: bool = inner.get_c(x + 1, y).a == 0.0 or inner.get_c(x, y + 1).a == 0.0
				if lit:
					cv.px(x, y, c("WHITE"))
				elif dark:
					cv.px(x, y, c("BLUE_HI"))
		# Facets and a glint that runs across.
		var fx: int = int(at.x - half * 0.5)
		cv.line(fx, int(at.y - high * 0.75), fx - 2, int(at.y - high * 0.3), see_through("WHITE", 0.75))
		cv.line(int(at.x + half * 0.5), int(at.y - high * 0.6), int(at.x + half * 0.2), int(at.y - 2.0), see_through("ICE", 0.8))
		if f < 3:
			var gx: int = int(at.x - half + 3.0) + f * int(half * 0.7)
			for i: int in range(int(high * 0.4)):
				var x3: int = gx + int(high * 0.2) - i / 2
				var y3: int = int(at.y - high * 0.72) + i
				if inner.get_c(x3, y3).a > 0.0 and inner.get_c(x3 + 1, y3).a > 0.0:
					cv.px(x3, y3, see_through("WHITE", 0.9))
					cv.px(x3 + 1, y3, see_through("WHITE", 0.6))
		var tips: Array = [[-half, 5], [half - 3.0, 4], [-half * 0.3, 3]]
		for t: Array in tips:
			cv.hline(int(at.x + float(t[0])), int(at.x + float(t[0])) + int(t[1]), int(at.y) + 2, c("SNOW"))
			cv.hline(int(at.x + float(t[0])) + 1, int(at.x + float(t[0])) + int(t[1]) - 1, int(at.y) + 1, c("WHITE"))
		frames.append(cv)
	_status("frozen", size, frames, 4.0, "frozen: a block of clear ice around the body")


func _stunned(size: int) -> void:
	var frames: Array[Canvas] = []
	var w: int = [24, 40][size]
	var h: int = [16, 20][size]
	var rx: float = [8.0, 14.0][size]
	for f: int in range(6):
		var cv: Canvas = canvas(w, h)
		var stars: Array[Vector3] = []
		for i: int in range(3 + size):
			var a: float = TAU * (float(i) / float(3 + size) + float(f) / 6.0 / float(3 + size))
			stars.append(Vector3(float(w) / 2.0 + cos(a) * rx, float(h) / 2.0 + sin(a) * 3.0, sin(a)))
		for i2: int in range(28):
			var a2: float = TAU * float(i2) / 28.0
			if i2 % 2 == 0:
				cv.px(floori(float(w) / 2.0 + cos(a2) * rx), floori(float(h) / 2.0 + sin(a2) * 3.0), see_through("WHITE", 0.6))
		stars.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.z < q.z)
		for s: Vector3 in stars:
			var star: Canvas = canvas(w, h)
			var rows: PackedStringArray = PackedStringArray(["..Y..", ".YWY.", "YWYGG", ".YGG.", ".G.G."]) if s.z > -0.3 else PackedStringArray([".Y.", "YGG", ".G."])
			star.stamp(rows, floori(s.x) - rows[0].length() / 2, floori(s.y) - rows.size() / 2, legend({"Y": "GOLD", "W": "WHITE", "G": "AMBER"}))
			star.outline(c("INK"))
			cv.blit_image(star.img, 0, 0)
		frames.append(cv)
	add_fx("status_stunned" + SUFFIX[size], frames, Vector2i(w / 2, h - 3), true, 10.0,
			"stunned: stars circle over the head of a %d px body; anchor = the TOP of the body" % [16, 32][size], [], {"body": [16, 32][size], "at": "head"})


func _wet(size: int) -> void:
	var frames: Array[Canvas] = []
	var k: int = size + 1
	for f: int in range(4):
		var cv: Canvas = _status_canvas(size)
		var at: Vector2i = STATUS_ANCHOR[size]
		for i: int in range(5 + size * 3):
			var age: int = (f + i) % 4
			var x: int = at.x - 7 * k + (i * 5 + 1) % (14 * k)
			var y: int = at.y - 5 * k - (i * 7) % (11 * k) + age * 3
			if age < 3 and y < at.y - 1:
				cv.px(x, y - 1, c("WHITE"))
				cv.vline(x, y, y + 1, c("WATER_HI"))
				cv.px(x + 1, y + 1, c("WATER_MID"))
				cv.px(x + 1, y, c("WATER_HI"))
				cv.px(x, y + 2, c("WATER"))
				cv.px(x + 1, y + 2, c("WATER"))
			elif age == 3:
				cv.px(x - 1, at.y - 1, c("SKY"))
				cv.px(x + 2, at.y - 1, c("SKY"))
				cv.hline(x, x + 1, at.y, c("WATER_HI"))
		frames.append(cv)
	_status("wet", size, frames, 8.0, "wet: drops run off the body")


# --- Elites ------------------------------------------------------------------------

## Ring of light on the ground, turning, and what `motif` puts around it. Drawn behind the
## body: call motif(canvas, size, frame, where, front) for the back half, then for the front.
func _aura(id: String, size: int, dark: String, light: String, motif: Callable) -> void:
	var frames: Array[Canvas] = []
	for f: int in range(6):
		var cv: Canvas = canvas(AURA_CELL[size].x, AURA_CELL[size].y)
		var at: Vector2 = Vector2(AURA_ANCHOR[size])
		var axes: Vector2 = RING[size]
		motif.call(cv, size, f, false)
		for y: int in range(cv.h):
			for x: int in range(cv.w):
				var v: Vector2 = (Vector2(float(x) + 0.5, float(y) + 0.5) - at) / axes
				var d: float = v.length()
				if d > 1.0 or cv.get_c(x, y).a > 0.0:
					continue
				var rim: float = 1.0 - 2.2 / axes.y
				if d > rim:
					var turn: float = fposmod(v.angle() / TAU * 6.0 - float(f) / 6.0, 1.0)
					cv.px(x, y, c(light if turn < 0.55 else dark))
				elif Canvas.bayer(x, y) < (d / rim) * 0.62:
					cv.px(x, y, see_through(dark, 0.8))
				else:
					cv.px(x, y, see_through(dark, 0.28))
		motif.call(cv, size, f, true)
		frames.append(cv)
	add_fx("elite_%s%s" % [id, SUFFIX[size]], frames, AURA_ANCHOR[size], true, 9.0,
			"aura of a %s elite, BEHIND a %d px body" % [id, [16, 32][size]], [], {"body": [16, 32][size]})


## `n` places on the aura's ring; `front` = only those in the front half (else the back).
func _rim(size: int, n: int, front: bool, turn: float = 0.0, out: float = 1.0) -> Array[Vector2]:
	var list: Array[Vector2] = []
	for i: int in range(n):
		var a: float = TAU * (float(i) + 0.5) / float(n) + turn
		if (sin(a) > 0.0) == front:
			list.append(Vector2(AURA_ANCHOR[size]) + Vector2(cos(a), sin(a)) * RING[size] * out)
	list.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.y < q.y)
	return list


func _stones(cv: Canvas, size: int, f: int, front: bool) -> void:
	for p: Vector2 in _rim(size, 7 + size * 2, front):
		var r: float = (1.5 + float(size)) * (0.8 + 0.5 * Canvas.hash01(int(p.x), size, 2))
		var lift: float = 3.0 + 2.0 * sin(float(f) / 6.0 * TAU + p.x) + float(size) * 3.0 * Canvas.hash01(int(p.x), 3, 3)
		var stone: Canvas = canvas(cv.w, cv.h)
		lump(stone, p.x, p.y - lift, r + 0.4, r, "ROCK_LO", "ROCK", "ROCK_HI")
		stone.outline(c("INK"))
		cv.blit_image(stone.img, 0, 0)


func _wind(cv: Canvas, size: int, f: int, front: bool) -> void:
	for k: int in range(3 + size):
		var a0: float = TAU * (float(k) / float(3 + size) + float(f) / 6.0)
		var high: float = 4.0 + float(k) * (5.0 + 3.0 * float(size))
		for i: int in range(18 + size * 14):
			var a: float = a0 + float(i) * (0.075 if size == 0 else 0.04)
			if (sin(a) > 0.0) != front:
				continue
			var p: Vector2 = Vector2(AURA_ANCHOR[size]) + Vector2(cos(a), sin(a)) * RING[size] * 0.98 - Vector2(0, high)
			cv.px(floori(p.x), floori(p.y), c("WHITE" if i > 9 else "SKY"))
			if i > 12 + size * 8:
				cv.px(floori(p.x), floori(p.y) + 1, c("SNOW"))


func _flames(cv: Canvas, size: int, f: int, front: bool) -> void:
	for p: Vector2 in _rim(size, 9 + size * 4, front):
		var phase: float = float(f) / 6.0 * TAU + p.x
		tongue(cv, p.x, floori(p.y), (6.0 if front else 9.0) * (1.0 + 0.8 * float(size)) + 2.0 * sin(phase), 1.8 + 1.1 * float(size), phase)


func _spikes(cv: Canvas, size: int, f: int, front: bool) -> void:
	var i: int = 0
	for p: Vector2 in _rim(size, 9 + size * 2, front):
		var h: float = (5.0 if front else 8.0) * (1.0 + 0.7 * float(size)) * (0.7 + 0.6 * Canvas.hash01(int(p.x), 2, 8))
		var lean: float = (p.x - float(AURA_ANCHOR[size].x)) / RING[size].x * h * 0.45
		var w: float = 1.7 + 1.3 * float(size)
		var spike: Canvas = canvas(cv.w, cv.h)
		poly(spike, PackedVector2Array([p + Vector2(-w, 0), p + Vector2(lean, -h), p + Vector2(w, 0)]), c("BLUE_HI"))
		poly(spike, PackedVector2Array([p + Vector2(-w, 0), p + Vector2(lean, -h), p + Vector2(0, 0)]), c("SNOW"))
		spike.outline(c("WATER_DEEP"))
		cv.blit_image(spike.img, 0, 0)
		if (i + f) % 6 == 0:
			sparkle(cv, floori(p.x + lean), floori(p.y - h) + 1, 1, "WHITE", "WHITE")
		i += 1


func _bats(cv: Canvas, size: int, f: int, front: bool) -> void:
	for p: Vector2 in _rim(size, 6, front, float(f) / 6.0 * TAU / 6.0, 1.02):
		var high: float = 7.0 + 9.0 * Canvas.hash01(int(sin(p.x)), 1, 1) + float(size) * 8.0
		var open: bool = (f + int(p.x)) % 2 == 0
		var rows: PackedStringArray = PackedStringArray(["r...r", "rrRrr", ".rrr.", "..r.."] if open else [".r.r.", ".rRr.", "rrrrr", "r.r.r"])
		var bat: Canvas = canvas(cv.w, cv.h)
		bat.stamp(rows, floori(p.x) - 2, floori(p.y - high), legend({"r": "RED_LO", "R": "GOLD"}))
		bat.outline(c("INK"))
		cv.blit_image(bat.img, 0, 0)
	for p2: Vector2 in _rim(size, 8, front, 0.3, 0.8):
		var up: int = (f * 2 + int(p2.x)) % (10 + size * 8)
		cv.vline(floori(p2.x), floori(p2.y) - up - 1, floori(p2.y) - up, c("BERRY"))


func _fuses(cv: Canvas, size: int, f: int, front: bool) -> void:
	for p: Vector2 in _rim(size, 6 + size * 2, front, float(f) / 6.0 * TAU / float(6 + size * 2)):
		var arm: int = 1 + (f + int(p.y)) % 2 + size
		sparkle(cv, floori(p.x), floori(p.y) - 2, arm, "WHITE", "GOLD")
		cv.px(floori(p.x) + 2, floori(p.y) - 5 - f % 3, c("ORANGE"))
		cv.px(floori(p.x) - 2, floori(p.y) - 4 - (f + 1) % 3, c("RED"))


func _glitter(cv: Canvas, size: int, f: int, front: bool) -> void:
	var i: int = 0
	for p: Vector2 in _rim(size, 8 + size * 2, front):
		var high: int = int(float(4 + size * 8) * Canvas.hash01(int(p.x), 6, 6)) + (f + i) % 6
		if i % 2 == 0:
			var arm: int = [0, 1, 2, 2, 1, 0][(f + i * 2) % 6] + size
			sparkle(cv, floori(p.x), floori(p.y) - high, arm, "WHITE", "GOLD")
		else:
			var coin: Canvas = canvas(cv.w, cv.h)
			var w: float = [2.2, 1.6, 0.7, 1.6, 2.2, 2.2][(f + i) % 6]
			coin.ellipse(p.x, p.y - 4.0, w, 2.2, c("GOLD"))
			coin.px(floori(p.x), floori(p.y) - 5, c("EMBER_PALE"))
			coin.outline(c("INK"))
			cv.blit_image(coin.img, 0, 0)
		i += 1
