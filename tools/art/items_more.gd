extends "res://tools/art/art_module.gd"
## Item icons of version 2.0 (docs/SPEC.md 11.3 to 11.7), appended to the atlas by items.gd.
## Pictures are rows of letters (Furniture.KEYS), centred in the 16x16 cell and outlined;
## structures use a cut of their own sprite wherever that is still readable at 16 px.

const Furniture := preload("res://tools/art/furniture.gd")
const BuildPieces := preload("res://tools/art/build_pieces.gd")

## Colour ramps of the new tool tiers: light, mid, dark.
const OBSIDIAN: PackedStringArray = ["STAR_HI", "PURPLE", "UI_SELECT"]
const STAR: PackedStringArray = ["WHITE", "STAR_HI", "STAR"]

var _fu: Furniture = null
var _bp: BuildPieces = null
var _lg: Dictionary[String, Color] = {}


func _init(palette: Dictionary[String, Color]) -> void:
	super(palette)
	_fu = Furniture.new(palette)
	_bp = BuildPieces.new(palette)
	_lg = legend(Furniture.KEYS)


## All new icons as [item id, 16x16 canvas], in atlas order. `shapes` = the tool templates of
## items.gd: "sword", "axe", "pickaxe".
func icons(shapes: Dictionary[String, PackedStringArray]) -> Array[Array]:
	var out: Array[Array] = []
	_food(out)
	_animal_goods(out)
	_materials(out)
	_gear(out, shapes)
	_potions(out)
	_structures(out)
	_thrown(out)
	for e: String in _fu.errors + _bp.errors:
		errors.append(e)
	return out


## `rows` centred in a cell, outlined.
func _icon(rows: Array, swap: Dictionary[String, String] = {}, outlined: bool = true) -> Canvas:
	var width: int = 0
	for r: String in rows:
		width = maxi(width, r.length())
	var lg: Dictionary[String, Color] = _lg.duplicate()
	for k: String in swap:
		lg[k] = c(swap[k])
	var cv: Canvas = canvas(16, 16)
	cv.stamp(PackedStringArray(rows), (16 - width) >> 1, (16 - rows.size() + 1) >> 1, lg)
	if outlined:
		cv.outline(c("INK"))
	return cv


## Rows y0..y1 of a finished frame, the first one at row `to`; the ground shadow is left out.
func _cut(frame: Canvas, y0: int, y1: int, to: int = 0) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var x0: int = (frame.w - 16) >> 1
	for y: int in range(y0, y1 + 1):
		for x: int in range(16):
			var col: Color = frame.get_c(x + x0, y)
			if col.a > 0.5:
				cv.px(x, y - y0 + to, col)
	# The frame has its outline already; only the cut edge below needs one.
	var ink: Color = c("INK")
	var last: int = y1 - y0 + to
	for x: int in range(16):
		if last < 15 and cv.solid(x, last) and cv.get_c(x, last) != ink:
			cv.px(x, last + 1, ink)
	return cv


# --- Food --------------------------------------------------------------------------

