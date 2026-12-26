extends "res://tools/art/art_module.gd"
## The face of the game (SPEC 9.3): the program icon (icon.png and icon.ico, the hero on a
## sunset tile), the big "PAT WORLD" logo of the main screen, the picture while the game
## starts, and the layers of the title scene (title/*.png), which MenuBackdrop moves against
## each other: sky, moon, clouds, two mountain ranges, two forests, the hill of the camp and
## the flying dragon.

const Ui := preload("res://tools/art/ui.gd")

const SCREEN: Vector2i = Vector2i(480, 270)
## The layers are wider than the screen by this on each side: room to slide.
const SIDE: int = 24

const ICON_SIZE: int = 32
## Sizes inside icon.ico; Explorer picks the nearest. Below ICON_SIZE the small drawing.
const ICO_SIZES: Array[int] = [16, 24, 32, 48, 64, 128, 256]
const ICO_HEADER: int = 6
const ICO_ENTRY: int = 16

## Left half of the hero's head, 13 px; mirrored for the right half.
const HEAD: PackedStringArray = [
	".......KKKKKK",
	".....KKhhhhhh",
	"....Khhhhhhhh",
	"...Khhhhhhhhh",
	"..Khhhhhhhhmm",
	"..Khhhmmmmmmm",
	".Khhmmmmmmmmm",
	".Khmmmmmmmmmm",
	".Kmmmmmmmmmmm",
	".Kmmmmmlmmmml",
	".Kmmmlldllldd",
	"KKmmldsssssss",
	"KdmmssKKKssss",
	"KsdmssKKKssss",
	"KsssssKKKssss",
	"KdssssKKKssss",
	".Kssbbssssrss",
	".Kdsbbbssssrr",
	"..Kdsssssssss",
	"...KKddssssss",
	".....KKKddddd",
	"...KKBBKKKKKK",
	"..KBBBBBBBBBB",
	".KBBBBBBBBBBB",
	".KDDBBBBBBBBB",
]
## The same for 16 px: the whole head.
const HEAD_SMALL: PackedStringArray = [
	"...KKKKKKKK...",
	"..KhhhhhhhhK..",
	".KhhhhhhhhhhK.",
	".KhmmmmmmmmhK.",
	"KmmmlmmmlmmmmK",
	"KmldsssssssdmK",
	"KdsKwssssKwsdK",
	"KssKKssssKKssK",
	".KbbssrrssbbK.",
	"..KdssssssdK..",
	"..KBBBBBBBBK..",
	".KDBBBBBBBBDK.",
]

const LOGO_CELL: int = 3
const LOGO_DEPTH: int = 4
const LOGO_DROP: int = 3

const DRAGON_CELL: Vector2i = Vector2i(72, 56)
const DRAGON_FRAMES: int = 8


func build() -> void:
	_icon()
	var logo: Canvas = _big_logo()
	add_png("ui/logo_big.png", logo, {"purpose": "the logo of the main screen: %d px letters with a side, INK outline and shadow" % (8 * LOGO_CELL)})
	_splash(logo)
	_sky()
	_moon()
	_clouds()
	_range("title/mountains_far.png", 150, 60.0, 0, "HILL_0", "DUSK_4", "DUSK_5", 11)
	_range("title/mountains_near.png", 130, 46.0, 24, "HILL_1", "HILL_0", "DUSK_4", 47)
	_forest("title/forest_far.png", 84, 12, 24, "HILL_2", "HILL_1", 71)
	_forest("title/forest_near.png", 78, 20, 40, "HILL_3", "HILL_2", 93)
	_hill()
	_dragon()


# --- Icon ---------------------------------------------------------------------------

