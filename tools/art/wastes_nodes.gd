extends "res://tools/art/nodes.gd"
## Things that stand in the Ember Wastes (SPEC 11.6, 11.7): charred tree, obsidian rock,
## sulfur vent, fire flower, cactus, meteor rock, each with its used-up look; the four tree
## stumps; the dragon's nest. Same rules as nodes.gd: INK outline, light from the top-left,
## baked shadow, bottom-centre on the tile.

const VENT_FRAMES: int = 4
const GLOW_FRAMES: int = 4
## Stumps: wood lo, mid, hi, cut face, rings, what lies on top ("" nothing, "snow", "ember").
const STUMPS: Dictionary[String, PackedStringArray] = {
	"stump_oak": ["WOOD_LO", "WOOD", "WOOD_HI", "WOOD_PALE", "WOOD_HI", ""],
	"stump_pine": ["UMBER", "WOOD_LO", "WOOD", "TAN", "WOOD", "resin"],
	"stump_snowy_pine": ["UMBER", "WOOD_LO", "WOOD", "TAN", "WOOD", "snow"],
	"stump_charred": ["ASH_LO", "ASH", "ASH_HI", "CINDER", "ASH_LO", "ember"],
}


func build() -> void:
	var tree: Canvas = _trim_top(_charred_tree())
	add_png("nodes/charred_tree.png", tree, {"purpose": "burnt tree of the Ember Wastes (chop with axe): wood, coal; bottom-centre on its tile", "cell": [tree.w, tree.h], "anchor": [tree.w / 2, tree.h - 1]})
	add_png("nodes/obsidian_rock.png", _obsidian_rock(false), _node_meta("obsidian rock (pickaxe tier frost): obsidian"))
	add_png("nodes/obsidian_rock_picked.png", _obsidian_rock(true), _node_meta("splinters left of an obsidian rock (only if it regrows in place)"))
	var vent: Array[Canvas] = []
	for f: int in range(VENT_FRAMES):
		vent.append(_sulfur_vent(true, f))
	add_png("nodes/sulfur_vent.png", vent[1], {"purpose": "sulfur vent with yellow crust and steam: sulfur; 16x24, the bottom 16x16 is its tile (still picture; sulfur_vent_steam moves)", "cell": [16, 24], "anchor": [8, 23]})
	add_png("nodes/sulfur_vent_steam.png", strip(vent), _loop_meta("the sulfur vent with drifting steam (loop), in place of sulfur_vent.png where nodes can move", Vector2i(16, 24), VENT_FRAMES, "steam"))
	add_png("nodes/sulfur_vent_picked.png", _sulfur_vent(false, 0), _node_meta("sulfur vent after its crust was taken (crust regrows)"))
	add_png("nodes/fire_flower.png", _fire_flower(true), _node_meta("fire flower (gather by hand): fire petals"))
	add_png("nodes/fire_flower_picked.png", _fire_flower(false), _node_meta("fire flower after picking (blooms again)"))
	add_png("nodes/cactus.png", _cactus(true), {"purpose": "cactus on sand with red fruit (gather): cactus fruit; 16x24, bottom-centre on its tile", "cell": [16, 24], "anchor": [8, 23]})
	add_png("nodes/cactus_picked.png", _cactus(false), {"purpose": "cactus after picking (fruit regrows)", "cell": [16, 24], "anchor": [8, 23]})
	var meteor: Array[Canvas] = []
	for f: int in range(GLOW_FRAMES):
		meteor.append(_meteor_rock(f))
	add_png("nodes/meteor_rock.png", meteor[1], _node_meta("meteor in its small crater, glowing cracks (pickaxe tier iron+): star shards (still picture; meteor_rock_glow moves)"))
	add_png("nodes/meteor_rock_glow.png", strip(meteor), _loop_meta("the meteor rock with pulsing cracks (loop), in place of meteor_rock.png where nodes can move", Vector2i(16, 16), GLOW_FRAMES, "glow"))
	add_png("nodes/meteor_rock_picked.png", _meteor_hole(), _node_meta("empty crater after a meteor was mined"))
	for id: String in STUMPS:
		add_png("nodes/%s.png" % id, _tree_stump(STUMPS[id]), _node_meta("%s: what a felled tree leaves; chop it with an axe" % id))
	add_png("structures/dragon_nest.png", _dragon_nest(), {"purpose": "the dragon's nest, its lair (2x2 tiles)", "cell": [32, 32], "frames": 1, "anchor": [16, 31], "footprint_tiles": [2, 2], "footprint_offset_tiles": [0, 0]})


