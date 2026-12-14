extends "res://tools/art/art_module.gd"
## Resource nodes (nodes/) and crop growth stages (crops/). All outlined in INK.


func build() -> void:
	_trees()
	_stump()
	_rocks()
	_bushes()
	_fiber_grass()
	_clay_patch()
	_crops()


# --- Helpers -----------------------------------------------------------------------



func _node_meta(purpose: String, frames: int = 1) -> Dictionary:
	var m: Dictionary = {"purpose": purpose, "cell": [16, 16], "anchor": [8, 15]}
	if frames > 1:
		m["frames"] = frames
	return m


# --- Trees -------------------------------------------------------------------------

func _trees() -> void:
	var oak: Canvas = canvas(16, 32)
	# Trunk with root flare, lit on the left.
	oak.box(6, 17, 9, 28, c("WOOD"))
	oak.box(5, 27, 10, 29, c("WOOD"))
	oak.px(4, 29, c("WOOD_LO"))
	oak.px(11, 29, c("WOOD_LO"))
	oak.vline(6, 17, 28, c("WOOD_HI"))
	oak.vline(9, 17, 29, c("WOOD_LO"))
	oak.px(10, 28, c("WOOD_LO"))
	oak.px(7, 22, c("WOOD_LO"))
	oak.px(8, 25, c("WOOD_LO"))
	oak.hline(6, 9, 17, c("UMBER"))
	oak.hline(6, 9, 18, c("WOOD_LO"))
	# Canopy: leaf clusters drawn back (top) to front (bottom).
	var leaf: PackedStringArray = ["FOREST", "GRASS_LO", "GRASS", "GRASS_HI"]
	ball(oak, 8.0, 9.5, 7.0, 8.0, leaf, -0.15)
	ball(oak, 8.5, 5.0, 4.5, 4.0, leaf, 0.1)
	ball(oak, 4.5, 8.0, 3.8, 3.8, leaf, 0.1)
	ball(oak, 11.5, 9.0, 3.8, 4.0, leaf, -0.1)
	ball(oak, 5.0, 14.0, 4.0, 3.5, leaf, -0.05)
	ball(oak, 11.0, 15.0, 4.0, 3.5, leaf, -0.25)
	oak.outline(c("INK"))
	add_png("nodes/oak_tree.png", oak, {"purpose": "oak tree resource node (chop with axe); bottom 16x16 is the node's tile", "cell": [16, 32], "anchor": [8, 31]})

	var pine: Canvas = canvas(16, 32)
	pine.box(7, 20, 8, 29, c("WOOD_LO"))
	pine.px(7, 29, c("WOOD"))
	pine.vline(7, 21, 28, c("WOOD"))
	pine.px(6, 29, c("WOOD_LO"))
	pine.px(9, 29, c("UMBER"))
	# Three tiers, bottom first so upper tiers overlap.
	_pine_tier(pine, 8, 9, 22, 7)
	_pine_tier(pine, 8, 5, 16, 6)
	_pine_tier(pine, 8, 1, 10, 4)
	pine.outline(c("INK"))
	add_png("nodes/pine_tree.png", pine, {"purpose": "pine tree resource node (chop with axe); bottom 16x16 is the node's tile", "cell": [16, 32], "anchor": [8, 31]})


## One pine tier: a triangle from apex (cx, top) to a base row `bottom` with half
## width `hw`; lit on the left half, dark on the right and along the drooping base.
func _pine_tier(cv: Canvas, cx: int, top: int, bottom: int, hw: int) -> void:
	var height: int = bottom - top
	for y: int in range(top, bottom + 1):
		var t: float = float(y - top) / float(height)
		var half: int = roundi(t * float(hw))
		for x: int in range(cx - half - 1, cx + half + 1):
			var rel: int = x - cx
			var col: String = "GRASS_LO"
			if rel < -1 and y < bottom - 1:
				col = "GRASS"
			if rel > 0:
				col = "FOREST"
			if y >= bottom - 1:
				col = "FOREST" if rel < 0 else "FOREST_LO"
			if y == bottom and (x + y) % 2 == 0:
				continue
			cv.px(x, y, c(col))
	# A few lit needle tips on the left edge.
	for y: int in range(top + 2, bottom - 1, 3):
		var t2: float = float(y - top) / float(height)
		var edge: int = cx - roundi(t2 * float(hw)) - 1
		cv.px(edge + 1, y, c("GRASS_HI"))


