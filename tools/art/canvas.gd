extends RefCounted
## Pixel canvas for the placeholder art generator: an RGBA8 Image plus small drawing
## helpers (rect, line, ellipse, stamp, shade, dither, outline). Integer pixels only,
## no anti-aliasing; every write clips to the canvas.

const BAYER4: PackedInt32Array = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
const CLEAR: Color = Color(0, 0, 0, 0)

var img: Image
var w: int
var h: int


func _init(width: int, height: int) -> void:
	w = width
	h = height
	img = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)


## Deterministic hash of integer coordinates to [0, 1). Used for all texture noise.
static func hash01(x: int, y: int, salt: int) -> float:
	var v: int = (x * 374761393 + y * 668265263 + salt * 1442695041) & 0xFFFFFFFF
	v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
	v = (v ^ (v >> 16)) & 0xFFFF
	return float(v) / 65536.0


## Ordered-dither threshold in (0, 1) for a pixel position (4x4 Bayer matrix).
static func bayer(x: int, y: int) -> float:
	return (float(BAYER4[(y & 3) * 4 + (x & 3)]) + 0.5) / 16.0


func inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < w and y < h


func px(x: int, y: int, c: Color) -> void:
	if inside(x, y):
		img.set_pixel(x, y, c)


func get_c(x: int, y: int) -> Color:
	if inside(x, y):
		return img.get_pixel(x, y)
	return CLEAR


func solid(x: int, y: int) -> bool:
	return get_c(x, y).a > 0.0


func rect(x: int, y: int, rw: int, rh: int, c: Color) -> void:
	for yy: int in range(y, y + rh):
		for xx: int in range(x, x + rw):
			px(xx, yy, c)


