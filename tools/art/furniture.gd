extends "res://tools/art/art_module.gd"
## Furniture, farm things, defences, lights and stations of version 2.0 (structures/,
## docs/SPEC.md 11.5 and 11.7). Every sheet is one row of frames, bottom-centre anchored on
## its tile; the taller cells reach over the tile behind. Outlined, baked ground shadow.
##
## Pictures are drawn as rows of letters (KEYS). Things that aim (ballista, cannon) have
## eight directions in the order of the projectiles: E, SE, S, SW, W, NW, N, NE.

const StructureArt := preload("res://tools/art/structures.gd")
const KEYS: Dictionary[String, String] = {
	"P": "WOOD_PALE", "H": "WOOD_HI", "w": "WOOD", "l": "WOOD_LO", "u": "UMBER",
	"W": "WHITE", "C": "CREAM", "p": "PARCHMENT", "T": "TAN",
	"s": "STONE_HI", "S": "STEEL", "m": "STONE", "d": "STONE_LO", "k": "ROCK_LO",
	"G": "GOLD", "a": "AMBER", "A": "AMBER_LO", "y": "AMBER_HI", "o": "ORANGE",
	"R": "RED_HI", "r": "RED", "e": "RED_LO",
	"B": "BLUE_HI", "b": "BLUE", "n": "WATER_DEEP", "K": "SKY",
	"L": "LEAF_HI", "g": "LEAF", "j": "LEAF_LO", "J": "PINE_LO",
	"O": "BRICK_HI", "q": "BRICK", "Q": "BRICK_LO",
	"V": "PURPLE", "v": "PURPLE_LO", "i": "UI_SELECT", "X": "PINK", "x": "BLUSH",
	"Y": "SAND_HI", "z": "SAND", "Z": "SAND_LO",
	"1": "STAR_LO", "2": "STAR", "3": "STAR_HI",
	"4": "EMBER_DEEP", "5": "EMBER_LO", "6": "EMBER", "7": "EMBER_HI", "8": "EMBER_PALE",
	"9": "ICE", "0": "SNOW_LO", "#": "INK",
}
## The dragon's colours (dragon.gd) in place of the KEYS of the same letters: things made of it.
const DRAGON_KEYS: Dictionary[String, String] = {"4": "EMBER_DEEP", "5": "EMBER_DARK", "6": "EMBER_LO", "7": "EMBER_MID", "8": "EMBER", "9": "EMBER_HI"}
const DIRS_DOC: String = "direction = E, SE, S, SW, W, NW, N, NE"

## Structures whose own sprite is their item icon; the frame it shows (0 if not listed) and
## the rows it is cut to (the lowest 16 if not listed).
const ICON_IDS: PackedStringArray = ["table", "chair", "flower_pot", "barrel", "trophy_troll", "trophy_yeti", "trophy_dragon", "scarecrow", "sprinkler", "beehive",
	"feeding_trough", "spike_trap", "brazier", "cauldron", "moon_chest"]
const ICON_FRAMES: Dictionary[String, int] = {"beehive": 1, "sprinkler": 1, "feeding_trough": 1, "spike_trap": 1, "brazier": 1, "cauldron": 1}
const ICON_CUTS: Dictionary[String, Vector2i] = {
	"trophy_troll": Vector2i(1, 14), "trophy_yeti": Vector2i(1, 14), "trophy_dragon": Vector2i(1, 14), "scarecrow": Vector2i(0, 14),
	"brazier": Vector2i(3, 18), "cauldron": Vector2i(3, 18), "moon_chest": Vector2i(3, 18),
}

var _st: StructureArt = null
var _icon_only: bool = false
var _first: Dictionary[String, Canvas] = {}
var _lg: Dictionary[String, Color] = {}


func _init(palette: Dictionary[String, Color]) -> void:
	super(palette)
	_st = StructureArt.new(palette)
	_lg = legend(KEYS)


func build() -> void:
	_furniture()
	_farm()
	_defence()
	_lights()
	_stations()
	_dragon_egg()
	_sapling()


## One row of frames for structure `id`; `names` tells what each frame shows.
func _add(id: String, frames: Array[Canvas], purpose: String, names: Array = [], extra: Dictionary = {}) -> void:
	var meta: Dictionary = {"purpose": purpose, "cell": [frames[0].w, frames[0].h], "anchor": [frames[0].w >> 1, frames[0].h - 1], "frames": frames.size()}
	if not names.is_empty():
		meta["frame_names"] = names
	meta.merge(extra)
	if _icon_only:
		_first[id] = frames[mini(ICON_FRAMES.get(id, 0), frames.size() - 1)]
		return
	add_png("structures/%s.png" % id, strip(frames), meta)


## The frame of every sheet that also makes a good item icon (items_more.gd), by structure id.
func icon_frames() -> Dictionary[String, Canvas]:
	_icon_only = true
	build()
	_icon_only = false
	var out: Dictionary[String, Canvas] = {}
	for id: String in ICON_IDS:
		out[id] = _first[id]
	return out


func teleporter_icon() -> Canvas:
	return _teleporter(GATES["purple"], 0)


## Rows of letters on a w x h canvas at (ox, oy), outlined.
func _pic(w: int, h: int, ox: int, oy: int, rows: Array, outlined: bool = true) -> Canvas:
	var cv: Canvas = canvas(w, h)
	cv.stamp(PackedStringArray(rows), ox, oy, _lg)
	if outlined:
		cv.outline(c("INK"))
	return cv


## Ground shadow under `cv`, `rx` px either side.
func _grounded(cv: Canvas, rx: float, ry: float = 1.8) -> Canvas:
	shadow(cv, cv.w / 2.0, cv.h - 1.5, rx, ry)
	return cv


# --- Furniture ---------------------------------------------------------------------