func _icon() -> void:
	var big: Canvas = _icon_tile(ICON_SIZE, 5)
	var left: Canvas = canvas(13, HEAD.size())
	left.stamp(HEAD, 0, 0, _head_legend())
	var top: int = ICON_SIZE - 1 - HEAD.size()
	var inside: Canvas = canvas(ICON_SIZE, ICON_SIZE)
	inside.blit_image(left.img, 3, top)
	left.flip_x()
	inside.blit_image(left.img, 16, top)
	# The light in the eyes is on the same side of both.
	for x: int in [9, 20]:
		inside.box(x, top + 12, x + 1, top + 13, c("WHITE"))
		inside.px(x + 1, top + 15, c("UI_INK_HI"))
	_into_tile(big, inside)
	add_png("ui/icon.png", _scaled(big, 256 / ICON_SIZE), {"purpose": "program icon (window, task bar): %d px drawing at %dx" % [ICON_SIZE, 256 / ICON_SIZE]}, false)
	var small: Canvas = _icon_tile(16, 2)
	var small_head: Canvas = canvas(16, 16)
	small_head.stamp(HEAD_SMALL, 1, 3, _head_legend())
	_into_tile(small, small_head)
	var images: Array[Image] = []
	for size: int in ICO_SIZES:
		if size == 16:
			images.append(small.img)
		else:
			images.append(_resized(big.img, size))
	files.append(ArtFile.new("ui/icon.ico", null, "", {"purpose": "icon of the Windows program, sizes %s" % [ICO_SIZES]}, false))
	files[-1].bytes = ico_bytes(images)


func _head_legend() -> Dictionary[String, Color]:
	return legend({"K": "INK", "h": "WOOD_HI", "m": "WOOD", "l": "WOOD_LO", "s": "SKIN", "d": "SKIN_LO", "b": "BLUSH",
			"r": "RED_LO", "w": "WHITE", "B": "BLUE_HI", "D": "BLUE"})


## A square tile with cut corners: the evening sky.
func _icon_tile(size: int, radius: int) -> Canvas:
	var cv: Canvas = canvas(size, size)
	var bands: PackedStringArray = ["DUSK_2", "DUSK_3", "DUSK_4", "DUSK_5", "DUSK_6"]
	for y: int in size:
		for x: int in size:
			if not _in_tile(x, y, size, radius):
				continue
			var edge: bool = not (_in_tile(x - 1, y, size, radius) and _in_tile(x + 1, y, size, radius)
					and _in_tile(x, y - 1, size, radius) and _in_tile(x, y + 1, size, radius))
			var band: int = clampi(floori(float(y) / float(size) * 1.5 * bands.size()), 0, bands.size() - 1)
			cv.px(x, y, c("INK") if edge else c(bands[band]))
	for star: Vector2i in [Vector2i(3, 3), Vector2i(28, 6), Vector2i(23, 2), Vector2i(9, 2)]:
		if size == ICON_SIZE:
			cv.px(star.x, star.y, c("CREAM"))
	return cv


static func _in_tile(x: int, y: int, size: int, radius: int) -> bool:
	if x < 0 or y < 0 or x >= size or y >= size:
		return false
	var dx: float = maxf(maxf(radius - (x + 0.5), x + 0.5 - (size - radius)), 0.0)
	var dy: float = maxf(maxf(radius - (y + 0.5), y + 0.5 - (size - radius)), 0.0)
	return dx * dx + dy * dy <= float(radius * radius)


## Puts `art` on the tile, cut off at the tile's own outline.
func _into_tile(tile: Canvas, art: Canvas) -> void:
	for y: int in tile.h:
		for x: int in tile.w:
			if art.solid(x, y) and tile.solid(x, y):
				var rim: bool = not (tile.solid(x - 1, y) and tile.solid(x + 1, y) and tile.solid(x, y + 1))
				tile.px(x, y, c("INK") if rim else art.get_c(x, y))


func _scaled(cv: Canvas, times: int) -> Canvas:
	var out: Canvas = canvas(cv.w * times, cv.h * times)
	out.blit_scaled(cv.img, 0, 0, times)
	return out