func _loop_meta(purpose: String, cell: Vector2i, frames: int, frame_name: String) -> Dictionary:
	var names: Array[String] = []
	for f: int in range(frames):
		names.append("%s_%d" % [frame_name, f])
	return {"purpose": purpose, "cell": [cell.x, cell.y], "anchor": [cell.x / 2, cell.y - 1], "frames": frames, "frame_names": names}


## Branch from `a` to `b`, `w0` px thick at its root and `w1` at its tip, lit on the left.
func _branch(cv: Canvas, a: Vector2, b: Vector2, w0: float, w1: float) -> void:
	var side: Vector2 = (b - a).orthogonal().normalized()
	if side.x > 0.0:
		side = -side
	poly(cv, PackedVector2Array([a + side * w0 * 0.5, b + side * w1 * 0.5, b - side * w1 * 0.5, a - side * w0 * 0.5]), c("ASH"))
	poly(cv, PackedVector2Array([a, b, b - side * w1 * 0.5, a - side * w0 * 0.5]), c("ASH_LO"))


func _charred_tree() -> Canvas:
	var cv: Canvas = canvas(32, 48)
	# Far branches, then the trunk and the near ones.
	_branch(cv, Vector2(17, 25), Vector2(25.5, 13), 4.4, 2.2)
	_branch(cv, Vector2(23, 16.5), Vector2(29.5, 17.5), 2.4, 1.6)
	_branch(cv, Vector2(25, 14), Vector2(24, 7), 2.4, 1.6)
	_branch(cv, Vector2(15, 28), Vector2(7, 18), 4.0, 2.2)
	_branch(cv, Vector2(9, 20), Vector2(2.5, 20.5), 2.2, 1.6)
	_branch(cv, Vector2(7.5, 18.5), Vector2(8, 11), 2.4, 1.6)
	_branch(cv, Vector2(16, 27), Vector2(15.5, 8), 5.0, 2.0)
	_branch(cv, Vector2(15.5, 12), Vector2(19, 5), 2.2, 1.4)
	poly(cv, PackedVector2Array([Vector2(13.6, 24), Vector2(18.4, 24), Vector2(19.4, 45), Vector2(12.6, 45)]), c("ASH"))
	poly(cv, PackedVector2Array([Vector2(16.6, 24), Vector2(18.4, 24), Vector2(19.4, 45), Vector2(17.0, 45)]), c("ASH_LO"))
	cv.line(13, 43, 14, 25, c("ASH_HI"))
	cv.line(14, 24, 14, 13, c("ASH_HI"))
	cv.line(12, 24, 8, 19, c("ASH_HI"))
	# Roots.
	cv.hline(10, 12, 44, c("ASH"))
	cv.hline(19, 21, 44, c("ASH_LO"))
	cv.px(11, 43, c("ASH_HI"))
	# Fire still glows in the cracks of the bark.
	for p: Vector2i in [Vector2i(15, 41), Vector2i(16, 40), Vector2i(16, 39), Vector2i(15, 38), Vector2i(15, 33), Vector2i(16, 32), Vector2i(16, 31), Vector2i(17, 30)]:
		cv.px(p.x, p.y, c("EMBER"))
	for p2: Vector2i in [Vector2i(16, 39), Vector2i(16, 32)]:
		cv.px(p2.x, p2.y, c("EMBER_HI"))
	for p3: Vector2i in [Vector2i(17, 40), Vector2i(17, 33), Vector2i(15, 20), Vector2i(20, 21), Vector2i(11, 23)]:
		cv.px(p3.x, p3.y, c("EMBER_LO"))
	cv.outline(c("INK"))
	# Glowing twig ends.
	for t: Vector2i in [Vector2i(2, 20), Vector2i(8, 11), Vector2i(19, 5), Vector2i(29, 17), Vector2i(24, 7)]:
		cv.px(t.x, t.y, c("EMBER"))
	shadow(cv, 16.0, 45.0, 9.0, 2.5)
	return cv


