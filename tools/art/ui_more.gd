extends "res://tools/art/art_module.gd"
## Small interface pictures of version 2.0 (docs/SPEC.md 11): one-row atlases with a json that
## names their cells, like map_markers and skill_icons: build menu tabs, friendship hearts,
## effects (buffs and statuses), speech bubbles (emotes), weather. Also the fishing bobber
## and the "!" of a bite (fx/), and the three late skill icons (added to the atlas by ui.gd).
## Rows of letters in Furniture.KEYS, outlined unless a picture brings its own ink ("#").

const Furniture := preload("res://tools/art/furniture.gd")

## 12x12 cells, art 10x10.
const BUILD_TABS: Dictionary[String, Array] = {
	"walls": ["OOOOOO.OOO", "qqqqqQ.qqQ", "QQQQQQ.QQQ", "OO.OOOOOO.", "qQ.qqqqqQ.", "QQ.QQQQQQ.", "OOOOOO.OOO", "qqqqqQ.qqQ", "QQQQQQ.QQQ"],
	"floors": ["...PHHHHHw", "..PHwwHHwl", "..HHHHwwl.", ".PHwwHHwl.", ".HHHHHwwl.", "PHHwwHHl..", "HwwHHHwl..", "llllllll.."],
	"doors": ["..HHHHHw..", ".HwwwwwwL.", ".HwlwwlwL.", ".HwlwwlwL.", ".HwlwwlwL.", ".HwwwwGwL.", ".HwlwwawL.", ".HwlwwlwL.", ".HwlwwlwL.", ".HwwwwwwL."],
	"roofs": ["....RR....", "...RrrR...", "..RrrrrR..", ".RrrRrrre.", "RrrrrrRrre", "eeeeeeeeee", ".CCCCCCCT.", ".CCCuuCCT.", ".CCCuuCCT."],
	"furniture": [".HHw......", ".Hwl......", ".Hwl......", ".Hwl......", ".HRRRRRr..", ".rrrrrre..", ".HwwwwwL..", ".Hl...lL..", ".Hl...lL..", ".Hl...lL.."],
	"farm": ["...G..G...", "..GaGGaG..", "..GaGGaG..", "..GaGGaG..", "...a.La...", ".L..Lg..L.", ".gL.gg.Lg.", "..gLgjLg..", "...gjgj...", "uluuluuulu"],
	"defence": ["SSSSmmmmm.", "SWrrWrrSm.", "SrrrWrrrm.", "SrrrWrrem.", "SrrrWrrem.", "SrrrWrrem.", ".SrGGGem..", ".SrrGrEm..", "..SrrEm...", "...mmm...."],
	"light": ["....7.....", "...77.....", "...7G7....", "..7GYG7...", "..7GYG7...", "...GYG....", "...HHw....", "...Hwl....", "....Hl....", "....Hl...."],
	"other": ["....SS....", ".S.SSSS.S.", ".SSSSSSSm.", "..SSkkSm..", "SSSkkkkSSm", "SSSkkkkSmm", "..SSkkSm..", ".SSSSSSmm.", ".S.SSmm.m.", "....mm...."],
}
## 9x9 cells, art 7x7 (the heart of the HUD's health bar, in three states).
const HEARTS: Dictionary[String, Array] = {
	"full": [".RR.rr.", "RWRrrrr", "RRrrrre", "rrrrrre", ".rrrre.", "..rre..", "...e..."],
	"half": [".RR.vv.", "RWRvvvv", "RRrvvvi", "rrrvvvi", ".rrvvi.", "..rvi..", "...i..."],
	"empty": [".vv.vv.", "vvvvvvv", "vvvvvvi", "vvvvvvi", ".vvvvi.", "..vvi..", "...i..."],
}
## 12x12 cells, art 10x10. First the buffs, then the statuses.
const EFFECTS: Dictionary[String, Array] = {
	"speed": ["......GG..", ".....GGa..", "WW..GGa...", "...GGGGGa.", "WWW.aaGGa.", ".....GGa..", "WW..GGa...", "....Ga....", "...Ga.....", "...a......"],
	"strength": [".SS....SS.", "sSS....SSm", "sSSPPPPSSm", "sSSHHHHSSm", "sSSllllSSm", "sSS....SSm", "sSS....SSm", ".mm....mm."],
	"regen": [".LL..gg.g.", "LLLLggLg..", "LLWLLLWLLg", "LLgWggWggg", "LggWWWWggj", ".ggggggjj.", "..ggggjj..", "...ggjj...", "....jj...."],
	"luck": ["..LL.Lg...", ".LLLLggg..", ".LLgLggj..", "..LLggj...", ".LLgLggj..", "LLLLgggj..", ".LgjLgj.j.", "...j...jj.", "......jj..", ".....jj..."],
	"fire_proof": ["BBBBKBBBBB", "BKKK7KKKKn", "BKK77KKKKn", "BKK787KKKn", "BK78887KKn", "BK78887KKn", ".BK777KKn.", ".BKKKKKn..", "..BKKnn...", "...nnn...."],
	"invisible": ["..999999..", ".9WWWW999.", "9WWWW99990", "9W##W##990", "9W##W##990", "9WWWWW9990", "9WWWW99990", "9W99990990", "9.99.90.90", "...9...0.."],
	"giant": ["....LL....", "...LLLg...", "..LLLggg..", ".LLLLgggg.", "LLLLLggggg", "...LLgg...", "...LLgg...", "...LLgg...", "...LLgg...", "...gggj..."],
	"burning": ["....6.....", "...66..6..", ".6.676.6..", ".667766 6.", ".67787766.", "667888776.", "6788W8876.", "6788W8876.", ".67888766.", "..66666..."],
	"poisoned": ["..LLLLLL..", ".LLLLLLLg.", "LLWLLLLLLg", "LL##LL##Lg", "LL##LL##Lg", "LLLL##LLgg", ".LLLLLLgg.", "..L#L#Lg..", "..L#L#Lg..", "...gggg..."],
	"frozen": ["....WW....", ".W..KK..W.", "..W.KK.W..", "...WKKW...", "WKKKWWKKKb", "WKKKWWKKKb", "...WKKb...", "..W.KK.b..", ".W..KK..b.", "....bb...."],
	"stunned": [".....G....", "....GYG...", ".YYYYYGGG.", "..YGGGGa..", "...GGGa...", "..YGGaGa..", "..Ga..aa..", "ww......lw", ".wwwwwwll.", "...llll..."],
	"wet": ["....W.....", "....KW....", "...WKK....", "...KKKb...", "..WKKKKb..", ".WKKKKKKb.", ".KWKKKKKb.", ".KWWKKKKb.", ".bKWKKKbb.", "..bbbbbb.."],
}
## 12x12 cells, no outline on rain, snow and ash.
const WEATHER: Dictionary[String, Array] = {
	"clear": ["....G.....", ".G.....G..", "...GGG....", "..GYYGG..G", "..GYGGa...", "G.GGGGa...", "...aaa..G.", ".G........", "....G..G..", ".........."],
	"rain": ["...sss....", "..sWWss...", ".sWWsssss.", "sWsssssSSs", "ssssSSSSSm", ".mmmmmmmm.", "..........", ".K..K..K..", ".b.K..K.b.", "..Kb..b..."],
	"storm": ["...mmm....", "..mmmmm...", ".mmmmmddd.", "mmmmmddddd", "mmmddddddk", ".kkkGGkkk.", "...GGa....", "..GGGGa.K.", "K...GGa.b.", "b..GGa...."],
	"fog": ["..ssssss..", ".sWWWWWss.", "..........", "ssWWWWWWss", ".mssssssm.", "..........", ".ssWWWWWs.", "..mssssm..", "..........", "...sssss.."],
	"snow": ["...sss....", "..sWWss...", ".sWWsssss.", "sWsssssSSs", "ssssSSSSSm", ".mmmmmmmm.", "..........", ".W...W..W.", "...W...W..", ".W...W...W"],
	"ash": ["...ddd....", "..dmmdd...", ".dmmddddd.", "dmdddddkkk", "ddddkkkkkk", ".kkkkkkkk.", ".7...m....", "...m...6.m", ".m...7....", "...6...m.."],
	"blood_moon": ["...RRR....", "..RRrr....", ".RRrr.....", ".Rrr......", ".Rrr......", ".Rrre.....", ".errre..r.", "..errrrre.", "...eeee...", ".........."],
	"meteor": ["........33", "......33.2", ".....3322.", "...33322..", "..3WW322..", ".3WWW322..", ".3WW3321..", ".333321...", "..2221....", ".........."],
}
const FLAT_WEATHER: PackedStringArray = ["blood_moon"]
## 16x16 speech bubbles; the picture sits in 10x8 px.
const EMOTES: Dictionary[String, Array] = {
	"wave": ["...S.S....", ".S.S.S....", ".S.S.S....", ".SSSSS..S.", ".SSSSS.SS.", "..SSSSSS..", "..ooSSo...", "...ooo...."],
	"exclaim": ["....rr....", "....rr....", "....rr....", "....rr....", "....rr....", "..........", "....rr....", "....rr...."],
	"sleep": ["bbbbb.....", "...bb.....", "..bb......", ".bb..BBBB.", "bbbbb..BB.", "......BB..", ".....BBBB.", ".........."],
	"happy": ["..........", "..##..##..", ".#..##..#.", "..........", ".x......x.", ".##rrrr##.", "...#rr#...", "....##...."],
	"angry": ["...r..r...", "...r..r...", ".rrr..rrr.", "..........", "..........", ".rrr..rrr.", "...r..r...", "...r..r..."],
	"music": ["...VVVVV..", "...VVVVV..", "...V...V..", "...V...V..", "...V.VVV..", ".VVV.VVV..", ".VVV......", ".........."],
	"heart": ["..RR..rr..", ".RRRrrrrr.", ".RRrrrrrr.", ".rrrrrrre.", "..rrrrre..", "...rrre...", "....re....", ".........."],
	"question": ["...bbbb...", "..bb..bb..", "......bb..", ".....bb...", "....bb....", "..........", "....bb....", "....bb...."],
	"food": ["......jj..", ".....jL...", "..rrrjrr..", ".rRRrrrre.", ".rRrrrrre.", ".rrrrrrre.", "..rrrrre..", "...ee.e..."],
}
const BUBBLE: PackedStringArray = [
	"..############..",
	".#WWWWWWWWWWWW#.",
	"#WWWWWWWWWWWWWp#",
	"#WWWWWWWWWWWWWp#",
	"#WWWWWWWWWWWWWp#",
	"#WWWWWWWWWWWWWp#",
	"#WWWWWWWWWWWWWp#",
	"#WWWWWWWWWWWWWp#",
	"#WWWWWWWWWWWWWp#",
	"#WWWWWWWWWWWWWp#",
	"#WWWWWWWWWWWWpp#",
	".#ppppWWWpppp##.",
	"..####WWp####...",
	".....#Wp#.......",
	".....#p#........",
	"......#.........",
]

