extends "res://tools/art/art_module.gd"
## Resource nodes (nodes/) and crop growth stages (crops/). All outlined in INK, lit
## from the top-left with 3-tone ramps and clean colour bands (no dither noise). Every
## node bakes a soft INK shadow ellipse at its base (ArtModule.shadow()); the footprint
## is one tile and the sprite stands bottom-centre on it (anchor = bottom-centre pixel).
## Trees are taller and wider than their tile (oak 32 px wide, pine 24 px, both drawn on
## a 48 px tall canvas whose empty top rows are trimmed off).

func build() -> void:
	_trees()
	_stump()
	_rocks()
	_bushes()
	_fiber_grass()
	_clay_patch()
	_frozen_north()
	_crops()


# --- Helpers -----------------------------------------------------------------------

func _node_meta(purpose: String, frames: int = 1) -> Dictionary:
	var m: Dictionary = {"purpose": purpose, "cell": [16, 16], "anchor": [8, 15]}
	if frames > 1:
		m["frames"] = frames
	return m


## Leaf cluster (oak canopy recipe): an INK disc of radius r + 1, LEAF_LO disc r, LEAF
## disc r - 2 nudged up-left, LEAF_HI disc r - 5 further up-left. Drawn back to front,
## later clusters overlap earlier ones with their own outline arc.
func _cluster(cv: Canvas, cx: float, cy: float, r: float) -> void:
	cv.ellipse(cx, cy, r + 1.0, r + 1.0, c("INK"))
	cv.ellipse(cx, cy, r, r, c("LEAF_LO"))
	cv.ellipse(cx - 1.0, cy - 1.0, r - 2.0, r - 2.0, c("LEAF"))
	if r - 5.0 >= 1.0:
		cv.ellipse(cx - 2.0, cy - 3.0, r - 5.0, r - 5.0, c("LEAF_HI"))


## Small leaf clumps for bushes and crops (no inner outlines; outline() the result):
## every clump's LEAF_LO disc first, then the LEAF discs nudged up-left, then LEAF_HI
## spots, so the clumps read as one rounded mass with lit lumps.
func _leaf_clumps(cv: Canvas, clumps: Array[Vector3]) -> void:
	for k: Vector3 in clumps:
		cv.ellipse(k.x, k.y, k.z, k.z, c("LEAF_LO"))
	for k2: Vector3 in clumps:
		cv.ellipse(k2.x - 0.8, k2.y - 0.9, k2.z - 1.2, k2.z - 1.2, c("LEAF"))
	for k3: Vector3 in clumps:
		cv.ellipse(k3.x - 1.4, k3.y - 1.8, maxf(k3.z - 3.0, 0.7), maxf(k3.z - 3.0, 0.7), c("LEAF_HI"))


# --- Trees -------------------------------------------------------------------------

func _trees() -> void:
	var o: Canvas = _trim_top(oak())
	add_png("nodes/oak_tree.png", o, {"purpose": "oak tree resource node (chop with axe); stands bottom-centre on its tile (trunk base and shadow in the bottom 16x16), the canopy overhangs the neighbours", "cell": [o.w, o.h], "anchor": [o.w / 2, o.h - 1]})
	var p: Canvas = _trim_top(pine())
	add_png("nodes/pine_tree.png", p, {"purpose": "pine tree resource node (chop with axe); stands bottom-centre on its tile (trunk base and shadow in the bottom 16x16)", "cell": [p.w, p.h], "anchor": [p.w / 2, p.h - 1]})


## `cv` without its fully transparent top rows (same width, same bottom).
func _trim_top(cv: Canvas) -> Canvas:
	var top: int = cv.img.get_used_rect().position.y
	var out: Canvas = canvas(cv.w, cv.h - top)
	out.blit_image(cv.img, 0, -top)
	return out