func _food(out: Array[Array]) -> void:
	out.append(["raw_chicken", _bird(["ROSE_LO", "ROSE", "ROSE_HI"])])
	out.append(["roast_chicken", _bird(["WOOD_LO", "WOOD_HI", "AMBER_HI"])])
	var chop: Array = [
		"....WWWWWW....",
		"..WWffffffWW..",
		".WffhhffffffW.",
		".WfhhffmfffffW",
		"Wffhffffffmffd",
		"WfffffWWffffdd",
		"WffmffWWffffd.",
		".WfffffffffdW.",
		".WWfffffddW...",
		"...WWWWW......",
	]
	out.append(["raw_pork", _icon(chop, {"W": "CREAM", "f": "ROSE", "h": "ROSE_HI", "m": "ROSE_LO", "d": "ROSE_LO"})])
	out.append(["pork_chop", _icon(chop, {"W": "WOOD_PALE", "f": "WOOD", "h": "WOOD_HI", "m": "UMBER", "d": "WOOD_LO"})])
	var beef: Array = [
		"..ffffff......",
		".fhhfffffWW...",
		"fhhffWffffWWf.",
		"fhffffWffffWff",
		"ffWWffWWWWWWfd",
		"fffWWWWfffffff",
		"ffffffWffWWffd",
		".fffffWfffWfdd",
		"..fffffffffdd.",
		"....ffffffd...",
	]
	out.append(["raw_beef", _icon(beef, {"W": "CREAM", "f": "RED", "h": "RED_HI", "d": "RED_LO"})])
	var steak: Array = beef.duplicate()
	steak[2] = "fhhffWfuffWWf."
	steak[5] = "fufWWWWffuffff"
	steak[6] = "ffuuffWffWWfud"
	steak[7] = ".fffuuWuffWfdd"
	out.append(["steak", _icon(steak, {"W": "CREAM", "f": "WOOD", "h": "WOOD_HI", "d": "WOOD_LO", "u": "UMBER"})])
	var leg: Array = [
		"......fffff...",
		"....ffhhffff..",
		"...ffhhfffffd.",
		"...fhhffffffd.",
		"...fhffffffdd.",
		"...ffffffffdd.",
		"....ffffffdd..",
		"....Wffffdd...",
		"...CWffdd.....",
		".C.CWT........",
		"CWCWT.........",
		"CWWT..........",
		".TWT..........",
		"..T...........",
	]
	out.append(["raw_mutton", _icon(leg, {"f": "BRICK", "h": "BRICK_HI", "d": "BRICK_LO"})])
	out.append(["mutton_chop", _icon([
		"...WW...WW....",
		"..WWW..WWW..W.",
		"...Wp...Wp.WWW",
		"...Wp...Wp.Wp.",
		"...Wp...Wp.Wp.",
		"..HHwH.HHwHpw.",
		".HPPHwwHPHwwwl",
		"HPPHHwHPPHwwll",
		"HPHwwwHPHwwlll",
		"HHwwwlHHwwwlll",
		".wwwll.wwwlll.",
		"..lll...lll...",
	])])
	out.append(["raw_venison", _icon([
		"....eeeeee....",
		"..eerRRreeee..",
		".erRRrreeRree.",
		"erRrreerrreee4",
		"erreeCeeeeree4",
		"errCCeeCCeee44",
		"eeeeeCCeeeee4.",
		".eereeeeeee44.",
		"..eeeeee4444..",
		"....4444......",
	])])
	out.append(["venison_steak", _icon([
		"....llllll....",
		"..llwHHwllll..",
		".lwHHwuuwwllu.",
		"lwHwuullwwlluu",
		"lwwullwwuullu4",
		"llllwwuullllu4",
		"lllluullwlluu.",
		".rrullllluuL..",
		"rRrrgllluuLgg.",
		"rrrrLg.....g..",
	])])
	var fish: Array = [
		".......tt.....",
		".....ttttt....",
		"...hhhhhhhh..t",
		"..hhhhmmmmhm.t",
		".h#hmmmmmmmmtt",
		"hhhmgmmmmmmmtt",
		"bbmmgmmmmmmm.t",
		".bbbmmmmmbb..t",
		"...bbbbbbb....",
		".....t..t.....",
	]
	out.append(["raw_fish", _icon(fish, {"h": "STONE_HI", "m": "STONE", "b": "WHITE", "t": "STONE_LO", "g": "STONE_LO"})])
	var baked: Array = fish.duplicate()
	baked[4] = ".h#hmmgmmgmmtt"
	baked[5] = "hhhmgmmgmmgmtt"
	baked[6] = "bbmmgmmgmmgm.t"
	out.append(["cooked_fish", _icon(baked, {"h": "AMBER_HI", "m": "WOOD_HI", "b": "WOOD_PALE", "t": "WOOD_LO", "g": "WOOD_LO"})])
	out.append(["raw_salmon", _icon(fish, {"h": "ROSE_LO", "m": "RED_HI", "b": "CREAM", "t": "BRICK", "g": "BRICK"})])
	out.append(["golden_fish", _golden_fish(fish)])
	out.append(["pufferfish", _icon([
		"....o...o.....",
		".o..yyyyy..o..",
		"..yyGGGGGyy...",
		".yGGGGGGGGGy.o",
		"yGGGaGGaGGGGoo",
		"y##GGGGGGaGGoo",
		"yW#GGGGGGGGGaa",
		"CCCGGaGGGGGa.a",
		"XCCCCCCCGGGa..",
		".CCCCCCCCCa..a",
		"..CWWWWWCa....",
		".a..CCCC..a...",
		"....a...a.....",
	])])
	out.append(["fish_stew", _icon([
		"...C...C......",
		"....C...C.....",
		"...C...C...h..",
		"..........hh..",
		"..wwwwwwwwhww.",
		".wooKKooohoool",
		"woKKKKoRooLool",
		"woKKooooLoRool",
		"Hwwoooooooowwl",
		"HHwwwwwwwwwwll",
		".HHwwwwwwwwll.",
		"..HHwwwwwlll..",
		"...wwllllll...",
	], {"h": "STONE_HI", "K": "WHITE", "o": "ORANGE"})])
	out.append(["egg", _icon([
		"....WW....",
		"..WWWWCC..",
		".WWWWCCCp.",
		".WWWCCCCp.",
		"WWWCCCCCCp",
		"WWCCCCCCpp",
		"WCCCCCCCpp",
		"CCCCCCCppT",
		"CCCCCCCppT",
		".CCCCpppT.",
		".pCppppTT.",
		"...TTTT...",
	])])
	out.append(["fried_egg", _icon([
		"....WWWWW.....",
		"..WWWWWWWWW...",
		".WWWWWWWWWWWW.",
		".WWWGGGGWWWWWp",
		"WWWGYYGGaWWWWp",
		"WWGGYGGGaaWWWp",
		"WWGGGGGGaaWWp.",
		"WWGGGGGaaWWWp.",
		".WWaaaaaWWWpp.",
		".WWWWWWWWWp...",
		"...pWWWppp....",
		".....ppp......",
	])])
	out.append(["omelette", _icon([
		"....GGGGG.....",
		"..GGYYYGGGGG..",
		".GYYYGGGGrGGG.",
		".GYYGLGGGGGGGa",
		"GYYGGGGGLGGGaa",
		"GYGGrGGGGGGGaa",
		"GGGGGGGGGaaaaA",
		"aaGGGGaaaaaLAA",
		"rrLaaaaaLrrLgA",
		".AALgrrLLgAAA.",
		"..AAAAAAAAA...",
	])])
	out.append(["cake", _icon([
		"......r.......",
		".....rRr......",
		"......r.......",
		"...WWWWWWWW...",
		"..WWWWWWWWWW..",
		".WXWWWXWWWXWC.",
		".WWWWWWWWWWWC.",
		".CWCCWWCCWWCT.",
		".PCPPCCPPCCPw.",
		".PPPPPPPPPPPw.",
		".XXXXXXXXXXXe.",
		".PPPPPPPPPPPw.",
		".wHHHHHHHHHwl.",
		"mSSSSSSSSSSSSd",
	])])
	out.append(["honey", _icon([
		"...wwwwwww...",
		"..wHHHHHHHl..",
		"...lllllll...",
		"..yaaaaaaaA..",
		".yGaaaaaaaaA.",
		"yGGaaaaaaaaaA",
		"yGpppppppppaA",
		"yGpp#GGG#ppaA",
		"yGppG#G#GppaA",
		"yGpppppppppaA",
		"yaaaaaaaaaaAA",
		".aaaaaaaaaAA.",
		"..AAAAAAAAA..",
	])])


