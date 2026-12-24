extends "res://tools/art/art_module.gd"
## Faces for the talk panel (portraits/, docs/SPEC.md 11.8): one 32x32 bust per person, one
## strip of FRAMES each, with a transparent background. All share one face: the same place
## for eyes, brows and mouth, so an expression reads the same on everybody; hair, hats,
## beards and clothes come from the person's own function and match the character sheet
## (characters.gd). Light from the top left, 1 px outline.

## Frame names in strip order. "blink" and "talk" are flashed over "neutral".
const FRAMES: PackedStringArray = ["neutral", "blink", "happy", "grumpy", "talk"]
const SIZE: int = 32
const PEOPLE: PackedStringArray = ["hermit", "smith", "farmer", "ranger", "trader", "alchemist", "fisher"]

## Skin light and dark, iris, eyebrows.
const LOOKS: Dictionary[String, Array] = {
	"hermit": ["SKIN", "SKIN_LO", "WATER", "WHITE"],
	"smith": ["SKIN", "SKIN_LO", "WOOD", "UMBER"],
	"farmer": ["SKIN", "SKIN_LO", "BLUE_HI", "AMBER_LO"],
	"ranger": ["SKIN", "SKIN_LO", "PINE_HI", "WOOD_LO"],
	"trader": ["SKIN", "SKIN_LO", "PURPLE", "STONE"],
	"alchemist": ["SKIN", "SKIN_LO", "GREEN", "PINK_LO"],
	"fisher": ["DIRT_HI", "DIRT", "WATER_MID", "WHITE"],
}


func build() -> void:
	for id: String in PEOPLE:
		var frames: Array[Canvas] = []
		for mood: String in FRAMES:
			frames.append(_portrait(id, mood))
		add_png("portraits/%s.png" % id, strip(frames), {
			"purpose": "%s's face for the talk panel" % id, "cell": [SIZE, SIZE], "frames": FRAMES.size(), "frame_names": Array(FRAMES),
		})
	var faces: Dictionary = {}
	for i: int in FRAMES.size():
		faces[FRAMES[i]] = i
	add_json("portraits/portraits.json", {
		"cell": [SIZE, SIZE],
		"frames": faces,
		"people": Array(PEOPLE),
		"image": "portraits/<person>.png",
		"rule": "one row, frame = column; blink: show it for about 0.12 s every few seconds instead of neutral; talk: alternate with neutral while text appears",
	}, "faces of the talk panel: frame of every expression")


func _portrait(id: String, mood: String) -> Canvas:
	var cv: Canvas = canvas(SIZE, SIZE)
	match id:
		"hermit":
			_hermit(cv)
		"smith":
			_smith(cv)
		"farmer":
			_farmer(cv)
		"ranger":
			_ranger(cv)
		"trader":
			_trader(cv)
		"alchemist":
			_alchemist(cv)
		"fisher":
			_fisher(cv)
	_features(cv, id, mood)
	cv.outline(c("INK"))
	return cv


# --- The shared face ---------------------------------------------------------------

## Rounded face, 18 px wide, rows 9 to 25, ears at rows 16 to 19.
func _face(cv: Canvas, id: String, ears: bool = true) -> void:
	var skin: Color = c(LOOKS[id][0])
	var dark: Color = c(LOOKS[id][1])
	if ears:
		cv.box(5, 16, 6, 19, skin)
		cv.px(6, 18, dark)
		cv.box(25, 16, 26, 19, dark)
		cv.px(25, 16, skin)
	for y: int in range(9, 26):
		var inset: int = [3, 1, 1][y - 9] if y < 12 else ([0, 1, 2, 4][y - 22] if y >= 22 else 0)
		for x: int in range(7 + inset, 25 - inset):
			cv.px(x, y, dark if x >= 23 - (1 if y > 20 else 0) - (inset >> 1) or y >= 25 else skin)