## Oak: a 4 px trunk under a full round canopy of four overlapping leaf clusters,
## centred 21 px above the base (y = 45).
func oak() -> Canvas:
	var cv: Canvas = canvas(32, 48)
	var trunk: Canvas = canvas(32, 48)
	trunk.box(14, 28, 17, 44, c("WOOD"))
	trunk.vline(14, 28, 44, c("WOOD_HI"))
	trunk.vline(17, 28, 44, c("WOOD_LO"))
	# Root flare and a bark knot.
	trunk.px(13, 44, c("WOOD_HI"))
	trunk.px(18, 44, c("WOOD_LO"))
	trunk.px(15, 39, c("WOOD_LO"))
	trunk.px(16, 40, c("WOOD_LO"))
	# Shade under the canopy.
	trunk.hline(14, 17, 34, c("WOOD_LO"))
	trunk.hline(14, 17, 35, c("UMBER"))
	trunk.outline(c("INK"))
	cv.blit_image(trunk.img, 0, 0)
	var cx: float = 16.0
	var cy: float = 24.0
	for d: Vector3 in [Vector3(-6, 2, 7), Vector3(6, 2, 7), Vector3(0, -4, 8), Vector3(0, 4, 6)]:
		_cluster(cv, cx + d.x, cy + d.y, d.z)
	for p: Vector2i in [Vector2i(11, 14), Vector2i(12, 13), Vector2i(5, 21), Vector2i(17, 21), Vector2i(10, 25)]:
		cv.px(p.x, p.y, c("LIME"))
	shadow(cv, 16.0, 45.0, 12.0, 3.0)
	return cv


## Pine: three stacked tiers (bottom first, so each upper tier's outline overlaps the
## one below), a 2 px trunk under them; `snowy` lays snow on every tier.
func pine(snowy: bool = false) -> Canvas:
	var cv: Canvas = canvas(24, 48)
	var trunk: Canvas = canvas(24, 48)
	trunk.box(11, 38, 12, 44, c("WOOD"))
	trunk.vline(11, 38, 44, c("WOOD_HI"))
	trunk.px(12, 44, c("WOOD_LO"))
	trunk.outline(c("INK"))
	cv.blit_image(trunk.img, 0, 0)
	_pine_tier(cv, 27, 40, 9, snowy)
	_pine_tier(cv, 21, 32, 7, snowy)
	_pine_tier(cv, 15, 25, 5, snowy)
	shadow(cv, 12.0, 45.0, 9.0, 2.5)
	return cv


## One pine tier: a triangle from a 2 px apex at row `top` to row `bottom`, `hw` px
## either side of the centre line x = 12; PINE_LO, the left half PINE, the lit left edge
## PINE_HI; outlined in INK on its own, then laid over the canvas.
func _pine_tier(cv: Canvas, top: int, bottom: int, hw: int, snowy: bool) -> void:
	var tier: Canvas = canvas(cv.w, cv.h)
	var cx: int = 12
	for y: int in range(top, bottom + 1):
		var t: float = float(y - top) / float(bottom - top)
		var w: int = 1 + roundi(t * float(hw - 1))
		for x: int in range(cx - w, cx + w):
			var col: String = "PINE" if x < cx else "PINE_LO"
			if x == cx - w and y > top:
				col = "PINE_HI"
			tier.px(x, y, c(col))
		# Needle tips: the lit side catches light a pixel in from the edge every 3 rows.
		if (y - top) % 3 == 2 and w > 2:
			tier.px(cx - w + 1, y, c("PINE_HI"))
	tier.px(cx - 1, top, c("PINE_HI"))
	if snowy:
		_tier_snow(tier, top, bottom, hw)
	tier.outline(c("INK"))
	cv.blit_image(tier.img, 0, 0)


