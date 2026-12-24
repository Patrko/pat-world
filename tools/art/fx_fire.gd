extends "res://tools/art/fx_module.gd"
## Fire: the dragon's breath, ground on fire, fireballs and where they hit, meteors, shock
## waves, explosions, embers. And the warnings on the ground before any of it lands: a tile
## that fills any shape, circles of the usual sizes, the cone of the breath.

const WARN_FILL: float = 0.36
const WARN_AREA: float = 0.14


func build() -> void:
	add_flying("imp_fire", _small_fireball, "fire thrown by the ember imp")
	add_flying("fire_staff", _big_fireball, "fireball of the fire staff")
	_breath()
	_burning_ground()
	_fireball()
	_burst("fireball_hit", 24.0, 7, "burst where a fireball lands (radius 22 to 24 px)")
	_burst("explosion", 36.0, 8, "explosion of a bomb or an explosive elite (radius 36 to 40 px)")
	_meteor()
	_shock("quake", 44.0, "ground wave of the lava golem's quake")
	_shock("shock_wave", 60.0, "shock wave of the landing dragon")
	_embers()
	_warning_fill()
	for r: int in [24, 36, 60]:
		_warning_circle(r)
	_warning_cone()


# --- Flying fire -------------------------------------------------------------------

func _small_fireball(cv: Canvas, dir: Vector2) -> void:
	_comet(cv, dir, 3.0, 8.0, 3)


func _big_fireball(cv: Canvas, dir: Vector2) -> void:
	_comet(cv, dir, 4.2, 9.0, 9)
	cv.px(floori(8.0 + dir.x * 2.5 - 1.0), floori(8.0 + dir.y * 2.5 - 1.0), c("WHITE"))


## Ball of `r` px flying toward `dir` with a tail of `tail` px.
func _comet(cv: Canvas, dir: Vector2, r: float, tail: float, seed_value: int) -> void:
	var head: Vector2 = Vector2(8, 8) + dir * (7.2 - r)
	for layer: int in range(FIRE.size()):
		var k: float = 1.0 - float(layer) * 0.2
		for i: int in range(12):
			var t: float = float(i) / 11.0
			if t > k + 0.05:
				break
			var wag: Vector2 = dir.orthogonal() * sin(t * 6.0 + float(seed_value)) * t * 1.3
			var at: Vector2 = head - dir * t * tail + wag
			var size: float = r * (k * 1.02 - t * 0.78)
			if size > 0.45:
				cv.ellipse(at.x, at.y, size, size, c(FIRE[layer]))
			elif layer < 2:
				cv.px(floori(at.x), floori(at.y), c(FIRE[layer + 1]))
	for s: int in [-1, 1]:
		var spark: Vector2 = head - dir * (tail - 1.0) + dir.orthogonal() * float(s) * (r - 0.6)
		cv.px(floori(spark.x), floori(spark.y), c("EMBER_HI" if s > 0 else "EMBER"))


## One puff of the breath, from the hot start at the mouth to a wisp of smoke.
func _breath() -> void:
	var frames: Array[Canvas] = []
	var sizes: Array[float] = [3.2, 5.6, 8.2, 9.6, 8.6, 6.0]
	for i: int in range(6):
		var cv: Canvas = canvas(24, 24)
		match i:
			0, 1, 2:
				blob(cv, 12.0, 12.0, sizes[i], FIRE, 20 + i, 0.16)
			3:
				blob(cv, 12.0, 12.0, sizes[i], ["EMBER_LO", "EMBER", "EMBER_WARM", "EMBER_HI"], 23, 0.2)
			4:
				for p: Vector2 in around(6, 12.0, 11.5, 5.2, 3):
					smoke(cv, p.x, p.y, 2.8, ["ASH", "EMBER_LO", "EMBER"])
				blob(cv, 12.0, 12.0, 4.0, ["EMBER", "EMBER_WARM", "EMBER_HI"], 24, 0.2)
			5:
				for p2: Vector2 in around(5, 12.0, 10.0, 6.2, 5):
					smoke(cv, p2.x, p2.y, 1.9)
				for p3: Vector2 in around(4, 12.0, 11.0, 8.6, 9):
					cv.px(floori(p3.x), floori(p3.y), c("EMBER_WARM"))
		frames.append(cv)
	add_fx("fire_breath", frames, Vector2i(12, 12), false, 15.0,
			"one puff of the dragon's breath, no direction: send many of them out of the mouth along the cone (about 100 px in one play), two or three every tick, and the breath is a steady stream",
			[], {"radius": 10})