func _furniture() -> void:
	_add("table", [_grounded(_pic(16, 16, 1, 2, [
		".PPPPPPPPPPPP.",
		"PHHHHHHHCCHHHw",
		"PHHwwHHHSSbHHw",
		"PHHHHHHHSSHwHw",
		"PHwHHHHHHHHHHw",
		"PHHHHwwwHHHHHw",
		"PHHHHHHHHHHwHw",
		"wwwwwwwwwwwwwl",
		".llllllllllll.",
		".wl.uuuuuu.lu.",
		".wl........lu.",
		".wl........lu.",
		".ll........uu.",
	]), 7.0)], "table")
	_add("chair", [_grounded(_pic(16, 16, 4, 1, [
		".PHHHHw.",
		"PHHHHHHw",
		"PwuHwuwl",
		"PwuHwuwl",
		"PwuHwuwl",
		"PHHHHHwl",
		"PRRRRRrl",
		"RRrrrrre",
		"eeeeeeee",
		"wllllllu",
		"wl....lu",
		"wl....lu",
		"wl....lu",
	]), 5.0)], "chair, facing the camera")
	_add("bookshelf", [_grounded(_bookshelf(), 7.5)], "bookshelf")
	_add("flower_pot", [_grounded(_pic(16, 16, 2, 1, [
		"...RR...X...",
		"..RrrR.XXX..",
		"..rGGr.XGXl.",
		"...rrgg.X.GG",
		"..L.gLg.gGaG",
		".LgLgLgLg.GG",
		"..jgjgLgjLg.",
		"...jgjgjgj..",
		"..OOOOOOOq..",
		"..qqqqqqqQ..",
		"...OqqqqQ...",
		"...OCqCqQ...",
		"...OqqqqQ...",
		"....qqqQ....",
	]), 5.0)], "flower pot")
	_add("painting", [_grounded(_pic(16, 24, 1, 1, [
		"......HH......",
		"......ww......",
		"GGGGGGGGGGGGGA",
		"GKKKKKKKKKKKKA",
		"GKKGGKKKKWWKKA",
		"GKGYYGKKWWWWKA",
		"GKGYYGKKKKKKKA",
		"GKKGGKKKKsKKKA",
		"GKKKKKKKsWmKKA",
		"GKsKKKKsmmddKA",
		"GsWmLLgmmmddjA",
		"GLLLLgggjjgggA",
		"GgggbBbggggjgA",
		"GggbBbgggjjjjA",
		"AAAAAAAAAAAAAA",
		"..Hw..uu..wl..",
		"..Hw..uu..wl..",
		".Hw...uu...wl.",
		".Hw...uu...wl.",
		"Hw....uu....wl",
		"Hw..........wl",
	]), 7.0)], "painting on an easel")
	for id: String in ["banner_red", "banner_blue"]:
		var frames: Array[Canvas] = []
		for f: int in range(3):
			frames.append(_grounded(_banner(id == "banner_red", f), 4.0))
		_add(id, frames, "standing banner: 3-frame wave loop")
	_add("big_chest", [_grounded(_big_chest(false), 7.5), _grounded(_big_chest(true), 7.5)], "big chest (32 slots)", ["closed", "open"])
	var barrel: Array = [
		"..PPPPPP..",
		".PHHHHHHw.",
		"PHwwwwwwHw",
		".wHHHHHHl.",
		"mSSSSSSmmd",
		"HHwHwwlwlu",
		"PHwHwwlwll",
		"PHwHwwlwll",
		"mSSSSSSmmd",
		"HHwHwwlwlu",
		"HHwHwwlwlu",
		"mSSSSSSmmd",
		".wwlwllul.",
	]
	var open_barrel: Array = barrel.duplicate()
	open_barrel[1] = ".PuuuuuuH."
	open_barrel[2] = "PuOrRuGGuw"
	open_barrel[3] = ".wrrGGaaHl"
	_add("barrel", [_grounded(_pic(16, 16, 3, 1, barrel), 6.0), _grounded(_pic(16, 16, 3, 1, open_barrel), 6.0)], "barrel (12 slots)", ["closed", "open"])
	_add("armor_stand", [_grounded(_pic(16, 24, 1, 1, [
		".....sSSm.....",
		"....sWSSSm....",
		"....SSSSSm....",
		"....Smmmmm....",
		"....S#u#u#....",
		"....SSu#um....",
		".....mu.u.....",
		"......wl......",
		".sSSssSSSSmmd.",
		"sWSSSWSSSSSmmd",
		"sSSmSSSSSmSSmd",
		"SSm.sSSGSSm.md",
		"mm..SSGGGSd.dd",
		"H...sSSGSSd..l",
		"H...SSSSSmd..l",
		"....mSSSSmd...",
		"....llllllu...",
		"....SmSmSmd...",
		"......wl......",
		"......wl......",
		"...Hwwwlllu...",
		"..Hwwllllluu..",
	]), 6.0)], "armour stand with a suit of iron")
	_trophies()


func _bookshelf() -> Canvas:
	var cv: Canvas = canvas(16, 24)
	cv.box(1, 1, 14, 22, c("WOOD"))
	cv.hline(1, 14, 1, c("WOOD_PALE"))
	cv.hline(1, 14, 2, c("WOOD_HI"))
	cv.vline(1, 1, 22, c("WOOD_HI"))
	cv.vline(14, 2, 22, c("WOOD_LO"))
	# Books per shelf: [width, height, light, dark]; 0 height leaves a gap.
	var rows: Array[Array] = [
		[[2, 5, "RED", "RED_LO"], [2, 4, "BLUE_HI", "BLUE"], [1, 5, "GOLD", "GOLD"], [2, 4, "LEAF", "LEAF_LO"], [1, 0, "", ""], [2, 5, "PURPLE", "PURPLE_LO"], [2, 3, "CREAM", "TAN"]],
		[[2, 4, "LEAF", "LEAF_LO"], [1, 5, "CREAM", "TAN"], [2, 5, "PINK", "PINK_LO"], [2, 0, "", ""], [2, 4, "RED", "RED_LO"], [1, 5, "BLUE", "BLUE"], [2, 5, "AMBER", "AMBER_LO"]],
		[[2, 5, "BLUE_HI", "BLUE"], [2, 5, "GOLD", "AMBER"], [2, 4, "PURPLE", "PURPLE_LO"], [2, 4, "RED", "RED_LO"], [1, 0, "", ""], [1, 5, "LEAF", "LEAF"], [2, 4, "BRICK_HI", "BRICK"]],
	]
	for r: int in rows.size():
		var top: int = 4 + r * 6
		cv.box(2, top, 13, top + 4, c("UMBER"))
		cv.hline(2, 13, top + 5, c("WOOD_HI"))
		var x: int = 2
		for b: Array in rows[r]:
			var bw: int = b[0]
			var bh: int = b[1]
			if bh > 0:
				cv.box(x, top + 5 - bh, x + bw - 1, top + 4, c(b[3]))
				cv.vline(x, top + 5 - bh, top + 4, c(b[2]))
				cv.px(x, top + 6 - bh, c("GOLD" if b[2] != "GOLD" else "CREAM"))
			x += bw
	cv.box(1, 22, 14, 22, c("WOOD_LO"))
	# A little plant on top of the empty spot of the middle shelf.
	cv.box(7, 13, 8, 14, c("BRICK_HI"))
	cv.px(8, 14, c("BRICK"))
	cv.box(7, 11, 8, 12, c("LEAF_HI"))
	cv.px(8, 12, c("LEAF"))
	cv.outline(c("INK"))
	return cv