## Plucked or roast bird on its back, a drumstick towards us; `k` = lo, mid, hi.
func _bird(k: PackedStringArray) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	lump(cv, 6.8, 7.6, 5.4, 4.4, k[0], k[1], k[2])
	cv.stamp(PackedStringArray(["l.l.", "ll.l"]), 1, 12, _lg)
	cv.box(1, 12, 5, 13, Color(0, 0, 0, 0))
	var leg: Canvas = canvas(16, 16)
	leg.thick_line(11, 10, 13, 12, 2, c("CREAM"))
	leg.box(14, 11, 14, 12, c("CREAM"))
	leg.box(12, 14, 13, 14, c("CREAM"))
	leg.px(14, 13, c("TAN"))
	lump(leg, 9.0, 8.6, 3.2, 3.0, k[0], k[1], k[2])
	for y: int in 16:
		for x: int in 16:
			# A shaded rim keeps the leg apart from the body.
			if leg.solid(x, y):
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if cv.solid(x + d.x, y + d.y) and not leg.solid(x + d.x, y + d.y):
						cv.px(x + d.x, y + d.y, c(k[0]))
	cv.blit_image(leg.img, 0, 0)
	cv.outline(c("INK"))
	return cv


func _golden_fish(fish: Array) -> Canvas:
	var cv: Canvas = _icon(fish, {"h": "SAND_HI", "m": "GOLD", "b": "WHITE", "t": "ORANGE", "g": "AMBER"})
	for p: Vector2i in [Vector2i(3, 3), Vector2i(13, 13)]:
		cv.px(p.x, p.y, c("WHITE"))
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			cv.px(p.x + d.x, p.y + d.y, c("GOLD"))
	return cv


# --- Animal products, fishing, farm tools ------------------------------------------

func _animal_goods(out: Array[Array]) -> void:
	out.append(["feather", _icon([
		"..........WWW.",
		"........WWWWWs",
		"......WWWWWWss",
		".....WWWWWsWs.",
		"....WWWWsWWss.",
		"...WWWWsWWWs..",
		"..WWWWsWWWs...",
		"..WWWsWWsss...",
		"..WWsWWWs.....",
		"..WsWWss......",
		"..mWss........",
		".m............",
		"m.............",
	])])
	out.append(["wool", _wool()])
	out.append(["truffle", _icon([
		"....llll......",
		"..llwwwlll....",
		".lwwllwwlluu..",
		"lwwlluullwllu.",
		"lwluuluuwwlluu",
		"llluwwluullluu",
		"ulluwlluulluu4",
		"uullluulluuu44",
		".uuluuulluu44.",
		"..44uuuuu44...",
		"....44444.....",
	])])
	var pail: Array = [
		"...mmmmmmm....",
		"..m.......m...",
		".m.........m..",
		".SSSSSSSSSSS..",
		"Skkkkkkkkkkkm.",
		"Sskkkkkkkkkmd.",
		".SsssssSSSmd..",
		".SsWsSSSSmmd..",
		".SsWSSSSSmmd..",
		".dmmmmmmmddd..",
		"..SsSSSSmmd...",
		"..SsSSSSmmd...",
		"..mmmmmmddd...",
		"...ddddddd....",
	]
	out.append(["bucket", _icon(pail)])
	for fill: Array in [["bucket_water", "Kbbbbbbbbbbbm", "KKbbKKbbbbbm"], ["bucket_milk", "WWWWWWWWWWWpm", "WWWWWWWWWppm"]]:
		var full: Array = pail.duplicate()
		full[4] = "S" + fill[1].substr(1, 11) + "m."
		full[5] = "Ss" + fill[2].substr(1, 9) + "md."
		out.append([fill[0], _icon(full)])
	out.append(["milk", _icon([
		"...bBb...",
		"...bbb...",
		"...sWs...",
		"...sWs...",
		"..sWWWs..",
		".sWWWWWs.",
		"sWWWWWWps",
		"sWWWWWWps",
		"sWWBBWWps",
		"sWBWWBWps",
		"sWWBBWWps",
		"sWWWWWpps",
		"sWWWWpppm",
		".mmmmmmm.",
	])])
	out.append(["saddle", _icon([
		"...ww.........",
		"..wHHw.....ww.",
		"..wHwwl...wHwl",
		"..lwwwwlllwwwl",
		"..lHHwwwwwwwl.",
		"rrlwHHHHwwwlrr",
		"rRrlwwwwwwlrre",
		"rRrrllllllrrre",
		"rGrrrrllrrrrGe",
		"rrrrrrllrrrree",
		"eeeee.ll.eeeee",
		"......SS......",
		".....S..m.....",
		".....mmmm.....",
	])])
	out.append(["fishing_rod", _icon([
		"...........wHP",
		"..........wH.C",
		".........wH..C",
		"........wH...C",
		".......wH....C",
		"......wH.....C",
		".....wH......C",
		"....wH.......r",
		"...lw.......rr",
		".SSlu.......WW",
		"SdSu........S.",
		"dSu.........S.",
		"luu.......S.S.",
		"uu.........SS.",
	])])
	out.append(["bait", _icon([
		".....RRR......",
		"....RXXXX.....",
		"...RXX..XX....",
		"...XX...XX.RR.",
		"...XX....XRXXX",
		"..SXXSSSSXXSXX",
		".SkXXkkkkkkkSX",
		".SkkXkkkkkkkm.",
		".sSSSSSSSSSmm.",
		".srrrrrrrrrrd.",
		".srCrCrCrCrrd.",
		".srrrrrrrrrrd.",
		".SSSSSSSmmmmd.",
		"..mmmmmmmddd..",
	], {"X": "PINK", "R": "BLUSH"})])
	out.append(["old_boot", _icon([
		"..lwwwwwl.....",
		"..luuuuuul....",
		"..Hwwwwwwl....",
		"..Hwllwwwl....",
		"..HwwwCwwl....",
		"..Hwwwwwwl....",
		"..HwwwCwwll...",
		"..Hwwwwwwwwl..",
		".jHwwwwwwwwwwl",
		".gHwlwwwwwwwwl",
		"Lgjwwwwwwwlwwl",
		".uuuuuuuuuuuuu",
		".uu...uuuuuuu.",
	])])
	out.append(["feather_arrow", _icon([
		"...........sSS",
		"...........SSm",
		"..........wmmd",
		".........wH...",
		"........wH....",
		".......wH.....",
		"......wH......",
		".....wH.......",
		"..WWwHs.......",
		".WWwHWWs......",
		"WWwHWWWs......",
		"WWWWWWs.......",
		".BWWss........",
		"..Bs..........",
	])])
	out.append(["treasure_map", _icon([
		".YzzzzYYzzzzz.",
		"YzzzzzzzzzzzzZ",
		"YzBBzzzzjzzzzZ",
		"zBBBBzzjgjzzZZ",
		"zzBBzzzzlzzzzZ",
		"YzzzzzzzzrzrzZ",
		"YzzwzwwzzzrzzZ",
		"zwwzzzzwwrzrzZ",
		"zwzzzzzzzzzzZZ",
		"YzzmdzzzzzzzzZ",
		"Yzmmddzzzzzz..",
		"zzzzzzzzzzZA..",
		".ZZZzzZZZZA...",
	])])
	out.append(["sapling", _icon([
		"......gg......",
		"..LL.gLLg.....",
		".LLLggLLgjgg..",
		".LLgggggjLLgg.",
		"..ggjgljgLggj.",
		"...jjgljggjj..",
		".....Hl.jj....",
		".....Hl.......",
		".....Hl.......",
		"...ZZzzZZZ....",
		"..OOOOOOOOq...",
		"...OqqqqqQ....",
		"...OqqqqqQ....",
		"....qqqqQ.....",
	], {"Z": "WOOD_LO", "z": "UMBER"})])
	out.append(["shovel", _icon([
		"...........HHw",
		"..........H..w",
		"..........w.wl",
		".........wwwl.",
		"........wH....",
		".......wH.....",
		"......wH......",
		"..WS.wH.......",
		".WSSSH........",
		"WSSSSSm.......",
		"SSSsSSm.......",
		"SSSSSm........",
		".SSmmm........",
		"..mm..........",
	])])