func _stump() -> void:
	var cv: Canvas = canvas(16, 16)
	# Bark (front), lit on the left.
	cv.box(4, 8, 11, 12, c("WOOD"))
	cv.vline(4, 8, 12, c("WOOD_HI"))
	cv.vline(10, 8, 12, c("WOOD_LO"))
	cv.vline(11, 8, 12, c("WOOD_LO"))
	cv.px(7, 11, c("WOOD_LO"))
	# Roots.
	cv.hline(2, 3, 12, c("WOOD_HI"))
	cv.hline(12, 13, 12, c("WOOD_LO"))
	cv.hline(3, 12, 13, c("WOOD_LO"))
	# Cut top with rings.
	cv.ellipse(8.0, 7.5, 4.5, 2.5, c("WOOD_PALE"))
	cv.hline(6, 9, 7, c("WOOD_HI"))
	cv.px(7, 7, c("WOOD_PALE"))
	cv.hline(7, 9, 9, c("WOOD_HI"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 14.0, 7.0, 2.0)
	add_png("nodes/stump.png", cv, _node_meta("tree stump left after chopping (regrows into a tree)"))


# --- Rocks -------------------------------------------------------------------------

func _rocks() -> void:
	var small: Canvas = canvas(16, 16)
	lump(small, 9.5, 10.5, 5.0, 3.6, "STONE_LO", "STONE", "STONE_HI")
	lump(small, 6.5, 9.5, 3.8, 3.4, "STONE_LO", "STONE", "STONE_HI")
	small.px(10, 9, c("STONE_LO"))
	small.px(11, 10, c("STONE_LO"))
	small.px(5, 8, c("WHITE"))
	small.outline(c("INK"))
	shadow(small, 8.5, 14.0, 7.0, 2.0)
	add_png("nodes/rock_small.png", small, _node_meta("small rock resource node (pickaxe): stone"))

	add_png("nodes/ore_copper.png", _ore_rock(["GOLD", "AMBER", "COPPER", "WOOD_LO"]), _node_meta("copper ore rock (pickaxe tier stone+): copper ore + stone"))
	add_png("nodes/ore_iron.png", _ore_rock(["WHITE", "STEEL", "STEEL", "INK"]), _node_meta("iron ore rock (pickaxe tier copper+): iron ore + stone"))


## Large boulder with 2x2 ore flecks; fleck = [glint, hi, mid, shade].
func _ore_rock(fleck: PackedStringArray) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	lump(cv, 8.5, 10.0, 6.5, 4.6, "STONE_LO", "STONE", "STONE_HI")
	lump(cv, 10.5, 7.0, 3.5, 3.2, "STONE_LO", "STONE", "STONE_HI")
	lump(cv, 5.5, 7.5, 3.8, 3.5, "STONE_LO", "STONE", "STONE_HI")
	var spots: Array[Vector2i] = [Vector2i(4, 7), Vector2i(9, 5), Vector2i(11, 9), Vector2i(6, 11)]
	for s: Vector2i in spots:
		cv.px(s.x, s.y, c(fleck[1]))
		cv.px(s.x + 1, s.y, c(fleck[2]))
		cv.px(s.x, s.y + 1, c(fleck[2]))
		cv.px(s.x + 1, s.y + 1, c(fleck[3]))
	cv.px(4, 7, c(fleck[0]))
	cv.px(9, 5, c(fleck[0]))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 14.0, 7.5, 2.0)
	return cv


# --- Plants ------------------------------------------------------------------------