func _banner(red: bool, f: int) -> Canvas:
	var cv: Canvas = canvas(16, 24)
	var hi: String = "RED_HI" if red else "BLUE_HI"
	var mid: String = "RED" if red else "BLUE"
	var lo: String = "RED_LO" if red else "WATER_DEEP"
	cv.box(7, 16, 8, 21, c("WOOD_LO"))
	cv.vline(7, 16, 21, c("WOOD_HI"))
	cv.box(5, 21, 10, 22, c("WOOD_LO"))
	cv.hline(5, 9, 21, c("WOOD_HI"))
	for x: int in range(3, 13):
		# A fold runs across the cloth, a third of a wave further every frame.
		var wave: float = sin(float(x) * 0.9 - float(f) * TAU / 3.0)
		# Swallowtail: longest at the sides.
		var tail: int = 13 + (absi(x - 7) if x <= 7 else absi(x - 8))
		var drop: int = 1 if wave > 0.4 else 0
		for y: int in range(3, tail + drop):
			cv.px(x, y, c(hi if wave > 0.75 and y > 3 else (lo if wave < -0.6 and y > 3 else mid)))
		cv.px(x, tail + drop - 1, c("GOLD"))
	var emblem: Array = ["G.GG.G", "GGGGGG", "aGrrGa", "GGGGGG", "aaaaaa"] if red else ["..GG..", "GGYYGG", ".GYGG.", ".GGGa.", "GG..aa"]
	cv.stamp(PackedStringArray(emblem), 5, 6, _lg)
	cv.box(2, 1, 13, 2, c("WOOD"))
	cv.hline(2, 13, 1, c("WOOD_HI"))
	cv.box(1, 1, 1, 2, c("GOLD"))
	cv.box(14, 1, 14, 2, c("AMBER"))
	cv.box(7, 0, 8, 0, c("GOLD"))
	cv.outline(c("INK"))
	return cv


func _big_chest(open: bool) -> Canvas:
	var cv: Canvas = canvas(16, 20)
	# Front: dark planks, gold edges.
	cv.box(1, 10, 14, 17, c("WOOD_LO"))
	cv.hline(1, 14, 13, c("UMBER"))
	cv.vline(1, 10, 17, c("WOOD"))
	cv.vline(14, 10, 17, c("UMBER"))
	cv.hline(1, 14, 17, c("UMBER"))
	for x: int in [1, 5, 10, 14]:
		cv.vline(x, 10, 17, c("AMBER"))
		cv.px(x, 12, c("SAND_HI"))
		cv.px(x, 17, c("AMBER_LO"))
	if open:
		cv.box(1, 1, 14, 5, c("UMBER"))
		cv.hline(2, 13, 1, c("WOOD"))
		cv.box(3, 3, 12, 5, c("INK"))
		for x: int in [1, 5, 10, 14]:
			cv.vline(x, 1, 5, c("AMBER"))
		cv.box(1, 6, 14, 9, c("WOOD"))
		cv.hline(1, 14, 6, c("WOOD_HI"))
		cv.box(2, 7, 13, 9, c("INK"))
		cv.stamp(PackedStringArray(["..GY..3...K.", ".GaGG323.KbK", "GaGaGG3GaGaG"]), 2, 7, _lg)
		cv.hline(1, 14, 10, c("GOLD"))
	else:
		cv.box(1, 3, 14, 9, c("WOOD"))
		cv.hline(2, 13, 2, c("WOOD_HI"))
		cv.hline(1, 14, 3, c("WOOD_HI"))
		cv.hline(1, 14, 6, c("WOOD_LO"))
		cv.vline(14, 3, 9, c("WOOD_LO"))
		for x: int in [1, 5, 10, 14]:
			cv.vline(x, 3 if x in [1, 14] else 2, 9, c("GOLD"))
			cv.px(x, 3, c("SAND_HI"))
		cv.hline(1, 14, 9, c("AMBER"))
		cv.box(7, 8, 8, 11, c("GOLD"))
		cv.px(7, 8, c("SAND_HI"))
		cv.px(8, 10, c("INK"))
		cv.px(8, 11, c("AMBER_LO"))
	cv.outline(c("INK"))
	return cv


func _trophies() -> void:
	var busts: Dictionary[String, Array] = {
		"trophy_troll": ["forest troll", [
			"....L.LL.L....",
			"...LgsssgLL...",
			"..gssssmmmgd..",
			"..smmmmmmmdd..",
			".smdddmmddddd.",
			".sm#GmmmG#mdd.",
			"mmmmmssmmmmmdd",
			"mmmmssmmdmmmdd",
			".mmmmmddmmmdd.",
			".mCdddddddCdd.",
			"..CWmmmmmWCd..",
			"...mmmmmddd...",
		]],
		"trophy_yeti": ["yeti", [
			"CC....00....TT",
			"CCT.0WWWW0.TTT",
			".CCT0WW009.TT.",
			"..CTWW0099TT..",
			"..0Wnnnnnn09..",
			".0WnGnnnnGn09.",
			".0Wn#nBBn#n09.",
			".00nnBnnBnn99.",
			".0W0nWnnWn099.",
			"..0WW0000099..",
			"..00W0W09099..",
			"...0909990....",
		]],
		"trophy_dragon": ["ember dragon", [
			"CC..........CT",
			"CCT........CCT",
			".CCT..CT..CCT.",
			"..CCT7CT6CCT..",
			"..4776666554..",
			"..47##66##54..",
			"...7G#66#G5...",
			"...77666665...",
			"...76466465...",
			"...C4C44C4C...",
			"...55555555...",
			"....444444....",
		]],
	}
	for id: String in busts:
		var cv: Canvas = canvas(16, 24)
		var lg: Dictionary[String, Color] = _lg.duplicate()
		if id == "trophy_dragon":
			lg.merge(legend(DRAGON_KEYS), true)
		cv.stamp(PackedStringArray(busts[id][1]), 1, 1, lg)
		cv.stamp(PackedStringArray([
			"..HHHHHHHHHw..",
			"..wwwwwwwwwl..",
			"...Hwwwwwwl...",
			"...HwGGGGwl...",
			"...HwaaaAwl...",
			"...Hwwwwwwl...",
			"..HHHHHHHHHw..",
			".Hwwwwwwwwwwl.",
			".llllllllllll.",
		]), 1, 13, _lg)
		cv.outline(c("INK"))
		_add(id, [_grounded(cv, 7.0)], "trophy: carved head of the %s on a plinth" % busts[id][0])


# --- Farm --------------------------------------------------------------------------