func _wool() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	for p: Array in [[4.6, 6.6, 3.3], [8.0, 4.8, 3.6], [11.6, 6.8, 3.2], [4.8, 10.6, 3.2], [8.2, 11.4, 3.2], [11.4, 10.6, 3.2], [8.0, 8.0, 4.0]]:
		cv.ellipse(p[0], p[1], p[2], p[2], c("CREAM"))
	cv.bevel(c("CREAM"), c("WHITE"), c("TAN"))
	# Tufts: lit on top, a soft shade below.
	for curl: Vector2i in [Vector2i(3, 6), Vector2i(7, 4), Vector2i(10, 7), Vector2i(6, 9)]:
		cv.stamp(PackedStringArray([".WW.", "WWWp", "p..T", ".TT."]), curl.x, curl.y, _lg)
	cv.outline(c("INK"))
	return cv


# --- Materials ---------------------------------------------------------------------

func _materials(out: Array[Array]) -> void:
	out.append(["brick", _icon([
		"....OOOOOOOO..",
		"...OqqqqqqqqQ.",
		"...qqqqqqqqQQ.",
		"...QQQQQQQQQQ.",
		"..............",
		"OOOOOOO.OOOOOO",
		"qqqqqqQQqqqqqQ",
		"qqqqqqQQqqqqqQ",
		"QQQQQQQQQQQQQQ",
	])])
	out.append(["glass", _icon([
		"SSSSSSSSSSSS",
		"SKKKKKKWWKKm",
		"SKKKKKWWKKKm",
		"SKKKKWWKKKKm",
		"SKKKWWKKKWKm",
		"SKKWWKKKWKKm",
		"SKWWKKKWKKKm",
		"SWWKKKWKKKBm",
		"SWKKKWKKKBBm",
		"SKKKKKKKBBBm",
		"SKKKKKKBBBBm",
		"mmmmmmmmmmmm",
	])])
	out.append(["sand", _icon([
		"......YY......",
		".....YzzY.....",
		"....YzzzzY....",
		"...YzzYzzzz...",
		"...zzzzzzzzZ..",
		"..YzzzzzYzzzZ.",
		".YzzYzzzzzzzZ.",
		".zzzzzzzzzzZZ.",
		"YzzzzzYzzzzzZZ",
		"zzzzzzzzzZzZZZ",
		".ZZZZZZZZZZZZ.",
	])])
	out.append(["nails", _icon([
		".SSSS.........",
		".mmmd...SSSS..",
		"..Sm....mmmd..",
		"..Sm.....Sm...",
		"..Sm.SSSSSm...",
		"..Sm.mmmdSm...",
		"..Sm..Sm.Sm...",
		"..Sm..Sm.Sm...",
		"..sm..Sm.Sm...",
		"...d..Sm.sm...",
		"......Sm..d...",
		"......sm......",
		".......d......",
	])])
	out.append(["star_shard", _shard()])
	out.append(["star_bar", _icon([
		"...WWWWWWWWW..",
		"..W33333333322",
		".W333W33333321",
		"W3333333333221",
		"22222222222211",
		"222W2222222211",
		"22WWW2222W221.",
		"222W222222221.",
		"1111111111111.",
	])])
	out.append(["obsidian", _icon([
		".....VVv......",
		"...VV3VVvi....",
		"..V33VVvvii...",
		".V33VVvvivii..",
		".V3VVvviivvii.",
		"VVVvvvivVVvii.",
		"VvvvviivV3vvii",
		"vvviiiivVvvvi#",
		"iviiviiivvii##",
		"iiiivviiiiii#.",
		".iiiiiiii###..",
		"..########....",
	])])
	out.append(["sulfur", _icon([
		"......YY......",
		".....YGGa.....",
		".YY..YGGa..G..",
		"YGGa.YGGa.YGa.",
		"YGGaaYGGaaYGa.",
		"YGGaaGGGaaGGaa",
		"YGGaaGGGaaGGaa",
		"YGGaGGGGaaGaaA",
		".kGaaGGaaaGaA.",
		"kmmkaaaaAkkAkk",
		"mmkkkmmkkmmkkk",
		".kkkk.kkkkkkk.",
	])])
	out.append(["fire_petal", _icon([
		"......7.......",
		".....787...7..",
		"..7..787..77..",
		"..777886.786..",
		"..7886867867..",
		"...6888G8867..",
		".77788GWG8866.",
		"778886GGG68665",
		".5668886888665",
		"...568868665..",
		"....5665655...",
		".....55j5.....",
		"......gj......",
		".......gj.....",
	])])
	out.append(["cactus_fruit", _icon([
		"....L..L..L...",
		"....gLgLgLg...",
		"...jXXXXXXj...",
		"..XxxXXXXXXR..",
		"..XxWXXCXXRR..",
		".XxxXXXXXXXRR.",
		".XXXCXXXXCXRR.",
		".XXXXXXXXXXRR.",
		".XXXXXXCXXXRR.",
		".XXCXXXXXXRRR.",
		"..XXXXXXCXRR..",
		"..RXXXXXXRRR..",
		"...RRRRRRRR...",
	], {"X": "PINK", "x": "BLUSH", "R": "PINK_LO"})])
	out.append(["mana_crystal", _icon([
		"......WW......",
		".....WKKb.....",
		".....WKKb.....",
		"....WKKBbb....",
		".W..WKKBbb..W.",
		"WKb.WKKBbb.WKb",
		"WKbbWKKBbbbWKb",
		"WKBbWKBBbbWKBb",
		".WKBbKBBbnWKBn",
		".WKBbKBBbnKBbn",
		"..WKBbBbnKBbn.",
		"...bbbbbnbbn..",
		"....nnnnnnn...",
	])])
	out.append(["dragon_scale", _icon([
		".....7766.....",
		"...77777666...",
		"..7777CT6666..",
		".7777CCT66665.",
		".7779CCT96665.",
		".77796CT69665.",
		".77696CT69655.",
		"..7696CT6965..",
		"..67966T6955..",
		"...66966955...",
		"...44699544...",
		"....449944....",
		".....4444.....",
		"......44......",
	], Furniture.DRAGON_KEYS)])
	# A glowing gem in the shape of a heart.
	out.append(["dragon_heart", _icon([
		"..777...666...",
		".78876.66666..",
		"7888776666665.",
		"78877766666655",
		"78777G66666655",
		"7777GWG6666555",
		".777GWWG66555.",
		".6776GWG66555.",
		"..6666G66555..",
		"...66666555...",
		"....666555....",
		".....6555.....",
		"......55......",
	])])
	out.append(["dragon_egg", _egg_icon()])


