extends "res://tools/art/art_module.gd"
## Homes of the two new people of version 2.0 (structures/, docs/SPEC.md 11.6): the alchemist's
## tower at the edge of the Ember Wastes and the fisher's hut by the water. Same footprint
## as the older dwellings (structures.gd): the bottom 3x2 tiles block, the rest overhangs.

const StructureArt := preload("res://tools/art/structures.gd")

var _st: StructureArt = null


func _init(palette: Dictionary[String, Color]) -> void:
	super(palette)
	_st = StructureArt.new(palette)


func build() -> void:
	_alchemist_tower()
	_fisher_hut()


## Round stone tower with a crooked violet hat, 48x64: a tile taller than the houses, still
## aligned to the bottom of its 3x3 tiles.
func _alchemist_tower() -> void:
	var cv: Canvas = canvas(48, 64)
	# Lean-to on the left: a bench full of flasks under an awning.
	cv.box(2, 47, 3, 60, c("WOOD_LO"))
	cv.box(2, 53, 14, 55, c("WOOD"))
	cv.hline(2, 14, 53, c("WOOD_HI"))
	cv.hline(2, 14, 55, c("WOOD_LO"))
	cv.box(4, 56, 12, 60, c("UMBER"))
	for f: Array in [[4, "GREEN", "GREEN_HI"], [8, "PINK", "BLUSH"], [12, "AMBER", "GOLD"]]:
		var fx: int = f[0]
		cv.box(fx, 50, fx + 2, 52, c(f[1]))
		cv.px(fx, 50, c(f[2]))
		cv.px(fx + 1, 49, c("SNOW_LO"))
		cv.px(fx + 1, 48, c("WOOD_PALE"))
	# Trunk of the tower: courses of stone, a round shading.
	for y: int in range(28, 61):
		var x0: int = 14 if y < 50 else 13
		var x1: int = 36 if y < 50 else 37
		for x: int in range(x0, x1 + 1):
			var row: int = (y - 28) / 4
			var joint: bool = (y - 28) % 4 == 3 or (x + row * 5) % 9 == 0
			var t: float = float(x - x0) / float(x1 - x0)
			var col: String = "STONE"
			if t < 0.16:
				col = "STONE" if joint else "STONE_HI"
			elif t > 0.74:
				col = "UI_INK_HI" if joint else "STONE_LO"
			elif joint:
				col = "STONE_LO"
			cv.px(x, y, c(col))
	# Ivy climbing the right side.
	for p: Array in [[35, 58], [36, 55], [34, 53], [36, 50], [35, 47], [36, 44], [34, 41], [33, 56], [31, 59]]:
		lump(cv, float(p[0]) + 0.5, float(p[1]) + 0.5, 2.2, 1.9, "PINE_LO", "LEAF_LO", "LEAF")
	# Balcony ring under the hat.
	cv.box(11, 27, 39, 30, c("WOOD_LO"))
	cv.hline(11, 39, 27, c("WOOD_HI"))
	cv.hline(11, 39, 28, c("WOOD"))
	for x: int in range(12, 40, 4):
		cv.vline(x, 29, 30, c("UMBER"))
	# The hat: a cone that leans to the right, its tip bent, bands of slate.
	for y: int in range(2, 28):
		var t: float = float(y - 2) / 25.0
		var mid: float = 25.0 + 7.0 * pow(1.0 - t, 2.2)
		var half: float = 0.6 + 15.8 * pow(t, 1.12)
		for x: int in range(floori(mid - half), ceili(mid + half) + 1):
			if absf(float(x) + 0.5 - mid) > half:
				continue
			var s: float = (float(x) + 0.5 - mid) / half
			var band: int = (y - 2) % 5
			var col: String = "PURPLE"
			if band == 4 and y < 25:
				col = "PURPLE_LO"
			elif s < -0.55:
				col = "STAR" if band != 0 else "UI_MUTED"
			elif s > 0.45:
				col = "PURPLE_LO"
			elif band == 0 and s < 0.1:
				col = "UI_MUTED"
			if y >= 26:
				col = "UI_SELECT"
			cv.px(x, y, c(col))
	# A gold moon on the tip and stars sewn on the hat.
	cv.stamp(PackedStringArray([".gg", "g..", "g..", ".gg"]), 31, 1, legend({"g": "GOLD"}))
	for p: Vector2i in [Vector2i(22, 20), Vector2i(30, 15), Vector2i(17, 24), Vector2i(33, 23)]:
		cv.px(p.x, p.y, c("GOLD"))
		cv.px(p.x + 1, p.y, c("AMBER"))
	# Crooked copper pipe out of the wall on the right.
	cv.box(37, 38, 41, 40, c("COPPER"))
	cv.hline(37, 41, 38, c("AMBER_HI"))
	cv.box(41, 31, 43, 40, c("COPPER"))
	cv.vline(41, 31, 40, c("AMBER_HI"))
	cv.vline(43, 32, 40, c("DIRT_LO"))
	cv.box(40, 30, 44, 31, c("BRICK_HI"))
	cv.hline(40, 44, 30, c("AMBER_HI"))
	# Round window, glowing green, a flask on its sill.
	cv.ellipse(25.0, 37.0, 5.0, 5.0, c("WOOD_LO"))
	cv.ellipse(25.0, 37.0, 3.8, 3.8, c("GREEN"))
	cv.ellipse(24.2, 36.0, 2.2, 2.2, c("GREEN_HI"))
	cv.vline(25, 33, 40, c("WOOD_LO"))
	cv.hline(21, 28, 37, c("WOOD_LO"))
	# Arched door.
	cv.ellipse(25.0, 50.0, 5.0, 4.0, c("UI_INK_HI"))
	cv.box(20, 50, 29, 60, c("UI_INK_HI"))
	cv.ellipse(25.0, 50.4, 4.0, 3.2, c("WOOD"))
	cv.box(21, 50, 28, 60, c("WOOD"))
	cv.vline(21, 50, 60, c("WOOD_HI"))
	cv.vline(24, 48, 60, c("WOOD_LO"))
	cv.vline(28, 50, 60, c("WOOD_LO"))
	cv.hline(21, 28, 52, c("STONE_LO"))
	cv.hline(21, 28, 57, c("STONE_LO"))
	cv.px(27, 55, c("GOLD"))
	cv.box(19, 61, 30, 61, c("STONE_HI"))
	# Awning over the bench.
	for x: int in range(1, 15):
		var y0: int = 45 - x / 5
		for y: int in range(y0, y0 + 4):
			cv.px(x, y, c("STAR_HI" if x / 2 % 2 == 0 else "PURPLE") if y < y0 + 3 else c("PURPLE_LO"))
	cv.outline(c("INK"))
	# Green smoke, no outline: it floats.
	for p: Array in [[43.0, 27.0, 1.8], [41.6, 23.4, 2.3], [44.0, 19.0, 2.6]]:
		cv.ellipse(p[0], p[1], p[2], p[2], c("GREEN"))
		cv.ellipse(float(p[0]) - 0.6, float(p[1]) - 0.7, float(p[2]) * 0.55, float(p[2]) * 0.55, c("GREEN_HI"))
	shadow(cv, 24.0, 62.0, 21.0, 2.0)
	var meta: Dictionary = _st._dwelling_meta("alchemist's tower at the edge of the Ember Wastes (NPC dwelling)")
	meta["cell"] = [48, 64]
	meta["anchor"] = [24, 63]
	meta["footprint_offset_tiles"] = [0, 2]
	meta["door_tile"] = [1, 3]
	meta["note"] = "3 tiles wide, 4 high; the bottom 3x2 tiles block movement like the other dwellings (3x3 tiles, bottom-aligned), the rest is roof overhang; tile coords within the sprite"
	add_png("structures/alchemist_tower.png", cv, meta)