## Eyes, brows, nose, cheeks and mouth of `mood`, over everything else.
func _features(cv: Canvas, id: String, mood: String) -> void:
	var skin: Color = c(LOOKS[id][0])
	var dark: Color = c(LOOKS[id][1])
	var iris: Color = c(LOOKS[id][2])
	var brow: Color = c(LOOKS[id][3])
	var ink: Color = c("INK")
	for side: int in 2:
		var ex: int = 10 if side == 0 else 19
		var toward: int = 1 if side == 0 else -1
		var outer: int = ex if side == 0 else ex + 2
		match mood:
			"blink":
				cv.hline(ex, ex + 2, 18, ink)
				cv.px(outer - toward, 17, ink)
			"happy":
				cv.hline(ex, ex + 2, 16, ink)
				cv.px(ex, 17, ink)
				cv.px(ex + 2, 17, ink)
				cv.px(ex - 1 if side == 0 else ex + 3, 18, ink)
			_:
				cv.box(ex, 15, ex + 2, 18, ink)
				cv.box(ex, 15, ex, 16, c("WHITE"))
				cv.px(ex + 1, 18, iris)
				cv.px(ex + 2, 18, iris)
				cv.px(ex + 2, 17, iris)
				if mood == "grumpy":
					# Heavy lids sloping towards the nose.
					cv.hline(ex, ex + 2, 15, skin)
					cv.px(ex, 16, ink)
					cv.px(ex + (2 if side == 0 else 0), 16, brow)
		# Brows: up when happy, knitted when grumpy.
		match mood:
			"happy":
				cv.hline(ex, ex + 2, 12, brow)
				cv.px(outer - toward, 13, brow)
			"grumpy":
				cv.px(outer - toward, 13, brow)
				cv.px(outer, 13, brow)
				cv.px(outer, 14, brow)
				cv.px(outer + toward, 14, brow)
				cv.px(outer + toward * 2, 15, brow)
				cv.px(outer + toward * 3, 15, brow)
			_:
				cv.hline(ex, ex + 2, 13, brow)
				cv.px(outer - toward, 14, brow)
		# Cheeks.
		var bx: int = 8 if side == 0 else 21
		cv.box(bx, 20, bx + 2, 20, c("BLUSH"))
		if mood == "happy":
			cv.box(bx, 21, bx + 2, 21, c("BLUSH"))
	# Nose.
	cv.box(15, 19, 16, 20, dark)
	cv.px(15, 19, skin)
	_mouth(cv, mood)


func _mouth(cv: Canvas, mood: String) -> void:
	var lip: Color = c("RED_LO")
	match mood:
		"happy":
			cv.stamp(PackedStringArray(["eeeeeeee", "eWWWWWWe", ".enppne.", "..eeee.."]), 12, 22, legend({"e": "INK", "W": "WHITE", "n": "RED_LO", "p": "PINK"}))
		"grumpy":
			cv.hline(14, 17, 23, lip)
			cv.px(13, 24, lip)
			cv.px(18, 24, lip)
		"talk":
			cv.stamp(PackedStringArray([".ee.", "ennE", "eppe", ".ee."]), 14, 21, legend({"e": "INK", "E": "INK", "n": "RED_LO", "p": "PINK"}))
		_:
			cv.hline(14, 17, 23, lip)
			cv.px(13, 22, lip)
			cv.px(18, 22, lip)


## Shoulders, rows 25 to 31: `lo`, `mid`, `hi`.
func _shoulders(cv: Canvas, lo: String, mid: String, hi: String) -> void:
	for y: int in range(25, 32):
		var inset: int = [6, 4, 3, 2, 2, 1, 1][y - 25]
		for x: int in range(inset + 1, 31 - inset):
			cv.px(x, y, c(hi if x < inset + 4 and y < 30 else (lo if x > 26 - inset else mid)))


# --- People ------------------------------------------------------------------------