func _shard() -> Canvas:
	var cv: Canvas = _icon([
		".........33...",
		"........3W2...",
		".......3W32...",
		"..3...3W332...",
		".3W3.3W3322...",
		"..3.3WW3321...",
		"...3WW33221...",
		"..3WW333211...",
		".3WWW332221...",
		".3WW3322211...",
		"..3332221.....",
		"...22211..3...",
		"....11...3W3..",
		"..........3...",
	], {}, false)
	cv.outline(c("INK"))
	return cv


func _egg_icon() -> Canvas:
	var egg: Canvas = canvas(16, 16)
	egg.stamp(PackedStringArray([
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
		"...555555...",
	]), 2, 1, legend({"4": "EMBER_HI", "5": "EMBER_DARK", "6": "EMBER_LO", "7": "EMBER_MID"}))
	egg.outline(c("INK"))
	return egg


## What enemies throw: never in a bag, but the item needs a picture.
func _thrown(out: Array[Array]) -> void:
	out.append(["imp_fire", _icon([
		"......5.......",
		"..5...55...5..",
		"..55.565..55..",
		"...6556655.5..",
		"..556676655...",
		".5566777665...",
		".5667888766.5.",
		"556788888765..",
		"5667888W8765..",
		"5678888W8765..",
		".56788888765..",
		".5667888765...",
		"..55667655....",
		"....5555......",
	])])


# --- Weapons, tools, armour --------------------------------------------------------

func _gear(out: Array[Array], shapes: Dictionary[String, PackedStringArray]) -> void:
	out.append(["obsidian_sword", _tool(shapes["sword"], OBSIDIAN, "EMBER", "ASH", "ASH_LO")])
	out.append(["obsidian_axe", _tool(shapes["axe"], OBSIDIAN, "EMBER", "ASH_HI", "ASH")])
	out.append(["obsidian_pickaxe", _tool(shapes["pickaxe"], OBSIDIAN, "EMBER", "ASH_HI", "ASH")])
	out.append(["star_sword", _starry(_tool(shapes["sword"], STAR, "GOLD", "PURPLE", "PURPLE_LO"))])
	out.append(["star_pickaxe", _starry(_tool(shapes["pickaxe"], STAR, "GOLD", "PURPLE", "PURPLE_LO"))])
	out.append(["dragon_sword", _icon([
		"...........779",
		"..........7796",
		".....C...77965",
		".....CT.77965.",
		"......T77965..",
		"......77965...",
		".C...77965T...",
		".CC.77965.CT..",
		"..CC7965..C...",
		"...C955.......",
		"...C9CC.......",
		"..44.TCC......",
		".44...TC......",
		"CC............",
	], Furniture.DRAGON_KEYS)])
	out.append(["war_hammer", _icon([
		"....WSSm......",
		"...WSSSSm.....",
		"..WSSSSSSmG...",
		".WSSsSSSSmGG..",
		".SSSSSSSmmGd..",
		".mSSSSSmmGdd..",
		"..mmSSmmGdd...",
		"...mmmGGHw....",
		"....dGGddHw...",
		"......dd.wHw..",
		"..........wHw.",
		"...........wHw",
		"............ru",
		".............r",
	])])
	out.append(["crossbow", _icon([
		"....SSSSS.....",
		"..HHHHHHHHw...",
		".HHw..PS.HHw..",
		"HHwC..PS..HHw.",
		"Hw.C.wHHl..Cw.",
		"w..CCwHHl.CC.l",
		"....CwHHlCC...",
		".....CCCCl....",
		".....wHHl.....",
		".....wrrl.....",
		".....wHHld....",
		".....wHHl.d...",
		".....wHHld....",
		".....llll.....",
	])])
	out.append(["boomerang", _icon([
		".......HHHHP..",
		".....HHHHwwwP.",
		"....HHrrwwwwwl",
		"...HHrrww..lll",
		"..HHrrw.......",
		"..HHww........",
		".HHww.........",
		".HHww.........",
		".Hbbl.........",
		".Bbbl.........",
		".Hwwl.........",
		".Pwwl.........",
		"..lll.........",
	])])
	out.append(["grapple_hook", _icon([
		".....SS.......",
		".SS..SSm..SS..",
		".SSm.SSm.SSm..",
		"..SS.SSm.Sm...",
		"..SSSSSmSSm...",
		"...SSSSSSm....",
		".....SSm......",
		".....Smm......",
		"....CGGa......",
		"...pC...CCC...",
		"...Cp..C...C..",
		"...pC..p...p..",
		"....CppC...C..",
		".....CC...pC..",
	])])
	out.append(["bomb", _icon([
		"..........G...",
		".........YWa..",
		"....TT....o...",
		"...T..T.......",
		"......T.......",
		"....mSSm......",
		"...vvdddii....",
		"..vVVvvviii...",
		".vVsVvvviiii..",
		".vVVvvviiii#..",
		".vvvvviiiii#..",
		".iviiiiiii##..",
		"..iiiiii###...",
		"...i#####.....",
	])])
	for s: Array in [
		["fire_staff", ["...7..7..", "..77.77..", ".7787776.", ".7888766.", ".788W865.", "..68865..", "...555..."], "WOOD_HI", "WOOD", "GOLD"],
		["ice_staff", ["....W....", "..W.WK.W.", "..WKWKKb.", ".WWWWKKb.", "..WKWKbb.", "..b.Kb.b.", "....b...."], "STONE_HI", "STONE", "WHITE"],
		["lightning_staff", ["....YG...", "...YGa...", "..YGG....", ".YGGGGa..", "...GGa...", "..YGa....", "..Ga....."], "PURPLE", "PURPLE_LO", "STEEL"],
	]:
		out.append([s[0], _staff(s[1], s[2], s[3], s[4])])
	out.append(["dragon_armor", _icon([
		"CC..........CC",
		"CCT........CCT",
		"7CCT7C..T6CCT5",
		"77766CCCT66555",
		"67764444445554",
		"44679999996544",
		".4.76444465.4.",
		"...76444465...",
		"...79999995...",
		"...44GGGG44...",
		"...76444465...",
		"..7799999955..",
		"..7666666555..",
		"..44.4..4.44..",
	], Furniture.DRAGON_KEYS)])
	out.append(["cooling_charm", _icon([
		"...G......G...",
		"..G........G..",
		"..G........G..",
		"...G......G...",
		"....G.GG.G....",
		"....yGaaGa....",
		"...yWKKKKba...",
		"..yWKWKKWKba..",
		"..aKKKWWKKba..",
		"..aKWWWWWWbA..",
		"..aKKKWWKKbA..",
		"..aBKWKKWbnA..",
		"...aBKKKbnA...",
		"....AAAAAA....",
	])])