## Whole steps stay sharp; the sizes between are scaled down smoothly from a large copy.
static func _resized(image: Image, size: int) -> Image:
	var out: Image = image.duplicate() as Image
	if size % image.get_width() == 0:
		out.resize(size, size, Image.INTERPOLATE_NEAREST)
		return out
	out.resize(size * image.get_width() / 8, size * image.get_width() / 8, Image.INTERPOLATE_NEAREST)
	out.resize(size, size, Image.INTERPOLATE_LANCZOS)
	return out


## A Windows icon file with every image as PNG inside.
static func ico_bytes(images: Array[Image]) -> PackedByteArray:
	var head: PackedByteArray = PackedByteArray()
	head.resize(ICO_HEADER + ICO_ENTRY * images.size())
	head.encode_u16(2, 1)
	head.encode_u16(4, images.size())
	var body: PackedByteArray = PackedByteArray()
	for i: int in images.size():
		var png: PackedByteArray = images[i].save_png_to_buffer()
		var at: int = ICO_HEADER + ICO_ENTRY * i
		# 0 stands for 256.
		head[at] = images[i].get_width() & 0xff
		head[at + 1] = images[i].get_height() & 0xff
		head.encode_u16(at + 4, 1)
		head.encode_u16(at + 6, 32)
		head.encode_u32(at + 8, png.size())
		head.encode_u32(at + 12, head.size() + body.size())
		body.append_array(png)
	head.append_array(body)
	return head


# --- Logo ---------------------------------------------------------------------------

func _big_logo() -> Canvas:
	var cells: Array[Vector2i] = []
	var at: int = 0
	var rows: int = 0
	for ch: String in Ui.LOGO_TEXT:
		if ch == " ":
			at += Ui.LOGO_WORD_GAP - Ui.LOGO_LETTER_GAP
			continue
		var glyph: PackedStringArray = PackedStringArray(Ui.LOGO_GLYPHS[ch])
		for y: int in glyph.size():
			for x: int in glyph[y].length():
				if glyph[y][x] == "#":
					cells.append(Vector2i(at + x, y))
		rows = maxi(rows, glyph.size())
		at += glyph[0].length() + Ui.LOGO_LETTER_GAP
	at -= Ui.LOGO_LETTER_GAP
	var height: int = rows * LOGO_CELL
	var face: Canvas = canvas(at * LOGO_CELL + 2, height + LOGO_DEPTH + 2)
	for cell: Vector2i in cells:
		face.rect(1 + cell.x * LOGO_CELL, 1 + cell.y * LOGO_CELL + LOGO_DEPTH, LOGO_CELL, LOGO_CELL, c("EMBER_DARK"))
	for cell: Vector2i in cells:
		for y: int in LOGO_DEPTH - 2:
			face.rect(1 + cell.x * LOGO_CELL, 1 + cell.y * LOGO_CELL + y + 1, LOGO_CELL, LOGO_CELL, c("EMBER_LO"))
	var filled: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		filled[cell] = true
	for cell: Vector2i in cells:
		for sy: int in LOGO_CELL:
			var y: int = cell.y * LOGO_CELL + sy
			var t: float = float(y) / float(height - 1)
			var x: int = 1 + cell.x * LOGO_CELL
			var color: Color = c("EMBER_PALE").lerp(c("GOLD"), clampf(t * 4.0, 0.0, 1.0)) if t < 0.25 \
					else c("GOLD").lerp(c("ORANGE"), clampf((t - 0.25) / 0.45, 0.0, 1.0)) if t < 0.7 \
					else c("ORANGE").lerp(c("EMBER"), (t - 0.7) / 0.3)
			var beside: bool = _is_top(filled, cell + Vector2i.LEFT) or _is_top(filled, cell + Vector2i.RIGHT)
			if sy == 0 and beside and _is_top(filled, cell):
				color = c("CREAM")
			face.hline(x, x + LOGO_CELL - 1, 1 + y, color)
	face.outline(c("INK"), true)
	var out: Canvas = canvas(face.w + LOGO_DROP, face.h + LOGO_DROP)
	var shade: Color = c("UI_EDGE")
	shade.a = 0.75
	for y: int in face.h:
		for x: int in face.w:
			if face.solid(x, y):
				out.px(x + LOGO_DROP, y + LOGO_DROP, shade)
	out.blit_image(face.img, 0, 0)
	return out