func _burning_ground() -> void:
	var frames: Array[Canvas] = []
	var names: Array = []
	# [x, base, height, half width, phase offset]
	var spots: Array[Array] = [
		[[4.0, 9, 6.0, 1.8, 0.0], [11.5, 8, 5.0, 1.6, 2.0], [7.6, 13, 9.0, 2.6, 4.0], [13.0, 14, 5.0, 1.5, 1.0]],
		[[7.0, 7, 5.0, 1.6, 3.0], [12.6, 10, 7.0, 2.0, 1.0], [3.4, 13, 7.0, 2.0, 5.0], [9.4, 15, 6.0, 1.9, 2.4]],
	]
	for variant: int in range(2):
		for f: int in range(4):
			var cv: Canvas = canvas(16, 16)
			for y: int in range(3, 16):
				for x: int in range(0, 16):
					var d: float = Vector2((float(x) - 7.5) / 8.0, (float(y) - 9.5) / 6.2).length()
					d += (Canvas.hash01(x / 2, y / 2, 60 + variant) - 0.5) * 0.3
					if d < 0.94:
						cv.px(x, y, see_through("EMBER_DEEP", 0.62))
					if d < 0.62 and Canvas.hash01(x, y, 61 + variant + f / 2) > 0.62:
						cv.px(x, y, c("EMBER_LO" if Canvas.hash01(x, y, 5) > 0.4 else "EMBER"))
			for s: Array in spots[variant]:
				var phase: float = float(s[4]) + float(f) * PI / 2.0
				tongue(cv, s[0], s[1], float(s[2]) + 1.4 * sin(phase), s[3], phase)
			frames.append(cv)
			names.append("%s_%d" % ["ab"[variant], f])
	add_fx("burning_ground", frames, Vector2i(0, 0), true, 8.0,
			"a ground tile on fire: two variants of four frames, choose one by the tile's position; anchor = the tile's corner", names)


# --- Falling fire ------------------------------------------------------------------

func _fireball() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(4):
		var cv: Canvas = canvas(24, 32)
		var phase: float = float(f) * PI / 2.0
		tongue(cv, 12.0, 22, 21.0 + 1.5 * sin(phase), 6.4, phase)
		tongue(cv, 7.6, 19, 12.0 + 1.5 * cos(phase), 2.6, phase + 1.0)
		tongue(cv, 16.6, 19, 12.0 - 1.5 * cos(phase), 2.6, phase + 2.6)
		blob(cv, 12.0, 22.0, 7.4, FIRE, 40 + f, 0.08)
		cv.ellipse(10.6, 20.6, 1.6, 1.4, c("WHITE"))
		frames.append(cv)
	add_fx("fireball", frames, Vector2i(12, 22), true, 12.0, "the dragon's fireball falling from the sky, tail up; anchor = the middle of the ball")


