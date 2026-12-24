extends "res://tools/art/art_module.gd"
## Interface pictures of the things that happen (SPEC 11.7): the multiplier of a kill streak,
## big and slanted, and the blood moon's disc for the HUD.

const LETTERS: Dictionary[String, Array] = {
	"x": ["###...###", "####.####", ".#######.", "..#####..", "...###...", "..#####..", ".#######.", "####.####", "###...###"],
	"2": ["..########..", ".##########.", "############", "####....####", "####....####", "........####", "......#####.", ".....#####..", "....#####...", "..#####.....",
		".#####......", "############", "############", "############"],
	"3": [".#########..", "###########.", "############", "###.....####", "........####", "....#######.", "....######..", "....#######.", "........####", "........####",
		"###.....####", "############", "###########.", ".#########.."],
	"4": ["......#####.", ".....######.", "....#######.", "...########.", "..####.####.", ".####..####.", "####...####.", "############", "############", "############",
		".......####.", ".......####.", ".......####.", ".......####."],
	"5": ["############", "############", "############", "####........", "####........", "##########..", "###########.", "############", "........####", "........####",
		"####....####", "############", ".##########.", "..########.."],
}
## Top, middle, bottom colour and the glow behind, one step hotter each time.
const HEAT: Array[Array] = [["SAND_HI", "GOLD", "AMBER", "WOOD_LO"], ["GOLD", "AMBER", "ORANGE", "BRICK_LO"], ["EMBER_HI", "ORANGE", "RED", "RED_LO"], ["STAR_HI", "PINK", "STAR", "STAR_LO"]]
const STREAK_CELL: Vector2i = Vector2i(40, 28)
const MOON_CELL: int = 24


func build() -> void:
	_streak()
	_blood_moon()


func _streak() -> void:
	var frames: Array[Canvas] = []
	var names: Array = []
	for flash: int in range(2):
		for n: int in range(4):
			var body: Canvas = canvas(STREAK_CELL.x, STREAK_CELL.y)
			var x: int = 5
			for ch: String in ["x", str(n + 2)]:
				var rows: Array = LETTERS[ch]
				var top: int = 20 - rows.size() + 1
				for r: int in range(rows.size()):
					var y: int = top + r
					var slant: int = (20 - y) / 4
					var t: float = float(y - 7) / 13.0
					var col: String = "WHITE" if flash == 1 else str(HEAT[n][0 if t < 0.3 else (1 if t < 0.68 else 2)])
					var row: String = rows[r]
					for k: int in range(row.length()):
						if row[k] == "#":
							body.px(x + k + slant, y, c(col))
				x += str(rows[0]).length() + 1
			# A bright line along every upper edge.
			var lit: Canvas = canvas(STREAK_CELL.x, STREAK_CELL.y)
			lit.blit_image(body.img, 0, 0)
			for y2: int in range(1, STREAK_CELL.y):
				for x2: int in range(STREAK_CELL.x):
					if body.solid(x2, y2) and not body.solid(x2, y2 - 1):
						lit.px(x2, y2, c("WHITE"))
			lit.outline(c("INK"))
			var cv: Canvas = canvas(STREAK_CELL.x, STREAK_CELL.y)
			# Thick coloured shadow under the ink, then sparks from x4 on.
			for d: Vector2i in [Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(-1, 1)]:
				for y3: int in range(STREAK_CELL.y):
					for x3: int in range(STREAK_CELL.x):
						if lit.solid(x3, y3):
							cv.px(x3 + d.x, y3 + d.y, c(str(HEAT[n][3])))
			cv.outline(c("INK"))
			cv.blit_image(lit.img, 0, 0)
			for i: int in range(n * 3):
				var sx: int = 2 + int(Canvas.hash01(i, n, 71) * 35.0)
				var sy: int = 2 + int(Canvas.hash01(i, n, 72) * 23.0)
				if cv.get_c(sx, sy).a == 0.0:
					cv.px(sx, sy, c(str(HEAT[n][0])))
			frames.append(cv)
			names.append("x%d%s" % [n + 2, "_flash" if flash == 1 else ""])
	add_png("ui/streak.png", strip(frames), {
		"purpose": "kill streak multiplier on the HUD: x2 to x5, then the same in white for the first moment (pop); see streak.json",
		"cell": [STREAK_CELL.x, STREAK_CELL.y], "frames": 8, "frame_names": names, "anchor": [20, 14],
	})
	_sidecar("streak", names, [STREAK_CELL.x, STREAK_CELL.y])


## Full, close and red: a pulse of four frames.
func _blood_moon() -> void:
	var frames: Array[Canvas] = []
	for f: int in range(4):
		var cv: Canvas = canvas(MOON_CELL, MOON_CELL)
		var glow: float = [9.6, 10.4, 11.2, 10.4][f]
		for y: int in range(MOON_CELL):
			for x: int in range(MOON_CELL):
				var d: float = Vector2(float(x) + 0.5 - 12.0, float(y) + 0.5 - 12.0).length()
				if d < glow and Canvas.bayer(x, y) < (glow - d) * 0.42:
					var halo: Color = c("RED")
					halo.a = 0.55
					cv.px(x, y, halo)
		var disc: Canvas = canvas(MOON_CELL, MOON_CELL)
		lump(disc, 12.0, 12.0, 7.6, 7.6, "RED_LO", "RED", "RED")
		# Light along the upper left edge, seas and craters: a moon, not a ball.
		for y2: int in range(MOON_CELL):
			for x2: int in range(MOON_CELL):
				if disc.solid(x2, y2) and Canvas.in_ellipse(x2, y2, 12.0, 12.0, 7.6, 7.6) and not Canvas.in_ellipse(x2, y2, 12.9, 13.0, 7.4, 7.4):
					disc.px(x2, y2, c("ROSE"))
		for sea: Array in [[10.0, 9.5, 2.4, 1.6], [15.0, 12.6, 1.7, 2.3], [9.4, 14.6, 1.9, 1.5], [13.4, 16.6, 1.4, 1.1], [14.4, 7.8, 1.1, 1.0]]:
			disc.ellipse(sea[0], sea[1], sea[2], sea[3], c("RED_LO"))
		for dot: Vector2i in [Vector2i(12, 13), Vector2i(7, 11), Vector2i(12, 11)]:
			disc.px(dot.x, dot.y, c("ROSE_LO"))
		disc.outline(c("INK"))
		cv.blit_image(disc.img, 0, 0)
		frames.append(cv)
	add_png("ui/blood_moon.png", strip(frames), {
		"purpose": "blood moon for the HUD, instead of the clock's moon: four frames of a slow pulse (about 4 per second); see blood_moon.json",
		"cell": [MOON_CELL, MOON_CELL], "frames": 4, "frame_names": ["pulse_0", "pulse_1", "pulse_2", "pulse_3"], "anchor": [12, 12],
	})
	_sidecar("blood_moon", ["pulse_0", "pulse_1", "pulse_2", "pulse_3"], [MOON_CELL, MOON_CELL])


func _sidecar(id: String, names: Array, cell: Array) -> void:
	var icons: Dictionary = {}
	for i: int in range(names.size()):
		icons[names[i]] = [i, 0]
	add_json("ui/%s.json" % id, {"image": "ui/%s.png" % id, "cell": cell, "columns": names.size(), "coords": "atlas coords in cells: [column, row]", "icons": icons},
			"cells of %s.png" % id)