## A tool template with ramp `t` on its head, guard `g`, handle `d`/`e`.
func _tool(rows: PackedStringArray, t: PackedStringArray, g: String, d: String, e: String) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.stamp(rows, 0, 0, legend({"a": t[0], "b": t[1], "c": t[2], "d": d, "e": e, "g": g, "p": g}))
	cv.outline(c("INK"))
	return cv


## Two sparkles beside a star weapon.
func _starry(cv: Canvas) -> Canvas:
	for p: Vector2i in [Vector2i(4, 5), Vector2i(12, 11)]:
		if not cv.solid(p.x, p.y):
			cv.px(p.x, p.y, c("WHITE"))
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if not cv.solid(p.x + d.x, p.y + d.y):
					cv.px(p.x + d.x, p.y + d.y, c("STAR_HI"))
	return cv


## Diagonal staff with `head` (9 wide) at its top right.
func _staff(head: Array, hi: String, lo: String, ring: String) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	for i: int in range(9):
		cv.px(1 + i, 14 - i, c(hi))
		cv.px(2 + i, 14 - i, c(lo))
	cv.box(8, 7, 9, 7, c(ring))
	cv.px(7, 6, c(ring))
	cv.px(10, 8, c(ring))
	cv.box(4, 11, 5, 11, c(ring))
	cv.outline(c("INK"))
	var top: Canvas = canvas(16, 16)
	top.stamp(PackedStringArray(head), 6, 1, _lg)
	top.outline(c("INK"))
	cv.blit_image(top.img, 0, 0)
	return cv


# --- Potions -----------------------------------------------------------------------

func _potions(out: Array[Array]) -> void:
	# Each kind has its own flask: f = the potion, h = light, d = dark.
	out.append(["speed_potion", _icon([
		".....ww...",
		".....Hl...",
		"....sKK...",
		"....sKK...",
		"...sKKKm..",
		"...shhfm..",
		"..shhYffm.",
		"..shYYffm.",
		".shYYYYfdm",
		".shhfYYfdm",
		"shhffYffdm",
		"shffYfffdm",
		".mddddddm.",
		"..mmmmmm..",
	], {"f": "AMBER", "h": "GOLD", "d": "AMBER_LO", "Y": "WHITE"})])
	out.append(["strength_potion", _icon([
		"...Hwwwwl...",
		"...Hwwwwl...",
		"..sSSSSSSm..",
		"...sKKKKm...",
		".ssshhhfmmm.",
		"shhhhffffffm",
		"shhWWffWWfdm",
		"shWWWWWWWWdm",
		"shhWWffWWfdm",
		"shhffffffddm",
		"sffffffffddm",
		"mdfffffdddmm",
		".mmmmmmmmmm.",
	], {"f": "RED", "h": "RED_HI", "d": "RED_LO"})])
	out.append(["fire_potion", _icon([
		"......7.....",
		"....787.....",
		"....7886....",
		".....68.....",
		"....sSSm....",
		"....sKKm....",
		"...sKKKKm...",
		"..shhhfffm..",
		".shhYffffdm.",
		".shYYhfffdm.",
		".shhYfffddm.",
		".sfffffdddm.",
		"..mdddddmm..",
		"...mmmmmm...",
	], {"f": "EMBER", "h": "EMBER_HI", "d": "EMBER_LO", "Y": "EMBER_PALE"})])
	out.append(["invisibility_potion", _icon([
		".....wH.....",
		".....wl.....",
		"....sSSm....",
		".....KK.....",
		"....sKKm....",
		"...sWhhfm...",
		"..sWhhfhfm..",
		".sWh#hf#hfm.",
		".sWh#hf#hfm.",
		".shhhhhfhdm.",
		"..shf##hdm..",
		"...shffdm...",
		"....sddm....",
		".....mm.....",
	], {"f": "ICE", "h": "SNOW", "d": "STONE", "#": "STONE_LO"})])
	out.append(["giant_potion", _icon([
		"....wwwwww....",
		"....Hwwwwl....",
		"...sSSSSSSm...",
		"....sKKKKm....",
		"..sssshhmmmm..",
		".shhhhYYffffm.",
		"shhhhYYYYffffm",
		"shhhYYYYYYfffm",
		"shhfffYYfffdfm",
		"shhfffYYffffdm",
		"shffffYYfffddm",
		"sfffffYYffdddm",
		".mdfffffffddm.",
		"..mmmmmmmmmm..",
	], {"f": "GREEN", "h": "GREEN_HI", "d": "GREEN_LO", "Y": "CREAM"})])