func _farm() -> void:
	_add("scarecrow", [_grounded(_pic(16, 24, 0, 0, [
		".....YzzZ.......",
		"....YzzzzZ......",
		"....zzzzzZ......",
		"....rrrrrr......",
		".YzzzzzzzzzZZ...",
		"..ZTppppppTZ....",
		"...p#pp#ppT.....",
		"...pppappTT.....",
		"...p#p#p#pT.....",
		"....pppTTT......",
		"z..RrrerrerrRr.z",
		"YzrrerRrrrerrreZ",
		"zYrRrrerrRrrerZz",
		".z..rRrrerre..z.",
		"....rrerRrre....",
		"....rRrrerre....",
		"....rrerrRre....",
		"....uuGuuuuu....",
		"....zYzzzYzZ....",
		"....z.zwlzZz....",
		"......Hwl.......",
		"......Hwl.......",
		"......Hwl.......",
	]), 4.0)], "scarecrow")
	var frames: Array[Canvas] = [_grounded(_sprinkler(-1), 4.0)]
	for f: int in range(3):
		frames.append(_grounded(_sprinkler(f), 4.0))
	_add("sprinkler", frames, "sprinkler: idle, then a 3-frame spray loop (at dawn)", ["idle", "spray_0", "spray_1", "spray_2"])
	_add("beehive", [_grounded(_beehive(-1), 6.0), _grounded(_beehive(0), 6.0), _grounded(_beehive(1), 6.0)], "beehive: empty, then full of honey (2-frame loop, bees)", ["empty", "full_0", "full_1"])
	_add("well", [_grounded(_pic(16, 24, 0, 0, [
		".......HH.......",
		".....RRRRrr.....",
		"...RRrRrrRree...",
		".RRrrRrrrRrreee.",
		"RrrRrrrRrrrerree",
		"eeeeeeeeeeeeeeee",
		".wHl........wlu.",
		"..Hl...TT...lu..",
		"..HwwwwwwwwwwumS",
		"..Hl...TT...lu.d",
		"..Hl...T....lu..",
		"..Hl..mSSd..lu..",
		"..Hl..Hwwlu.lu..",
		"..Hl..Hwwlu.lu..",
		".SHlKBllluBBlus.",
		"sSnnbbKbbbKbnnmd",
		"Sssnnnnnnnnnnmmd",
		"SssssSSSSmmmmmmd",
		"mssmdssmmdsmmmdd",
		"dddddddddddddddk",
		"SmdsssmdssmmdSmk",
		"mmdsmmmdsmmmdmdk",
		".kkkkkkkkkkkkkk.",
	]), 8.0)], "well")
	var trough: Array = [
		"..............",
		"PHHHHHHHHHHHHw",
		"HuuuuuuuuuuuuH",
		"HuuuuuuuuuuuuH",
		"PwwwwwwwwwwwwH",
		"PHHHwHHHHHwHHl",
		"wwwlwwwwwwlwwl",
		".llllllllllll.",
		".wl........lu.",
		".wl........lu.",
	]
	var full: Array = trough.duplicate()
	full[0] = "...YzL.Yz.o..."
	full[1] = "PYzzLgzzzoogzw"
	full[2] = "HzYzzzZzYzzoZH"
	full[3] = "HZzZzYzZzzZzZH"
	_add("feeding_trough", [_grounded(_pic(16, 16, 1, 4, trough), 7.5), _grounded(_pic(16, 16, 1, 4, full), 7.5)], "feeding trough", ["empty", "full"])


## nodes/sapling.png: a planted sapling growing up (SPEC 11.4), one frame per third of its time.
func _sapling() -> void:
	if _icon_only:
		return
	var sprout: Canvas = _pic(16, 16, 4, 9, [
		".LL..Lg.",
		".gLg.gj.",
		"..gjLg..",
		"...Lj...",
		"..ugju..",
		".uulluu.",
	])
	var small: Canvas = _pic(16, 16, 3, 3, [
		"....LLg...",
		"..LLLggj..",
		".LLggLgjg.",
		".gggLgjgj.",
		"LLgjgjgLgj",
		"ggjgLggjjj",
		".jjgggjjj.",
		"...jHjj...",
		"....Hl....",
		"....Hl....",
		"...uHlu...",
		"..uulluu..",
	])
	var young: Canvas = _pic(16, 24, 1, 2, [
		".....LLLg.....",
		"...LLLLgggj...",
		"..LLLggLggjj..",
		"..LLgggggLgj..",
		".LLgggLLgggjj.",
		".LgLLggggggjj.",
		"LLggLgggLLggjj",
		"LgggggLgggggjj",
		"gggLgggggjgjjj",
		".jggggLgjgjjj.",
		".jjggjggjjjjj.",
		"..jjjjgjjjjj..",
		"....jjHwjj....",
		"......Hw......",
		"......Hw......",
		"......Hl......",
		"......Hl......",
		"......Hl......",
		".....uHwu.....",
		"....uulllu....",
	])
	var frames: Array[Canvas] = []
	for s: Canvas in [sprout, small]:
		var tall: Canvas = canvas(16, 24)
		tall.blit_image(s.img, 0, 8)
		frames.append(_grounded(tall, 5.0))
	frames.append(_grounded(young, 6.0))
	add_png("nodes/sapling.png", strip(frames), {
		"purpose": "planted sapling: 3 growth stages (one per third of its time), then it is a tree",
		"cell": [16, 24], "anchor": [8, 23], "frames": 3, "frame_names": ["sprout", "small", "young"],
	})


func _sprinkler(f: int) -> Canvas:
	# A turning arm with a nozzle at both ends on a steel foot; edge on in every third frame.
	var arm: Array = [".y.....y.", "yOq...yOq", ".OOyyyOq.", "..qqOqq..", "...SSm...", "...SSm...", "...Smd...", ".sSSmmdd.", "sSmmmmddd", "ddddddddd"]
	if f == 1:
		arm[0] = "...yOq..."
		arm[1] = "...yOq..."
		arm[2] = "..yOOqq.."
		arm[3] = "...OqQ..."
	var cv: Canvas = _pic(16, 16, 4, 5, arm)
	if f < 0:
		return cv
	# Drops on two arcs, further out every frame.
	var drops: Array[Array] = [
		[[3, 3], [2, 5], [1, 4], [12, 3], [13, 5], [14, 4], [6, 3], [9, 3]],
		[[2, 2], [1, 5], [0, 7], [13, 2], [14, 5], [15, 7], [7, 1], [4, 3], [11, 3]],
		[[0, 6], [1, 9], [0, 11], [15, 6], [14, 9], [15, 11], [3, 1], [12, 1], [2, 4], [13, 4]],
	]
	for d: Array in drops[f]:
		cv.px(d[0], d[1], c("WHITE"))
		cv.px(d[0], int(d[1]) + 1, c("SKY"))
	return cv


func _beehive(f: int) -> Canvas:
	var full: bool = f >= 0
	var cv: Canvas = _pic(16, 16, 2, 1, [
		"....YzzZ....",
		"...YzzzzZ...",
		"...ZZZZZA...",
		"..YzzzzzzZ..",
		"..YzzzzzzZ..",
		"..ZZZZZZZA..",
		".YzzzzzzzzZ.",
		".YzzuuuzzzZ.",
		".ZZu###uZZA.",
		".Yzu###uzzZ.",
		".YzzzzzzzzZ.",
		"HHHHHHHHHHHw",
		".wl......lu.",
		".wl......lu.",
	])
	if not full:
		return cv
	# Honey runs out of the door and over the board.
	for p: Vector2i in [Vector2i(6, 10), Vector2i(7, 10), Vector2i(6, 11), Vector2i(8, 10), Vector2i(6, 12), Vector2i(9, 7), Vector2i(9, 8), Vector2i(10, 7)]:
		cv.px(p.x, p.y, c("AMBER"))
	cv.px(6, 10, c("GOLD"))
	cv.px(9, 7, c("GOLD"))
	cv.px(6, 13, c("AMBER_LO"))
	# Two bees.
	for b: Vector2i in ([Vector2i(1, 5), Vector2i(13, 2)] if f == 0 else [Vector2i(0, 3), Vector2i(13, 4)]):
		cv.px(b.x, b.y, c("GOLD"))
		cv.px(b.x + 1, b.y, c("INK"))
		cv.px(b.x, b.y - 1, c("WHITE"))
	return cv