static func _is_top(filled: Dictionary[Vector2i, bool], cell: Vector2i) -> bool:
	return filled.has(cell) and not filled.has(cell + Vector2i.UP)


## The logo alone while the program starts, instead of the engine's picture.
func _splash(logo: Canvas) -> void:
	var cv: Canvas = canvas(SCREEN.x, SCREEN.y)
	cv.img.fill(c("DUSK_0"))
	var at: Vector2i = (SCREEN - Vector2i(logo.w, logo.h)) / 2
	cv.img.blend_rect(logo.img, Rect2i(0, 0, logo.w, logo.h), at)
	add_png("ui/splash.png", cv, {"purpose": "shown while the game starts (project setting boot_splash)"}, false)


# --- Title scene ----------------------------------------------------------------------

func _sky() -> void:
	var stops: Array[Array] = [[0.0, "DUSK_0"], [0.22, "DUSK_1"], [0.42, "DUSK_2"], [0.56, "DUSK_3"],
			[0.67, "DUSK_4"], [0.76, "DUSK_5"], [0.86, "DUSK_6"], [1.0, "DUSK_6"]]
	var cv: Canvas = canvas(SCREEN.x, SCREEN.y)
	for y: int in SCREEN.y:
		for x: int in SCREEN.x:
			# Half a step of dither: no visible bands in 8 bits.
			var t: float = (float(y) + Canvas.bayer(x, y) * 3.0) / float(SCREEN.y + 2)
			var i: int = 1
			while t > float(stops[i][0]):
				i += 1
			var from: float = stops[i - 1][0]
			var to: float = stops[i][0]
			cv.px(x, y, c(stops[i - 1][1]).lerp(c(stops[i][1]), (t - from) / (to - from)))
	add_png("title/sky.png", cv, {"purpose": "title scene: evening sky, screen size"}, false)


func _moon() -> void:
	const R: float = 34.0
	var cv: Canvas = canvas(72, 72)
	for y: int in 72:
		for x: int in 72:
			if not Canvas.in_ellipse(x, y, 36.0, 36.0, R, R):
				continue
			var color: String = "CREAM"
			if not Canvas.in_ellipse(x, y, 33.0, 32.0, R, R):
				color = "TAN"
			elif not Canvas.in_ellipse(x, y, 35.0, 34.5, R, R):
				color = "PARCHMENT"
			cv.px(x, y, c(color))
	var craters: Array[Vector3] = [Vector3(24, 26, 7), Vector3(45, 20, 4), Vector3(50, 40, 8), Vector3(30, 48, 5),
			Vector3(20, 42, 3), Vector3(38, 32, 3), Vector3(42, 56, 3), Vector3(34, 12, 3)]
	for crater: Vector3 in craters:
		cv.ellipse(crater.x, crater.y, crater.z, crater.z * 0.92, c("PARCHMENT"))
		for y: int in range(int(crater.y - crater.z) - 1, int(crater.y + crater.z) + 2):
			for x: int in range(int(crater.x - crater.z) - 1, int(crater.x + crater.z) + 2):
				if Canvas.in_ellipse(x, y, crater.x, crater.y, crater.z, crater.z * 0.92) \
						and not Canvas.in_ellipse(x, y, crater.x + 1.0, crater.y + 1.2, crater.z, crater.z * 0.92):
					cv.px(x, y, c("TAN"))
	add_png("title/moon.png", cv, {"purpose": "title scene: the moon"})