var _lg: Dictionary[String, Color] = {}


func _init(palette: Dictionary[String, Color]) -> void:
	super(palette)
	_lg = legend(Furniture.KEYS)


func build() -> void:
	_atlas("build_tabs", 12, BUILD_TABS, "build menu tab icons", {"L": "WOOD_LO", "E": "RED_LO"}, ["farm"])
	_atlas("hearts", 9, HEARTS, "friendship hearts: full, half, empty")
	_atlas("effects", 12, EFFECTS, "effect icons, first the buffs (speed, strength, regen, luck, fire_proof, invisible, giant), then the statuses (burning, poisoned, frozen, stunned, wet)")
	_weather()
	_emotes()
	_fishing()


## One row of `cell` px cells: ui/<id>.png with ui/<id>.json. `swap` changes letters, not in the
## pictures `plain`.
func _atlas(id: String, cell: int, pictures: Dictionary[String, Array], purpose: String, swap: Dictionary[String, String] = {}, plain: PackedStringArray = []) -> void:
	var frames: Array[Canvas] = []
	for key: String in pictures:
		var lg: Dictionary[String, Color] = _lg.duplicate()
		if key not in plain:
			for k: String in swap:
				lg[k] = c(swap[k])
		var rows: PackedStringArray = PackedStringArray(pictures[key])
		var cv: Canvas = canvas(cell, cell)
		cv.stamp(rows, 1, 1 + ((cell - 2 - rows.size()) >> 1), lg)
		cv.outline(c("INK"))
		frames.append(cv)
	_write(id, frames, pictures.keys(), purpose)