# --- Defence -----------------------------------------------------------------------

func _defence() -> void:
	var plate: Array = [
		"HHHHHHHHHHHHHw",
		"Hwwwwwwwwwwwwl",
		"Hwwwwwwwwwwwwl",
		"Hwwwwwwwwwwwwl",
		"H###wwwwww###l",
		"Hlllwwwwwwllll",
		"Hwwwwwwwwwwwwl",
		"Hwwww###wwwwwl",
		"Hwwwwlllwwwwwl",
		"Hwwwwwwwwwwwwl",
		"H###wwwwww###l",
		"wlllllllllllll",
	]
	var down: Canvas = _pic(16, 16, 1, 2, plate)
	var up: Canvas = _pic(16, 16, 1, 2, plate)
	for s: Vector2i in [Vector2i(3, 6), Vector2i(12, 6), Vector2i(7, 9), Vector2i(3, 12), Vector2i(12, 12)]:
		_spike(up, s)
	_add("spike_trap", [down, up], "spike trap, a floor plate you walk over", ["down", "up"])
	var ballista: Array[Canvas] = []
	var cannon: Array[Canvas] = []
	for shot: bool in [false, true]:
		for d: int in range(8):
			ballista.append(_ballista(d, shot))
			cannon.append(_cannon(d, shot))
	_add("ballista", ballista, "ballista: frames 0-7 loaded, 8-15 just shot; " + DIRS_DOC, [], {"directions": 8})
	_add("cannon", cannon, "cannon: frames 0-7 ready, 8-15 recoil; " + DIRS_DOC, [], {"directions": 8})
	var bells: Array[Canvas] = []
	for f: int in range(3):
		bells.append(_grounded(_bell(f), 7.0))
	_add("alarm_bell", bells, "alarm bell: still, then the 2-frame ringing loop", ["still", "ring_0", "ring_1"])


## A steel spike 6 px tall whose foot is centred on `at`.
func _spike(cv: Canvas, at: Vector2i) -> void:
	cv.stamp(PackedStringArray(["..#..", "..#..", ".#W#.", ".#W#.", "#WSd#", "#WSd#", "#####"]), at.x - 2, at.y - 5, _lg)


## Unit vector of direction `d` (0 = E, clockwise) in the tilted view.
func _aim(d: int) -> Vector2:
	var a: float = float(d) * PI / 4.0
	return Vector2(cos(a), sin(a) * 0.78)


## Round bar from `a` to `b`, `r` thick either side, lit from the top left; `k` = lo, mid, hi.
func _tube(cv: Canvas, a: Vector2, b: Vector2, r0: float, r1: float, k: PackedStringArray) -> void:
	var ab: Vector2 = b - a
	for y: int in range(cv.h):
		for x: int in range(cv.w):
			var p: Vector2 = Vector2(x + 0.5, y + 0.5)
			var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
			var off: Vector2 = p - (a + ab * t)
			var r: float = lerpf(r0, r1, t)
			if off.length() > r:
				continue
			var l: float = off.dot(Vector2(-0.6, -0.8)) / r
			cv.px(x, y, c(k[2] if l > 0.35 else (k[0] if l < -0.35 else k[1])))


func _ballista(d: int, shot: bool) -> Canvas:
	var cv: Canvas = canvas(24, 24)
	# Turntable on a stout foot.
	cv.stamp(PackedStringArray([
		"...wwwwww...",
		".wwwwwwwwll.",
		"lwwwwwwwwllu",
		".lllllllllu.",
		"...lllluu...",
		"..wwllluuu..",
		".wwlllluuuu.",
	]), 6, 16, _lg)
	cv.outline(c("INK"))
	var top: Canvas = canvas(24, 24)
	var dir: Vector2 = _aim(d)
	var side: Vector2 = _aim((d + 2) % 8)
	var o: Vector2 = Vector2(12, 12)
	var front: Vector2 = o + dir * 4.0
	var tips: Array[Vector2] = [front + side * 9.5 - dir * 3.0, front - side * 9.5 - dir * 3.0]
	_tube(top, o - dir * 6.5, front + dir * 1.5, 1.7, 1.7, ["WOOD_LO", "WOOD", "WOOD_HI"])
	for t: Vector2 in tips:
		var bend: Vector2 = front + (t - front) * 0.55 + dir * 1.2
		_tube(top, front, bend, 1.4, 1.3, ["WOOD", "WOOD_HI", "WOOD_PALE"])
		_tube(top, bend, t, 1.3, 1.0, ["WOOD", "WOOD_HI", "WOOD_PALE"])
		_tube(top, t - (t - bend) * 0.2, t, 1.1, 1.0, ["STONE", "STEEL", "WHITE"])
	top.outline(c("INK"))
	var nock: Vector2 = o - dir * 4.0 if not shot else front - dir * 2.5
	for t: Vector2 in tips:
		top.line(floori(t.x), floori(t.y), floori(nock.x), floori(nock.y), c("CREAM"))
	if not shot:
		var bolt: Canvas = canvas(24, 24)
		_tube(bolt, nock, o + dir * 8.0, 0.75, 0.75, ["CREAM", "CREAM", "CREAM"])
		_tube(bolt, o + dir * 7.6, o + dir * 10.0, 1.5, 0.6, ["STONE", "STEEL", "WHITE"])
		_tube(bolt, nock - dir * 0.6, nock + dir * 1.6, 1.4, 0.8, ["RED_LO", "RED", "RED"])
		bolt.outline(c("INK"))
		top.blit_image(bolt.img, 0, 0)
	cv.blit_image(top.img, 0, 0)
	shadow(cv, 12.0, 22.5, 8.0, 1.6)
	return cv


