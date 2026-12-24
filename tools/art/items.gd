extends "res://tools/art/art_module.gd"
## Item icons: 16x16 each, packed in items/items.png with items.json (name -> coords).
## Tools and weapons are drawn diagonally (handle bottom-left, head top-right); every
## icon gets the 1 px INK outline, so shapes keep a 1 px margin inside the cell. Lit
## from the top-left with clean 3-tone bands (lump()), bright accent colours.

const StructureArt := preload("res://tools/art/structures.gd")

const ItemsMore := preload("res://tools/art/items_more.gd")
const COLS: int = 8
const CLEAR_PX: Color = Color(0, 0, 0, 0)


const SWORD: PackedStringArray = [
	"................",
	".............ab.",
	"............abc.",
	"...........abc..",
	"..........abc...",
	".........abc....",
	"........abc.....",
	".......abc......",
	"......abc.......",
	"..g..abc........",
	"...gabc.........",
	"....gg..........",
	"...de.g.........",
	"..de............",
	".pp.............",
	"................",
]

## Broader than the metal swords, with a barbed edge of ice.
const FROST_SWORD: PackedStringArray = [
	"................",
	"............aab.",
	"...........aabb.",
	"..........aabbc.",
	"......a..aabbc..",
	"......aaaabbc...",
	".......aabbc....",
	"......aabbccc...",
	"...a.aabbc.c....",
	"..gaaabbc.......",
	"...gabbc........",
	"....ggc.........",
	"...de.gg........",
	"..de............",
	".pp.............",
	"................",
]

const AXE: PackedStringArray = [
	"................",
	"....aa..........",
	"...abbb....de...",
	"..abbbbc..de....",
	"..abbbbbcde.....",
	"...abbbcde......",
	"....abcde.......",
	".....cde........",
	".....de.........",
	"....de..........",
	"...de...........",
	"..de............",
	".de.............",
	"................",
	"................",
	"................",
]

const PICKAXE: PackedStringArray = [
	"................",
	"......aabbb.....",
	"....aab...bbc...",
	"...ab.....dcbc..",
	"..ab.....de..cc.",
	"..a.....de....c.",
	"..a....de.......",
	"......de........",
	".....de.........",
	"....de..........",
	"...de...........",
	"..de............",
	".de.............",
	"................",
	"................",
	"................",
]

const HOE: PackedStringArray = [
	"................",
	"...........dee..",
	"..........deabc.",
	".........de.abc.",
	"........de..abc.",
	".......de...bc..",
	"......de........",
	".....de.........",
	"....de..........",
	"...de...........",
	"..de............",
	".de.............",
	"................",
	"................",
	"................",
	"................",
]

const HAMMER: PackedStringArray = [
	"................",
	".........a......",
	"........abb.....",
	".......abbbb....",
	"......abbbbbc...",
	".......bbbbcc...",
	"........bdcc....",
	".......de.c.....",
	"......de........",
	".....de.........",
	"....de..........",
	"...de...........",
	"..de............",
	".de.............",
	"................",
	"................",
]

const SPEAR: PackedStringArray = [
	"................",
	"..............a.",
	"............aab.",
	"...........aabc.",
	"..........abbc..",
	"...........cc...",
	"..........rr....",
	".........de.....",
	"........de......",
	".......de.......",
	"......de........",
	".....de.........",
	"....de..........",
	"...de...........",
	"..de............",
	"................",
]

const GOBLIN_SPEAR: PackedStringArray = [
	"................",
	".............a..",
	"............abb.",
	"...........abbc.",
	"..........abbc..",
	"...........bc...",
	"..........rr....",
	".........err....",
	"........de.r....",
	".......de.......",
	"......de........",
	".....de.........",
	"....de..........",
	"...de...........",
	"..de............",
	"................",
]

const ARROW: PackedStringArray = [
	"................",
	"............aa..",
	"...........abbc.",
	"............bc..",
	"..........d.c...",
	".........d......",
	"........d.......",
	".......d........",
	"......d.........",
	".....d..........",
	"..f.d...........",
	"..ff............",
	".fwf............",
	"..w.............",
	"................",
	"................",
]

const TORCH: PackedStringArray = [
	"................",
	"...........r....",
	"..........rar...",
	".........raga...",
	".........agwgr..",
	".........rggar..",
	"..........tta...",
	".........tts....",
	"........de......",
	".......de.......",
	"......de........",
	".....de.........",
	"....de..........",
	"...de...........",
	"................",
	"................",
]