func _stump() -> void:
	var cv: Canvas = canvas(16, 16)
	cv.ellipse(8.0, 12.0, 5.5, 2.5, c("WOOD_LO"))
	cv.box(3, 8, 12, 12, c("WOOD_LO"))
	cv.vline(3, 8, 12, c("WOOD"))
	cv.vline(12, 8, 12, c("UMBER"))
	cv.px(11, 13, c("UMBER"))
	cv.px(6, 10, c("UMBER"))
	cv.px(9, 11, c("UMBER"))
	# Roots.
	cv.box(1, 12, 2, 13, c("WOOD_LO"))
	cv.box(13, 12, 14, 13, c("UMBER"))
	# Cut top with rings.
	cv.ellipse(8.0, 8.0, 5.5, 3.0, c("WOOD_HI"))
	cv.hline(5, 10, 8, c("WOOD"))
	cv.hline(6, 9, 6, c("WOOD"))
	cv.hline(6, 9, 10, c("WOOD"))
	cv.px(4, 7, c("WOOD"))
	cv.px(4, 9, c("WOOD"))
	cv.px(11, 7, c("WOOD"))
	cv.px(11, 9, c("WOOD"))
	cv.px(7, 8, c("WOOD_HI"))
	cv.px(8, 8, c("WOOD_LO"))
	cv.outline(c("INK"))
	add_png("nodes/stump.png", cv, _node_meta("tree stump left after chopping (regrows into a tree)"))


# --- Rocks -------------------------------------------------------------------------

func _rocks() -> void:
	var stone: PackedStringArray = ["STONE_LO", "STONE", "STONE_HI"]
	var small: Canvas = canvas(16, 16)
	ball(small, 9.0, 10.5, 5.0, 3.8, stone, -0.1)
	ball(small, 6.5, 9.5, 3.8, 3.5, stone, 0.1)
	small.px(9, 9, c("STONE_LO"))
	small.px(10, 10, c("STONE_LO"))
	small.px(10, 11, c("STONE_LO"))
	small.outline(c("INK"))
	add_png("nodes/rock_small.png", small, _node_meta("small rock resource node (pickaxe): stone"))

	add_png("nodes/ore_copper.png", _ore_rock(["AMBER", "COPPER", "COPPER", "RED_LO"]), _node_meta("copper ore rock (pickaxe tier stone+): copper ore + stone"))
	add_png("nodes/ore_iron.png", _ore_rock(["CREAM", "STEEL", "STEEL", "STONE_LO"]), _node_meta("iron ore rock (pickaxe tier copper+): iron ore + stone"))


## Large boulder with 2x2 ore flecks; fleck = [highlight, mid, mid, shade].
func _ore_rock(fleck: PackedStringArray) -> Canvas:
	var stone: PackedStringArray = ["STONE_LO", "STONE", "STONE_HI"]
	var cv: Canvas = canvas(16, 16)
	ball(cv, 8.0, 10.0, 6.5, 4.8, stone, -0.15)
	ball(cv, 5.5, 7.5, 3.8, 3.6, stone, 0.1)
	ball(cv, 10.5, 7.0, 3.3, 3.2, stone, 0.0)
	var spots: Array[Vector2i] = [Vector2i(4, 7), Vector2i(9, 6), Vector2i(11, 10), Vector2i(6, 11)]
	for s: Vector2i in spots:
		cv.px(s.x, s.y, c(fleck[0]))
		cv.px(s.x + 1, s.y, c(fleck[1]))
		cv.px(s.x, s.y + 1, c(fleck[2]))
		cv.px(s.x + 1, s.y + 1, c(fleck[3]))
	cv.outline(c("INK"))
	return cv


# --- Plants ------------------------------------------------------------------------