# --- Structures --------------------------------------------------------------------

## Icons of placeable things, cut from their sprites or drawn smaller.
func _structures(out: Array[Array]) -> void:
	for id: String in BuildPieces.WALLS:
		out.append([id, _bp.wall_tile(id, 0)])
	for id: String in ["stone_door", "iron_door"]:
		out.append([id, _door_icon(id)])
	out.append(["fence_gate", _bp.gate_tile(false)])
	for id: String in ["stone_floor", "brick_floor", "checker_floor"]:
		out.append([id, _framed(_bp.floor_tile(id))])
	out.append(["gravel_path", _framed(_bp.edged_floor("gravel_path", 15))])
	for id: String in ["carpet_red", "carpet_blue"]:
		out.append([id, _rug(id)])
	for id: String in ["thatch_roof", "tile_roof"]:
		out.append([id, _roof_icon(id)])
	var sheets: Dictionary[String, Canvas] = _fu.icon_frames()
	for id: String in sheets:
		out.append([id, _cut(sheets[id], maxi(sheets[id].h - 16, 0), sheets[id].h - 1)] if id not in Furniture.ICON_CUTS \
				else [id, _cut(sheets[id], Furniture.ICON_CUTS[id].x, Furniture.ICON_CUTS[id].y, (16 - (Furniture.ICON_CUTS[id].y - Furniture.ICON_CUTS[id].x)) >> 1)])
	out.append(["bookshelf", _icon([
		"PPPPPPPPPPPP",
		"Huuuuuuuuuul",
		"HrBbGLu3VuCl",
		"HrBbGLg3VCCl",
		"HrBbGLg3VCCl",
		"HHHHHHHHHHHl",
		"Huuuuuuuuuul",
		"HLgCrruBbuGl",
		"HLgCrraBbGGl",
		"HLgCrraBbGGl",
		"HHHHHHHHHHHl",
		"Huuuuuuuuuul",
		"llllllllllll",
	])])
	out.append(["painting", _icon([
		"GGGGGGGGGGGGGA",
		"GyyyyyyyyyyyyA",
		"GyKKKKKKWWKKaA",
		"GyKYYKKWWWWKaA",
		"GyKYYKKKKKKKaA",
		"GyKKKKKsKKKKaA",
		"GyKKsKsWmKKKaA",
		"GyKsWmmmddKjaA",
		"GyLLLggmmjjgaA",
		"GygggbBgggggaA",
		"GygggBbbgggjaA",
		"GaaaaaaaaaaaaA",
		"AAAAAAAAAAAAAA",
	])])
	for id: String in ["banner_red", "banner_blue"]:
		var red: bool = id == "banner_red"
		out.append([id, _icon([
			"Gwwwwwwwwwwwwa",
			"GHHHHHHHHHHHHa",
			"..xXXXXXXXXR..",
			"..xXXXXXXXXR..",
			"..xXGXGGXGXR.." if red else "..xXXXGGXXXR..",
			"..xXGGGGGGXR.." if red else "..xXGGYYGGXR..",
			"..xXGGGGGGXR.." if red else "..xXXGYGGXXR..",
			"..xXaaaaaaXR.." if red else "..xXGGXXaaXR..",
			"..xXXXXXXXXR..",
			"..xXXXXXXXXR..",
			"..xXXXRRXXXR..",
			"..xXXR..RXXR..",
			"..GXR....RXG..",
			"..GG......GG..",
		], {"x": "RED_HI" if red else "BLUE_HI", "X": "RED" if red else "BLUE", "R": "RED_LO" if red else "WATER_DEEP"})])
	out.append(["big_chest", _icon([
		".HHHHHHHHHHHH.",
		"GHHGHHHHHHGHHG",
		"GwwGwwwwwwGwwG",
		"GllGllllllGllG",
		"GwwGwwwwwwGwwG",
		"GwwGwwGGwwGwwa",
		"aaaaaaGGaaaaaa",
		"GllallG#llalla",
		"GllallaallallA",
		"GuuauuuuuuauuA",
		"GllallllllallA",
		"GllallllllallA",
		"AuuAuuuuuuAuuA",
	])])
	out.append(["armor_stand", _icon([
		".....sSSm.....",
		"....sWSSSm....",
		"....SSSSSm....",
		"....Suuuum....",
		".sSSmSuumSmmd.",
		"sWSSSWSSSSSmmd",
		"SSmSSSGSSSmSmd",
		"mm.SSGGGSSm.dd",
		"H..sSSGSSSd..l",
		"...SSSSSSmd...",
		"...llllllll...",
		"......Hl......",
		"......Hl......",
		"...Hwwwwllu...",
	])])
	out.append(["well", _icon([
		"......RR......",
		"...RRRrrree...",
		".RRrrrrrrrree.",
		"eeeeeeeeeeeeee",
		".Hl...TT...lu.",
		".Hl...TT...lu.",
		".Hl..mSSd..lu.",
		".Hl..Hwwl..lu.",
		"sSSBbbbbbBbSmd",
		"SsssSSSSSmmmmd",
		"mssmdssmmdsmmd",
		"dddddddddddddd",
		"Smdsssmdssmmdk",
		".kkkkkkkkkkkk.",
	])])
	out.append(["alarm_bell", _icon([
		"......mm......",
		".....mddm.....",
		"....YGGGGa....",
		"...YGGGGGaa...",
		"...YWGGGGaa...",
		"...YWGGGGaa...",
		"...YGGGGGaa...",
		"..YGGGGGGaaA..",
		"..YGGGGGGaaA..",
		".YGGGGGGGGaaA.",
		".AAAAAAAAAAAA.",
		"......dd......",
		"......md......",
	])])
	out.append(["ballista", _icon([
		"......SS......",
		".....SWWm.....",
		"......HH......",
		"...PHHCCHHw...",
		".PHHwlCClwHHw.",
		"SHwl..CC..lwHS",
		"SC....CC....CS",
		"..CC..CC..CC..",
		"....CCCCCC....",
		"......rr......",
		"....HHrrwl....",
		"...Hwwwwwwl...",
		"....lllllu....",
		"...wl.uu.lu...",
	])])
	out.append(["cannon", _icon([
		".........mSSm.",
		".......mSSSSSm",
		".....mmmS####m",
		"....mmmmm####S",
		"..GGmdddm####m",
		".mGGGdddd###Sd",
		"mmmGGddddSSSd.",
		"mddddGdddddd..",
		"dddddGGvvvlwu.",
		".dvvvGGwwlHwlu",
		"H.HwwwwwwlwSlu",
		"lwwlllllllHwlu",
		"wSlu......llu.",
		"llu...........",
	])])
	out.append(["wall_torch", _icon([
		"......o.......",
		".....oao......",
		"....oaGao.....",
		"....aGYGo.....",
		"....aGYGa.....",
		"....TTTTw.....",
		"....TTTww.....",
		".....Hl.......",
		".d..mHlmd.....",
		"...SmHlmmd....",
		".....Hl.......",
		".....Hl.......",
		".....lu.......",
	])])
	out.append(["street_lamp", _icon([
		"......ds......",
		".....dssd.....",
		"....dmssmd....",
		"...dmssmmdd...",
		"..dddddddddd..",
		"...mGYYYGGd...",
		"...mYYWWYGd...",
		"...mYWWWYGd...",
		"...mGYWYGad...",
		"...mGGGGaad...",
		"..dddddddddd..",
		"....dmmmmd....",
		"......sd......",
		"......sd......",
	])])
	out.append(["star_lamp", _icon([
		"......33......",
		"......32......",
		"..3333W32222..",
		"...3WWW3222...",
		"....3W3322....",
		"...3333222....",
		"...332.221....",
		"...G..y..a......",
		"...Gy.ya.aA...",
		"....Gaaaaa....",
		"......ya......",
		"......ya......",
		"....GaaaaA....",
	])])
	out.append(["teleporter", _cut(_fu.teleporter_icon(), 10, 23, 1)])