func build() -> void:
	var st: StructureArt = StructureArt.new(pal)
	var icons: Array[Array] = [
		["wood", _wood()],
		["stone", _rock(PackedStringArray())],
		["fiber", _fiber()],
		["berries", _berries()],
		["clay", _clay()],
		["coal", _coal()],
		["copper_ore", _rock(PackedStringArray(["GOLD", "AMBER", "COPPER", "WOOD_LO"]))],
		["iron_ore", _rock(PackedStringArray(["WHITE", "STEEL", "STEEL", "INK"]))],
		["copper_bar", _ingot(["AMBER", "COPPER", "WOOD_LO"])],
		["iron_bar", _ingot(["WHITE", "STEEL", "STONE"])],
		["raw_meat", _raw_meat()],
		["cooked_meat", _cooked_meat()],
		["wheat", _wheat()],
		["carrot", _carrot()],
		["bread", _bread()],
		["wheat_seeds", _seed_packet("wheat")],
		["carrot_seeds", _seed_packet("carrot")],
		["berry_seeds", _seed_packet("berry")],
		["bandage", _bandage()],
		["health_potion", _potion()],
		["arrow", _ascii(ARROW, {"a": "STONE_HI", "b": "STONE", "c": "STONE_LO", "d": "WOOD", "f": "RED", "w": "WHITE"})],
		["bow", _bow()],
	]
	for tier: String in ["wooden", "stone", "copper", "iron"]:
		icons.append(["%s_sword" % tier, _tiered(SWORD, tier, {"g": _guard(tier), "p": _guard(tier)})])
	icons.append(["spear", _ascii(SPEAR, {"a": "STONE_HI", "b": "STONE", "c": "STONE_LO", "r": "TAN", "d": "WOOD", "e": "WOOD_LO"})])
	for tier2: String in ["wooden", "stone", "copper", "iron"]:
		icons.append(["%s_axe" % tier2, _tiered(AXE, tier2, {})])
	for tier3: String in ["wooden", "stone", "copper", "iron"]:
		icons.append(["%s_pickaxe" % tier3, _tiered(PICKAXE, tier3, {})])
	icons.append_array([
		["hoe", _tiered(HOE, "stone", {})],
		["watering_can_empty", _watering_can(false)],
		["watering_can_full", _watering_can(true)],
		["hammer", _tiered(HAMMER, "iron", {})],
		["wooden_shield", _wooden_shield()],
		["iron_shield", _iron_shield()],
		["leather_armor", _armor(["WOOD_HI", "WOOD", "WOOD_LO"], false)],
		["iron_armor", _armor(["WHITE", "STEEL", "STONE"], true)],
		["torch", _ascii(TORCH, {"r": "ORANGE", "a": "AMBER", "g": "GOLD", "w": "WHITE", "t": "TAN", "s": "SAND_LO", "d": "WOOD", "e": "WOOD_LO"})],
		["slime_gel", _slime_gel()],
		["wolf_pelt", _wolf_pelt()],
		["bone", _bone()],
		["goblin_spear", _ascii(GOBLIN_SPEAR, {"a": "STONE", "b": "STONE_LO", "c": "STONE_LO", "r": "RED", "d": "WOOD_LO", "e": "UMBER"})],
		["troll_tusk", _tusk()],
		["leather", _leather()],
		["wood_wall", _outlined(st.wall_tile(0))],
		["wood_fence", st.fence_tile(10)],
		["wood_floor", _floor_icon(st)],
		["wood_door", _door_icon()],
		["chest", st.chest_tile(false)],
		["workbench", st.workbench_tile()],
		["campfire", st.campfire_tile(true, 0)],
		["furnace", _furnace_icon()],
		["bed", st.bed_tile()],
		# Task 19a: the trade currency (appended so every other icon keeps its cell).
		["coin", _coin()],
		# Task 26b, the Frozen North (appended too).
		["ice_gel", _slime_gel(["BLUE", "BLUE_HI", "SKY"], true)],
		["frost_pelt", _wolf_pelt(["BLUE", "BLUE_HI", "ICE", "SNOW"])],
		["frost_crystal", _frost_crystal()],
		["yeti_horn", _yeti_horn()],
		["frost_bar", _ingot(["SNOW", "SKY", "BLUE"])],
		["snowberries", _berries(["BLUE", "SKY", "SNOW"], "PINE", "PINE_HI")],
		["snowberry_jam", _jam_jar()],
		["hot_stew", _hot_stew()],
		["pumpkin", _pumpkin()],
		["pumpkin_soup", _pumpkin_soup()],
		["pumpkin_seeds", _seed_packet("pumpkin")],
		["frost_sword", _tiered(FROST_SWORD, "frost", {"g": "BLUE", "p": "SKY"})],
		["frost_axe", _tiered(AXE, "frost", {})],
		["frost_pickaxe", _tiered(PICKAXE, "frost", {})],
		["frost_shield", _frost_shield()],
		["fur_armor", _fur_armor()],
		["lantern", st.lantern_tile(0)],
		["ice_boulder", _ice_boulder_icon()],
	])
	for e: String in st.errors:
		errors.append(e)
	# Version 2.0 (items_more.gd) goes last, so the older icons keep their cells.
	var more: ItemsMore = ItemsMore.new(pal)
	icons.append_array(more.icons({"sword": SWORD, "axe": AXE, "pickaxe": PICKAXE}))
	for e: String in more.errors:
		errors.append(e)
	var rows: int = ceili(float(icons.size()) / float(COLS))
	var atlas: Canvas = canvas(COLS * 16, rows * 16)
	var coords: Dictionary = {}
	for i: int in range(icons.size()):
		var entry: Array = icons[i]
		var icon: Canvas = entry[1]
		atlas.blit_image(icon.img, (i % COLS) * 16, (i / COLS) * 16)
		coords[entry[0]] = [i % COLS, i / COLS]
	add_png("items/items.png", atlas, {
		"purpose": "item icon atlas (%d icons); see items.json" % icons.size(),
		"cell": [16, 16], "columns": COLS,
	})
	add_json("items/items.json", {
		"image": "items/items.png",
		"tile_size": 16,
		"columns": COLS,
		"coords": "atlas coords in cells: [column, row]; pixel rect = column*16, row*16, 16, 16",
		"icons": coords,
	}, "item icon names -> atlas coords")


# --- Helpers -----------------------------------------------------------------------

func _ascii(rows: PackedStringArray, map: Dictionary[String, String]) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.stamp(rows, 0, 0, legend(map))
	cv.outline(c("INK"))
	return cv


## ASCII tool/weapon with a tier ramp on a/b/c and a dark wood handle on d/e.
func _tiered(rows: PackedStringArray, tier: String, extra: Dictionary[String, String]) -> Canvas:
	var t: PackedStringArray = tier_ramp(tier)
	var map: Dictionary[String, String] = {"a": t[0], "b": t[1], "c": t[2], "d": "WOOD", "e": "WOOD_LO"}
	if tier == "wooden":
		map["d"] = "WOOD_LO"
		map["e"] = "UMBER"
	map.merge(extra, true)
	return _ascii(rows, map)