## Burst of fire of radius `r` in `count` frames: flash, fire, smoke with embers.
func _burst(id: String, r: float, count: int, purpose: String) -> void:
	var size: int = ceili(r) * 2 + 12
	var mid: float = float(size) / 2.0
	var frames: Array[Canvas] = []
	for f: int in range(count):
		var cv: Canvas = canvas(size, size)
		var t: float = float(f) / float(count - 1)
		if f == 0:
			blob(cv, mid, mid, r * 0.46, ["EMBER_HI", "EMBER_PALE", "WHITE", "WHITE"], 1, 0.1)
			for p: Vector2 in around(8, mid, mid, r * 0.66, 2):
				cv.line(floori(p.x), floori(p.y), floori(lerpf(p.x, mid, 0.35)), floori(lerpf(p.y, mid, 0.35)), c("EMBER_PALE"))
		elif t < 0.5:
			var grow: float = [0.0, 0.76, 0.98, 1.0][mini(f, 3)]
			for p: Vector2 in around(10, mid, mid, r * grow * 0.62, 4 + f):
				blob(cv, p.x, p.y, r * 0.34, ["ASH", "EMBER_LO", "EMBER", "EMBER_WARM"] if f >= 2 else ["EMBER_LO", "EMBER", "EMBER_WARM", "EMBER_HI"], int(p.x), 0.1)
			blob(cv, mid, mid, r * grow * (0.76 if f == 1 else 0.68), FIRE if f == 1 else PackedStringArray(["EMBER", "EMBER_WARM", "EMBER_HI", "EMBER_PALE"]), 6 + f, 0.13)
			if f == 1:
				blob(cv, mid, mid, r * 0.34, ["EMBER_PALE", "WHITE"], 3, 0.1)
		else:
			# Smoke with fire left in it, then holes in the smoke, then wisps that rise.
			var late: float = (t - 0.5) * 2.0
			var puffs: Array[Vector3] = []
			for i: int in range(15):
				var inner: bool = i >= 10
				var from: Vector2 = Vector2(mid, mid - late * 7.0)
				var way: Vector2 = Vector2.from_angle(TAU * (float(i) + 0.6 * Canvas.hash01(i, 8, 2)) / (5.0 if inner else 10.0))
				var p: Vector2 = from + way * r * ((0.3 if inner else 0.68) + 0.2 * late)
				puffs.append(Vector3(p.x, p.y, r * lerpf(0.33 if inner else 0.27, 0.04, late) * (0.75 + 0.5 * Canvas.hash01(i, 3, 9))))
			if late < 0.15:
				cloud(cv, puffs, ["ASH_LO", "ASH", "CINDER_MID"])
				for i3: int in range(0, 15, 2):
					blob(cv, puffs[i3].x, puffs[i3].y, puffs[i3].z * 0.86, ["EMBER_LO", "EMBER", "EMBER_WARM", "EMBER_HI"], i3, 0.12)
			else:
				cloud(cv, puffs)
				if late < 0.5:
					for i4: int in [1, 4, 8, 11, 13]:
						blob(cv, puffs[i4].x, puffs[i4].y, puffs[i4].z * 0.5, ["EMBER_LO", "EMBER_WARM"], i4, 0.1)
		if f >= 1:
			for i2: int in range(12):
				var out: Vector2 = around(12, mid, mid, minf(r * (0.7 + 0.5 * t), mid - 2.0), 15)[i2]
				if i2 % 3 != f % 3 or t < 0.6:
					cv.px(floori(out.x), floori(out.y), c("EMBER_HI" if i2 % 2 else "EMBER_PALE"))
		frames.append(cv)
	add_fx(id, frames, Vector2i(size / 2, size / 2), false, 15.0, purpose, [], {"radius": int(r)})


func _meteor() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(4):
		var cv: Canvas = canvas(48, 64)
		var phase: float = float(f) * PI / 2.0
		# It falls toward the lower left: the fire trails to the upper right.
		var ball: Vector2 = Vector2(15.0, 49.0)
		var away: Vector2 = Vector2(0.52, -0.854)
		for layer: int in range(FIRE.size()):
			var k: float = 1.0 - float(layer) * 0.19
			for i: int in range(30):
				var t: float = float(i) / 29.0
				if t > k:
					break
				var at: Vector2 = ball + away * t * 50.0 + away.orthogonal() * sin(t * 8.0 - phase) * 2.6 * t
				var size: float = 11.0 * (k - t * 0.95)
				if size > 0.5:
					cv.ellipse(at.x, at.y, size, size, c(FIRE[layer]))
		var rock: Canvas = canvas(48, 64)
		lump(rock, ball.x - 1.0, ball.y + 1.0, 7.4, 7.0, "ASH_LO", "STAR_LO", "PURPLE")
		rock.line(11, 47, 15, 50, c("STAR_HI"))
		rock.line(15, 50, 14, 54, c("STAR"))
		rock.px(19, 47, c("STAR_HI"))
		rock.outline(c("INK"))
		cv.blit_image(rock.img, 0, 0)
		for i2: int in range(5):
			var spark: Vector2 = ball + away * (14.0 + float((i2 * 11 + f * 9) % 34)) + away.orthogonal() * (float(i2) - 2.0) * 3.4
			cv.px(floori(spark.x), floori(spark.y), c("EMBER_PALE"))
		frames.append(cv)
	add_fx("meteor", frames, Vector2i(15, 49), true, 12.0,
			"meteor falling toward the lower left (6 px left for every 10 px down); anchor = the middle of the rock")
	var trail: Array[Canvas] = []
	for f2: int in range(5):
		var cv2: Canvas = canvas(16, 16)
		var r: float = [4.6, 5.4, 4.6, 3.0, 1.6][f2]
		if f2 < 2:
			blob(cv2, 8.0, 8.0, r, [["EMBER", "EMBER_WARM", "EMBER_HI"], ["EMBER_LO", "EMBER", "EMBER_WARM"]][f2], f2, 0.12)
		else:
			smoke(cv2, 8.0, 8.0, r)
			if f2 < 4:
				smoke(cv2, 8.0 + r * 0.8, 8.0 - r * 0.6, r * 0.6)
		trail.append(cv2)
	add_fx("meteor_trail", trail, Vector2i(8, 8), false, 10.0, "puff a falling meteor or fireball leaves behind it")
	_meteor_hit()