## One row of clouds that repeats sideways.
func _clouds() -> void:
	const W: int = 512
	const H: int = 60
	var cv: Canvas = canvas(W, H)
	for y: int in H:
		for x: int in W:
			var n: float = _wrap_noise(x, y * 5, W, 64, 5) * 0.62 + _wrap_noise(x, y * 4, W, 32, 9) * 0.26 + _wrap_noise(x, y * 3, W, 8, 13) * 0.12
			var band: float = 1.0 - absf(float(y) / float(H - 1) - 0.5) * 2.0
			var v: float = n * 0.8 + band * 0.32
			if v > 0.72:
				var color: Color = c("DUSK_5") if v > 0.8 else c("DUSK_4")
				color.a = 0.55 if v > 0.8 else 0.35
				cv.px(x, y, color)
	add_png("title/clouds.png", cv, {"purpose": "title scene: thin clouds, repeat sideways"}, false)


## Smooth noise 0..1 that repeats after `period` px sideways; `step` px between its points.
static func _wrap_noise(x: int, y: int, period: int, step: int, salt: int) -> float:
	var fx: float = float(x) / float(step)
	var fy: float = float(y) / float(step)
	var ix: int = floori(fx)
	var iy: int = floori(fy)
	var u: float = smoothstep(0.0, 1.0, fx - ix)
	var v: float = smoothstep(0.0, 1.0, fy - iy)
	var n: int = period / step
	var a: float = lerpf(Canvas.hash01(posmod(ix, n), iy, salt), Canvas.hash01(posmod(ix + 1, n), iy, salt), u)
	var b: float = lerpf(Canvas.hash01(posmod(ix, n), iy + 1, salt), Canvas.hash01(posmod(ix + 1, n), iy + 1, salt), u)
	return lerpf(a, b, v)


## A mountain range `height` px high: peaks from straight slopes, lit from the right where
## the moon is, `cap` on the highest tops.
func _range(path: String, height: int, spacing: float, shift: int, body: String, lit: String, cap: String, salt: int) -> void:
	var w: int = SCREEN.x + SIDE * 2
	var cv: Canvas = canvas(w, height)
	var peaks: Array[Vector2] = []
	var at: float = -spacing + float(shift)
	var i: int = 0
	while at < w + spacing:
		peaks.append(Vector2(at, height * (0.08 + 0.42 * Canvas.hash01(i, 0, salt))))
		at += spacing * (0.6 + 0.8 * Canvas.hash01(i, 1, salt))
		i += 1
	for x: int in w:
		var top: float = height
		var peak: Vector2 = peaks[0]
		for p: Vector2 in peaks:
			var y: float = p.y + absf(float(x) - p.x) * 0.82
			if y < top:
				top = y
				peak = p
		var rough: int = roundi((_wrap_noise(x, 0, 4096, 6, salt) - 0.5) * 5.0)
		var from: int = maxi(roundi(top) + rough, 0)
		for y: int in range(from, height):
			# The ridge runs down from the peak in a crooked line; right of it is the lit side.
			var down: float = float(y) - peak.y
			var ridge: float = peak.x + sin(down * 0.16 + peak.x) * 3.0 - down * 0.12
			var is_lit: bool = float(x) > ridge and float(x) < ridge + 3.0 + down * 0.5 + 4.0 * _wrap_noise(y, x, 4096, 5, salt + 1)
			var color: String = lit if is_lit else body
			var snow: float = height * 0.13 + 5.0 * _wrap_noise(x, 7, 4096, 4, salt + 2)
			if peak.y < height * 0.34 and down < snow and is_lit:
				color = cap
			cv.px(x, y, c(color))
	add_png(path, cv, {"purpose": "title scene: mountains, %d px wider than the screen on each side" % SIDE}, false)