func _cannon(d: int, shot: bool) -> Canvas:
	var cv: Canvas = canvas(24, 24)
	var dir: Vector2 = _aim(d)
	var o: Vector2 = Vector2(12, 12) - (dir * 2.0 if shot else Vector2.ZERO)
	var iron: PackedStringArray = ["UI_INK_HI", "STONE_LO", "STONE"]
	# Carriage: a plank turntable with two wheels.
	cv.stamp(PackedStringArray([
		"....wwwwwwww....",
		"..wwHHHHHHwwww..",
		".wHHHwwwwwwwwll.",
		".lwwwwwwwwwwlll.",
		"..lllllllllllu..",
		"....uuuuuuuu....",
	]), 4, 14, _lg)
	for wx: int in [2, 15]:
		cv.stamp(PackedStringArray([".HHw..", "HuluwX", "wluluL", "HuGuwL", "wluluL", "wululL", ".lll.."]), wx, 15, legend({"H": "WOOD_HI", "w": "WOOD", "l": "WOOD_LO", "u": "UMBER", "G": "STEEL", "X": "WOOD_LO", "L": "WOOD_LO"}))
	cv.outline(c("INK"))
	var gun: Canvas = canvas(24, 24)
	var muzzle: Vector2 = o + dir * 8.0
	_tube(gun, o - dir * 4.5, o + dir * 7.0, 4.0, 2.7, iron)
	# Knob behind, two gold bands, a thicker lip.
	_tube(gun, o - dir * 7.6, o - dir * 7.0, 1.4, 1.4, iron)
	_tube(gun, muzzle - dir * 0.8, muzzle, 3.5, 3.5, ["STONE_LO", "STONE", "STONE_HI"])
	gun.outline(c("INK"))
	for s: float in [-2.6, 3.0]:
		_band(gun, o + dir * s, dir, 4.0 if s < 0.0 else 3.2)
	if d in [1, 2, 3]:
		# The bore faces the camera.
		var m: Vector2 = muzzle + dir * 0.8
		gun.ellipse(m.x, m.y, 2.6, 2.4 if d == 2 else 2.8, c("STONE"))
		gun.ellipse(m.x + 0.2, m.y + 0.2, 1.8, 1.7, c("INK"))
	elif d in [0, 4]:
		gun.vline(roundi(muzzle.x + dir.x * 3.0 - 0.5), 10, 13, c("INK"))
	cv.blit_image(gun.img, 0, 0)
	shadow(cv, 12.0, 22.0, 10.0, 1.8)
	return cv


## Gold band across a barrel at `at`.
func _band(cv: Canvas, at: Vector2, dir: Vector2, r: float) -> void:
	var ink: Color = c("INK")
	for y: int in range(cv.h):
		for x: int in range(cv.w):
			var off: Vector2 = Vector2(x + 0.5, y + 0.5) - at
			if absf(off.dot(dir.normalized())) > 0.7 or off.length() > r + 0.6 or not cv.solid(x, y) or cv.get_c(x, y) == ink:
				continue
			var l: float = off.dot(Vector2(-0.6, -0.8)) / r
			cv.px(x, y, c("SAND_HI" if l > 0.45 else ("AMBER" if l < -0.3 else "GOLD")))


func _bell(f: int) -> Canvas:
	var cv: Canvas = canvas(16, 24)
	cv.stamp(PackedStringArray([
		"PHHHHHHHHHHHHw",
		"wwwwwwwwwwwwwl",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hl........wu.",
		".Hwwwwwwwwwwu.",
		".Hllllllllllu.",
		".Hl........wu.",
		".Hl........wu.",
		"Hwwl......wllu",
		"lllu......uuuu",
	]), 1, 3, _lg)
	cv.outline(c("INK"))
	var bell: Canvas = canvas(16, 24)
	var rows: Array = [
		"...mm...",
		"..YGGa..",
		".YGGGaa.",
		".YGGGaa.",
		".YGGGaA.",
		"YGGGGaaA",
		"AAAAAAAA",
	]
	if f == 0:
		bell.stamp(PackedStringArray(rows), 4, 5, _lg)
		bell.box(7, 12, 8, 13, c("STONE_LO"))
	else:
		# Swung aside: every row leans a bit further, the clapper hits the rim.
		var lean: int = 1 if f == 1 else -1
		for i: int in rows.size():
			bell.stamp(PackedStringArray([rows[i]]), 4 + lean * [0, 0, 0, 1, 1, 1, 1][i], 5 + i, _lg)
		# The rim tilts: one side drops a pixel.
		var low: int = 4 + lean + (0 if lean < 0 else 5)
		bell.box(low, 12, low + 2, 12, c("AMBER_LO"))
		var cx: int = 7 - lean * 2
		bell.box(cx, 12, cx + 1, 13, c("STONE_LO"))
	bell.outline(c("INK"))
	cv.blit_image(bell.img, 0, 0)
	if f > 0:
		for s: Vector2i in ([Vector2i(0, 7), Vector2i(0, 11), Vector2i(15, 9)] if f == 1 else [Vector2i(15, 7), Vector2i(15, 11), Vector2i(0, 9)]):
			cv.px(s.x, s.y, c("SAND_HI"))
	return cv


# --- Lights ------------------------------------------------------------------------

func _lights() -> void:
	# On a wall: frames 0-2 on the front of the wall to the north, 3-5 and 6-8 sticking out
	# from the wall to the west and to the east.
	var torches: Array[Canvas] = []
	for f: int in range(3):
		var cv: Canvas = _pic(16, 32, 5, 9, [
			".TTTT.",
			".TTTw.",
			"..Hl..",
			"dmHlmd",
			"..Hl..",
			"..lu..",
		])
		_st._small_flame(cv, 7, 8, f)
		torches.append(cv)
	for east: bool in [false, true]:
		for f: int in range(3):
			var cv: Canvas = _pic(16, 32, 0, 16, [
				"....TTTT",
				"....TTTw",
				"S...wl..",
				"mS.wl...",
				"mSwl....",
				"mSl.....",
				"m.......",
			])
			_st._small_flame(cv, 5, 15, f)
			if east:
				cv.flip_x()
			torches.append(cv)
	_add("wall_torch", torches, "torch on a wall, 3-frame loops: frames 0-2 on the front of the wall to the north (it hangs over that tile), 3-5 on a wall to the west, 6-8 on a wall to the east",
			["north_0", "north_1", "north_2", "west_0", "west_1", "west_2", "east_0", "east_1", "east_2"])
	var lamps: Array[Canvas] = []
	for f: int in range(3):
		lamps.append(_grounded(_street_lamp(f), 4.0))
	_add("street_lamp", lamps, "street lamp: 3-frame loop")
	var braziers: Array[Canvas] = []
	for f: int in range(4):
		braziers.append(_grounded(_brazier(f - 1), 5.5))
	_add("brazier", braziers, "brazier (warms like a campfire): unlit, then a 3-frame flame loop", ["unlit", "lit_0", "lit_1", "lit_2"])
	var stars: Array[Canvas] = []
	for f: int in range(4):
		stars.append(_grounded(_star_lamp(f), 4.5))
	_add("star_lamp", stars, "star lamp: 4-frame twinkle loop")


func _street_lamp(f: int) -> Canvas:
	var cv: Canvas = _pic(16, 32, 3, 1, [
		"....ds....",
		"...dssd...",
		"..dmssmd..",
		".dddddddd.",
		"..mGYYGd..",
		"..mYWWGd..",
		"..mYWYGd..",
		"..mGYYad..",
		"..mGGaad..",
		".dddddddd.",
		"...dmmd...",
		"....sd....",
		"....sd....",
		"..d.sd.d..",
		"...dsdd...",
		"....sd....",
		"....sd....",
		"....sd....",
		"....sd....",
		"....sd....",
		"....sd....",
		"....sd....",
		"....sd....",
		"...dsdd...",
		"....sd....",
		"....sd....",
		"...smdd...",
		"..smmddd..",
		"..dddddd..",
	])
	# The flame breathes; a sparkle walks round the glass.
	if f == 1:
		cv.box(7, 6, 8, 7, c("SAND_HI"))
		cv.px(7, 6, c("WHITE"))
	elif f == 2:
		cv.box(7, 6, 8, 8, c("WHITE"))
		cv.px(6, 7, c("SAND_HI"))
	for s: Vector2i in [[Vector2i(3, 5), Vector2i(13, 9)], [Vector2i(13, 4), Vector2i(2, 8)], [Vector2i(3, 10), Vector2i(12, 2)]][f]:
		cv.px(s.x, s.y, c("GOLD"))
	return cv