func _hermit(cv: Canvas) -> void:
	_shoulders(cv, "UMBER", "WOOD_LO", "WOOD")
	# Hood with its tip hanging to the right, then the face inside it.
	lump(cv, 16.0, 14.5, 12.6, 13.2, "PINE_LO", "PINE", "PINE_HI")
	cv.stamp(PackedStringArray(["..hhmm.", ".hmmmml", "hmmmmml", "mmmmlll", "mmmmll."]), 22, 1, legend({"h": "PINE_HI", "m": "PINE", "l": "PINE_LO"}))
	cv.box(5, 22, 26, 26, c("PINE"))
	cv.box(4, 24, 6, 28, c("PINE"))
	cv.box(25, 23, 27, 28, c("PINE_LO"))
	cv.ellipse(16.0, 17.6, 10.0, 9.2, c("PINE_LO"))
	_face(cv, "hermit", false)
	for y: int in range(8, 12):
		for x: int in range(7, 25):
			if not Canvas.in_ellipse(x, y, 16.0, 18.0, 9.4, 8.2):
				cv.px(x, y, c("PINE_LO"))
	# A big white beard down to the belt.
	for y: int in range(20, 32):
		var half: float = [7.6, 9.0, 9.4, 9.4, 9.2, 8.8, 8.2, 7.4, 6.4, 5.2, 3.8, 2.2][y - 20]
		for x: int in range(5, 27):
			var dx: float = float(x) + 0.5 - 16.0
			if absf(dx) <= half and (y > 21 or absf(dx) > 5.4):
				cv.px(x, y, c("STONE_HI" if dx > half - 2.0 or y > 29 else "WHITE"))
	cv.stamp(PackedStringArray([".wwww..wwww.", "wwwwwwwwwwwp", "w..ww..ww..p"]), 10, 20, legend({"w": "WHITE", "p": "STONE_HI"}))
	for p: Vector2i in [Vector2i(10, 25), Vector2i(20, 25), Vector2i(13, 28), Vector2i(18, 28), Vector2i(16, 26)]:
		cv.vline(p.x, p.y, p.y + 1, c("PARCHMENT"))


func _smith(cv: Canvas) -> void:
	_shoulders(cv, "STONE_LO", "STONE", "STONE_HI")
	# Leather apron with its straps.
	cv.box(9, 27, 22, 31, c("WOOD"))
	cv.vline(9, 25, 31, c("WOOD_HI"))
	cv.vline(22, 25, 31, c("WOOD_LO"))
	# Hair behind, close-cropped on top.
	lump(cv, 16.0, 13.0, 11.0, 10.0, "UMBER", "UMBER", "WOOD_LO")
	_face(cv, "smith")
	cv.box(8, 6, 23, 10, c("UMBER"))
	cv.box(10, 4, 21, 5, c("UMBER"))
	cv.hline(11, 17, 5, c("WOOD_LO"))
	cv.hline(9, 14, 6, c("WOOD_LO"))
	# Red band, knotted on the right.
	cv.box(6, 9, 25, 11, c("RED"))
	cv.hline(6, 18, 9, c("RED_HI"))
	cv.hline(7, 25, 11, c("RED_LO"))
	cv.stamp(PackedStringArray(["rr..", "rrr.", ".err", "..er"]), 25, 9, legend({"r": "RED", "e": "RED_LO"}))
	# Sideburns running into a full beard.
	cv.box(6, 12, 7, 22, c("UMBER"))
	cv.box(24, 12, 25, 22, c("UMBER"))
	for y: int in range(20, 30):
		var half: float = [10.0, 10.0, 10.0, 9.6, 9.0, 8.2, 7.2, 6.0, 4.6, 2.6][y - 20]
		for x: int in range(5, 27):
			var dx: float = float(x) + 0.5 - 16.0
			if absf(dx) <= half and (y > 21 or absf(dx) > 7.0):
				cv.px(x, y, c("UMBER" if dx > half - 3.0 or y > 27 else ("WOOD_LO" if dx < -half + 4.0 or (x + y * 2) % 5 == 0 else "UMBER")))
	cv.stamp(PackedStringArray([".hhhh..hhhu.", "hhuuuuuuuuuu"]), 10, 20, legend({"h": "WOOD_LO", "u": "UMBER"}))
	cv.box(13, 22, 18, 24, c("SKIN"))
	cv.hline(14, 17, 24, c("SKIN_LO"))