func _write(id: String, frames: Array[Canvas], keys: Array, purpose: String) -> void:
	var coords: Dictionary = {}
	for i: int in keys.size():
		coords[keys[i]] = [i, 0]
	add_png("ui/%s.png" % id, strip(frames), {
		"purpose": "%s; see %s.json" % [purpose, id], "cell": [frames[0].w, frames[0].h], "columns": frames.size(),
	})
	var data: Dictionary = {
		"image": "ui/%s.png" % id, "columns": frames.size(), "coords": "atlas coords in cells: [column, row]", "icons": coords,
		"tile_size": frames[0].w,
	}
	add_json("ui/%s.json" % id, data, purpose)


## Weather: the cloud or moon is outlined, what falls out of it is not.
func _weather() -> void:
	var frames: Array[Canvas] = []
	for key: String in WEATHER:
		var cv: Canvas = canvas(12, 12)
		var rows: PackedStringArray = PackedStringArray(WEATHER[key])
		var solid_rows: int = rows.size()
		if key in ["rain", "snow", "ash", "storm"]:
			solid_rows = 6
		cv.stamp(rows.slice(0, solid_rows), 1, 1, _lg)
		if key == "fog":
			# Three soft banks, no ink.
			frames.append(cv)
			continue
		cv.outline(c("INK"))
		if key == "storm":
			var bolt: Canvas = canvas(12, 12)
			bolt.stamp(PackedStringArray(["..GG", ".GG.", "GGGa", ".Ga.", "Ga.."]), 4, 6, _lg)
			bolt.outline(c("INK"))
			cv.blit_image(bolt.img, 0, 0)
			cv.stamp(PackedStringArray(["........K.", "K.......b.", "b........."]), 1, 8, _lg)
		elif solid_rows < rows.size():
			for y: int in range(solid_rows, rows.size()):
				for x: int in rows[y].length():
					if rows[y][x] != ".":
						cv.px(x + 1, y + 1, _lg[rows[y][x]])
		frames.append(cv)
	_write("weather", frames, WEATHER.keys(), "weather icons: clear, rain, storm, fog, snow, ash, blood_moon, meteor")