func _brazier(f: int) -> Canvas:
	var cv: Canvas = _pic(16, 20, 2, 9, [
		".s.sSSmm.d..",
		"SSmmmmmmmdd.",
		"sm44444444dd",
		".sSmmmmmddd.",
		"..smmmmddd..",
		"...Smmmdd...",
		"..d..md..k..",
		".d...md...k.",
		".d..dddd..k.",
	])
	if f < 0:
		cv.box(5, 10, 10, 11, c("ASH"))
		cv.px(6, 10, c("ASH_HI"))
		cv.px(9, 11, c("ASH_HI"))
		return cv
	cv.box(4, 11, 11, 11, c("EMBER"))
	_st._flame(cv, 8, 11, 9, f)
	return cv


func _star_lamp(f: int) -> Canvas:
	var cv: Canvas = canvas(16, 24)
	cv.stamp(PackedStringArray([
		"......GG......",
		"..G...ya...a..",
		"..G...ya...a..",
		"..Ga..ya..aA..",
		"...Gaayaaaa...",
		".....Gaa......",
		"......ya......",
		"......ya......",
		"....GGaaaa....",
		"...GaaaaaAA...",
	]), 1, 13, _lg)
	cv.outline(c("INK"))
	var bob: int = [0, -1, -1, 0][f]
	var star: Canvas = canvas(16, 24)
	star.stamp(PackedStringArray([
		".....3......",
		"....3W3.....",
		"....3W32....",
		"33333W322222",
		".3WWWW33222.",
		"..33WW3322..",
		"...3W3322...",
		"..33333222..",
		"..332.2221..",
		".32.....21..",
	]), 2, 2 + bob, _lg)
	star.outline(c("STAR_LO"))
	cv.blit_image(star.img, 0, 0)
	var twinkles: Array[Array] = [[Vector2i(2, 2), Vector2i(13, 10)], [Vector2i(13, 2)], [Vector2i(1, 10), Vector2i(12, 1)], [Vector2i(3, 1), Vector2i(14, 5)]]
	for t: Vector2i in twinkles[f]:
		cv.px(t.x, t.y, c("WHITE"))
		if f % 2 == 0:
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				cv.px(t.x + d.x, t.y + d.y, c("STAR_HI"))
	return cv


# --- Stations and chests -----------------------------------------------------------

## Teleporter colours in frame order: light, mid, dark.
const GATES: Dictionary[String, Array] = {
	"blue": ["SKY", "BLUE_HI", "WATER_DEEP"], "green": ["GREEN_HI", "GREEN", "GREEN_LO"],
	"red": ["RED_HI", "RED", "RED_LO"], "purple": ["STAR_HI", "STAR", "STAR_LO"],
}


func _stations() -> void:
	var gates: Array[Canvas] = []
	var names: Array = []
	for id: String in GATES:
		for f: int in range(5):
			gates.append(_teleporter(GATES[id], f - 1))
			names.append("%s_%s" % [id, "idle" if f == 0 else "active_%d" % (f - 1)])
	_add("teleporter", gates, "teleporter pad, 4 colours x 5 frames: frame = colour * 5 for the resting pad, + 1..4 for the active loop (linked, or someone travelling)",
			names, {"colors": GATES.keys(), "frames_per_color": 5})
	var pots: Array[Canvas] = []
	for f: int in range(4):
		pots.append(_grounded(_cauldron(f - 1), 6.5))
	_add("cauldron", pots, "cauldron (potion station): cold, then a 3-frame bubbling loop", ["cold", "brewing_0", "brewing_1", "brewing_2"])
	_add("moon_chest", [_grounded(_moon_chest(0), 7.5), _grounded(_moon_chest(1), 7.5), _grounded(_moon_chest(2), 7.5)],
			"moon chest (blood moon reward): closed, closed with a glint (alternate slowly), open", ["closed", "glint", "open"])


func _teleporter(k: Array, f: int) -> Canvas:
	var cv: Canvas = canvas(16, 24)
	var hi: Color = c(k[0])
	var mid: Color = c(k[1])
	var lo: Color = c(k[2])
	# Stone ring, flat on the ground, thicker towards the camera.
	cv.ellipse(8.0, 17.6, 7.0, 5.2, c("STONE_LO"))
	cv.ellipse(8.0, 16.2, 7.0, 5.2, c("STONE"))
	for y: int in range(10, 18):
		for x: int in range(16):
			if Canvas.in_ellipse(x, y, 8.0, 16.2, 7.0, 5.2) and not Canvas.in_ellipse(x, y, 8.6, 17.0, 7.0, 5.2):
				cv.px(x, y, c("STONE_HI"))
	cv.ellipse(8.0, 16.2, 5.0, 3.5, c("UI_INK"))
	cv.ellipse(8.0, 16.6, 4.4, 2.9, lo)
	cv.outline(c("INK"))
	# Gems set in the ring.
	for g: Vector2i in [Vector2i(7, 21), Vector2i(2, 18), Vector2i(12, 18)]:
		cv.box(g.x, g.y - 1, g.x + 1, g.y - 1, hi if f >= 0 else mid)
		cv.px(g.x + 1, g.y - 1, mid if f >= 0 else lo)
	if f < 0:
		cv.box(6, 16, 9, 16, mid)
		cv.box(7, 15, 8, 15, mid)
		return cv
	# Swirl: two arms turning a quarter per frame, light rising out of it.
	for i: int in range(26):
		var t: float = float(i) / 26.0
		for arm: int in 2:
			var a: float = t * 4.2 + float(arm) * PI - float(f) * PI / 4.0
			cv.px(floori(8.0 + cos(a) * 4.6 * t), floori(16.7 + sin(a) * 3.0 * t), hi if t < 0.75 else mid)
	cv.box(7, 16, 8, 16, c("WHITE"))
	var veil: Color = mid
	for y: int in range(3, 16):
		veil.a = 0.10 + 0.32 * float(y - 3) / 12.0
		for x: int in range(3, 13):
			if (x + y + f) % 4 == 0 and not Canvas.in_ellipse(x, y, 8.0, 16.6, 4.4, 2.9):
				cv.px(x, y, veil)
	for m: int in 5:
		var x: int = [4, 11, 7, 9, 5][m]
		var y: int = 14 - (([0, 5, 9, 3, 7][m] + f * 3) % 12)
		cv.px(x, y, c("WHITE") if y > 7 else hi)
		cv.px(x, y + 1, hi if y > 7 else mid)
	return cv