## Tier ramp for tool heads and blades: [hi, mid, lo].
static func tier_ramp(tier: String) -> PackedStringArray:
	match tier:
		"wooden":
			return PackedStringArray(["WOOD_PALE", "WOOD_HI", "WOOD"])
		"stone":
			return PackedStringArray(["STONE_HI", "STONE", "STONE_LO"])
		"copper":
			return PackedStringArray(["AMBER", "COPPER", "WOOD_LO"])
		"frost":
			return PackedStringArray(["WHITE", "SKY", "BLUE"])
	return PackedStringArray(["WHITE", "STEEL", "STONE"])


func _guard(tier: String) -> String:
	match tier:
		"copper":
			return "COPPER"
		"iron":
			return "STONE"
	return "WOOD_LO"


func _outlined(cv: Canvas) -> Canvas:
	cv.outline(c("INK"))
	return cv




## Discs stamped along a quadratic Bezier; radius goes r_end -> r_mid -> r_end, or
## r_end -> r_mid (taper from start to end) when `taper` is true.
func _curve(cv: Canvas, p0: Vector2, ctrl: Vector2, p2: Vector2, r_end: float, r_mid: float, col: Color, taper: bool = false) -> void:
	for i: int in range(41):
		var t: float = float(i) / 40.0
		var p: Vector2 = p0.lerp(ctrl, t).lerp(ctrl.lerp(p2, t), t)
		var k: float = (1.0 - t) if taper else (1.0 - absf(2.0 * t - 1.0))
		var r: float = lerpf(r_end, r_mid, k)
		cv.ellipse(p.x, p.y, r, r, col)


# --- Materials ---------------------------------------------------------------------

func _log(cv: Canvas, x0: int, y0: int, x1: int) -> void:
	cv.box(x0, y0, x1, y0 + 3, c("WOOD"))
	cv.hline(x0, x1, y0, c("WOOD_HI"))
	cv.hline(x0, x1, y0 + 3, c("WOOD_LO"))
	cv.px(x0 + 2, y0 + 2, c("WOOD_LO"))
	cv.px(x0 + 5, y0 + 1, c("WOOD_LO"))
	# End grain on the right.
	cv.box(x1 - 1, y0, x1 + 1, y0 + 3, c("WOOD_PALE"))
	cv.px(x1, y0 + 1, c("WOOD_HI"))
	cv.px(x1, y0 + 2, c("WOOD_HI"))
	cv.px(x1 + 1, y0 + 3, c("WOOD_HI"))


func _wood() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	_log(cv, 4, 4, 12)
	_log(cv, 2, 9, 10)
	cv.outline(c("INK"))
	return cv


## Rock chunk; `fleck` = [hi, mid, mid, shade] adds ore flecks, empty = plain stone.
func _rock(fleck: PackedStringArray) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	lump(cv, 8.5, 9.0, 5.5, 4.5, "STONE_LO", "STONE", "STONE_HI")
	lump(cv, 6.0, 7.5, 3.0, 2.8, "STONE_LO", "STONE", "STONE_HI")
	if fleck.is_empty():
		cv.px(9, 8, c("STONE_LO"))
		cv.px(10, 9, c("STONE_LO"))
		cv.px(10, 10, c("STONE_LO"))
		cv.px(5, 6, c("WHITE"))
	else:
		for s: Vector2i in [Vector2i(5, 7), Vector2i(9, 8), Vector2i(6, 10)]:
			cv.px(s.x, s.y, c(fleck[0]))
			cv.px(s.x + 1, s.y, c(fleck[1]))
			cv.px(s.x, s.y + 1, c(fleck[2]))
			cv.px(s.x + 1, s.y + 1, c(fleck[3]))
	cv.outline(c("INK"))
	return cv


func _fiber() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var strands: Array[Array] = [
		[6, 13, 3, 3, "LEAF_LO"], [7, 13, 5, 1, "OLIVE"], [8, 13, 8, 2, "LEAF"],
		[9, 13, 11, 1, "OLIVE"], [10, 13, 13, 3, "LEAF_LO"], [8, 13, 9, 2, "LEAF_HI"],
	]
	for s: Array in strands:
		cv.line(s[0], s[1], s[2], s[3], c(s[4]))
	cv.box(6, 12, 10, 13, c("LEAF"))
	cv.hline(5, 10, 9, c("WOOD_LO"))
	cv.px(5, 9, c("WOOD_HI"))
	cv.outline(c("INK"))
	return cv


func _berries(fruit: PackedStringArray = ["RED_LO", "BERRY", "BLUSH"], leaf: String = "LEAF", leaf_hi: String = "LEAF_HI") -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.line(8, 4, 10, 2, c("WOOD_LO"))
	poly(cv, PackedVector2Array([Vector2(10, 2), Vector2(14, 1), Vector2(13, 4)]), c(leaf))
	cv.px(12, 2, c(leaf_hi))
	lump(cv, 8.0, 7.0, 2.8, 2.8, fruit[0], fruit[1], fruit[2])
	lump(cv, 5.0, 11.0, 2.8, 2.8, fruit[0], fruit[1], fruit[2])
	lump(cv, 11.0, 11.0, 2.8, 2.8, fruit[0], fruit[1], fruit[2])
	for h: Vector2i in [Vector2i(7, 6), Vector2i(4, 10), Vector2i(10, 10)]:
		cv.px(h.x, h.y, c("WHITE"))
	cv.outline(c("INK"))
	return cv