func _emotes() -> void:
	var frames: Array[Canvas] = []
	for key: String in EMOTES:
		var cv: Canvas = canvas(16, 16)
		cv.stamp(BUBBLE, 0, 0, _lg)
		var lg: Dictionary[String, Color] = _lg.duplicate()
		if key == "wave":
			lg.merge(legend({"S": "AMBER", "o": "ORANGE"}), true)
		cv.stamp(PackedStringArray(EMOTES[key]), 3, 2, lg)
		frames.append(cv)
	_write("emotes", frames, EMOTES.keys(), "speech bubbles over a head (tail at the bottom, x 6)")


# --- Fishing -----------------------------------------------------------------------

func _fishing() -> void:
	var ball: Array = [".rr.", "rWrr", "rrre", "WWWs", ".ss."]
	var frames: Array[Canvas] = []
	for f: int in range(4):
		var cv: Canvas = canvas(12, 12)
		var y: int = [2, 3, 4, 6][f]
		cv.px(5, y - 1, c("UMBER"))
		cv.stamp(PackedStringArray(ball), 4, y, _lg)
		cv.outline(c("INK"))
		# The waterline hides what is under water; rings around it.
		var line: int = 7
		for yy: int in range(line, 12):
			for x: int in 12:
				cv.px(x, yy, Color(0, 0, 0, 0))
		var ring: Array = [
			["...WWWWWW...", "............"],
			["..W......W..", "...WWWWWW..."],
			[".W.WWWWWW.W.", "..W......W.."],
			["W..WWWWWW..W", ".WW......WW."],
		][f]
		cv.stamp(PackedStringArray(ring), 0, line, _lg)
		if f == 3:
			for p: Vector2i in [Vector2i(1, 3), Vector2i(10, 3), Vector2i(3, 5), Vector2i(8, 5), Vector2i(2, 1)]:
				cv.px(p.x, p.y, c("WHITE"))
				cv.px(p.x, p.y + 1, c("SKY"))
		frames.append(cv)
	add_png("fx/bobber.png", strip(frames), {
		"purpose": "fishing bobber on the water: frames 0-1 float loop, 2 nibble, 3 bite (pulled under, splash); the line starts at (5, 1)",
		"cell": [12, 12], "frames": 4, "frame_names": ["float_0", "float_1", "nibble", "bite"], "anchor": [6, 7],
	})
	var bites: Array[Canvas] = []
	for f: int in 2:
		var cv: Canvas = canvas(8, 14)
		cv.stamp(PackedStringArray(["RRrr", "RRrr", "RRrr", ".Rr.", ".Rr.", ".Rr.", "....", ".Rr.", ".Rr."] if f == 0 else ["YYGG", "YYGG", "YYGG", "YYGG", ".YG.", ".YG.", ".YG.", "....", ".YG.", ".YG."]), 2, 3 - f * 2, _lg)
		cv.outline(c("INK"))
		bites.append(cv)
	add_png("fx/bite.png", strip(bites), {
		"purpose": "the '!' over the bobber when a fish bites: 2 frames, alternate fast", "cell": [8, 14], "frames": 2, "anchor": [4, 13],
	})