## Where a meteor lands: flash, a crown of fire and flying stones, smoke; then the crater.
func _meteor_hit() -> void:
	var frames: Array[Canvas] = []
	var mid: float = 48.0
	for f: int in range(8):
		var cv: Canvas = canvas(96, 96)
		var t: float = float(f) / 7.0
		if f == 0:
			blob(cv, mid, mid, 26.0, ["STAR", "STAR_HI", "WHITE", "WHITE", "WHITE"], 2, 0.1)
			for i: int in range(4):
				var way: Vector2 = Vector2.from_angle(float(i) * PI / 2.0)
				cv.thick_line(floori(mid), floori(mid), floori(mid + way.x * 40.0), floori(mid + way.y * 40.0), 2, c("WHITE"))
		else:
			var reach: float = 36.0 * minf(0.62 + t * 1.1, 1.18)
			ring(cv, mid, mid, reach, 3.0 if f < 4 else 1.0, "EMBER_HI" if f < 3 else ("EMBER" if f < 5 else "ASH_HI"), 1.0 if f < 3 else 0.86 - t * 0.7, f)
			ring(cv, mid, mid, reach - 3.0, 2.0, "EMBER" if f < 4 else "ASH", 1.0 if f < 3 else 0.7 - t * 0.6, f + 9)
			if f < 5:
				for p: Vector2 in around(9, mid, mid, 17.0 + 3.0 * float(f), 21):
					tongue(cv, p.x, floori(p.y) + 4, 17.0 - 3.0 * float(f), 4.4 - 0.5 * float(f), p.x + float(f))
				blob(cv, mid, mid + 2.0, 17.0 - 2.6 * float(f), FIRE, 30 + f, 0.14)
				if f < 3:
					blob(cv, mid, mid + 2.0, 9.0 - 2.0 * float(f), ["STAR_HI", "WHITE"], 3, 0.1)
			else:
				var puffs: Array[Vector3] = []
				for p2: Vector2 in around(11, mid, mid - float(f) * 2.0, 18.0 + float(f), 22):
					puffs.append(Vector3(p2.x, p2.y, (11.5 - float(f) * 1.4) * (0.8 + 0.5 * Canvas.hash01(int(p2.x), 1, 3))))
				for p4: Vector2 in around(5, mid, mid - float(f) * 2.0, 8.0, 23):
					puffs.append(Vector3(p4.x, p4.y, 13.0 - float(f) * 1.8))
				cloud(cv, puffs)
			# Stones thrown out in arcs.
			for i2: int in range(9):
				var way2: Vector2 = Vector2.from_angle(TAU * (float(i2) + 0.3 * Canvas.hash01(i2, 4, 2)) / 9.0)
				var far: float = 12.0 + 40.0 * t * (0.7 + 0.4 * Canvas.hash01(i2, 5, 2))
				var at: Vector2 = Vector2(mid, mid) + way2 * Vector2(1, 0.75) * far - Vector2(0, sin(PI * minf(t * 1.2, 1.0)) * 12.0)
				if f < 7:
					cv.box(floori(at.x), floori(at.y), floori(at.x) + 1, floori(at.y) + 1, c("STAR_LO"))
					cv.px(floori(at.x), floori(at.y), c("STAR_HI" if i2 % 3 == 0 else "PURPLE"))
		frames.append(cv)
	add_fx("meteor_hit", frames, Vector2i(48, 48), false, 14.0, "a meteor lands (radius 36 to 40 px)", [], {"radius": 38})
	var craters: Array[Canvas] = []
	for hot: int in range(2):
		var cv3: Canvas = canvas(48, 32)
		cv3.ellipse(24.0, 17.0, 20.0, 12.0, c("CINDER_LO"))
		cv3.ellipse(24.0, 16.0, 18.4, 10.6, c("CINDER_HI"))
		cv3.ellipse(24.0, 17.0, 16.4, 9.4, c("ASH_LO"))
		cv3.ellipse(24.0, 18.0, 14.6, 7.8, c("ASH"))
		if hot == 0:
			cv3.ellipse(24.0, 19.0, 11.0, 5.4, c("EMBER_LO"))
			cv3.ellipse(24.0, 19.4, 8.4, 3.8, c("EMBER"))
			cv3.ellipse(24.0, 19.8, 5.2, 2.2, c("EMBER_HI"))
		for i3: int in range(11):
			var p3: Vector2 = Vector2(24, 16.5) + (around(11, 0.0, 0.0, 1.0, 33)[i3] * Vector2(20.5, 12.4))
			cv3.box(floori(p3.x), floori(p3.y), floori(p3.x) + 1, floori(p3.y) + (i3 % 2), c("ASH" if i3 % 3 else "ASH_HI"))
		for i4: int in range(6):
			var a: Vector2 = Vector2.from_angle(TAU * (float(i4) + 0.4) / 6.0)
			cv3.line(floori(24.0 + a.x * 13.0), floori(17.5 + a.y * 7.0), floori(24.0 + a.x * 17.0), floori(17.0 + a.y * 9.6), c("EMBER" if hot == 0 else "ASH_LO"))
		craters.append(cv3)
	add_fx("crater", craters, Vector2i(24, 18), false, 0.0, "crater on the ground, under the meteor rock; fade it out after a while", ["hot", "cold"])