func _clay() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# A rounded block of wet clay: lit top face, darker front, finger dents.
	cv.box(3, 5, 12, 8, c("SKIN"))
	cv.box(2, 7, 13, 12, c("SKIN_LO"))
	cv.box(3, 5, 12, 7, c("SKIN"))
	cv.hline(4, 11, 5, c("PARCHMENT"))
	cv.hline(2, 13, 12, c("DIRT_LO"))
	cv.vline(13, 7, 12, c("DIRT_LO"))
	cv.px(2, 7, CLEAR_PX)
	cv.px(13, 7, CLEAR_PX)
	cv.px(2, 12, CLEAR_PX)
	cv.px(13, 12, CLEAR_PX)
	cv.px(6, 6, c("SKIN_LO"))
	cv.px(9, 6, c("SKIN_LO"))
	cv.px(7, 10, c("DIRT_LO"))
	cv.px(10, 9, c("SKIN"))
	cv.outline(c("INK"))
	return cv


func _coal() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	lump(cv, 7.5, 8.5, 5.0, 4.5, "INK", "PURPLE_LO", "STONE_LO")
	lump(cv, 11.5, 11.5, 2.5, 2.2, "INK", "PURPLE_LO", "STONE_LO")
	cv.px(5, 6, c("STONE_HI"))
	cv.px(9, 7, c("STONE"))
	cv.outline(c("INK"))
	return cv


func _ingot(t: PackedStringArray) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var rows: PackedStringArray = [
		"................",
		"................",
		"................",
		"................",
		"................",
		"....aaaaaaaa....",
		"...awwaaaaaab...",
		"..aaaaaaaaaabb..",
		"..bbbbbbbbbbbc..",
		"..bbbbbbbbbbbc..",
		"..cccccccccccc..",
	]
	cv.stamp(rows, 0, 1, legend({"a": t[0], "b": t[1], "c": t[2], "w": "CREAM"}))
	cv.outline(c("INK"))
	return cv


# --- Food --------------------------------------------------------------------------

func _raw_meat() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	lump(cv, 8.5, 8.5, 5.5, 4.3, "RED_LO", "RED", "RED")
	# Fat rim on the lit edge and marbling.
	for y: int in range(16):
		for x: int in range(16):
			if cv.solid(x, y) and (not cv.solid(x - 1, y) or not cv.solid(x, y - 1)):
				cv.px(x, y, c("PARCHMENT"))
	cv.line(7, 8, 10, 7, c("PARCHMENT"))
	cv.px(9, 10, c("PARCHMENT"))
	# Bone end.
	cv.ellipse(5.5, 9.5, 1.6, 1.6, c("CREAM"))
	cv.px(6, 10, c("TAN"))
	cv.outline(c("INK"))
	return cv


func _cooked_meat() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.thick_line(4, 11, 7, 8, 2, c("PARCHMENT"))
	cv.line(5, 12, 7, 10, c("TAN"))
	cv.ellipse(3.0, 12.0, 1.4, 1.4, c("CREAM"))
	cv.ellipse(4.5, 13.5, 1.4, 1.4, c("PARCHMENT"))
	lump(cv, 9.5, 6.5, 4.5, 4.2, "WOOD_LO", "WOOD", "WOOD_HI")
	cv.px(8, 4, c("WOOD_PALE"))
	cv.px(9, 4, c("WOOD_PALE"))
	cv.px(10, 8, c("WOOD_LO"))
	cv.outline(c("INK"))
	return cv


func _wheat() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var tops: Array[Vector2i] = [Vector2i(4, 5), Vector2i(8, 4), Vector2i(12, 5)]
	for t: Vector2i in tops:
		cv.line(8, 14, t.x, t.y + 2, c("OLIVE"))
	for t2: Vector2i in tops:
		cv.ellipse(float(t2.x) + 0.5, float(t2.y), 1.3, 2.5, c("AMBER"))
		cv.px(t2.x, t2.y - 1, c("GOLD"))
		cv.px(t2.x, t2.y, c("GOLD"))
		cv.px(t2.x + 1, t2.y + 1, c("WOOD"))
	cv.hline(7, 9, 11, c("WOOD_LO"))
	cv.outline(c("INK"))
	return cv


func _carrot() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	for leaf: Array in [[11, 5, 11, 1, "LEAF"], [11, 5, 14, 2, "LEAF_HI"], [12, 5, 14, 5, "LEAF_LO"]]:
		cv.thick_line(leaf[0], leaf[1], leaf[2], leaf[3], 1, c(leaf[4]))
	poly(cv, PackedVector2Array([Vector2(9.0, 4.0), Vector2(13.0, 7.5), Vector2(3.0, 14.5), Vector2(2.0, 13.5)]), c("ORANGE"))
	cv.bevel(c("ORANGE"), c("AMBER"), c("COPPER"))
	for l: Vector2i in [Vector2i(8, 8), Vector2i(6, 11), Vector2i(10, 7)]:
		cv.px(l.x, l.y, c("COPPER"))
	cv.outline(c("INK"))
	return cv


func _bread() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	lump(cv, 8.0, 9.5, 6.2, 3.9, "WOOD", "WOOD_HI", "WOOD_PALE")
	for s: int in [4, 7, 10]:
		cv.line(s, 9, s + 2, 7, c("WOOD"))
		cv.px(s, 8, c("CREAM"))
	cv.outline(c("INK"))
	return cv