# --- Skills (put into ui/skill_icons.png by ui.gd) -----------------------------------

## 16x16 icon of a level 12, 15 or 18 skill.
func skill_icon(key: String) -> Canvas:
	var rows: Array = {
		"skill_whirlwind": [
			"..sssssssss...",
			".sWWWWWWWWWss.",
			"sWs.......sWWs",
			"mssWWWWWWWWWsm",
			".mmssssssssm..",
			"..sWWWWWWWs...",
			"..msWWWWWssm..",
			"....mmmmmm....",
			"....sWWWWs....",
			"....mssssm....",
			".....sWWs.....",
			"......mmm.....",
			".....sWs......",
			"......m.......",
		],
		"skill_meteor_strike": [
			"..........7..7",
			".......7.77.77",
			"......77.7877.",
			".7...778788...",
			"....77888877..",
			"...67788887...",
			"..6lll7887..7.",
			".6lwwwll77....",
			".lwHHwwl6.....",
			".lwHwwwll.....",
			".lwwwulll.....",
			"..lwwllu......",
			"...lllu.......",
			"..............",
		],
		"skill_shadow_step": [], # Drawn below.
	}[key]
	var cv: Canvas = canvas(16, 16)
	if key == "skill_shadow_step":
		# A runner leaving two shadows of himself behind.
		var runner: PackedStringArray = ["...hh.", "...hbb", ".hhbb.", "h.hb.b", "..hbbb", "..hb..", ".hbbb.", "hb..b.", "h...bb"]
		var tones: Array[PackedStringArray] = [["STAR_LO", "STAR_LO"], ["STAR", "STAR"], ["WHITE", "STAR_HI"]]
		for i: int in 3:
			var who: Canvas = canvas(16, 16)
			who.stamp(runner, 1 + i * 4, 4, legend({"h": tones[i][0], "b": tones[i][1]}))
			if i == 2:
				who.outline(c("INK"))
			cv.blit_image(who.img, 0, 0)
		cv.hline(1, 3, 13, c("STAR_LO"))
		cv.hline(0, 2, 6, c("STAR"))
		cv.hline(1, 2, 9, c("STAR_LO"))
		return cv
	cv.stamp(PackedStringArray(rows), 1, 1, _lg)
	cv.outline(c("INK"))
	return cv