## A row of pines on uneven ground.
func _forest(path: String, height: int, small: int, tall: int, body: String, rim: String, salt: int) -> void:
	var w: int = SCREEN.x + SIDE * 2
	var cv: Canvas = canvas(w, height)
	var ground: PackedInt32Array = PackedInt32Array()
	for x: int in w:
		var y: int = tall + 2 + roundi(_wrap_noise(x, 0, 4096, 60, salt) * float(height - tall) * 0.45)
		ground.append(y)
		cv.vline(x, y, height - 1, c(body))
	var at: float = 0.0
	var i: int = 0
	while at < w:
		var size: int = roundi(lerpf(small, tall, Canvas.hash01(i, 2, salt)))
		_pine(cv, roundi(at), ground[mini(roundi(at), w - 1)] + 3, size, c(body), c(rim))
		at += size * (0.28 + 0.3 * Canvas.hash01(i, 3, salt))
		i += 1
	add_png(path, cv, {"purpose": "title scene: forest, %d px wider than the screen on each side" % SIDE}, false)


## A pine with its foot at (x, y): tiers that get wider, the right edge lit.
func _pine(cv: Canvas, x: int, y: int, size: int, body: Color, rim: Color) -> void:
	var tiers: int = maxi(size / 7, 2)
	for row: int in size:
		var t: float = float(row) / float(size)
		var tier: float = fposmod(t * float(tiers), 1.0)
		var half: int = roundi((0.35 * t + 0.13 * tier + 0.02) * float(size) * 0.62)
		var yy: int = y - size + row
		cv.hline(x - half, x + half, yy, body)
		if half > 1 and tier > 0.45:
			cv.px(x + half, yy, rim)
	cv.vline(x, y - size - 1, y - size, body)


## The hill of the camp, drawn for daylight (the scene tints and lights it): grass over a
## cliff of earth, rising to the right.
func _hill() -> void:
	var w: int = SCREEN.x + SIDE * 2
	const H: int = 92
	var cv: Canvas = canvas(w, H)
	for x: int in w:
		var top: int = hill_top(x)
		var soil: int = top + 13 + roundi(_wrap_noise(x, 0, 4096, 7, 31) * 7.0)
		for y: int in range(top, H):
			var color: String = "GRASS"
			if y == top:
				color = "GRASS_HI"
			elif y < top + 3:
				color = "GRASS_PATCH"
			elif y >= soil:
				color = "DIRT_LO" if y > soil + 2 else "UMBER"
				if y > soil + 4 and _wrap_noise(x, y * 2, 4096, 9, 33) > 0.8:
					color = "DIRT"
			elif y >= soil - 2:
				color = "GRASS_LO"
			elif Canvas.hash01(x, y, 35) > 0.93:
				color = "GRASS_LO" if Canvas.hash01(x, y, 36) > 0.4 else "GRASS_HI"
			cv.px(x, y, c(color))
		# Blades of grass on the edge.
		var blade: float = Canvas.hash01(x, 0, 37)
		if blade > 0.55:
			cv.vline(x, top - 1 - roundi((blade - 0.55) * 6.0), top - 1, c("GRASS_HI" if blade > 0.8 else "GRASS_PATCH"))
	add_png("title/hill.png", cv, {"purpose": "title scene: the hill of the camp, daylight colours, %d px wider than the screen on each side" % SIDE}, false)


## First row of ground of the hill at column `x` of its picture.
static func hill_top(x: int) -> int:
	var t: float = clampf((float(x) - 130.0) / 190.0, 0.0, 1.0)
	return 62 - roundi(38.0 * t * t * (3.0 - 2.0 * t)) + roundi(sin(float(x) * 0.045) * 2.0)


## The dragon in flight from the side, to the left: a dark shape against the moon, its wings
## in DRAGON_FRAMES steps of one beat.
func _dragon() -> void:
	var frames: Array[Canvas] = []
	for i: int in DRAGON_FRAMES:
		frames.append(_dragon_frame(float(i) / float(DRAGON_FRAMES)))
	add_png("title/dragon.png", strip(frames), {
		"purpose": "title scene: dragon in flight, facing left, one wing beat",
		"cell": [DRAGON_CELL.x, DRAGON_CELL.y], "frames": DRAGON_FRAMES,
	})