func _seed_packet(kind: String) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.box(4, 3, 11, 13, c("PARCHMENT"))
	cv.vline(4, 3, 13, c("CREAM"))
	cv.vline(11, 3, 13, c("TAN"))
	cv.hline(4, 11, 13, c("TAN"))
	for x: int in range(4, 12):
		cv.px(x, 2 + (x % 2), c("TAN"))
	cv.hline(5, 10, 4, c("TAN"))
	match kind:
		"wheat":
			cv.vline(8, 8, 11, c("OLIVE"))
			cv.ellipse(8.0, 7.5, 1.0, 2.0, c("AMBER"))
			cv.px(7, 6, c("GOLD"))
		"carrot":
			poly(cv, PackedVector2Array([Vector2(6, 8), Vector2(10, 8), Vector2(8, 12.5)]), c("ORANGE"))
			cv.px(7, 8, c("AMBER"))
			cv.hline(7, 9, 7, c("LEAF"))
			cv.px(8, 6, c("LEAF_HI"))
		"berry":
			cv.box(6, 8, 7, 9, c("BERRY"))
			cv.box(8, 10, 9, 11, c("BERRY"))
			cv.px(7, 9, c("RED_LO"))
			cv.px(9, 11, c("RED_LO"))
			cv.hline(8, 9, 7, c("LEAF"))
		"pumpkin":
			cv.box(5, 8, 10, 11, c("ORANGE"))
			cv.hline(6, 9, 12, c("ORANGE"))
			cv.vline(6, 8, 10, c("AMBER"))
			cv.vline(7, 9, 11, c("COPPER"))
			cv.vline(9, 9, 11, c("COPPER"))
			cv.box(7, 6, 8, 7, c("LEAF_LO"))
	cv.outline(c("INK"))
	return cv


# --- Supplies ----------------------------------------------------------------------

func _bandage() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.box(7, 7, 13, 11, c("CREAM"))
	cv.hline(7, 13, 11, c("PARCHMENT"))
	cv.vline(13, 7, 11, c("PARCHMENT"))
	cv.ellipse(5.5, 9.0, 3.6, 3.6, c("CREAM"))
	cv.ellipse(5.5, 9.0, 1.6, 1.6, c("PARCHMENT"))
	cv.px(5, 9, c("TAN"))
	cv.px(4, 11, c("PARCHMENT"))
	cv.px(7, 12, c("PARCHMENT"))
	# Red cross on the strip.
	cv.hline(9, 11, 9, c("RED"))
	cv.vline(10, 8, 10, c("RED"))
	cv.outline(c("INK"))
	return cv


func _potion() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.ellipse(8.0, 10.5, 4.6, 4.2, c("SKY"))
	# Liquid below the glass line.
	for y: int in range(9, 16):
		for x: int in range(16):
			if cv.solid(x, y):
				cv.px(x, y, c("RED") if x < 10 or y < 12 else c("RED_LO"))
	cv.hline(4, 12, 9, c("RED_HI"))
	cv.recolor(c("RED"), c("RED_LO"), 0, 14, 15, 15)
	cv.box(7, 3, 8, 6, c("SKY"))
	cv.vline(8, 3, 6, c("STEEL"))
	cv.box(7, 1, 8, 2, c("WOOD"))
	cv.px(7, 1, c("WOOD_HI"))
	cv.px(5, 8, c("WHITE"))
	cv.px(5, 10, c("WHITE"))
	cv.px(5, 11, c("WHITE"))
	cv.outline(c("INK"))
	return cv


func _bow() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.line(13, 2, 2, 13, c("CREAM"))
	_curve(cv, Vector2(13.5, 2.5), Vector2(2.0, 2.0), Vector2(2.5, 13.5), 0.55, 1.25, c("WOOD"))
	cv.bevel(c("WOOD"), c("WOOD_HI"), c("WOOD_LO"))
	cv.box(5, 5, 6, 6, c("RED_LO"))
	cv.px(5, 5, c("RED"))
	cv.outline(c("INK"))
	return cv