# --- On the ground -----------------------------------------------------------------

## A wave running out over the ground: a crest of dust and fire, cracks behind it.
func _shock(id: String, r: float, purpose: String) -> void:
	var size: int = int(r) * 2 + 8
	var mid: float = float(size) / 2.0
	var frames: Array[Canvas] = []
	for f: int in range(6):
		var cv: Canvas = canvas(size, size)
		var t: float = float(f + 1) / 6.0
		var at: float = r * (1.0 - pow(1.0 - t, 1.7))
		var left: float = 1.0 if f < 4 else (0.72 if f == 4 else 0.4)
		if f < 5:
			for i: int in range(9):
				var way: Vector2 = Vector2.from_angle(TAU * (float(i) + 0.5 * Canvas.hash01(i, 8, 3)) / 9.0)
				var p: Vector2 = Vector2(mid, mid) + way * at * 0.2
				for k: int in range(3):
					var turn: float = (Canvas.hash01(i, k, 4) - 0.5) * 1.1
					var q: Vector2 = p + way.rotated(turn) * at * 0.2
					cv.line(floori(p.x), floori(p.y), floori(q.x), floori(q.y), c("EMBER" if f < 3 else "EMBER_LO"))
					p = q
		ring(cv, mid, mid, at - 5.0, 3.0, "EMBER_LO", left * 0.7, f)
		ring(cv, mid, mid, at - 2.0, 3.0, "EMBER", left * 0.92, f + 3)
		ring(cv, mid, mid, at, 3.0, "EMBER_HI", left, f + 6)
		ring(cv, mid, mid, at, 1.0, "EMBER_PALE", left * 0.9, f + 6)
		for p2: Vector2 in around(int(r * 0.4), mid, mid, at - 1.0, 50):
			var lift: float = 3.0 + 3.0 * Canvas.hash01(int(p2.x), int(p2.y), 6)
			if f < 5:
				tongue(cv, p2.x, floori(p2.y), lift * (1.2 - t * 0.6), 1.6, p2.x)
		frames.append(cv)
	add_fx(id, frames, Vector2i(size / 2, size / 2), false, 15.0, purpose + " (radius %d px)" % int(r), [], {"radius": int(r)})


func _embers() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(4):
		var cv: Canvas = canvas(8, 8)
		match f:
			0:
				cv.box(3, 3, 4, 4, c("EMBER_PALE"))
				sparkle(cv, 3, 3, 1, "WHITE", "EMBER_HI")
			1:
				cv.box(3, 3, 4, 4, c("EMBER_HI"))
				cv.px(4, 4, c("EMBER"))
			2:
				cv.px(3, 3, c("EMBER_WARM"))
				cv.px(4, 4, c("EMBER_LO"))
			3:
				cv.px(3, 4, c("EMBER_LO"))
		frames.append(cv)
	add_fx("ember", frames, Vector2i(4, 4), false, 6.0, "ember particle from hot to out; let it rise and drift")


# --- Warnings ----------------------------------------------------------------------

## Whether the marching stripes of the warnings cover pixel (x, y) in frame `f`.
static func _stripe(x: int, y: int, f: int) -> bool:
	return posmod(x + y - f * 4, 16) < 8


