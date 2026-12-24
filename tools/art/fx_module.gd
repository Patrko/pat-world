extends "res://tools/art/art_module.gd"
## Base of the effect modules of version 2.0 (fx_fire.gd, fx_weather.gd, fx_weapons.gd,
## fx_status.gd), all built by fx_more.gd: add_fx() writes a one-row strip and remembers its
## numbers for fx/fx.json. Painters shared by them: flames, ragged blobs of light, smoke,
## rings, stars, strips that point in eight directions. Fire and light have no INK outline,
## solid things do.

const FIRE: PackedStringArray = ["EMBER_LO", "EMBER", "EMBER_WARM", "EMBER_HI", "EMBER_PALE"]
const SMOKE: PackedStringArray = ["ASH", "CINDER_MID", "CINDER_HI"]
const ICE: PackedStringArray = ["WATER_DEEP", "BLUE", "BLUE_HI", "ICE", "WHITE"]
const SPARK: PackedStringArray = ["PURPLE", "GOLD", "EMBER_PALE", "WHITE"]
const DIRS: Array[String] = ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
const DIR_RULE: String = "frame i flies i*45 degrees clockwise from east (screen y down)"

## fx id -> its entry in fx/fx.json.
var table: Dictionary = {}


## Strip fx/<id>.png. `anchor` = the pixel of a cell that belongs on the effect's position;
## `loop` = runs until it is taken away, otherwise it plays once at `fps`.
func add_fx(id: String, frames: Array[Canvas], anchor: Vector2i, loop: bool, fps: float, purpose: String, names: Array = [], extra: Dictionary = {}) -> void:
	var cell: Array = [frames[0].w, frames[0].h]
	var meta: Dictionary = {"purpose": purpose, "cell": cell, "frames": frames.size(), "anchor": [anchor.x, anchor.y]}
	var entry: Dictionary = {"image": "fx/%s.png" % id, "cell": cell, "frames": frames.size(), "anchor": [anchor.x, anchor.y], "loop": loop, "fps": fps}
	if not names.is_empty():
		meta["frame_names"] = names
		entry["frame_names"] = names
		if names.size() != frames.size():
			errors.append("fx %s: %d names for %d frames" % [id, names.size(), frames.size()])
	for key: String in extra:
		meta[key] = extra[key]
		entry[key] = extra[key]
	table[id] = entry
	add_png("fx/%s.png" % id, strip(frames), meta)


## Eight-direction strip in the layout of the arrow: `draw` is called with (canvas, direction).
func add_flying(id: String, draw: Callable, purpose: String) -> void:
	var frames: Array[Canvas] = []
	for i: int in range(8):
		var cv: Canvas = canvas(16, 16)
		draw.call(cv, Vector2.from_angle(float(i) * PI / 4.0))
		frames.append(cv)
	add_fx(id, frames, Vector2i(8, 8), false, 0.0, purpose + "; 8 directions", [], {"directions": Array(DIRS), "direction_rule": DIR_RULE})


# --- Painters ----------------------------------------------------------------------

## Light with a ragged edge: bands of `names` (outside first), `rough` = how far lobes stick out.
func blob(cv: Canvas, cx: float, cy: float, r: float, names: PackedStringArray, seed_value: int, rough: float = 0.14) -> void:
	if r <= 0.0:
		return
	var a1: float = Canvas.hash01(seed_value, 1, 77) * TAU
	var a2: float = Canvas.hash01(seed_value, 2, 77) * TAU
	var reach: int = ceili(r * (1.0 + rough * 1.6)) + 1
	for y: int in range(floori(cy) - reach, floori(cy) + reach + 1):
		for x: int in range(floori(cx) - reach, floori(cx) + reach + 1):
			var v: Vector2 = Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy)
			var a: float = v.angle()
			var edge: float = r * (1.0 + rough * (0.6 * sin(a * 3.0 + a1) + 0.7 * sin(a * 7.0 + a2) + 0.45 * sin(a * 12.0 + a1 * 2.0)))
			var d: float = v.length() / maxf(edge, 0.5)
			if d >= 1.0:
				continue
			var band: int = mini(int((1.0 - d * d) * float(names.size()) * 1.02), names.size() - 1)
			cv.px(x, y, c(names[band]))