func _watering_can(full: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	_curve(cv, Vector2(3.5, 8.0), Vector2(4.0, 1.5), Vector2(9.5, 7.0), 0.6, 0.6, c("STONE"))
	cv.thick_line(10, 10, 13, 6, 2, c("STEEL"))
	cv.box(13, 4, 14, 6, c("STONE"))
	cv.px(13, 4, c("STEEL"))
	cv.box(3, 7, 10, 13, c("STEEL"))
	cv.bevel(c("STEEL"), c("WHITE"), c("STONE"))
	cv.hline(4, 8, 7, c("INK"))
	if full:
		cv.hline(5, 7, 7, c("WATER_HI"))
		cv.px(4, 7, c("WATER"))
		cv.px(8, 7, c("WATER"))
	cv.outline(c("INK"))
	if full:
		cv.px(14, 8, c("WATER_HI"))
		cv.px(13, 10, c("WATER_HI"))
	return cv


func _wooden_shield() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	lump(cv, 8.0, 8.0, 6.3, 6.3, "WOOD_LO", "WOOD", "WOOD_HI")
	for y: int in range(16):
		for x: int in range(16):
			if not cv.solid(x, y):
				continue
			var d: float = Vector2(float(x) + 0.5 - 8.0, float(y) + 0.5 - 8.0).length()
			if d > 5.3:
				cv.px(x, y, c("WOOD_LO"))
			elif x == 5 or x == 10:
				cv.px(x, y, c("WOOD_LO"))
	lump(cv, 8.0, 8.0, 1.8, 1.8, "STONE", "STEEL", "WHITE")
	cv.outline(c("INK"))
	return cv


func _iron_shield() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	poly(cv, PackedVector2Array([Vector2(3, 2), Vector2(13, 2), Vector2(13, 8), Vector2(8, 14.5), Vector2(3, 8)]), c("STEEL"))
	cv.bevel(c("STEEL"), c("WHITE"), c("STONE"))
	cv.vline(8, 3, 12, c("STONE"))
	cv.hline(4, 12, 6, c("STONE"))
	cv.px(7, 3, c("WHITE"))
	cv.px(7, 5, c("WHITE"))
	cv.outline(c("INK"))
	return cv


func _armor(t: PackedStringArray, metal: bool) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var shape: PackedVector2Array = [
		Vector2(4, 2), Vector2(6.5, 2), Vector2(8, 4), Vector2(9.5, 2), Vector2(12, 2),
		Vector2(14.5, 5.5), Vector2(12, 7.5), Vector2(12, 13.5), Vector2(4, 13.5),
		Vector2(4, 7.5), Vector2(1.5, 5.5),
	]
	poly(cv, shape, c(t[1]))
	cv.bevel(c(t[1]), c(t[0]), c(t[2]))
	if metal:
		cv.hline(5, 11, 7, c(t[2]))
		cv.hline(5, 11, 10, c(t[2]))
		for r: Vector2i in [Vector2i(5, 5), Vector2i(10, 5), Vector2i(6, 12), Vector2i(10, 12)]:
			cv.px(r.x, r.y, c("STONE_LO"))
	else:
		cv.hline(5, 11, 10, c("WOOD_LO"))
		cv.px(8, 10, c("GOLD"))
		cv.px(8, 5, c("CREAM"))
		cv.px(8, 7, c("CREAM"))
		cv.px(7, 6, c("CREAM"))
		cv.px(9, 6, c("CREAM"))
	cv.outline(c("INK"))
	return cv


# --- Monster drops -----------------------------------------------------------------

## Blob of gel in the slime's colours; `frozen` = the ice slime's: ice shards stick out.
func _slime_gel(t: PackedStringArray = ["PINK_LO", "PINK", "BLUSH"], frozen: bool = false) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	if frozen:
		for s: Vector3i in [Vector3i(10, 3, 5), Vector3i(12, 5, 4), Vector3i(3, 6, 3)]:
			cv.vline(s.x, s.y, s.y + s.z, c("WHITE"))
			cv.vline(s.x + 1, s.y + 1, s.y + s.z, c("SKY"))
	lump(cv, 8.0, 10.0, 5.5, 3.8, t[0], t[1], t[2])
	lump(cv, 7.0, 7.0, 3.0, 2.8, t[0], t[1], t[2])
	cv.box(5, 5, 6, 6, c("WHITE"))
	cv.px(7, 5, c("WHITE"))
	cv.px(11, 14, c(t[1]))
	cv.outline(c("INK"))
	return cv


## Hide in the wolf's colours: `t` = fur dark, mid, light and the pale belly.
func _wolf_pelt(t: PackedStringArray = ["STONE_LO", "STONE", "STONE_HI", "CREAM"]) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	# Stretched hide: head flap on top, four leg flaps, tail at the bottom.
	poly(cv, PackedVector2Array([
		Vector2(6.5, 1), Vector2(9.5, 1), Vector2(10, 3.5), Vector2(13.5, 2.5), Vector2(14.5, 5.5),
		Vector2(11.5, 6.5), Vector2(11.5, 10), Vector2(14.5, 11), Vector2(13.5, 13.5), Vector2(10, 12),
		Vector2(9, 15), Vector2(7, 15), Vector2(6, 12), Vector2(2.5, 13.5), Vector2(1.5, 11),
		Vector2(4.5, 10), Vector2(4.5, 6.5), Vector2(1.5, 5.5), Vector2(2.5, 2.5), Vector2(6, 3.5),
	]), c(t[1]))
	cv.bevel(c(t[1]), c(t[2]), c(t[0]))
	# Wolf colours (creatures.gd): grey-blue fur with a dark spine, the pale belly
	# showing on the flanks and a pale tail tip.
	cv.box(7, 3, 8, 12, c(t[0]))
	cv.px(7, 2, c(t[0]))
	cv.box(5, 7, 6, 9, c(t[3]))
	cv.box(9, 7, 10, 9, c(t[3]))
	cv.hline(7, 8, 14, c(t[3]))
	cv.outline(c("INK"))
	return cv


func _bone() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.thick_line(5, 10, 10, 5, 2, c("PARCHMENT"))
	for k: Vector2 in [Vector2(3.5, 10.5), Vector2(5.5, 12.5), Vector2(10.5, 3.5), Vector2(12.5, 5.5)]:
		cv.ellipse(k.x, k.y, 1.7, 1.7, c("PARCHMENT"))
	cv.bevel(c("PARCHMENT"), c("CREAM"), c("TAN"))
	cv.outline(c("INK"))
	return cv


func _tusk() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	_curve(cv, Vector2(3.5, 13.0), Vector2(4.0, 3.0), Vector2(13.0, 2.5), 2.4, 0.5, c("PARCHMENT"), true)
	cv.bevel(c("PARCHMENT"), c("CREAM"), c("TAN"))
	cv.box(2, 12, 5, 14, c("TAN"))
	cv.hline(2, 5, 12, c("SAND_LO"))
	cv.outline(c("INK"))
	return cv


func _leather() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	poly(cv, PackedVector2Array([Vector2(3, 4), Vector2(6, 2.5), Vector2(10, 3), Vector2(13.5, 4), Vector2(13, 11), Vector2(10.5, 13.5), Vector2(5, 13), Vector2(2.5, 11)]), c("WOOD"))
	cv.bevel(c("WOOD"), c("WOOD_HI"), c("WOOD_LO"))
	for s: Vector2i in [Vector2i(5, 5), Vector2i(7, 5), Vector2i(9, 5), Vector2i(11, 6), Vector2i(11, 8), Vector2i(11, 10), Vector2i(4, 7), Vector2i(4, 9)]:
		cv.px(s.x, s.y, c("WOOD_LO"))
	cv.line(6, 11, 10, 8, c("WOOD_HI"))
	cv.outline(c("INK"))
	return cv


# --- The Frozen North (SPEC 10.2) ----------------------------------------------------

## Cluster of three pointed ice crystals.
func _frost_crystal() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.stamp(PackedStringArray([
		"................",
		".......w........",
		"......wsb.......",
		"......wsb.......",
		".....wssbb......",
		".....wssbb..w...",
		"..w..wssbb.wsb..",
		".wsb.wssbb.wsb..",
		".wsb.wssbbwssb..",
		".wssbwssbbwssb..",
		"..wsbwssbbwsb...",
		"..wssbssbbwsb...",
		"...wsbssbwsb....",
		"....sbssbsb.....",
		"......bbb.......",
	]), 0, 0, legend({"w": "WHITE", "s": "SKY", "b": "BLUE"}))
	cv.outline(c("INK"))
	return cv


## Heavy curved horn, point up right, with ridges and a tuft of pale blue fur at its base.
func _yeti_horn() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	_curve(cv, Vector2(4.5, 11.0), Vector2(14.5, 12.5), Vector2(12.5, 2.5), 0.6, 3.0, c("PARCHMENT"), true)
	cv.bevel(c("PARCHMENT"), c("CREAM"), c("TAN"))
	for r: Array in [[7, 9, 7, 13], [9, 9, 10, 12], [11, 7, 12, 10]]:
		cv.line(r[0], r[1], r[2], r[3], c("TAN"))
	cv.stamp(PackedStringArray([".hi.", "hiib", "iiib", "hiib", "iibb", ".ib."]), 1, 8, legend({"h": "SNOW", "i": "ICE", "b": "BLUE_HI"}))
	cv.outline(c("INK"))
	return cv


## Glass jar of blue snowberry jam under a red cloth lid.
func _jam_jar() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.box(4, 6, 11, 13, c("BLUE_HI"))
	cv.box(3, 7, 12, 12, c("BLUE_HI"))
	cv.vline(12, 7, 12, c("BLUE"))
	cv.hline(4, 11, 13, c("BLUE"))
	cv.vline(11, 11, 13, c("BLUE"))
	cv.vline(4, 7, 10, c("WHITE"))
	# Berries behind the glass, a paper label.
	for b: Vector2i in [Vector2i(6, 7), Vector2i(10, 8), Vector2i(8, 6)]:
		cv.px(b.x, b.y, c("SNOW"))
	cv.box(6, 9, 10, 11, c("CREAM"))
	cv.box(7, 10, 8, 10, c("BLUE"))
	# Cloth lid tied with a string.
	cv.box(4, 2, 11, 3, c("RED"))
	cv.hline(5, 9, 2, c("RED_HI"))
	cv.hline(4, 11, 4, c("CREAM"))
	cv.box(3, 5, 12, 5, c("RED"))
	cv.px(11, 3, c("RED_LO"))
	cv.px(12, 5, c("RED_LO"))
	cv.px(6, 5, c("RED_LO"))
	cv.px(9, 5, c("RED_LO"))
	cv.outline(c("INK"))
	return cv


## Wooden bowl of meat stew with carrot and herbs, steam curling up from it.
func _hot_stew() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.ellipse(8.0, 8.5, 6.5, 2.6, c("WOOD_HI"))
	for y: int in range(9, 15):
		var half: int = [6, 6, 6, 5, 4, 3][y - 9]
		cv.hline(8 - half, 7 + half, y, c("WOOD"))
		cv.px(8 - half, y, c("WOOD_HI"))
		cv.hline(8 + half / 2, 7 + half, y, c("WOOD_LO"))
	cv.ellipse(8.0, 8.5, 5.4, 1.9, c("COPPER"))
	cv.box(4, 8, 5, 8, c("AMBER"))
	cv.box(9, 9, 10, 9, c("AMBER"))
	cv.box(6, 8, 7, 9, c("WOOD_LO"))
	cv.box(10, 7, 11, 8, c("WOOD_LO"))
	cv.px(8, 7, c("LEAF"))
	cv.px(12, 8, c("LEAF"))
	cv.outline(c("INK"))
	# Steam, not outlined: two curls.
	cv.stamp(PackedStringArray([".w...w.", "w...w..", "w...w..", ".w...w.", ".w...w."]), 4, 0, legend({"w": "CREAM"}))
	return cv


func _pumpkin() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	big_pumpkin(cv, 8.0, 9.2, 6.2, 5.0)
	cv.px(10, 2, c("LEAF"))
	cv.px(11, 3, c("LEAF"))
	cv.outline(c("INK"))
	return cv


## Orange soup in a hollowed pumpkin, a swirl of cream on it, the lid leaning behind.
func _pumpkin_soup() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	big_pumpkin(cv, 8.0, 10.2, 6.2, 4.4)
	# Cut off the top: open shell with a pale rim.
	cv.rect(0, 0, 16, 7, CLEAR_PX)
	cv.ellipse(8.0, 7.5, 6.3, 2.5, c("WOOD_PALE"))
	cv.ellipse(8.0, 7.6, 5.2, 1.7, c("AMBER"))
	cv.stamp(PackedStringArray([".www.", "w...w", "..ww."]), 5, 6, legend({"w": "CREAM"}))
	# Lid with its stem.
	var lid: Canvas = canvas(16, 16)
	lump(lid, 11.5, 3.6, 3.2, 1.9, "COPPER", "ORANGE", "AMBER")
	lid.box(11, 1, 12, 2, c("LEAF_LO"))
	lid.outline(c("INK"))
	var bowl: Canvas = canvas(16, 16)
	bowl.blit_image(cv.img, 0, 0)
	bowl.outline(c("INK"))
	lid.blit_image(bowl.img, 0, 0)
	return lid


## Kite shield of blue ice with a white snowflake.
func _frost_shield() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	poly(cv, PackedVector2Array([Vector2(3, 2), Vector2(8, 1), Vector2(13, 2), Vector2(13.5, 8), Vector2(8, 14.8), Vector2(2.5, 8)]), c("BLUE_HI"))
	cv.bevel(c("BLUE_HI"), c("SNOW"), c("BLUE"))
	for y: int in range(3, 13):
		for x: int in range(8, 13):
			if cv.get_c(x, y) == c("BLUE_HI") and x + y > 13:
				cv.px(x, y, c("BLUE"))
	cv.stamp(PackedStringArray(["...w...", ".w.w.w.", "..www..", "wwwswww", "..www..", ".w.w.w.", "...w..."]), 5, 4, legend({"w": "WHITE", "s": "SKY"}))
	cv.outline(c("INK"))
	return cv


## Leather jerkin with thick pale fur on collar, sleeves and hem.
func _fur_armor() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.stamp(PackedStringArray([
		"................",
		"...ww......wS...",
		"..wwSSw..wSSSs..",
		".wwSSSSSSSSSSss.",
		".wSSSSsSSsSSSSs.",
		"wSSSsHWssWWsSSSs",
		"wSSssHWWWWLssSSs",
		".ss.HWWWWWWL.ss.",
		"....HWWWWWWL....",
		"....uuuggUUU....",
		"....HWWWWWWL....",
		"....HWWWWWLL....",
		"...wSSwSSSSSs...",
		"...SSsSSsSSss...",
		"...s.s.ss.s.s...",
	]), 0, 0, legend({"w": "WHITE", "S": "SNOW", "s": "SNOW_LO", "H": "WOOD_HI", "W": "WOOD", "L": "WOOD_LO",
		"u": "WOOD_LO", "U": "UMBER", "g": "GOLD"}))
	cv.outline(c("INK"))
	return cv


func _ice_boulder_icon() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	ice_boulder(cv, 8.0, 8.0, 6.2)
	cv.outline(c("INK"))
	return cv


# --- Placeable icons ---------------------------------------------------------------

## Gold coin seen slightly from above: an amber rim around a gold face (lit from the
## top-left: bright rim and a cream glint upper left, shaded rim lower right), a
## stamped bar in the middle and the coin's wood-brown edge showing below the face.
func _coin() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var cx: float = 7.5
	var cy: float = 7.5
	cv.ellipse(cx, cy + 1.0, 5.6, 5.6, c("WOOD"))
	for y: int in range(16):
		for x: int in range(16):
			if not Canvas.in_ellipse(x, y, cx, cy, 5.6, 5.6):
				continue
			var nx: float = (float(x) + 0.5 - cx) / 5.6
			var ny: float = (float(y) + 0.5 - cy) / 5.6
			var lit: float = nx + ny
			if Canvas.in_ellipse(x, y, cx, cy, 4.1, 4.1):
				# Face, with its inner rim shaded on the lower right.
				var inner: bool = not Canvas.in_ellipse(x, y, cx, cy, 3.1, 3.1)
				cv.px(x, y, c("AMBER") if inner and lit > 0.45 else c("GOLD"))
			else:
				cv.px(x, y, c("GOLD") if lit < -0.35 else c("AMBER"))
	cv.px(5, 5, c("CREAM"))
	cv.px(6, 5, c("CREAM"))
	cv.px(5, 6, c("CREAM"))
	cv.vline(7, 6, 9, c("AMBER"))
	cv.vline(8, 6, 9, c("AMBER"))
	cv.px(7, 6, c("CREAM"))
	cv.outline(c("INK"))
	return cv


func _floor_icon(st: StructureArt) -> Canvas:
	var tile: Canvas = st.floor_tile()
	var cv: Canvas = canvas(16, 16)
	for y: int in range(3, 13):
		for x: int in range(2, 14):
			cv.px(x, y, tile.get_c(x, y + 1))
	cv.outline(c("INK"))
	return cv


func _door_icon() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.box(4, 1, 11, 14, c("WOOD_LO"))
	cv.box(5, 2, 10, 14, c("WOOD"))
	cv.vline(5, 2, 14, c("WOOD_HI"))
	cv.vline(7, 2, 14, c("WOOD_LO"))
	cv.vline(9, 2, 14, c("WOOD_LO"))
	cv.hline(5, 10, 4, c("WOOD_LO"))
	cv.hline(5, 10, 11, c("WOOD_LO"))
	cv.box(9, 8, 9, 9, c("GOLD"))
	cv.outline(c("INK"))
	return cv


func _furnace_icon() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.box(9, 1, 12, 4, c("STONE"))
	cv.vline(9, 1, 4, c("STONE_HI"))
	cv.hline(10, 11, 1, c("INK"))
	cv.box(2, 4, 13, 6, c("STONE_HI"))
	cv.box(2, 7, 13, 14, c("STONE"))
	cv.hline(2, 13, 9, c("STONE_LO"))
	cv.hline(2, 13, 12, c("STONE_LO"))
	cv.vline(2, 7, 14, c("STONE_HI"))
	cv.vline(13, 7, 14, c("STONE_LO"))
	cv.box(5, 9, 10, 14, c("INK"))
	cv.box(6, 11, 9, 14, c("RED"))
	cv.box(6, 12, 9, 13, c("AMBER"))
	cv.px(7, 12, c("GOLD"))
	cv.outline(c("INK"))
	return cv