func _cauldron(f: int) -> Canvas:
	var cv: Canvas = _pic(16, 20, 1, 6, [
		"..dddddddddd..",
		".dJJJJJJJJJJk.",
		"dJJJJJJJJJJJJk",
		"mdddddddddddkk",
		".iiiiiiiiiiii.",
		"dmvviiiiiiiiid",
		"dsvviiiiiiiiid",
		".mvviiiiiiii#.",
		".vviiiiiiiii#.",
		"..viiiiiii##..",
		"..ii######ii..",
		"..ii......##..",
	])
	if f < 0:
		return cv
	for y: int in range(7, 9):
		for x: int in range(2, 14):
			if cv.get_c(x, y) == c("PINE_LO"):
				cv.px(x, y, c("GREEN_LO" if y == 7 else "GREEN"))
	# Bubbles: [x, y, size] per frame, and steam.
	var bubbles: Array = [[[4, 7, 2], [9, 8, 1], [11, 6, 2]], [[6, 6, 2], [10, 7, 2], [3, 8, 1]], [[8, 6, 3], [4, 7, 1], [12, 7, 1]]][f]
	for b: Array in bubbles:
		var size: int = b[2]
		cv.box(b[0], int(b[1]), int(b[0]) + size - 1, int(b[1]) + size - 1, c("GREEN_HI"))
		cv.px(int(b[0]) + size - 1, int(b[1]) + size - 1, c("GREEN"))
		if size == 3:
			cv.px(b[0], b[1], c("WHITE"))
	for p: Array in [[[5, 3], [10, 1], [11, 4]], [[4, 2], [9, 4], [12, 3]], [[5, 1], [7, 3], [11, 2]]][f]:
		cv.px(p[0], p[1], c("GREEN_HI"))
		cv.px(p[0], int(p[1]) + 1, c("GREEN"))
	# Coals under it.
	for x: int in range(5, 11):
		cv.px(x, 17, c(["EMBER", "EMBER_HI", "EMBER_LO"][(x + f) % 3]))
	return cv


func _moon_chest(f: int) -> Canvas:
	var cv: Canvas = canvas(16, 20)
	if f < 2:
		cv.stamp(PackedStringArray([
			"..VVVVVVVVVV..",
			".Vvvvvvvvvvvi.",
			"sVvvvvvvvvvviS",
			"SvvvvYYYvvvviS",
			"SvvvYYvvvvvviS",
			"SvvvYYvvvvvvim",
			"SvvvvYYYvvvvim",
			"mmmmmmmmmmmmmd",
			"SsSSSSssSSSSSm",
			"SviiiiGaiiiiim",
			"SviiiiGAiiiiim",
			"mviiiiiiiiiiid",
			"mviiiiiiiiiiid",
			"mSmmmmmmmmmmdd",
		]), 1, 4, _lg)
	else:
		cv.stamp(PackedStringArray([
			".iiiiiiiiiiii.",
			"SiYYiiiiiiYiiS",
			"SYiiiiYiiiiiiS",
			"SiYYiiiiiYiiiS",
			"mddddddddddddm",
			"SWWWWWWWWWWWWm",
			"S3Y33GG3BK3Y3m",
			"S32GGaG3KbK32m",
			"SsSSSSssSSSSSm",
			"SviiiiGaiiiiim",
			"Sviiiiiiiiiiim",
			"mviiiiiiiiiiid",
			"mviiiiiiiiiiid",
			"mSmmmmmmmmmmdd",
		]), 1, 4, _lg)
	cv.outline(c("INK"))
	if f == 1:
		for p: Vector2i in [Vector2i(3, 6), Vector2i(12, 13)]:
			cv.px(p.x, p.y, c("WHITE"))
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				cv.px(p.x + d.x, p.y + d.y, c("STAR_HI"))
	if f == 2:
		for p: Vector2i in [Vector2i(3, 1), Vector2i(8, 0), Vector2i(12, 2), Vector2i(6, 2)]:
			cv.px(p.x, p.y, c("STAR_HI"))
	return cv


# --- Dragon egg --------------------------------------------------------------------

func _dragon_egg() -> void:
	# The dragon's own colours: its red scales, speckles that glow like its belly.
	var egg: Dictionary[String, Color] = legend({"4": "EMBER_HI", "5": "EMBER_DARK", "6": "EMBER_LO", "7": "EMBER_MID"})
	var shell: Dictionary[String, Color] = legend({"4": "EMBER_DEEP", "5": "EMBER_DARK", "6": "EMBER_LO", "7": "EMBER_MID"})
	var frames: Array[Canvas] = []
	for f: int in range(5):
		var cv: Canvas = canvas(16, 20)
		if f < 4:
			cv.stamp(PackedStringArray([
				"....6776....",
				"...677766...",
				"..67776665..",
				"..77466665..",
				".6764566655.",
				".7766666655.",
				".7666674665.",
				"677666645665",
				"676666666655",
				"676466666655",
				"666456667455",
				"666666664555",
				".6666666555.",
				".5666665555.",
				"..55555555..",
			]), 2, 2, egg)
		else:
			# Hatched: the lower shell with a jagged rim.
			cv.stamp(PackedStringArray([
				".7...7...6..",
				"677.676.665.",
				"674647464655",
				"644444444455",
				"776444446655",
				"677766666555",
				".6666666555.",
				".5666665555.",
				"..55555555..",
			]), 2, 8, shell)
		# Straw nest.
		cv.stamp(PackedStringArray([
			"zZ..........zZ",
			"YzZzYzZzzYzZzZ",
			"ZzzZzzYzZzzZzA",
			".ZAZzZZAZzZAA.",
		]), 1, 15, _lg)
		cv.outline(c("INK"))
		var cracks: Array[Array] = []
		if f >= 2 and f < 4:
			cracks.append([Vector2i(3, 8), Vector2i(5, 10), Vector2i(7, 8), Vector2i(9, 10)])
		if f == 3:
			cracks.append([Vector2i(9, 10), Vector2i(11, 8), Vector2i(13, 10)])
			cracks.append([Vector2i(7, 8), Vector2i(8, 5), Vector2i(6, 3)])
			cracks.append([Vector2i(5, 10), Vector2i(6, 13)])
		for l: Array in cracks:
			for i: int in range(l.size() - 1):
				cv.line(l[i].x, l[i].y, l[i + 1].x, l[i + 1].y, c("INK"))
		if f == 3:
			# Something glows inside.
			for p: Vector2i in [Vector2i(7, 9), Vector2i(10, 10), Vector2i(8, 9)]:
				cv.px(p.x, p.y, c("EMBER_PALE"))
		if f == 1:
			for p: Vector2i in [Vector2i(0, 6), Vector2i(1, 4), Vector2i(15, 6), Vector2i(14, 4)]:
				cv.px(p.x, p.y, c("EMBER_HI"))
		frames.append(_grounded(cv, 7.0))
	_add("dragon_egg", frames, "dragon egg in a straw nest: whole, warm (alternate with whole when it lies by a fire), small crack, big cracks, empty shell",
			["whole", "warm", "crack_light", "crack_heavy", "hatched"])