func _warning_fill() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(4):
		var cv: Canvas = canvas(16, 16)
		for y: int in range(16):
			for x: int in range(16):
				cv.px(x, y, see_through("RED", WARN_FILL if _stripe(x, y, f) else WARN_AREA))
		frames.append(cv)
	add_fx("warning_fill", frames, Vector2i(0, 0), true, 10.0,
			"seamless tile for a danger area of ANY radius, angle and direction: use it as the repeating texture of the area's polygon (texture position = world position)")


## Danger circle: the whole area is tinted, the fill grows from the middle; full = it hits.
func _warning_circle(r: int) -> void:
	var size: int = r * 2 + 8
	var mid: float = float(size) / 2.0
	var frames: Array[Canvas] = []
	for f: int in range(8):
		var cv: Canvas = canvas(size, size)
		var fill: float = float(r) * float(f + 1) / 8.0
		for y: int in range(size):
			for x: int in range(size):
				var v: Vector2 = Vector2(float(x) + 0.5 - mid, float(y) + 0.5 - mid)
				var d: float = v.length()
				if d <= float(r) - 1.0:
					var full: bool = d <= fill
					cv.px(x, y, see_through("RED", (0.52 if _stripe(x, y, f) else WARN_FILL) if full else WARN_AREA))
					if full and d > fill - 1.0 and f < 7:
						cv.px(x, y, see_through("EMBER_HI", 0.8))
				elif d <= float(r):
					cv.px(x, y, c("RED"))
				elif d <= float(r) + 1.0:
					cv.px(x, y, see_through("INK", 0.45))
		# Marks that turn around the rim.
		for i: int in range(8):
			var a: float = TAU * (float(i) + float(f) / 8.0) / 8.0
			for k: int in range(-2, 3):
				var p: Vector2 = Vector2(mid, mid) + Vector2.from_angle(a + float(k) / float(r)) * (float(r) - 0.5)
				cv.px(floori(p.x), floori(p.y), c("EMBER_HI"))
		frames.append(cv)
	add_fx("warning_circle_%d" % r, frames, Vector2i(size / 2, size / 2), false, 0.0,
			"danger circle of %d px filling up: frame = share of the warning time; the last one hits" % r, [], {"radius": r})


## The breath's cone (50 degrees, 100 px) in the eight directions, three steps of filling.
func _warning_cone() -> void:
	var r: float = 100.0
	var half: float = deg_to_rad(25.0)
	var frames: Array[Canvas] = []
	var names: Array = []
	for i: int in range(8):
		for step: int in range(3):
			var cv: Canvas = canvas(208, 208)
			var aim: float = float(i) * PI / 4.0
			var fill: float = r * [0.34, 0.68, 1.0][step]
			for y: int in range(208):
				for x: int in range(208):
					var v: Vector2 = Vector2(float(x) + 0.5 - 104.0, float(y) + 0.5 - 104.0)
					var d: float = v.length()
					if d > r or d < 1.0:
						continue
					var off: float = absf(angle_difference(v.angle(), aim))
					if off > half:
						continue
					if d > r - 1.0 or (half - off) * d < 1.0:
						cv.px(x, y, c("RED"))
					else:
						cv.px(x, y, see_through("RED", (0.52 if _stripe(x, y, step) else WARN_FILL) if d <= fill else WARN_AREA))
						if d <= fill and d > fill - 1.0 and step < 2:
							cv.px(x, y, see_through("EMBER_HI", 0.8))
			frames.append(cv)
			names.append("%s_%d" % [DIRS[i], step])
	# One row would be 4992 px wide: a direction per column, a step per row.
	var cols: Array[Canvas] = []
	for step2: int in range(3):
		for i2: int in range(8):
			cols.append(frames[i2 * 3 + step2])
	add_png("fx/warning_cone.png", pack(cols, 8), {
		"purpose": "danger cone of the dragon's breath (50 degrees, 100 px): columns = directions, rows = filling up; for other angles use warning_fill",
		"cell": [208, 208], "columns": 8, "rows": 3, "anchor": [104, 104], "directions": Array(DIRS), "frame_names": names, "radius": 100,
	}, false)
	table["warning_cone"] = {"image": "fx/warning_cone.png", "cell": [208, 208], "columns": 8, "rows": 3, "frames": 24, "anchor": [104, 104],
		"loop": false, "fps": 0.0, "directions": Array(DIRS), "radius": 100, "arc_degrees": 50}