func _framed(tile: Canvas) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	for y: int in range(2, 14):
		for x: int in range(2, 14):
			cv.px(x, y, tile.get_c(x, y))
	cv.outline(c("INK"))
	return cv


## A door leaf alone, taller than in its wall.
func _door_icon(id: String) -> Canvas:
	var stone: bool = id == "stone_door"
	var swap: Dictionary[String, String] = {"S": "STEEL", "W": "WHITE", "m": "STONE", "D": "STONE_LO", "a": "AMBER_LO"}
	if stone:
		swap = {"S": "STONE", "W": "STONE_HI", "m": "STONE_LO", "a": "WOOD_LO", "G": "COPPER"}
	return _icon([
		".SSSSSSSS.",
		"SWWWWWWWSm",
		"SWSSSSSSmm",
		"SWS####Smm" if not stone else "SWSmmmmSmm",
		"SWS#S#SSmm" if not stone else "SWmSSSSmmm",
		"SWSSSSSSmm" if not stone else "SWmSSSSWmm",
		"SmmmmmmmmD" if not stone else "SWmSSSSWmm",
		"SWSSSSGGmm" if not stone else "SWmSSSGGmm",
		"SWSSSSaGmm" if not stone else "SWmSSSaGmm",
		"SWSSSSSSmm" if not stone else "SWmSSSSWmm",
		"SmmmmmmmmD" if not stone else "SWmSSSSWmm",
		"SWSSSSSSmm" if not stone else "SWSWWWWSmm",
		"SWSSSSSSmm",
		"Smmmmmmmmm",
	], swap)


## A little rug lying flat, fringes left and right.
func _rug(id: String) -> Canvas:
	var red: bool = id == "carpet_red"
	return _icon([
		"CrrrrrrrrrrrrC",
		"TrGGGGGGGGGGrT",
		"CrGRRRxxRRRGrC",
		"TrGRRxGGxRRGrT",
		"CrGRxGRRGxRGrC",
		"TrGRxGRRGxRGrT",
		"CrGRRxGGxRRGrC",
		"TrGRRRxxRRRGrT",
		"CrGGGGGGGGGGrC",
		"TrrrrrrrrrrrrT",
	], {"r": "RED_LO" if red else "WATER_DEEP", "R": "RED" if red else "BLUE", "x": "RED_HI" if red else "BLUE_HI"})


## A small gable roof.
func _roof_icon(id: String) -> Canvas:
	var swap: Dictionary[String, String] = {"Y": "ROSE_HI", "h": "RED_HI", "m": "RED", "l": "RED_LO", "e": "BRICK_LO"}
	if id == "thatch_roof":
		swap = {"Y": "SAND_HI", "h": "SAND", "m": "SAND_LO", "l": "AMBER_LO", "e": "WOOD_LO"}
	return _icon([
		"...YYYYYYYY...",
		"..Yhhhhhhhml..",
		"..hmmhmmhmml..",
		".hllllllllmll.",
		".hhmhhmhhmmml.",
		".hmmhmmhmmmll.",
		"hhllllllllmlll",
		"hmhhmhhmhhmmll",
		"hmmhmmhmmhmmll",
		"eeeeeeeeeeeeee",
		".ppppppppppppT",
		".pppHuuHpppTT.",
		".pppHuuHpppTT.",
	], swap)