## Rectangle given by inclusive corners.
func box(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	rect(mini(x0, x1), mini(y0, y1), absi(x1 - x0) + 1, absi(y1 - y0) + 1, c)


func frame_rect(x: int, y: int, rw: int, rh: int, c: Color) -> void:
	hline(x, x + rw - 1, y, c)
	hline(x, x + rw - 1, y + rh - 1, c)
	vline(x, y, y + rh - 1, c)
	vline(x + rw - 1, y, y + rh - 1, c)


func hline(x0: int, x1: int, y: int, c: Color) -> void:
	for x: int in range(mini(x0, x1), maxi(x0, x1) + 1):
		px(x, y, c)


func vline(x: int, y0: int, y1: int, c: Color) -> void:
	for y: int in range(mini(y0, y1), maxi(y0, y1) + 1):
		px(x, y, c)


## Bresenham line, inclusive of both ends.
func line(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	var x: int = x0
	var y: int = y0
	while true:
		px(x, y, c)
		if x == x1 and y == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy


## Line drawn with a square brush of the given size (top-left anchored).
func thick_line(x0: int, y0: int, x1: int, y1: int, size: int, c: Color) -> void:
	for oy: int in range(size):
		for ox: int in range(size):
			line(x0 + ox, y0 + oy, x1 + ox, y1 + oy, c)


## Filled ellipse; a pixel is in when its center lies inside. Centers may be fractional.
func ellipse(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y: int in range(floori(cy - ry) - 1, ceili(cy + ry) + 1):
		for x: int in range(floori(cx - rx) - 1, ceili(cx + rx) + 1):
			if in_ellipse(x, y, cx, cy, rx, ry):
				px(x, y, c)


static func in_ellipse(x: int, y: int, cx: float, cy: float, rx: float, ry: float) -> bool:
	var nx: float = (float(x) + 0.5 - cx) / maxf(rx, 0.01)
	var ny: float = (float(y) + 0.5 - cy) / maxf(ry, 0.01)
	return nx * nx + ny * ny <= 1.0


## Ellipse lit from the top-left: ramp is [lo, mid, hi] (optionally a 4th "deep" shade
## first: [deep, lo, mid, hi]). Bands are ordered-dithered where `dither` is true.
func ball(cx: float, cy: float, rx: float, ry: float, ramp: Array[Color], dither: bool = true) -> void:
	for y: int in range(floori(cy - ry) - 1, ceili(cy + ry) + 1):
		for x: int in range(floori(cx - rx) - 1, ceili(cx + rx) + 1):
			if not in_ellipse(x, y, cx, cy, rx, ry):
				continue
			var nx: float = (float(x) + 0.5 - cx) / maxf(rx, 0.01)
			var ny: float = (float(y) + 0.5 - cy) / maxf(ry, 0.01)
			px(x, y, ramp_pick(ramp, light_at(nx, ny), x, y, dither))


## Light value for a normalized position on a sphere-ish shape: about +1 at the
## top-left rim, -1 at the bottom-right rim.
static func light_at(nx: float, ny: float) -> float:
	var nz: float = sqrt(maxf(0.0, 1.0 - nx * nx - ny * ny))
	# Light direction (-0.55, -0.65, 0.52), normalized-ish.
	return -0.55 * nx - 0.65 * ny + 0.52 * nz - 0.1


## Picks a ramp color for a light value in about [-1, 1].
static func ramp_pick(ramp: Array[Color], l: float, x: int, y: int, dither: bool) -> Color:
	var n: int = ramp.size()
	# Map light to a continuous index in [0, n-1].
	var t: float = clampf((l + 0.75) / 1.5, 0.0, 0.999) * float(n)
	var i: int = floori(t)
	if dither:
		var frac: float = t - float(i)
		if frac > 0.75 and i < n - 1 and bayer(x, y) < (frac - 0.75) * 2.0:
			i += 1
	return ramp[clampi(i, 0, n - 1)]


## Recolors every pixel exactly equal to `mid` with a bevel: top/left border pixels
## of that region become `hi`, bottom/right border pixels `lo`.
func bevel(mid: Color, hi: Color, lo: Color, x0: int = 0, y0: int = 0, x1: int = -1, y1: int = -1) -> void:
	if x1 < 0:
		x1 = w - 1
	if y1 < 0:
		y1 = h - 1
	var src: Image = img.duplicate() as Image
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			if src.get_pixel(x, y) != mid:
				continue
			var up: bool = y > 0 and src.get_pixel(x, y - 1) == mid
			var left: bool = x > 0 and src.get_pixel(x - 1, y) == mid
			var down: bool = y < h - 1 and src.get_pixel(x, y + 1) == mid
			var right: bool = x < w - 1 and src.get_pixel(x + 1, y) == mid
			var top_left_edge: bool = not up or not left
			var bottom_right_edge: bool = not down or not right
			if top_left_edge and not bottom_right_edge:
				img.set_pixel(x, y, hi)
			elif bottom_right_edge and not top_left_edge:
				img.set_pixel(x, y, lo)


## Replaces one exact color by another inside an optional rectangle.
func recolor(from: Color, to: Color, x0: int = 0, y0: int = 0, x1: int = -1, y1: int = -1) -> void:
	if x1 < 0:
		x1 = w - 1
	if y1 < 0:
		y1 = h - 1
	for y: int in range(maxi(y0, 0), mini(y1, h - 1) + 1):
		for x: int in range(maxi(x0, 0), mini(x1, w - 1) + 1):
			if img.get_pixel(x, y) == from:
				img.set_pixel(x, y, to)


## Ordered-dither fill of a rectangle: pixels whose Bayer threshold is below
## `density` (0..1) get the color.
func dither_rect(x: int, y: int, rw: int, rh: int, c: Color, density: float) -> void:
	for yy: int in range(y, y + rh):
		for xx: int in range(x, x + rw):
			if bayer(xx, yy) < density:
				px(xx, yy, c)


## Draws ASCII pixel art. Each string is a row; characters map through `legend`
## (missing characters, '.' and ' ' are transparent).
func stamp(rows: PackedStringArray, ox: int, oy: int, legend: Dictionary[String, Color], flip_x: bool = false) -> void:
	for ry: int in range(rows.size()):
		var row: String = rows[ry]
		var n: int = row.length()
		for rx: int in range(n):
			var ch: String = row[rx]
			if ch == "." or ch == " " or not legend.has(ch):
				continue
			var x: int = ox + (n - 1 - rx if flip_x else rx)
			px(x, oy + ry, legend[ch])


## Paints a 1 px outline: every transparent pixel next to an opaque one (4-neighbour,
## or 8-neighbour with `diagonal`) becomes `c`.
func outline(c: Color, diagonal: bool = false) -> void:
	var src: Image = img.duplicate() as Image
	for y: int in range(h):
		for x: int in range(w):
			if src.get_pixel(x, y).a > 0.0:
				continue
			var hit: bool = false
			for d: Vector2i in _neighbours(diagonal):
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and src.get_pixel(nx, ny).a > 0.0:
					hit = true
					break
			if hit:
				img.set_pixel(x, y, c)


func _neighbours(diagonal: bool) -> Array[Vector2i]:
	var n: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	if diagonal:
		n.append_array([Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)])
	return n


## Copies the opaque pixels of an image onto this canvas at (ox, oy).
func blit_image(s: Image, ox: int, oy: int) -> void:
	for y: int in range(s.get_height()):
		for x: int in range(s.get_width()):
			var c: Color = s.get_pixel(x, y)
			if c.a > 0.0:
				px(ox + x, oy + y, c)


## Nearest-neighbour upscaled copy of a region of an image, blitted at (ox, oy).
## Partly transparent pixels (baked shadows) are blended over what is there.
func blit_scaled(s: Image, ox: int, oy: int, scale: int) -> void:
	for y: int in range(s.get_height()):
		for x: int in range(s.get_width()):
			var c: Color = s.get_pixel(x, y)
			if c.a >= 1.0:
				rect(ox + x * scale, oy + y * scale, scale, scale, c)
			elif c.a > 0.0:
				rect(ox + x * scale, oy + y * scale, scale, scale, get_c(ox + x * scale, oy + y * scale).blend(c))


func flip_x() -> void:
	img.flip_x()


func clear() -> void:
	img.fill(CLEAR)


## Rotates a square canvas 90 degrees clockwise in place.
func rotate_cw() -> void:
	var src: Image = img.duplicate() as Image
	for y: int in range(h):
		for x: int in range(w):
			# Destination (x, y) takes source pixel (y, h - 1 - x).
			img.set_pixel(x, y, src.get_pixel(y, h - 1 - x))


## Shifts all pixels by (dx, dy); pixels moved in from outside are transparent.
func shift(dx: int, dy: int) -> void:
	var src: Image = img.duplicate() as Image
	img.fill(CLEAR)
	for y: int in range(h):
		for x: int in range(w):
			var c: Color = src.get_pixel(x, y)
			if c.a > 0.0:
				px(x + dx, y + dy, c)