## Hut of weathered boards on short stilts under a sea-blue roof, with a net, a lifebuoy,
## a rack of drying fish and a pair of oars.
func _fisher_hut() -> void:
	var cv: Canvas = canvas(48, 48)
	# Stilts and the deck.
	for x: int in [6, 15, 31, 39]:
		cv.box(x, 41, x + 1, 46, c("WOOD_LO"))
		cv.vline(x, 41, 46, c("WOOD"))
	cv.box(3, 40, 43, 42, c("WOOD_HI"))
	cv.hline(3, 43, 40, c("WOOD_PALE"))
	cv.hline(3, 43, 42, c("WOOD_LO"))
	for x: int in range(7, 43, 5):
		cv.px(x, 41, c("WOOD_LO"))
	# Steps in the middle.
	for i: int in 2:
		cv.box(20, 43 + i * 2, 28, 43 + i * 2, c("WOOD_PALE"))
		cv.box(20, 44 + i * 2, 28, 44 + i * 2, c("WOOD_LO"))
	# Walls: upright grey-blue boards.
	for x: int in range(7, 40):
		var b: int = (x - 7) % 4
		cv.vline(x, 22, 39, c("CLOAK_LO" if b == 3 else ("CLOAK_HI" if b == 0 and x < 30 else "CLOAK")))
	cv.vline(7, 22, 39, c("SNOW_LO"))
	cv.vline(39, 22, 39, c("CLOAK_LO"))
	for p: Vector2i in [Vector2i(9, 26), Vector2i(33, 37), Vector2i(17, 37), Vector2i(13, 24)]:
		cv.px(p.x, p.y, c("CLOAK_LO"))
	# Roof: sea-blue shingles, a patch of thatch.
	for y: int in range(6, 25):
		var t: int = y - 6
		var x0: int = 9 - mini(t, 6)
		var x1: int = 37 + mini(t, 6)
		for x: int in range(x0, x1 + 1):
			var row: int = t / 4
			var col: String = "WATER"
			if t % 4 == 3:
				col = "WATER_DEEP"
			elif (x + row * 2) % 4 == 3:
				col = "WATER_DEEP" if t % 4 == 2 else "WATER"
			elif t % 4 == 0 and x < 28:
				col = "WATER_MID"
			if x <= x0 + 1:
				col = "WATER_HI"
			if x >= x1 - 2:
				col = "WATER_DEEP"
			if y == 24:
				col = "UI_INK_HI"
			cv.px(x, y, c(col))
	cv.hline(9, 37, 5, c("WATER_HI"))
	cv.box(28, 12, 34, 16, c("SAND_LO"))
	cv.hline(28, 34, 12, c("SAND_HI"))
	for x: int in range(28, 35, 2):
		cv.vline(x, 13, 17, c("SAND"))
	# Tin chimney.
	cv.box(12, 1, 15, 8, c("STEEL"))
	cv.vline(12, 1, 8, c("WHITE"))
	cv.vline(15, 1, 8, c("STONE"))
	cv.box(11, 0, 16, 1, c("STONE"))
	cv.hline(12, 15, 1, c("STONE_HI"))
	# Door with a fish cut into it.
	cv.box(20, 27, 27, 39, c("WOOD"))
	cv.vline(20, 27, 39, c("WOOD_HI"))
	cv.vline(27, 27, 39, c("WOOD_LO"))
	cv.hline(20, 27, 27, c("WOOD_HI"))
	cv.stamp(PackedStringArray([".hh.h", "hhhhh", ".hh.h"]), 21, 30, legend({"h": "UMBER"}))
	cv.px(26, 35, c("GOLD"))
	_st._window(cv, 10, 28, true)
	# Lifebuoy.
	cv.stamp(PackedStringArray([".rWWr.", "rr..rr", "W....W", "W....W", "rr..rr", ".rWWr."]), 31, 26, legend({"r": "RED", "W": "WHITE"}))
	# Rack with a drying fish on the left, a pole for the net on the right.
	cv.box(0, 26, 7, 26, c("WOOD_HI"))
	cv.vline(1, 26, 45, c("WOOD"))
	cv.stamp(PackedStringArray([".d.", ".s.", "sSm", "sSm", "SSm", "SSm", ".m.", "S.m"]), 3, 27, legend({"s": "WHITE", "S": "STEEL", "m": "STONE", "d": "TAN"}))
	cv.vline(46, 25, 46, c("WOOD"))
	cv.hline(40, 46, 25, c("WOOD_HI"))
	# A crate with the catch.
	cv.box(33, 42, 41, 46, c("WOOD"))
	cv.hline(33, 41, 42, c("WOOD_PALE"))
	cv.hline(33, 41, 44, c("WOOD_LO"))
	cv.vline(41, 42, 46, c("WOOD_LO"))
	cv.stamp(PackedStringArray(["s.S.s.S", "SSmSSmS"]), 34, 40, legend({"s": "WHITE", "S": "ICE", "m": "BLUE_HI"}))
	cv.outline(c("INK"))
	# The net between the wall and its pole, light as air: no outline.
	for y: int in range(27, 40):
		for x: int in range(41, 45):
			if (x + y) % 3 == 0 or (x - y + 60) % 3 == 0:
				cv.px(x, y, c("SAND_HI" if y < 31 else "SAND_LO"))
	for x: int in [41, 43]:
		cv.box(x, 27, x + 1, 27, c("ORANGE" if x == 41 else "RED"))
	shadow(cv, 24.0, 46.0, 22.0, 2.0)
	add_png("structures/fisher_hut.png", cv, _st._dwelling_meta("fisher's hut on stilts by the water (NPC dwelling)"))