func _farmer(cv: Canvas) -> void:
	_shoulders(cv, "RED_LO", "RED", "RED_HI")
	# Overalls: two straps with brass buttons, and a bib.
	cv.box(10, 28, 21, 31, c("BLUE"))
	cv.hline(10, 21, 28, c("BLUE_HI"))
	for x: int in [8, 21]:
		cv.box(x, 25, x + 2, 31, c("BLUE"))
		cv.vline(x, 25, 31, c("BLUE_HI"))
		cv.box(x + 1, 28, x + 2, 29, c("GOLD"))
	# Hair down to the jaw.
	cv.box(5, 10, 26, 21, c("AMBER_LO"))
	cv.box(5, 10, 6, 20, c("ORANGE"))
	cv.box(25, 10, 26, 22, c("WOOD_LO"))
	_face(cv, "farmer", false)
	cv.stamp(PackedStringArray(["hhhhhhhhhhhhhhhhhh", "hhohhhohhhhohhhlll", "hh.ohh..hhh..hh.ll", "h...h....h....h..l"]), 7, 10, legend({"h": "AMBER_LO", "o": "ORANGE", "l": "WOOD_LO"}))
	# Straw hat: wide brim, red band, a wheat ear in it.
	for y: int in range(7, 11):
		var half: float = [13.0, 15.0, 15.0, 12.5][y - 7]
		for x: int in range(0, 32):
			var dx: float = float(x) + 0.5 - 16.0
			if absf(dx) <= half:
				cv.px(x, y, c("SAND_HI" if y == 7 and dx < 4.0 else ("AMBER" if y == 10 or dx > half - 4.0 else "GOLD")))
	for y: int in range(1, 7):
		var half: float = [6.0, 7.6, 8.4, 8.8, 9.0, 9.2][y - 1]
		for x: int in range(5, 27):
			var dx: float = float(x) + 0.5 - 16.0
			if absf(dx) <= half:
				var col: String = "GOLD"
				if dx > half - 3.0:
					col = "AMBER"
				elif dx < -half + 4.0 and y < 5:
					col = "SAND_HI"
				if y >= 5:
					col = "RED_LO" if dx > half - 4.0 else ("RED_HI" if dx < -half + 3.0 else "RED")
				cv.px(x, y, c(col))
	for p: Vector2i in [Vector2i(12, 3), Vector2i(17, 2), Vector2i(20, 4), Vector2i(7, 9), Vector2i(14, 9), Vector2i(21, 8)]:
		cv.hline(p.x, p.x + 1, p.y, c("AMBER"))
	cv.stamp(PackedStringArray(["..g", ".gA", "gAg", ".s.", "s.."]), 23, 1, legend({"g": "SAND_HI", "A": "AMBER", "s": "OLIVE"}))
	# Freckles.
	for p: Vector2i in [Vector2i(9, 19), Vector2i(11, 21), Vector2i(20, 21), Vector2i(22, 19)]:
		cv.px(p.x, p.y, c("SKIN_LO"))


func _ranger(cv: Canvas) -> void:
	# Two arrows over the shoulder.
	for a: Vector2i in [Vector2i(27, 3), Vector2i(23, 1)]:
		cv.thick_line(a.x + 1, a.y + 4, a.x - 3, 22, 1, c("WOOD_PALE"))
		cv.stamp(PackedStringArray([".r.r", "oroo", ".oor", ".ro."]), a.x, a.y, legend({"r": "RED", "o": "ORANGE"}))
	_shoulders(cv, "CLOAK_LO", "CLOAK", "CLOAK_HI")
	lump(cv, 16.0, 14.2, 12.6, 12.8, "CLOAK_LO", "CLOAK", "CLOAK_HI")
	cv.box(5, 20, 26, 25, c("CLOAK"))
	cv.box(24, 20, 26, 25, c("CLOAK_LO"))
	# Fur trim: a ring of tufts round the face.
	cv.ellipse(16.0, 17.0, 11.0, 10.4, c("CREAM"))
	for i: int in range(18):
		var a: float = float(i) * TAU / 18.0
		var p: Vector2 = Vector2(16.0, 17.0) + Vector2(cos(a) * 11.0, sin(a) * 10.4)
		cv.ellipse(p.x, p.y, 1.5, 1.5, c("CREAM" if cos(a) + sin(a) < 0.5 else "TAN"))
	_face(cv, "ranger", false)
	for y: int in range(9, 12):
		for x: int in range(7, 25):
			if not Canvas.in_ellipse(x, y, 16.0, 18.0, 9.4, 8.6):
				cv.px(x, y, c("TAN"))
	# Brown fringe swept to the side.
	cv.stamp(PackedStringArray([
		"...hhhhhhhww....",
		".hhhhwwwwwwwww..",
		"hhhwwwwwwwwwwww.",
		"hww.wwww.www.www",
		"hw...ww...w...ww",
		"w.....w.......w.",
	]), 8, 8, legend({"h": "WOOD", "w": "WOOD_LO"}))
	# Red scarf up to the chin.
	for y: int in range(25, 31):
		var half: float = [9.0, 11.0, 11.6, 11.6, 11.0, 9.0][y - 25]
		for x: int in range(3, 29):
			var dx: float = float(x) + 0.5 - 16.0
			if absf(dx) <= half:
				cv.px(x, y, c("RED_LO" if dx > half - 4.0 or y >= 30 or y == 28 and (x + 2) % 9 < 5 else ("RED_HI" if y == 25 and dx < 0.0 else "RED")))
	cv.box(19, 28, 23, 31, c("RED"))
	cv.vline(23, 28, 31, c("RED_LO"))
	cv.hline(19, 22, 28, c("RED_HI"))