func _dragon_frame(phase: float) -> Canvas:
	var cv: Canvas = canvas(DRAGON_CELL.x, DRAGON_CELL.y)
	# +1 = wings up. The way down is faster than the way up.
	var beat: float = cos(phase * TAU)
	var lift: float = -beat * 1.5
	var body: Color = c("INK")
	var y: float = 30.0 + lift
	var shoulder: Vector2 = Vector2(31, y - 3)
	_wing(cv, shoulder + Vector2(5, 0), beat * 0.9 - 0.05, 0.86, c("HILL_2"), c("HILL_1"))
	# Tail, body, neck and head as a row of discs along a curve.
	var spine: Array[Vector3] = [Vector3(69, y - 3 + beat * 2.0, 0.6), Vector3(60, y + 2 + beat, 1.2), Vector3(50, y + 2, 2.2),
			Vector3(41, y, 4.2), Vector3(32, y - 0.5, 4.8), Vector3(24, y - 3, 3.0), Vector3(17, y - 7, 2.2), Vector3(12, y - 8, 2.6)]
	for i: int in spine.size() - 1:
		for step: int in 13:
			var p: Vector3 = spine[i].lerp(spine[i + 1], float(step) / 12.0)
			cv.ellipse(p.x, p.y, p.z, p.z, body)
	# Tip of the tail, snout, jaw, horns and the legs held back.
	poly(cv, PackedVector2Array([Vector2(66, y - 6 + beat * 2.0), Vector2(72, y - 5 + beat * 2.0), Vector2(67, y + 1 + beat * 2.0)]), body)
	poly(cv, PackedVector2Array([Vector2(13, y - 11), Vector2(4, y - 7), Vector2(5, y - 5), Vector2(13, y - 5)]), body)
	cv.line(13, roundi(y - 10), 19, roundi(y - 14), body)
	cv.line(14, roundi(y - 10), 19, roundi(y - 12), body)
	cv.thick_line(41, roundi(y + 3), 47, roundi(y + 7), 2, body)
	cv.thick_line(30, roundi(y + 3), 34, roundi(y + 7), 2, body)
	cv.px(10, roundi(y - 8), c("EMBER_HI"))
	_wing(cv, shoulder, beat, 1.0, body, c("HILL_1"))
	return cv


## A wing from `root`: an arm that bends at the wrist and three fingers with skin between;
## `beat` 1 = up, -1 = down.
func _wing(cv: Canvas, root: Vector2, beat: float, size: float, skin: Color, rim: Color) -> void:
	var up: float = -beat
	var wrist: Vector2 = root + Vector2(-2.0, up * 14.0 - 1.0) * size
	var tips: Array[Vector2] = [root + Vector2(8.0, up * 27.0 + 1.0) * size, root + Vector2(20.0, up * 22.0 + 2.0) * size,
			root + Vector2(25.0, up * 11.0 + 3.0) * size]
	var edge: PackedVector2Array = PackedVector2Array([root + Vector2(-4, 1) * size, wrist, tips[0]])
	for i: int in 2:
		edge.append(tips[i].lerp(tips[i + 1], 0.5).lerp(root + Vector2(6, 0), 0.24))
		edge.append(tips[i + 1])
	edge.append(tips[2].lerp(root + Vector2(12, 2), 0.55))
	edge.append(root + Vector2(12, 2) * size)
	poly(cv, edge, skin)
	for tip: Vector2 in tips:
		cv.line(roundi(wrist.x), roundi(wrist.y), roundi(tip.x), roundi(tip.y), rim)
	cv.line(roundi(root.x - 3), roundi(root.y), roundi(wrist.x), roundi(wrist.y), rim)