func _bush(berries: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	_leaf_clumps(cv, [Vector3(5.0, 9.5, 4.0), Vector3(11.0, 9.5, 4.0), Vector3(8.0, 6.5, 4.5), Vector3(8.0, 10.5, 4.0)])
	if berries:
		for s: Vector2i in [Vector2i(4, 9), Vector2i(8, 5), Vector2i(11, 8), Vector2i(7, 11), Vector2i(11, 12)]:
			cv.box(s.x, s.y, s.x + 1, s.y + 1, c("BERRY"))
			cv.px(s.x, s.y, c("WHITE"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 14.0, 7.0, 2.0)
	return cv


func _bushes() -> void:
	add_png("nodes/berry_bush.png", _bush(true), _node_meta("berry bush with berries (gather by hand): berries"))
	add_png("nodes/berry_bush_picked.png", _bush(false), _node_meta("berry bush after picking (berries regrow)"))


func _fiber_grass() -> void:
	var cv: Canvas = canvas(16, 16)
	# Tall tapered blades, back (dark) to front (lit): [base x0, base x1, tip x, tip y, colour].
	var blades: Array[Array] = [
		[3.5, 6.5, 1.0, 8.0, "LEAF_LO"], [9.5, 12.5, 15.0, 7.0, "LEAF_LO"],
		[5.0, 8.0, 3.0, 3.0, "LEAF"], [8.0, 11.0, 13.0, 2.0, "OLIVE"],
		[6.5, 9.5, 8.0, 1.0, "LEAF"],
	]
	for b: Array in blades:
		var x0: float = b[0]
		var x1: float = b[1]
		poly(cv, PackedVector2Array([Vector2(x0, 14.0), Vector2(x1, 14.0), Vector2(b[2], b[3])]), c(b[4]))
	# Lit left edges and tips.
	cv.line(7, 12, 8, 2, c("LEAF_HI"))
	cv.line(5, 12, 3, 4, c("LEAF_HI"))
	cv.px(8, 1, c("LIME"))
	cv.px(3, 3, c("LIME"))
	cv.px(13, 2, c("GOLD"))
	cv.hline(4, 11, 13, c("LEAF_LO"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 14.5, 5.5, 1.5)
	add_png("nodes/fiber_grass.png", cv, _node_meta("fiber grass (gather by hand): fiber, sometimes seeds"))


func _clay_patch() -> void:
	var cv: Canvas = canvas(16, 16)
	cv.ellipse(8.5, 11.0, 6.0, 3.2, c("SKIN_LO"))
	cv.ellipse(5.5, 9.5, 3.2, 2.5, c("SKIN_LO"))
	cv.bevel(c("SKIN_LO"), c("SKIN"), c("DIRT_LO"))
	var lumps: Array[Vector2i] = [Vector2i(6, 10), Vector2i(10, 11), Vector2i(12, 10)]
	for l: Vector2i in lumps:
		cv.px(l.x, l.y, c("SKIN"))
		cv.px(l.x + 1, l.y + 1, c("DIRT_LO"))
	cv.outline(c("INK"))
	shadow(cv, 8.5, 14.0, 7.0, 1.5)
	add_png("nodes/clay_patch.png", cv, _node_meta("clay patch on the beach (dig by hand/hoe): clay"))


# --- The Frozen North (SPEC 10.2) ----------------------------------------------------

func _frozen_north() -> void:
	var p: Canvas = _trim_top(pine(true))
	add_png("nodes/snowy_pine.png", p, {"purpose": "snow-covered pine resource node of the snow (chop with axe); same size and placement as pine_tree", "cell": [p.w, p.h], "anchor": [p.w / 2, p.h - 1]})
	add_png("nodes/snowberry_bush.png", _snowberry_bush(true), _node_meta("snowberry bush with pale icy berries (gather by hand): snowberries"))
	add_png("nodes/snowberry_bush_picked.png", _snowberry_bush(false), _node_meta("snowberry bush after picking (berries regrow)"))
	add_png("nodes/frost_crystal_rock.png", _frost_crystal_rock(), _node_meta("frost crystal rock (pickaxe tier iron+): frost crystals"))


## Snow on a pine tier: SNOW on the lit half, SNOW_LO on the other, WHITE along the lit
## edge; it covers the upper part of the tier and hangs down in uneven tongues.
func _tier_snow(tier: Canvas, top: int, bottom: int, hw: int) -> void:
	var tongues: PackedInt32Array = [2, 1, 0, 1, 2, 2, 1, 0]
	var cx: int = 12
	for y: int in range(top, bottom + 1):
		for x: int in range(cx - hw - 1, cx + hw + 1):
			if not tier.solid(x, y):
				continue
			# The wider the tier, the more of its top hides under the tier above.
			var depth: float = float(hw) * 0.75 + 1.0 + float(tongues[posmod(x + top, tongues.size())]) + absf(float(x) + 0.5 - float(cx)) * 0.35
			if float(y - top) > depth:
				continue
			var col: String = "SNOW" if x < cx + 1 else "SNOW_LO"
			if x < cx and not tier.solid(x - 1, y):
				col = "WHITE"
			tier.px(x, y, c(col))


## Low evergreen bush in pine greens with a snow cap; `berries` adds the icy berries.
func _snowberry_bush(berries: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var clumps: Array[Vector3] = [Vector3(4.8, 10.0, 3.8), Vector3(11.2, 10.0, 3.8), Vector3(8.0, 7.5, 4.2), Vector3(8.0, 10.8, 3.6)]
	for k: Vector3 in clumps:
		cv.ellipse(k.x, k.y, k.z, k.z, c("PINE_LO"))
	for k2: Vector3 in clumps:
		cv.ellipse(k2.x - 0.8, k2.y - 0.9, k2.z - 1.3, k2.z - 1.3, c("PINE"))
	for s: Vector2i in [Vector2i(4, 11), Vector2i(8, 9), Vector2i(10, 12), Vector2i(12, 9)]:
		cv.px(s.x, s.y, c("PINE_HI"))
	# Snow resting on the top and on the shoulders.
	cv.stamp(PackedStringArray([
		"....wwSS...",
		"..wwSSSSSs.",
		".wSSSSSSSss",
		".SS.SSs.Ss.",
		"....s......",
	]), 3, 3, legend({"w": "WHITE", "S": "SNOW", "s": "SNOW_LO"}))
	cv.stamp(PackedStringArray(["wS", "S."]), 2, 7, legend({"w": "WHITE", "S": "SNOW"}))
	if berries:
		for b: Vector2i in [Vector2i(3, 9), Vector2i(7, 8), Vector2i(11, 9), Vector2i(6, 12), Vector2i(10, 12)]:
			cv.px(b.x, b.y, c("WHITE"))
			cv.px(b.x + 1, b.y, c("SKY"))
			cv.px(b.x, b.y + 1, c("SKY"))
			cv.px(b.x + 1, b.y + 1, c("BLUE"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 14.0, 7.0, 2.0)
	return cv


## Ice crystal: a shard from its base (x0..x1 at y1) to its tip, split into a lit and a
## shaded facet.
func _shard(cv: Canvas, base0: Vector2, base1: Vector2, tip: Vector2, mid: String, lo: String) -> void:
	poly(cv, PackedVector2Array([base0, base1, tip]), c(mid))
	poly(cv, PackedVector2Array([base0.lerp(base1, 0.5), base1, tip]), c(lo))


func _frost_crystal_rock() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Shards behind, the rock, then the big shards in front of it.
	_shard(cv, Vector2(9.5, 11.0), Vector2(13.5, 11.0), Vector2(14.2, 3.5), "BLUE_HI", "BLUE")
	_shard(cv, Vector2(2.5, 11.0), Vector2(6.0, 11.0), Vector2(2.2, 4.5), "SKY", "BLUE_HI")
	lump(cv, 8.5, 11.3, 6.5, 3.6, "STONE_LO", "STONE", "STONE_HI")
	_shard(cv, Vector2(5.0, 12.0), Vector2(10.5, 12.0), Vector2(8.0, 0.5), "SKY", "BLUE_HI")
	_shard(cv, Vector2(9.5, 13.0), Vector2(13.0, 13.0), Vector2(12.0, 7.0), "SKY", "BLUE")
	cv.vline(7, 4, 7, c("WHITE"))
	cv.px(6, 8, c("WHITE"))
	cv.px(6, 9, c("WHITE"))
	cv.px(3, 7, c("WHITE"))
	cv.px(3, 8, c("WHITE"))
	cv.px(11, 10, c("WHITE"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 14.0, 7.5, 2.0)
	return cv


# --- Crops -------------------------------------------------------------------------

func _crops() -> void:
	var stages: Dictionary = {
		"wheat": [_wheat(0), _wheat(1), _wheat(2), _wheat(3)],
		"carrot": [_carrot(0), _carrot(1), _carrot(2), _carrot(3)],
		"berry_bush": [_berry_crop(0), _berry_crop(1), _berry_crop(2), _berry_crop(3)],
		"pumpkin": [_pumpkin(0), _pumpkin(1), _pumpkin(2), _pumpkin(3)],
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
	cv.px(x, y, c("LEAF_LO"))
	cv.px(x, y - 1, c("LEAF"))
	cv.px(x - 1, y - 2, c("LEAF_HI"))
	cv.px(x + 1, y - 2, c("LEAF_HI"))


func _wheat(stage: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	match stage:
		0:
			_sprout(cv, 5, 12)
			_sprout(cv, 10, 13)
		1:
			for x: int in [4, 6, 8, 10, 12]:
				cv.line(x, 13, x + (1 if x > 8 else (-1 if x < 8 else 0)), 9, c("LEAF"))
				cv.px(x, 13, c("LEAF_LO"))
			cv.px(5, 9, c("LEAF_HI"))
			cv.px(8, 9, c("LEAF_HI"))
		2:
			for x: int in [3, 5, 7, 9, 11, 13]:
				var top: int = 5 + (x % 3)
				cv.line(x, 13, x + (1 if x > 8 else -1), top, c("LEAF_LO" if x % 4 == 1 else "LEAF"))
				cv.px(x + (1 if x > 8 else -1), top, c("LEAF_HI"))
		3:
			for x: int in [3, 5, 7, 9, 11, 13]:
				var top2: int = 6 + (x % 3)
				var lean: int = 1 if x > 8 else -1
				cv.line(x, 13, x + lean, top2, c("OLIVE"))
				# Grain head: 2 px wide, 4 px tall, lit on the left.
				var hx: int = x + lean - (1 if lean < 0 else 0)
				cv.box(hx, top2 - 4, hx + 1, top2 - 1, c("AMBER"))
				cv.vline(hx, top2 - 4, top2 - 2, c("GOLD"))
				cv.px(hx + 1, top2 - 1, c("ORANGE"))
	return cv


func _carrot(stage: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	match stage:
		0:
			_sprout(cv, 8, 13)
		1:
			cv.line(8, 13, 6, 9, c("LEAF"))
			cv.line(8, 13, 10, 9, c("LEAF"))
			cv.line(8, 13, 8, 8, c("LEAF_HI"))
			cv.px(5, 8, c("LEAF_HI"))
			cv.px(11, 8, c("LEAF_LO"))
		2:
			_carrot_leaves(cv, 0)
		3:
			_carrot_leaves(cv, 1)
			cv.box(6, 12, 9, 14, c("ORANGE"))
			cv.hline(6, 9, 14, c("COPPER"))
			cv.px(9, 13, c("COPPER"))
			cv.px(6, 12, c("AMBER"))
			cv.px(7, 12, c("AMBER"))
	return cv


func _carrot_leaves(cv: Canvas, up: int) -> void:
	var tips: Array[Vector2i] = [Vector2i(3, 6), Vector2i(6, 3), Vector2i(9, 3), Vector2i(12, 5), Vector2i(13, 9), Vector2i(2, 10)]
	for i: int in range(tips.size()):
		var t: Vector2i = tips[i] - Vector2i(0, up)
		cv.line(7 + (i % 2), 12 - up, t.x, t.y, c("LEAF" if i % 2 == 0 else "LEAF_LO"))
		cv.px(t.x, t.y, c("LEAF_HI"))
		cv.px(t.x + (1 if t.x < 8 else -1), t.y, c("LEAF_HI"))


## Berry crop: sprout, then leaf clumps (bush recipe).
func _berry_crop(stage: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	match stage:
		0:
			_sprout(cv, 8, 13)
			cv.px(7, 12, c("LEAF"))
		1:
			cv.vline(8, 12, 13, c("WOOD_LO"))
			_leaf_clumps(cv, [Vector3(8.0, 9.5, 3.2)])
		2:
			cv.vline(8, 12, 13, c("WOOD_LO"))
			_leaf_clumps(cv, [Vector3(6.0, 9.0, 3.2), Vector3(10.0, 9.0, 3.2), Vector3(8.0, 7.0, 3.5)])
			for f: Vector2i in [Vector2i(5, 8), Vector2i(10, 9), Vector2i(8, 6)]:
				cv.px(f.x, f.y, c("WHITE"))
		3:
			cv.vline(8, 13, 14, c("WOOD_LO"))
			_leaf_clumps(cv, [Vector3(5.0, 9.5, 3.8), Vector3(11.0, 9.5, 3.8), Vector3(8.0, 6.5, 4.2), Vector3(8.0, 10.5, 3.6)])
			for s: Vector2i in [Vector2i(4, 9), Vector2i(8, 5), Vector2i(11, 8), Vector2i(7, 11)]:
				cv.box(s.x, s.y, s.x + 1, s.y + 1, c("BERRY"))
				cv.px(s.x, s.y, c("WHITE"))
	return cv


## Pumpkin vine: sprout, a leafy vine, a bigger one in flower with a small green fruit, and
## the ripe orange pumpkin filling most of the tile.
func _pumpkin(stage: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	match stage:
		0:
			_sprout(cv, 6, 13)
			_sprout(cv, 10, 13)
		1:
			cv.line(4, 13, 12, 12, c("LEAF_LO"))
			_vine_leaf(cv, 3, 9)
			_vine_leaf(cv, 8, 8)
			cv.px(13, 11, c("LEAF_HI"))
		2:
			cv.line(2, 13, 13, 13, c("LEAF_LO"))
			_vine_leaf(cv, 1, 8)
			_vine_leaf(cv, 6, 5)
			_vine_leaf(cv, 10, 8)
			lump(cv, 6.5, 12.0, 2.6, 2.2, "LEAF_LO", "OLIVE", "LIME")
			# A yellow blossom.
			cv.stamp(PackedStringArray([".y.", "yoy", ".y."]), 11, 4, legend({"y": "GOLD", "o": "ORANGE"}))
		3:
			_vine_leaf(cv, 0, 4)
			_vine_leaf(cv, 11, 3)
			big_pumpkin(cv, 8.0, 9.8, 6.6, 4.8)
	return cv


## Broad vine leaf, 5x5, its top-left at (x, y).
func _vine_leaf(cv: Canvas, x: int, y: int) -> void:
	cv.stamp(PackedStringArray([".HLL.", "HLLLD", "LLDLD", ".LDD.", "..D.."]), x, y,
			legend({"H": "LEAF_HI", "L": "LEAF", "D": "LEAF_LO"}))