func _trader(cv: Canvas) -> void:
	_shoulders(cv, "PURPLE_LO", "PURPLE", "STAR")
	cv.stamp(PackedStringArray(["G........G", "aG......Ga", ".aG....Ga.", "..aG..Ga..", "...aGGa...", "....Gg...."]), 11, 26, legend({"G": "GOLD", "a": "AMBER", "g": "SAND_HI"}))
	# Pack straps.
	for x: int in [5, 24]:
		cv.box(x, 26, x + 2, 31, c("WOOD_LO"))
		cv.vline(x, 26, 31, c("WOOD"))
	# Grey hair at the sides.
	cv.box(5, 12, 26, 22, c("STONE"))
	cv.box(5, 12, 6, 21, c("STONE_HI"))
	cv.box(25, 12, 26, 22, c("STONE_LO"))
	_face(cv, "trader", false)
	cv.box(7, 11, 8, 15, c("STONE_HI"))
	cv.box(23, 11, 24, 16, c("STONE"))
	# Pointed hat bent to the right, gold band.
	for y: int in range(0, 9):
		var t: float = float(y) / 8.0
		var mid: float = 16.0 + 6.0 * pow(1.0 - t, 1.6)
		var half: float = 1.4 + 9.0 * pow(t, 0.9)
		for x: int in range(4, 30):
			var dx: float = float(x) + 0.5 - mid
			if absf(dx) <= half:
				cv.px(x, y, c("STAR" if dx < -half * 0.45 else ("PURPLE_LO" if dx > half * 0.45 else "PURPLE")))
	cv.box(23, 0, 25, 2, c("PURPLE_LO"))
	cv.box(24, 2, 25, 4, c("PINK"))
	cv.box(6, 8, 25, 9, c("GOLD"))
	cv.hline(6, 13, 8, c("SAND_HI"))
	cv.box(20, 8, 25, 9, c("AMBER"))
	cv.box(14, 7, 17, 10, c("AMBER"))
	cv.box(15, 8, 16, 9, c("PINK"))
	cv.box(1, 10, 30, 11, c("PURPLE"))
	cv.hline(2, 16, 10, c("STAR"))
	cv.hline(2, 30, 12, c("PURPLE_LO"))
	cv.box(26, 10, 30, 11, c("PURPLE_LO"))
	# A grand moustache.
	cv.stamp(PackedStringArray(["....hhm..hhm....", "..hhhhmmmmhmmm..", "hhhmmm....mmmmll", "h..............l"]), 8, 19, legend({"h": "STONE_HI", "m": "STONE", "l": "STONE_LO"}))