## Tongue of flame standing on row `base`, `h` high, `half` wide on each side at its foot.
func tongue(cv: Canvas, cx: float, base: int, h: float, half: float, phase: float, names: PackedStringArray = FIRE) -> void:
	var rows: int = roundi(h)
	for i: int in range(rows):
		var t: float = float(i) / maxf(h, 1.0)
		var wide: float = half * pow(1.0 - t, 0.7) * (0.8 + 0.4 * sin(PI * minf(t * 1.8 + 0.2, 1.0)))
		var x0: float = cx + sin(phase + float(i) * minf(0.7, 7.0 / maxf(h, 1.0))) * t * half * 0.9
		for x: int in range(floori(x0 - wide), ceili(x0 + wide)):
			var q: float = absf(float(x) + 0.5 - x0) / maxf(wide, 0.5)
			if q > 1.0:
				continue
			var heat: float = (1.0 - q * 0.75) * (1.0 - t * 0.72)
			cv.px(x, base - i, c(names[clampi(int(heat * float(names.size()) * 1.05), 1 if i > 0 else 0, names.size() - 1)]))


## Round puff of smoke lit from the top-left.
func smoke(cv: Canvas, cx: float, cy: float, r: float, names: PackedStringArray = SMOKE) -> void:
	if r < 0.8:
		cv.px(floori(cx), floori(cy), c(names[1]))
		return
	lump(cv, cx, cy, r, r, names[0], names[1], names[2])


## Cloud: round puffs [x, y, r] grown together, lit from the top-left as one mass.
func cloud(cv: Canvas, puffs: Array[Vector3], names: PackedStringArray = SMOKE) -> void:
	var mass: Canvas = canvas(cv.w, cv.h)
	for p: Vector3 in puffs:
		if p.z >= 0.7:
			mass.ellipse(p.x, p.y, p.z, p.z, c(names[1]))
	for y: int in range(cv.h):
		for x: int in range(cv.w):
			if not mass.solid(x, y):
				continue
			var col: String = names[1]
			if not mass.solid(x + 1, y + 1) or not mass.solid(x, y + 2):
				col = names[0]
			else:
				for p2: Vector3 in puffs:
					if p2.z > 1.6 and Canvas.in_ellipse(x, y, p2.x - p2.z * 0.3, p2.y - p2.z * 0.36, p2.z * 0.48, p2.z * 0.44):
						col = names[2]
						break
			cv.px(x, y, c(col))


## Circle line of `thick` px with outer radius `r`; `keep` < 1 breaks it up (ordered by angle).
func ring(cv: Canvas, cx: float, cy: float, r: float, thick: float, col: String, keep: float = 1.0, seed_value: int = 0) -> void:
	var reach: int = ceili(r) + 1
	for y: int in range(floori(cy) - reach, floori(cy) + reach + 1):
		for x: int in range(floori(cx) - reach, floori(cx) + reach + 1):
			var v: Vector2 = Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy)
			var d: float = v.length()
			if d > r or d <= r - thick:
				continue
			if keep < 1.0 and Canvas.hash01(int((v.angle() + PI) / TAU * r * 1.6), seed_value, 41) > keep:
				continue
			cv.px(x, y, c(col))


## Four-pointed sparkle.
func sparkle(cv: Canvas, x: int, y: int, arm: int, core: String, ray: String) -> void:
	for i: int in range(1, arm + 1):
		for d: Vector2i in [Vector2i(i, 0), Vector2i(-i, 0), Vector2i(0, i), Vector2i(0, -i)]:
			cv.px(x + d.x, y + d.y, c(ray))
	cv.px(x, y, c(core))


## Colour with another alpha.
func see_through(color_name: String, alpha: float) -> Color:
	var col: Color = c(color_name)
	col.a = alpha
	return col


## `n` places scattered on a ring around (cx, cy): the angle is spread evenly, then shaken.
func around(n: int, cx: float, cy: float, r: float, seed_value: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i: int in range(n):
		var a: float = (float(i) + (Canvas.hash01(i, seed_value, 11) - 0.5) * 0.7) / float(n) * TAU
		out.append(Vector2(cx, cy) + Vector2.from_angle(a) * r * (0.86 + 0.28 * Canvas.hash01(i, seed_value, 12)))
	return out