func _bush(berries: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var leaf: PackedStringArray = ["FOREST", "GRASS_LO", "GRASS", "GRASS_HI"]
	ball(cv, 8.0, 9.5, 6.5, 5.0, leaf, -0.15)
	ball(cv, 5.0, 8.0, 3.5, 3.5, leaf, 0.1)
	ball(cv, 9.5, 6.5, 3.8, 3.5, leaf, 0.1)
	ball(cv, 11.0, 11.0, 3.5, 3.0, leaf, -0.2)
	if berries:
		var spots: Array[Vector2i] = [Vector2i(4, 6), Vector2i(9, 4), Vector2i(7, 9), Vector2i(11, 8), Vector2i(3, 11), Vector2i(9, 12)]
		for s: Vector2i in spots:
			cv.box(s.x, s.y, s.x + 1, s.y + 1, c("RED"))
			cv.px(s.x + 1, s.y + 1, c("RED_LO"))
		cv.px(4, 6, c("CREAM"))
		cv.px(7, 9, c("CREAM"))
	cv.outline(c("INK"))
	return cv


func _bushes() -> void:
	add_png("nodes/berry_bush.png", _bush(true), _node_meta("berry bush with berries (gather by hand): berries"))
	add_png("nodes/berry_bush_picked.png", _bush(false), _node_meta("berry bush after picking (berries regrow)"))


func _fiber_grass() -> void:
	var cv: Canvas = canvas(16, 16)
	var blades: Array[Array] = [
		[7, 13, 2, 5, "GRASS_LO"], [8, 13, 13, 4, "GRASS_LO"],
		[7, 13, 4, 2, "GRASS"], [8, 13, 11, 1, "GRASS"],
		[7, 13, 6, 1, "OLIVE"], [8, 13, 9, 2, "OLIVE"],
		[8, 13, 14, 8, "GRASS"], [7, 13, 1, 9, "GRASS"],
		[8, 13, 8, 3, "GRASS_HI"],
	]
	for b: Array in blades:
		cv.line(b[0], b[1], b[2], b[3], c(b[4]))
	cv.box(5, 12, 10, 14, c("GRASS_LO"))
	cv.hline(6, 9, 12, c("GRASS"))
	cv.px(6, 14, c("FOREST"))
	cv.px(10, 13, c("FOREST"))
	cv.outline(c("INK"))
	add_png("nodes/fiber_grass.png", cv, _node_meta("fiber grass (gather by hand): fiber, sometimes seeds"))


func _clay_patch() -> void:
	var cv: Canvas = canvas(16, 16)
	cv.ellipse(8.5, 10.5, 6.5, 3.8, c("SKIN_LO"))
	cv.ellipse(5.5, 9.0, 3.5, 2.8, c("SKIN_LO"))
	cv.bevel(c("SKIN_LO"), c("SKIN"), c("WOOD_LO"))
	var lumps: Array[Vector2i] = [Vector2i(6, 9), Vector2i(10, 11), Vector2i(12, 9), Vector2i(4, 11)]
	for l: Vector2i in lumps:
		cv.px(l.x, l.y, c("SKIN"))
		cv.px(l.x + 1, l.y, c("SKIN"))
		cv.px(l.x, l.y + 1, c("WOOD_LO"))
		cv.px(l.x + 1, l.y + 1, c("WOOD_LO"))
	cv.outline(c("INK"))
	add_png("nodes/clay_patch.png", cv, _node_meta("clay patch on the beach (dig by hand/hoe): clay"))


# --- Crops -------------------------------------------------------------------------

func _crops() -> void:
	var stages: Dictionary = {
		"wheat": [_wheat(0), _wheat(1), _wheat(2), _wheat(3)],
		"carrot": [_carrot(0), _carrot(1), _carrot(2), _carrot(3)],
		"berry_bush": [_berry_crop(0), _berry_crop(1), _berry_crop(2), _berry_crop(3)],
	}
	for crop: String in stages:
		var frames: Array[Canvas] = []
		for f: Canvas in stages[crop]:
			f.outline(c("INK"))
			frames.append(f)
		add_png("crops/%s.png" % crop, strip(frames), {
			"purpose": "%s crop growth stages 0-3 (3 = ripe), drawn over tilled soil" % crop,
			"cell": [16, 16], "frames": 4, "anchor": [8, 15],
		})


func _sprout(cv: Canvas, x: int, y: int) -> void:
	cv.px(x, y, c("GRASS_LO"))
	cv.px(x, y - 1, c("GRASS"))
	cv.px(x - 1, y - 2, c("GRASS_HI"))
	cv.px(x + 1, y - 2, c("GRASS_HI"))


func _wheat(stage: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	match stage:
		0:
			_sprout(cv, 5, 12)
			_sprout(cv, 10, 13)
		1:
			for x: int in [4, 6, 8, 10, 12]:
				cv.line(x, 13, x + (1 if x > 8 else (-1 if x < 8 else 0)), 9, c("GRASS"))
				cv.px(x, 13, c("GRASS_LO"))
			cv.px(5, 9, c("GRASS_HI"))
			cv.px(8, 9, c("GRASS_HI"))
		2:
			for x: int in [3, 5, 7, 9, 11, 13]:
				var top: int = 5 + (x % 3)
				cv.line(x, 13, x + (1 if x > 8 else -1), top, c("GRASS_LO" if x % 4 == 1 else "GRASS"))
				cv.px(x + (1 if x > 8 else -1), top, c("GRASS_HI"))
		3:
			for x: int in [3, 5, 7, 9, 11, 13]:
				var top2: int = 6 + (x % 3)
				var lean: int = 1 if x > 8 else -1
				cv.line(x, 13, x + lean, top2, c("OLIVE"))
				# Grain head: 2 px wide, 4 px tall, lit on the left.
				var hx: int = x + lean - (1 if lean < 0 else 0)
				cv.box(hx, top2 - 4, hx + 1, top2 - 1, c("AMBER"))
				cv.vline(hx, top2 - 4, top2 - 2, c("GOLD"))
				cv.px(hx + 1, top2 - 1, c("WOOD"))
	return cv


func _carrot(stage: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	match stage:
		0:
			_sprout(cv, 8, 13)
		1:
			cv.line(8, 13, 6, 9, c("GRASS"))
			cv.line(8, 13, 10, 9, c("GRASS"))
			cv.line(8, 13, 8, 8, c("GRASS_HI"))
			cv.px(5, 8, c("GRASS_HI"))
			cv.px(11, 8, c("GRASS_LO"))
		2:
			_carrot_leaves(cv, 0)
		3:
			_carrot_leaves(cv, 1)
			cv.box(6, 12, 9, 14, c("AMBER"))
			cv.hline(6, 9, 14, c("COPPER"))
			cv.px(9, 13, c("COPPER"))
			cv.px(6, 12, c("GOLD"))
	return cv


func _carrot_leaves(cv: Canvas, up: int) -> void:
	var tips: Array[Vector2i] = [Vector2i(3, 6), Vector2i(6, 3), Vector2i(9, 3), Vector2i(12, 5), Vector2i(13, 9), Vector2i(2, 10)]
	for i: int in range(tips.size()):
		var t: Vector2i = tips[i] - Vector2i(0, up)
		cv.line(7 + (i % 2), 12 - up, t.x, t.y, c("GRASS" if i % 2 == 0 else "GRASS_LO"))
		cv.px(t.x, t.y, c("GRASS_HI"))
		cv.px(t.x + (1 if t.x < 8 else -1), t.y, c("GRASS_HI"))


func _berry_crop(stage: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var leaf: PackedStringArray = ["FOREST", "GRASS_LO", "GRASS", "GRASS_HI"]
	match stage:
		0:
			_sprout(cv, 8, 13)
			cv.px(7, 12, c("GRASS"))
		1:
			cv.vline(8, 12, 13, c("WOOD_LO"))
			ball(cv, 8.0, 9.5, 3.5, 3.0, leaf, 0.0)
		2:
			cv.vline(8, 12, 13, c("WOOD_LO"))
			ball(cv, 8.0, 8.5, 5.0, 4.5, leaf, -0.1)
			ball(cv, 6.0, 7.0, 2.5, 2.5, leaf, 0.15)
			for f: Vector2i in [Vector2i(5, 6), Vector2i(10, 7), Vector2i(7, 10), Vector2i(11, 10)]:
				cv.px(f.x, f.y, c("CREAM"))
		3:
			cv.vline(8, 13, 14, c("WOOD_LO"))
			ball(cv, 8.0, 8.5, 6.0, 5.0, leaf, -0.1)
			ball(cv, 5.5, 7.0, 3.0, 3.0, leaf, 0.15)
			for s: Vector2i in [Vector2i(4, 6), Vector2i(9, 5), Vector2i(7, 9), Vector2i(11, 9), Vector2i(4, 10)]:
				cv.box(s.x, s.y, s.x + 1, s.y + 1, c("RED"))
				cv.px(s.x + 1, s.y + 1, c("RED_LO"))
	return cv