func _alchemist(cv: Canvas) -> void:
	_shoulders(cv, "TAN", "CREAM", "WHITE")
	# Open collar over a green shirt, a vial in the pocket.
	cv.stamp(PackedStringArray(["pggggggggp", ".pggggggp.", "..pggggp..", "...pggp...", "....pp....", "....pp...."]), 11, 26, legend({"g": "PINE", "p": "TAN"}))
	cv.box(23, 28, 26, 31, c("PARCHMENT"))
	cv.box(24, 26, 25, 28, c("GREEN"))
	cv.px(24, 26, c("GREEN_HI"))
	# Hair: a cloud of spikes.
	for s: Array in [[5, 9, 4.0], [8, 5, 4.2], [13, 3, 4.0], [18, 4, 4.0], [23, 5, 4.2], [27, 10, 3.6], [4, 15, 3.4], [27, 16, 3.4], [5, 20, 2.8], [26, 21, 2.6]]:
		lump(cv, float(s[0]) + 0.5, float(s[1]) + 0.5, s[2], s[2], "PINK_LO", "PINK", "BLUSH")
	for t: Array in [[3, 3, 7, 6], [10, 0, 12, 4], [19, 0, 18, 4], [28, 2, 24, 6], [0, 11, 4, 13], [31, 11, 27, 13], [1, 19, 4, 18], [30, 20, 26, 19]]:
		cv.thick_line(t[0], t[1], t[2], t[3], 2, c("PINK" if int(t[0]) > 14 else "BLUSH"))
	cv.box(8, 5, 23, 12, c("PINK"))
	_face(cv, "alchemist", false)
	cv.stamp(PackedStringArray([
		"hhhhhhmmmmmmmmmmll",
		"hhhhmmmmmmmmmmmmll",
		"hhmmmmmmmmmmmmmmml",
		"mm.mmm.mmm..mm.mml",
		"m...m...m....m...l",
	]), 7, 8, legend({"h": "BLUSH", "m": "PINK", "l": "PINK_LO"}))
	# Goggles pushed up on the forehead.
	cv.box(5, 6, 26, 7, c("UMBER"))
	cv.hline(5, 26, 6, c("WOOD_LO"))
	for x: int in [7, 17]:
		cv.ellipse(float(x) + 4.0, 6.5, 4.4, 3.8, c("AMBER"))
		cv.ellipse(float(x) + 3.8, 6.2, 4.0, 3.4, c("GOLD"))
		cv.ellipse(float(x) + 4.0, 6.5, 2.8, 2.4, c("GREEN_LO"))
		cv.ellipse(float(x) + 3.6, 6.2, 2.2, 1.8, c("GREEN"))
		cv.box(x + 2, 5, x + 3, 5, c("WHITE"))
	# A smudge of soot.
	cv.px(21, 22, c("ASH_HI"))
	cv.px(22, 22, c("ASH_HI"))


func _fisher(cv: Canvas) -> void:
	_shoulders(cv, "AMBER", "GOLD", "SAND_HI")
	# Striped shirt in the open coat, a wooden toggle.
	for y: int in range(25, 32):
		cv.hline(12, 19, y, c("WHITE" if (y / 2) % 2 == 0 else "BLUE"))
	cv.vline(11, 26, 31, c("AMBER"))
	cv.vline(20, 26, 31, c("AMBER_LO"))
	cv.box(21, 29, 22, 29, c("WOOD_LO"))
	# Crown of the knitted cap, behind the forehead.
	lump(cv, 16.0, 9.0, 11.0, 7.4, "WATER_DEEP", "BLUE", "BLUE_HI")
	# White hair and beard round a tanned face.
	cv.box(5, 12, 26, 22, c("STONE_HI"))
	cv.box(5, 12, 6, 22, c("WHITE"))
	_face(cv, "fisher")
	for y: int in range(19, 29):
		var half: float = [10.6, 10.6, 10.6, 10.4, 10.0, 9.2, 8.2, 6.8, 5.0, 2.8][y - 19]
		for x: int in range(5, 27):
			var dx: float = float(x) + 0.5 - 16.0
			if absf(dx) <= half and (y > 22 or absf(dx) > 7.4 + float(19 - y) * 0.4):
				cv.px(x, y, c("STONE_HI" if dx > half - 3.0 or y > 26 else "WHITE"))
	cv.stamp(PackedStringArray([".wwww..wwww.", "wwwwwwwwwwwp"]), 10, 20, legend({"w": "WHITE", "p": "STONE_HI"}))
	for p: Vector2i in [Vector2i(9, 24), Vector2i(21, 24), Vector2i(15, 26)]:
		cv.px(p.x, p.y, c("PARCHMENT"))
	# The cap's checked band, its ribs and the bobble.
	for y: int in range(8, 12):
		for x: int in range(5, 27):
			cv.px(x, y, c("CREAM" if (x / 2 + y / 2) % 2 == 0 else ("RED_LO" if x > 21 else "RED")))
	for x: int in [9, 13, 18, 22]:
		cv.vline(x, 3 + absi(x - 16) / 3, 7, c("WATER_DEEP"))
	lump(cv, 16.0, 1.9, 3.0, 2.4, "STONE_HI", "WHITE", "WHITE")
	# A fish hook in the band.
	cv.stamp(PackedStringArray(["S.", "S.", "SS"]), 23, 8, legend({"S": "STEEL"}))