func _obsidian_rock(picked: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	if not picked:
		# Tall glassy splinters: a light and a dark facet each.
		_shard(cv, Vector2(9.0, 12.0), Vector2(14.0, 12.0), Vector2(13.6, 3.5), "PURPLE_LO", "ASH_LO")
		_shard(cv, Vector2(1.8, 12.0), Vector2(6.0, 12.0), Vector2(2.6, 5.0), "PURPLE", "PURPLE_LO")
		_shard(cv, Vector2(4.0, 13.0), Vector2(10.8, 13.0), Vector2(7.6, 0.6), "PURPLE", "PURPLE_LO")
	lump(cv, 8.0, 12.0, 6.6, 2.4, "ASH_LO", "PURPLE_LO", "PURPLE")
	_shard(cv, Vector2(9.0, 14.0), Vector2(13.4, 14.0), Vector2(11.6, 8.0 if not picked else 10.0), "PURPLE", "ASH_LO")
	_shard(cv, Vector2(2.0, 14.0), Vector2(6.4, 14.0), Vector2(4.4, 9.5 if not picked else 10.5), "PURPLE", "PURPLE_LO")
	if not picked:
		cv.line(7, 3, 6, 9, c("STAR_HI"))
		cv.px(7, 4, c("WHITE"))
		cv.px(7, 5, c("WHITE"))
		cv.px(3, 7, c("STAR_HI"))
		cv.px(3, 8, c("STAR_HI"))
		cv.px(12, 6, c("PURPLE"))
		cv.px(12, 7, c("PURPLE"))
		cv.px(11, 10, c("WHITE"))
	cv.px(4, 11, c("STAR_HI"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 14.0, 7.5, 2.0)
	return cv


## Low cone with a hot hole and a crust of sulfur; the steam climbs through the frames.
func _sulfur_vent(full: bool, frame: int) -> Canvas:
	var h: int = 24 if full else 16
	var by: int = h - 16
	var cv: Canvas = canvas(16, h)
	poly(cv, PackedVector2Array([Vector2(1.2, by + 14), Vector2(4.4, by + 7.5), Vector2(11.6, by + 7.5), Vector2(14.8, by + 14)]), c("ASH"))
	poly(cv, PackedVector2Array([Vector2(9.0, by + 14), Vector2(9.5, by + 8), Vector2(11.6, by + 7.5), Vector2(14.8, by + 14)]), c("ASH_LO"))
	cv.line(2, by + 13, 4, by + 9, c("ASH_HI"))
	if full:
		# Yellow crust running down from the rim.
		cv.stamp(PackedStringArray([
			"..yyyyyyyy..",
			".yyyyyyygggo",
			".wyygygyggoo",
			".yy.gy.ygo.o",
			"yy...g..go..",
			"g....o...o..",
		]), 2, by + 7, legend({"y": "GOLD", "g": "AMBER", "o": "AMBER_LO", "w": "EMBER_PALE"}))
	cv.ellipse(8.0, float(by) + 7.8, 3.4, 1.6, c("INK"))
	cv.hline(6, 9, by + 8, c("EMBER"))
	cv.px(7, by + 8, c("EMBER_HI"))
	if full:
		# Loose lumps of sulfur at the foot.
		cv.box(1, by + 12, 2, by + 13, c("GOLD"))
		cv.px(2, by + 13, c("AMBER"))
		cv.px(13, by + 13, c("GOLD"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, float(by) + 14.0, 7.5, 2.0)
	if full:
		# Three puffs a third of the way apart: they swell, drift and break up, behind the cone.
		for i: int in range(3):
			var t: float = fposmod((float(frame) / float(VENT_FRAMES) + float(i)) / 3.0, 1.0)
			var at: Vector2 = Vector2(8.0 + 2.4 * sin(t * 4.2 + 0.3), 14.5 - t * 12.0)
			var puffs: Array[Vector3] = [Vector3(at.x, at.y, 1.3 + 1.6 * t)]
			if t > 0.3:
				puffs.append(Vector3(at.x + 2.0, at.y + 1.4, 1.0 + 0.8 * t))
			if t > 0.75:
				puffs = [Vector3(at.x - 1.6, at.y, 1.2), Vector3(at.x + 1.8, at.y + 1.4, 1.0)]
			for shade: bool in [true, false]:
				var col: Color = c("OLIVE" if shade else "SAND_HI")
				col.a = 0.9 - 0.35 * t
				for p: Vector3 in puffs:
					for y: int in range(cv.h):
						for x: int in range(cv.w):
							var off: float = 0.0 if shade else 0.8
							if Canvas.in_ellipse(x, y, p.x - off, p.y - off, p.z, p.z) and Canvas.in_ellipse(x, y, p.x, p.y, p.z, p.z) and cv.get_c(x, y).a < 1.0:
								cv.px(x, y, col)
	return cv


func _fire_flower(bloom: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Two dark leaves and a stem.
	cv.stamp(PackedStringArray([
		"......s......",
		"L.....s....L.",
		"lLL...s..LLd.",
		".lLL..s.LLd..",
		"..lLLLsLLd...",
		"....lLsLd....",
		".....ddd.....",
	]), 2, 8, legend({"s": "LEAF_LO", "L": "PINE", "l": "PINE_HI", "d": "PINE_LO"}))
	if bloom:
		# A flame of petals: red outside, white-hot heart.
		cv.stamp(PackedStringArray([
			"......r.....",
			".r....rr..r.",
			".rr..roor.rr",
			".ror.roorror",
			"rroorooooror",
			"roohohhooohr",
			"roohhhphhohr",
			".rohhpwphhor",
			".rrohhphhor.",
			"..rrohhhrr..",
			"....rrrr....",
		]), 2, 0, legend({"r": "EMBER_LO", "o": "EMBER", "h": "EMBER_HI", "p": "EMBER_PALE", "w": "WHITE"}))
	else:
		cv.box(7, 7, 8, 8, c("LEAF_LO"))
		cv.px(7, 7, c("EMBER_LO"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 14.5, 5.5, 1.5)
	return cv


func _cactus(fruit: bool) -> Canvas:
	var cv: Canvas = canvas(16, 24)
	# Arms first, the body over their roots.
	for arm: Array in [[1, 8, 14], [12, 6, 12]]:
		var x: int = arm[0]
		var top: int = arm[1]
		var root: int = arm[2]
		cv.box(x, top + 1, x + 2, root + 1, c("LEAF"))
		cv.px(x + 1, top, c("LEAF"))
		cv.vline(x, top + 1, root, c("LEAF_HI"))
		cv.vline(x + 2, top + 1, root - 1, c("LEAF_LO"))
		cv.box(x + 1 if x < 6 else 9, root, 6 if x < 6 else x + 1, root + 1, c("LEAF"))
		cv.hline(x + 1 if x < 6 else 9, 6 if x < 6 else x + 2, root + 2, c("LEAF_LO"))
	cv.box(6, 4, 10, 21, c("LEAF"))
	cv.box(7, 3, 9, 3, c("LEAF"))
	cv.vline(6, 5, 21, c("LEAF_HI"))
	cv.px(7, 4, c("LEAF_HI"))
	cv.box(10, 5, 10, 21, c("LEAF_LO"))
	cv.vline(8, 5, 21, c("LEAF_LO"))
	# Spines.
	for s: Vector2i in [Vector2i(7, 8), Vector2i(9, 6), Vector2i(9, 11), Vector2i(7, 14), Vector2i(9, 17), Vector2i(2, 11), Vector2i(13, 9), Vector2i(7, 19)]:
		cv.px(s.x, s.y, c("SAND_HI"))
	if fruit:
		for f: Vector2i in [Vector2i(1, 6), Vector2i(13, 4), Vector2i(11, 9)]:
			cv.box(f.x, f.y, f.x + 1, f.y + 1, c("BERRY"))
			cv.px(f.x, f.y, c("WHITE"))
			cv.px(f.x + 1, f.y + 1, c("RED_LO"))
		cv.stamp(PackedStringArray([".p.p.", "ppgpp", ".pPp."]), 6, 1, legend({"p": "PINK", "P": "PINK_LO", "g": "GOLD"}))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 22.0, 6.5, 2.0)
	return cv


## The crater of a meteor: a rim of thrown-up ash round a dark hollow.
func _crater(cv: Canvas) -> void:
	cv.ellipse(8.0, 11.5, 7.6, 3.9, c("CINDER_HI"))
	cv.ellipse(8.4, 11.9, 7.0, 3.5, c("ASH"))
	cv.ellipse(8.0, 11.4, 5.8, 2.6, c("ASH_LO"))


func _meteor_rock(frame: int) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	_crater(cv)
	cv.outline(c("INK"))
	var glow: int = [0, 1, 2, 1][frame]
	var rock: Canvas = canvas(16, 16)
	lump(rock, 9.8, 7.6, 4.2, 4.2, "ASH_LO", "PURPLE_LO", "PURPLE_LO")
	lump(rock, 6.4, 6.4, 4.4, 4.6, "ASH_LO", "PURPLE_LO", "STONE_LO")
	lump(rock, 7.6, 9.4, 5.0, 2.8, "ASH_LO", "PURPLE_LO", "PURPLE_LO")
	# Light breaks out of the cracks.
	rock.stamp(PackedStringArray([
		".....q....",
		"....qp....",
		".q...p..q.",
		"..qppwp.p.",
		"...p.pwwp.",
		"..qp...pq.",
		"..p.q...p.",
		"..q.......",
	]), 3, 3, legend({"q": ["STAR_LO", "STAR", "STAR"][glow], "p": ["STAR", "STAR", "STAR_HI"][glow], "w": ["STAR_HI", "WHITE", "WHITE"][glow]}))
	rock.px(4, 4, c("STONE_HI"))
	rock.px(5, 3, c("STONE_HI"))
	rock.outline(c("INK"))
	cv.blit_image(rock.img, 0, 0)
	# Sparks around it.
	var sparks: Array[Array] = [[Vector2i(2, 5), Vector2i(13, 2)], [Vector2i(2, 4), Vector2i(14, 6)], [Vector2i(3, 2), Vector2i(14, 5)], [Vector2i(12, 1), Vector2i(1, 7)]]
	for p: Vector2i in sparks[frame]:
		if not cv.solid(p.x, p.y):
			cv.px(p.x, p.y, c("STAR_HI"))
	shadow(cv, 8.0, 13.6, 7.8, 2.2)
	return cv


func _meteor_hole() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	_crater(cv)
	cv.px(6, 11, c("STAR_LO"))
	cv.px(9, 12, c("STAR"))
	cv.px(10, 11, c("STAR_LO"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 13.6, 7.8, 2.2)
	return cv


## A sawn stump, big enough to invite the axe: a wide cut face with rings and a wedge
## notch, thick bark, roots gripping the ground.
func _tree_stump(look: PackedStringArray) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var wood: Dictionary[String, Color] = legend({"d": look[0], "m": look[1], "h": look[2], "f": look[3], "r": look[4]})
	cv.stamp(PackedStringArray([
		"...ffffffff...",
		".ffrrrrrrrfff.",
		".frfffffffrff.",
		".frffrrffrffm.",
		".hffrrrrrffdm.",
		".hhffffffmddd.",
		".hmmmhmmdmmdd.",
		".hmdmhmmdmmdd.",
		"hhmdmmmdmmmddd",
		"hmmmmhmmmddmdd",
		"hm.hmm..mmd.dd",
	]), 1, 3, wood)
	match look[5]:
		"resin":
			cv.px(4, 9, c("GOLD"))
			cv.px(4, 10, c("AMBER"))
			cv.px(10, 10, c("AMBER"))
		"snow":
			cv.stamp(PackedStringArray([
				"....wwwwSS....",
				"..wwwwSSSSSS..",
				"..wSSSSSSs....",
				"...sSs........",
			]), 1, 2, legend({"w": "WHITE", "S": "SNOW", "s": "SNOW_LO"}))
			cv.stamp(PackedStringArray(["wSS", ".ss"]), 0, 12, legend({"w": "WHITE", "S": "SNOW", "s": "SNOW_LO"}))
			cv.stamp(PackedStringArray(["wSS"]), 11, 13, legend({"w": "WHITE", "S": "SNOW"}))
		"ember":
			for p: Vector2i in [Vector2i(6, 6), Vector2i(7, 7), Vector2i(8, 7), Vector2i(4, 11), Vector2i(10, 10)]:
				cv.px(p.x, p.y, c("EMBER"))
			cv.px(7, 6, c("EMBER_HI"))
			cv.px(4, 10, c("EMBER_HI"))
	cv.outline(c("INK"))
	shadow(cv, 8.0, 13.8, 7.8, 2.0)
	return cv


# --- The dragon's nest ---------------------------------------------------------------

## A curved fang of black rock from its root to its tip, lit on its left edge.
func _fang(cv: Canvas, pts: PackedVector2Array, w0: float) -> void:
	var fang: Canvas = canvas(32, 32)
	for i: int in range(24):
		var t: float = float(i) / 23.0
		var p: Vector2 = pts[0].bezier_interpolate(pts[1], pts[1], pts[2], t)
		var r: float = maxf(w0 * (1.0 - t), 0.6)
		fang.ellipse(p.x, p.y, r, r, c("ASH_LO"))
	for i: int in range(24):
		var t: float = float(i) / 23.0
		var p: Vector2 = pts[0].bezier_interpolate(pts[1], pts[1], pts[2], t)
		var r: float = maxf(w0 * (1.0 - t), 0.6)
		fang.ellipse(p.x - r * 0.35, p.y - r * 0.2, r * 0.7, r * 0.8, c("ASH"))
	for i: int in range(24):
		var t: float = float(i) / 23.0
		var p: Vector2 = pts[0].bezier_interpolate(pts[1], pts[1], pts[2], t)
		if i > 5:
			fang.px(floori(p.x - maxf(w0 * (1.0 - t), 0.6) * 0.8), floori(p.y), c("CINDER_HI"))
	fang.outline(c("INK"))
	cv.blit_image(fang.img, 0, 0)


func _dragon_nest() -> Canvas:
	var cv: Canvas = canvas(32, 32)
	# Fangs of rock stand round the hollow; the back ones first.
	_fang(cv, PackedVector2Array([Vector2(10, 14), Vector2(8, 7), Vector2(11, 3)]), 2.6)
	_fang(cv, PackedVector2Array([Vector2(22, 14), Vector2(24, 7), Vector2(21, 3)]), 2.6)
	_fang(cv, PackedVector2Array([Vector2(4.5, 20), Vector2(0.5, 11), Vector2(5, 5.5)]), 3.2)
	_fang(cv, PackedVector2Array([Vector2(27.5, 20), Vector2(31.5, 11), Vector2(27, 5.5)]), 3.2)
	# The bowl: basalt rim, fire inside.
	var bowl: Canvas = canvas(32, 32)
	lump(bowl, 16.0, 20.5, 14.6, 9.6, "ASH_LO", "ASH", "ASH_HI")
	bowl.ellipse(16.0, 16.8, 11.2, 5.4, c("INK"))
	bowl.ellipse(16.0, 17.4, 10.4, 4.7, c("EMBER_DEEP"))
	bowl.ellipse(16.0, 18.2, 9.4, 3.8, c("EMBER_LO"))
	bowl.ellipse(16.0, 19.0, 7.6, 2.8, c("EMBER"))
	bowl.ellipse(16.0, 19.6, 5.0, 1.8, c("EMBER_HI"))
	bowl.outline(c("INK"))
	cv.blit_image(bowl.img, 0, 0)
	# Treasure and an egg on the embers.
	var hoard: Canvas = canvas(32, 32)
	lump(hoard, 11.0, 19.5, 3.6, 2.2, "AMBER", "GOLD", "EMBER_PALE")
	lump(hoard, 21.0, 19.8, 3.2, 2.0, "AMBER", "GOLD", "EMBER_PALE")
	hoard.px(9, 20, c("AMBER_LO"))
	hoard.px(12, 20, c("AMBER_LO"))
	hoard.px(20, 20, c("AMBER_LO"))
	lump(hoard, 16.0, 16.6, 3.4, 4.3, "EMBER_LO", "EMBER", "EMBER_HI")
	hoard.px(17, 15, c("EMBER_LO"))
	hoard.px(15, 18, c("EMBER_LO"))
	hoard.px(18, 18, c("EMBER_DEEP"))
	hoard.outline(c("INK"))
	cv.blit_image(hoard.img, 0, 0)
	# The front of the bowl covers their feet: stones and glowing joints.
	for y: int in range(21, 32):
		for x: int in range(32):
			if bowl.solid(x, y) and not Canvas.in_ellipse(x, y, 16.0, 17.0, 11.6, 5.6):
				cv.px(x, y, bowl.get_c(x, y))
	for s: Array in [[7.0, 24.5, 4.2, 3.4], [25.0, 24.5, 4.0, 3.4], [12.6, 27.0, 4.0, 2.8], [20.0, 27.0, 4.2, 2.9]]:
		var stone: Canvas = canvas(32, 32)
		lump(stone, s[0], s[1], s[2], s[3], "ASH_LO", "ASH", "ASH_HI")
		stone.outline(c("INK"))
		cv.blit_image(stone.img, 0, 0)
	for g: Vector2i in [Vector2i(16, 25), Vector2i(16, 26), Vector2i(10, 24), Vector2i(22, 24), Vector2i(4, 27), Vector2i(28, 27)]:
		cv.px(g.x, g.y, c("EMBER"))
	cv.px(16, 25, c("EMBER_HI"))
	# A horned skull leans against it.
	cv.stamp(PackedStringArray(["w....w", "bwwwwb", ".wkwk.", ".bwwb.", "..bb.."]), 2, 25, legend({"w": "CREAM", "b": "TAN", "k": "INK"}))
	cv.outline(c("INK"))
	shadow(cv, 16.0, 30.0, 15.5, 2.0)
	return cv
