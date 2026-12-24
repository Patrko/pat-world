extends "res://tools/art/art_module.gd"
## UI pieces (ui/) for "Pat World" in the docs/SPEC.md 9.1 palette, styled per SPEC 9.3:
## panels are a 1 px UI_EDGE outer line (corner pixels cut), a UI_INK fill and a 1 px
## UI_INK_HI highlight on the inner top row; buttons, slots, badges, the clock pill and
## the prompt are the same family (hover: UI_INK_HI fill; focus / selected: a GOLD line;
## disabled and sunken wells: UI_TRACK). Also: segmented stat bars (UI_TRACK track, fills
## with a hi row on top, a lo row at the bottom and a lo tick every BAR_TICK px), slider
## knob, 8x8 icons, cursor, cooldown overlay, prompt and menu pointers, world map
## markers, the "PAT WORLD" logo and the 5x7 bitmap font (font_5x7.png + BMFont text
## font_5x7.fnt, imported by Godot as a FontFile). The font page carries a baked 1 px
## outline in its red channel so Label/Button `outline_size` >= 1 draws it (outline
## color from the theme).

const Font5x7 := preload("res://tools/art/font_5x7.gd")

const UiMore := preload("res://tools/art/ui_more.gd")
const FONT_COLS: int = 16
## Glyph cell on the font page: widest glyph (5) and CELL_H (9) plus the 1 px outline
## ring on every side, rounded up.
const FONT_CELL: Vector2i = Vector2i(8, 12)
const FONT_OUTLINE: int = 1

## 9-slice frames (panel, buttons, inset, focus ring): size and margin.
const FRAME_SIZE: int = 9
const FRAME_MARGIN: int = 3
## Stat bar: height (1 px outline, hi row, 3 mid rows, lo row, outline) and the fill
## tile width (a lo tick in its last column, so ticks fall every BAR_TICK px).
const BAR_HEIGHT: int = 7
const BAR_TICK: int = 9

## Bar ramps: [file key, hi, mid, lo] (palette names).
const BAR_RAMPS: Array[Array] = [
	["health", "RED_HI", "RED", "RED_LO"],
	["hunger", "AMBER_HI", "AMBER", "AMBER_LO"],
	["stamina", "GREEN_HI", "GREEN", "GREEN_LO"],
	["xp", "SAND_HI", "GOLD", "AMBER"],
]

## Clock pill (SPEC 9.3): 13 px tall, round ends. Left cap; `E` edge, `H` the top
## highlight row, `I` fill. The right cap is its mirror.
const PILL_CAP: PackedStringArray = [
	"....EEE",
	"..EEHHH",
	".EHIIII",
	".EIIIII",
	"EIIIIII",
	"EIIIIII",
	"EIIIIII",
	"EIIIIII",
	"EIIIIII",
	".EIIIII",
	".EIIIII",
	"..EEIII",
	"....EEE",
]

## Interaction prompt pointer (SPEC 9.3, "a 3 px pointer under it"): its first row lies
## on the panel's bottom edge line and opens it; `E` edge, `I` fill. The up pointer
## (prompt below its target) opens the top edge into the highlight row (`H`); the left
## pointer (prompt beside its target) opens the left edge.
const POINTER_DOWN: PackedStringArray = [
	".IIIII.",
	".EIIIE.",
	"..EIE..",
	"...E...",
]
const POINTER_UP: PackedStringArray = [
	"...E...",
	"..EHE..",
	".EHHHE.",
	".HHHHH.",
]
const POINTER_LEFT: PackedStringArray = [
	"....",
	"..EI",
	".EII",
	"EIII",
	".EII",
	"..EI",
	"....",
]

## Menu pointer (title screen and pause menu): a GOLD triangle pointing right, AMBER
## underside, drawn with a 1 px UI_EDGE outline; the left-pointing one is its mirror.
const MENU_POINTER: PackedStringArray = [
	"g..",
	"gg.",
	"ggg",
	"ga.",
	"a..",
]

## "PAT WORLD" logo (SPEC 9.3): chunky letters on a cell grid (3-cell strokes), each
## cell LOGO_CELL px, so the letters are 24 px tall (about 3.4x the 5x7 font). Bands
## by pixel row: GOLD down to LOGO_AMBER_FROM, AMBER to LOGO_ORANGE_FROM, then ORANGE;
## a 1 px INK outline (8-neighbour) and a UI_EDGE drop shadow LOGO_SHADOW px down-right.
const LOGO_TEXT: String = "PAT WORLD"
const LOGO_CELL: int = 2
const LOGO_LETTER_GAP: int = 2
const LOGO_WORD_GAP: int = 5
const LOGO_AMBER_FROM: int = 11
const LOGO_ORANGE_FROM: int = 14
const LOGO_SHADOW: Vector2i = Vector2i(2, 3)
const LOGO_GLYPHS: Dictionary[String, Array] = {
	"P": [
		"########..",
		"#########.",
		"##########",
		"###....###",
		"###....###",
		"###....###",
		"##########",
		"#########.",
		"########..",
		"###.......",
		"###.......",
		"###.......",
	],
	"A": [
		"..######..",
		".########.",
		"##########",
		"###....###",
		"###....###",
		"###....###",
		"##########",
		"##########",
		"###....###",
		"###....###",
		"###....###",
		"###....###",
	],
	"T": [
		"#########",
		"#########",
		"#########",
		"...###...",
		"...###...",
		"...###...",
		"...###...",
		"...###...",
		"...###...",
		"...###...",
		"...###...",
		"...###...",
	],
	"W": [
		"###.........###",
		"###.........###",
		"###.........###",
		"###...###...###",
		"###...###...###",
		"###...###...###",
		"###...###...###",
		"###...###...###",
		"###############",
		"###############",
		".#############.",
		"..#####.#####..",
	],
	"O": [
		"..######..",
		".########.",
		"##########",
		"###....###",
		"###....###",
		"###....###",
		"###....###",
		"###....###",
		"###....###",
		"##########",
		".########.",
		"..######..",
	],
	"R": [
		"########..",
		"#########.",
		"##########",
		"###....###",
		"###....###",
		"###....###",
		"##########",
		"#########.",
		"########..",
		"###..###..",
		"###...###.",
		"###....###",
	],
	"L": [
		"###......",
		"###......",
		"###......",
		"###......",
		"###......",
		"###......",
		"###......",
		"###......",
		"###......",
		"#########",
		"#########",
		"#########",
	],
	"D": [
		"########..",
		"#########.",
		"##########",
		"###....###",
		"###....###",
		"###....###",
		"###....###",
		"###....###",
		"###....###",
		"##########",
		"#########.",
		"########..",
	],
}

## 8x8 UI icons; `k` is the UI_EDGE outline (legend in _icons()).
const ICONS: Dictionary[String, String] = {
	"heart": ".kk.kk.,krrkrrk,krwrrrk,krrrrrk,.krrrk.,..kRk..,...k...",
	"hunger": "...kkkk.,..kawaak,.kaaaaak,.kaaaaWk,.kkaaWk.,.kckkk..,kck.....,kk......",
	"stamina": "....kkk.,...kggk.,..kggk..,.kgggkkk,.kkkgggk,...kggk.,..kggk..,..kkk...",
	"sun": "a..a..a,..kkk..,.kyyyk.,akywyka,.kyyyk.,..kkk..,a..a..a",
	"moon": "..kkk..,.kmmk..,kmmk...,kmmk...,kmmk...,.kmmkk.,..kkk..",
	"quest": ".kkk.,.kyk.,.kyk.,.kyk.,.kkk.,.kyk.,.kkk.",
	"npc_marker": ".kkkk.,krrrrk,krwwrk,krrrrk,.krrk.,..kk..",
	"cursor": "kk......,kwk.....,kwwk....,kwwwk...,kwwwwk..,kwkkkk..,kk......",
	"coin": "..kkk..,.kwyyk.,kwyyyak,kyyayak,kyyyaak,.kaaak.,..kkk..",
	"track": "kk...,kyk..,kyyk.,kyyyk,kyyk.,kyk..,kk...",
	"snowflake": "...s...,.s.w.s.,..sws..,swwwwws,..sws..,.s.w.s.,...s...",
}

## Map markers (task 19a), 11x11 cells in ui/map_markers.png: the player arrow per facing
## (CREAM, INK outline), home (red roof), one letter badge per NPC (bright fill, INK
## border and letter; the dark badges' letter CREAM), the troll lair skull and the ice
## cave's horned skull in ice blue.
const MARKER_CELL: int = 11
const PLAYER_ARROW: PackedStringArray = [
	".........",
	".........",
	"kkkkkkkkk",
	"kwwwwwwwk",
	".kwwwwwk.",
	"..kwwwk..",
	"...kwk...",
	"....k....",
	".........",
]
const HOME_MARKER: PackedStringArray = [
	"....k....",
	"...krk...",
	"..krrrk..",
	".krrrrrk.",
	"kkkkkkkkk",
	".kpppppk.",
	".kppWppk.",
	".kppWppk.",
	".kkkkkkk.",
]
## Slider knob (task 21, the settings' volume slider): 5x9, UI_EDGE outline, lit from
## the top-left (light column left, shade right and bottom). `l` light, `m` mid, `s` shade.
const SLIDER_KNOB: PackedStringArray = [
	".kkk.",
	"kllmk",
	"klmsk",
	"klmsk",
	"klmsk",
	"klmsk",
	"klmsk",
	"kmssk",
	".kkk.",
]
const LAIR_MARKER: PackedStringArray = [
	"..kkkkk..",
	".kpppppk.",
	"kpppppppk",
	"kpkkpkkpk",
	"kpkkpkkpk",
	"kppppkppk",
	".kpppppk.",
	"..kpkpk..",
	"...kkk...",
]
const ICE_CAVE_MARKER: PackedStringArray = [
	"k.......k",
	"kk.kkk.kk",
	"kckiiikck",
	".kiiiiik.",
	"kikkikkbk",
	"kikkikkbk",
	"kiiikibbk",
	".kiiibbk.",
	"..kikik..",
	"..kkkkk..",
]
## Badge key -> [letter, fill color, letter color].
const NPC_BADGES: Dictionary[String, Array] = {
	"hermit": ["H", "LIME", "INK"],
	"smith": ["S", "STEEL", "INK"],
	"farmer": ["F", "GOLD", "INK"],
	"trader": ["T", "PURPLE", "CREAM"],
}
## Badges added after the lair marker, so the older markers keep their cells.
const LATE_BADGES: Dictionary[String, Array] = {
	"ranger": ["R", "CLOAK", "CREAM"],
}
## Other co-op players (task 27b), after the badges: a round dot in the tunic colour,
## lit from the top-left; also the colour dot in the player lists.
const FRIEND_MARKER: PackedStringArray = [
	".........",
	"..kkkkk..",
	".kTTTTTk.",
	".kTwTTTk.",
	".kTTTTtk.",
	".kTTTttk.",
	".kTTtttk.",
	"..kkkkk..",
	".........",
]
## Marker key -> [shade, light]: the tunics of the player sheets (characters.gd).
const FRIEND_COLORS: Dictionary[String, Array] = {
	"friend_blue": ["BLUE", "BLUE_HI"],
	"friend_red": ["RED_LO", "RED"],
	"friend_green": ["LEAF_LO", "LEAF_HI"],
	"friend_purple": ["PURPLE_LO", "PURPLE"],
}


## Skill icons (task 17b), 16x16 in the item icon style (1 px INK outline on the solid
## shapes, light from the top-left); keys = SkillDef.icon, in unlock order.
const SKILL_ICON_KEYS: Array[String] = [
	"skill_power_strike", "skill_lunge", "skill_spin_slash", "skill_second_wind",
	"skill_whirlwind", "skill_meteor_strike", "skill_shadow_step",
]

## Map markers of version 2.0, after the friends' dots: rows (up to 11x11) and their colours.
const MORE_MARKERS: Dictionary[String, Array] = {
	# A fish on the badge, as F is the Farmer's.
	"fisher": [[".kkkkkkkkk.", ".kbbbbbbbk.", ".kbbbbbbbk.", ".kbwwwbwbk.", ".kwkwwwwbk.", ".kwwwwwwbk.", ".kwwwwwwbk.", ".kbwwwbwbk.", ".kbbbbbbbk.", ".kbbbbbbbk.", ".kkkkkkkkk."],
		{"b": "BLUE", "w": "WHITE"}],
	"treasure": [[".kk.....kk.", "krrk...krrk", "krRrk.krRrk", ".krRrkrRrk.", "..krRrRrk..", "...krRrk...", "..krRrRrk..", ".krRrkrRrk.", "krRrk.krRrk", "krrk...krrk", ".kk.....kk."],
		{"r": "RED", "R": "RED_HI"}],
	"pet": [["...kk.kk...", "..kppkppk..", ".kkppkppkk.", "kppkkkkkppk", "kppkpppkppk", ".kkpppppkk.", "..kpppppk..", ".kpppppppk.", ".kpppppppk.", ".kppkkkppk.", "..kk...kk.."],
		{"p": "PINK"}],
	"ping": [["...kkkkk...", "..kyyyyyk..", ".kyyYYYyak.", ".kyYkkkyak.", ".kyYkkkyak.", ".kyyYyyyak.", "..kyyyyak..", "...kyyak...", "....kak....", "....kak....", ".....k....."],
		{"y": "GOLD", "Y": "CREAM", "a": "AMBER"}],
	"horse": [["...kkk.....", "..kwhhkk...", ".kwwhhhhk..", ".kwhkhhhhk.", "kwhhhhwhhk.", "kwhhhkwwhhk", "kphhkk.whhk", ".kkk.kwhhhk", "....kwhhhhk", "....kwhhhhk", "....kkkkkkk"],
		{"w": "CREAM", "h": "WOOD", "p": "TAN"}],
	"teleporter": [["....kkk....", "...kwsk....", "..kwssdk...", ".kwssssdk..", "kwsswssddk.", "kssswwsddk.", "ksssssddkk.", ".ksssddk...", "..ksddk....", "...kdk.....", "....k......"],
		{"w": "STAR_HI", "s": "STAR", "d": "STAR_LO"}],
	"dragon_lair": [["c.........c", "cc.kkkkk.cc", ".ckeeeeekc.", ".keeeeeeek.", ".keyyeyyek.", ".keykekyek.", ".keeeeeeek.", ".kEekekeEk.", "..kEEEEEk..", "..kckckck..", "...k.k.k..."],
		{"c": "CREAM", "e": "EMBER", "E": "EMBER_LO", "y": "EMBER_PALE"}],
}

## Power Strike: a sword driven down to the right, a gold impact burst at its tip.
const POWER_STRIKE_SWORD: PackedStringArray = [
	"................",
	".pp.............",
	"..de............",
	"...de.g.........",
	"....gg..........",
	"...ghms.........",
	"..g..hms........",
	"......hms.......",
	".......hms......",
	"........hms.....",
	".........hm.....",
	"................",
	"................",
	"................",
	"................",
	"................",
]
const POWER_STRIKE_BURST: PackedStringArray = [
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"...........r....",
	"...........y.r..",
	"...........yy...",
	"........ryywyyr.",
	"..........yyy...",
	".........r.y.r..",
	"...........r....",
	"................",
]

## Lunge: a sword thrust to the right; speed lines trail behind it.
const LUNGE_SWORD: PackedStringArray = [
	"................",
	"................",
	"................",
	"................",
	"................",
	".....g..........",
	".....ghhhhhhh...",
	".pdddgmmmmmmmmh.",
	".....gsssssss...",
	".....g..........",
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
]
const LUNGE_LINES: PackedStringArray = [
	"................",
	"................",
	"................",
	"................",
	".lll............",
	"................",
	"................",
	"................",
	"................",
	"................",
	".lll............",
	"................",
	"..ll............",
	"................",
	"................",
	"................",
]

## Spin Slash: a short sword in the middle of a slash ring.
const SPIN_SLASH_SWORD: PackedStringArray = [
	"................",
	"................",
	"................",
	"................",
	"................",
	"..........h.....",
	".........hm.....",
	"........hms.....",
	".....g.hms......",
	"......gms.......",
	"......dg........",
	".....d..g.......",
	"................",
	"................",
	"................",
	"................",
]

## Second Wind: a green cross with a wind curl under its left arm.
const SECOND_WIND_WIND: PackedStringArray = [
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"................",
	"..ww............",
	".w..w...........",
	".w.w..wwww......",
	"..w.......ww....",
	"...wwwwww.......",
	"................",
]



func build() -> void:
	_panel()
	_button_states()
	_slots()
	_badges()
	_pill()
	_bars()
	_slider()
	_icons()
	_pointers()
	_cooldown()
	_skill_icons()
	_map_markers()
	_logo()
	_font()


# --- Frames ------------------------------------------------------------------------

## A w x h UI frame (SPEC 9.3): 1 px `edge` line with the corner pixels cut, `fill`
## inside (none for ""), and a 1 px `top` row on the inner top row (none for "").
func _ui_frame(w: int, h: int, edge: String, fill: String, top: String) -> Canvas:
	var cv: Canvas = canvas(w, h)
	if not fill.is_empty():
		cv.rect(1, 1, w - 2, h - 2, c(fill))
	if not top.is_empty():
		cv.hline(1, w - 2, 1, c(top))
	cv.hline(1, w - 2, 0, c(edge))
	cv.hline(1, w - 2, h - 1, c(edge))
	cv.vline(0, 1, h - 2, c(edge))
	cv.vline(w - 1, 1, h - 2, c(edge))
	return cv


func _nine(purpose: String) -> Dictionary:
	return {"purpose": purpose, "nine_slice_margins": [FRAME_MARGIN, FRAME_MARGIN, FRAME_MARGIN, FRAME_MARGIN]}


func _panel() -> void:
	add_png("ui/panel.png", _ui_frame(FRAME_SIZE, FRAME_SIZE, "UI_EDGE", "UI_INK", "UI_INK_HI"), _nine(
			"panel frame, 9-slice: 1 px UI_EDGE line (corners cut), UI_INK fill, UI_INK_HI inner top row; also the normal button"))


## Button states, the sunken well and the focus ring, all in the panel's 9-slice layout.
func _button_states() -> void:
	add_png("ui/button_hover.png", _ui_frame(FRAME_SIZE, FRAME_SIZE, "UI_EDGE", "UI_INK_HI", ""), _nine(
			"hovered button, 9-slice: UI_EDGE line, UI_INK_HI fill"))
	add_png("ui/panel_inset.png", _ui_frame(FRAME_SIZE, FRAME_SIZE, "UI_EDGE", "UI_TRACK", "UI_EDGE"), _nine(
			"sunken well, 9-slice: UI_EDGE line, UI_TRACK fill, a UI_EDGE shadow on the inner top row; pressed button, text field, list well"))
	add_png("ui/button_disabled.png", _ui_frame(FRAME_SIZE, FRAME_SIZE, "UI_EDGE", "UI_TRACK", ""), _nine(
			"disabled button, 9-slice: UI_EDGE line, flat UI_TRACK fill"))
	add_png("ui/focus_ring.png", _ui_frame(FRAME_SIZE, FRAME_SIZE, "GOLD", "", ""), _nine(
			"keyboard focus overlay, 9-slice: 1 px GOLD line over the frame's edge line (corners cut, transparent inside)"))


## 18x18 slots: the panel family. Selected: GOLD line, UI_SELECT fill.
func _slots() -> void:
	var normal: Canvas = _ui_frame(18, 18, "UI_EDGE", "UI_INK", "UI_INK_HI")
	var selected: Canvas = _ui_frame(18, 18, "GOLD", "UI_SELECT", "UI_INK_HI")
	add_png("ui/slot.png", normal, {"purpose": "inventory/hotbar slot 18x18 (16x16 icon area inside): UI_EDGE line, UI_INK fill, UI_INK_HI top row", "content_rect": [1, 1, 16, 16]})
	add_png("ui/slot_selected.png", selected, {"purpose": "inventory/hotbar slot 18x18, selected: GOLD line, UI_SELECT fill", "content_rect": [1, 1, 16, 16]})
	add_png("ui/skill_slot.png", _ui_frame(18, 18, "UI_EDGE", "UI_INK", "UI_INK_HI"), {"purpose": "Q/R skill slot frame 18x18 (same as the item slot)", "content_rect": [1, 1, 16, 16]})
	add_png("ui/skill_slot_selected.png", _ui_frame(18, 18, "GOLD", "UI_SELECT", "UI_INK_HI"), {"purpose": "skill slot frame 18x18, selected (the picked skill in the character panel): GOLD line, UI_SELECT fill", "content_rect": [1, 1, 16, 16]})


## The clock pill: PILL_CAP, a 1 px middle column, the mirrored cap.
func _pill() -> void:
	var cap_w: int = PILL_CAP[0].length()
	var lg: Dictionary[String, Color] = legend({"E": "UI_EDGE", "H": "UI_INK_HI", "I": "UI_INK"})
	var cv: Canvas = canvas(cap_w * 2 + 1, PILL_CAP.size())
	cv.stamp(PILL_CAP, 0, 0, lg)
	cv.stamp(PILL_CAP, cap_w + 1, 0, lg, true)
	for y: int in PILL_CAP.size():
		cv.px(cap_w, y, cv.get_c(cap_w - 1, y))
	add_png("ui/pill.png", cv, {
		"purpose": "clock pill, 9-slice (stretch horizontally only, it is drawn 13 px tall): UI_EDGE line with round ends, UI_INK fill, UI_INK_HI top row",
		"nine_slice_margins": [cap_w, cap_w, cap_w, cap_w],
	})


## Stat bars (SPEC 9.3): the track (UI_EDGE line with cut corners, UI_TRACK inside;
## 9-slice) and one fill tile per ramp, tiled horizontally inside the track: hi row,
## three mid rows with a lo tick in the last column, lo row.
func _bars() -> void:
	var track: Canvas = _ui_frame(5, BAR_HEIGHT, "UI_EDGE", "UI_TRACK", "")
	add_png("ui/bar_track.png", track, {
		"purpose": "stat bar track, 9-slice: UI_EDGE line (corners cut), UI_TRACK inside; %d px tall, fills sit 1 px inside" % BAR_HEIGHT,
		"nine_slice_margins": [2, 2, 2, 2], "fill_inset": 1,
	})
	for r: Array in BAR_RAMPS:
		var cv: Canvas = canvas(BAR_TICK, BAR_HEIGHT - 2)
		cv.rect(0, 1, BAR_TICK, BAR_HEIGHT - 4, c(r[2]))
		cv.hline(0, BAR_TICK - 1, 0, c(r[1]))
		cv.hline(0, BAR_TICK - 1, BAR_HEIGHT - 3, c(r[3]))
		cv.vline(BAR_TICK - 1, 1, BAR_HEIGHT - 4, c(r[3]))
		add_png("ui/bar_fill_%s.png" % r[0], cv, {
			"purpose": "%s bar fill tile (%s / %s / %s): tile horizontally inside the track; a lo tick every %d px" % [
					r[0], r[1], r[2], r[3], BAR_TICK],
			"nine_slice_margins": [0, 1, 0, 1], "tile": "horizontal",
		})


## Volume slider knob, normal (CREAM / PARCHMENT / TAN) and highlighted (hover or
## keyboard focus: GOLD / AMBER / ORANGE). The track is bar_track.png; the filled part
## is a flat style in the theme.
func _slider() -> void:
	var looks: Array[Array] = [
		["slider_grabber", ["CREAM", "PARCHMENT", "TAN"], "volume slider knob 5x9 (UI_EDGE outline, CREAM lit from the top-left)"],
		["slider_grabber_hover", ["GOLD", "AMBER", "ORANGE"], "volume slider knob 5x9, hovered or focused (GOLD)"],
	]
	for look: Array in looks:
		var names: Array = look[1]
		var cv: Canvas = canvas(5, 9)
		cv.stamp(SLIDER_KNOB, 0, 0, legend({"k": "UI_EDGE", "l": names[0], "m": names[1], "s": names[2]}))
		add_png("ui/%s.png" % look[0], cv, {"purpose": look[2]})


func _icons() -> void:
	var purposes: Dictionary[String, String] = {
		"heart": "health icon (HUD badge)", "hunger": "hunger icon, drumstick (HUD badge)",
		"stamina": "stamina icon, lightning (HUD badge)", "sun": "clock icon, day (GOLD)", "moon": "clock icon, night",
		"quest": "quest marker (above NPCs with a quest, quest tracker)", "npc_marker": "map marker for a found NPC",
		"cursor": "mouse cursor, hotspot at (0, 0)",
		"coin": "coin next to prices and the coin count (trade window)",
		"track": "tracked-quest marker (quest log list)",
		"snowflake": "cold icon, snowflake (HUD badge)",
	}
	for icon_name: String in ICONS:
		var file_name: String = "cursor" if icon_name == "cursor" else "icon_" + icon_name
		add_png("ui/%s.png" % file_name, _icon(icon_name), {"purpose": purposes[icon_name]})


## Legend of the 8x8 icons; `starving` turns the drumstick's meat red.
func _icon_legend(starving: bool = false) -> Dictionary[String, Color]:
	var lg: Dictionary[String, Color] = legend({
		"k": "UI_EDGE", "r": "RED", "R": "RED_LO", "w": "CREAM", "a": "AMBER", "W": "AMBER_LO",
		"c": "CREAM", "g": "GREEN", "m": "STONE_HI", "y": "GOLD", "s": "SKY",
	})
	return lg if not starving else legend({
		"k": "UI_EDGE", "a": "RED", "W": "RED_LO", "w": "RED_HI", "c": "CREAM",
	})


## Icon `icon_name` (ICONS) on an 8x8 canvas, centred (the cursor at the top-left).
func _icon(icon_name: String, starving: bool = false) -> Canvas:
	var rows: PackedStringArray = ICONS[icon_name].split(",")
	var lg: Dictionary[String, Color] = _icon_legend(starving)
	if icon_name == "hunger" and not starving:
		lg["w"] = c("AMBER_HI")
	var cv: Canvas = canvas(8, 8)
	var ox: int = (8 - rows[0].length()) / 2
	var oy: int = (8 - rows.size()) / 2
	if icon_name == "cursor":
		ox = 0
		oy = 0
	cv.stamp(rows, ox, oy, lg)
	return cv


## The 11x11 stat badges (SPEC 9.3): badge.png (the empty small panel) and one per
## stat with its icon centred on the used pixels (rounded to the left, and down so it
## clears the top highlight row); the hunger badge also in red (starving blink).
func _badges() -> void:
	var size: int = 11
	add_png("ui/badge.png", _ui_frame(size, size, "UI_EDGE", "UI_INK", "UI_INK_HI"), {
		"purpose": "HUD stat icon badge 11x11 (small panel: UI_EDGE line, UI_INK fill, UI_INK_HI top row)",
	})
	var looks: Array[Array] = [
		["badge_health", "heart", false], ["badge_hunger", "hunger", false],
		["badge_hunger_starving", "hunger", true], ["badge_stamina", "stamina", false],
		["badge_cold", "snowflake", false],
	]
	for look: Array in looks:
		var icon: Canvas = _icon(look[1], look[2])
		var used: Rect2i = icon.img.get_used_rect()
		var cv: Canvas = _ui_frame(size, size, "UI_EDGE", "UI_INK", "UI_INK_HI")
		var ox: int = (size - used.size.x) / 2 - used.position.x
		var oy: int = (size - used.size.y + 1) / 2 - used.position.y
		cv.blit_image(icon.img, ox, oy)
		add_png("ui/%s.png" % look[0], cv, {
			"purpose": "HUD stat badge 11x11 with the %s icon%s" % [look[1], " in red (starving blink)" if look[2] else ""],
		})


## Interaction prompt pointers (down / up / left) and the menu pointers (right / left).
func _pointers() -> void:
	var lg: Dictionary[String, Color] = legend({"E": "UI_EDGE", "I": "UI_INK", "H": "UI_INK_HI"})
	var looks: Array[Array] = [
		["prompt_pointer_down", POINTER_DOWN, "under the prompt (target below it); row 0 lies on the panel's bottom edge line"],
		["prompt_pointer_up", POINTER_UP, "over the prompt (target above it); the last row lies on the panel's top edge line"],
		["prompt_pointer_left", POINTER_LEFT, "left of the prompt (target left of it); the last column lies on the panel's left edge line"],
	]
	for look: Array in looks:
		var rows: PackedStringArray = look[1]
		var cv: Canvas = canvas(rows[0].length(), rows.size())
		cv.stamp(rows, 0, 0, lg)
		add_png("ui/%s.png" % look[0], cv, {"purpose": "interaction prompt pointer, %s" % look[2]})
	var right: Canvas = canvas(MENU_POINTER[0].length() + 2, MENU_POINTER.size() + 2)
	right.stamp(MENU_POINTER, 1, 1, legend({"g": "GOLD", "a": "AMBER"}))
	right.outline(c("UI_EDGE"))
	add_png("ui/menu_pointer_right.png", right, {"purpose": "menu pointer left of the focused menu item, pointing right (GOLD, UI_EDGE outline)"})
	var left: Canvas = canvas(right.w, right.h)
	left.blit_image(right.img, 0, 0)
	left.flip_x()
	add_png("ui/menu_pointer_left.png", left, {"purpose": "menu pointer right of the focused menu item, pointing left (mirror of menu_pointer_right)"})


## ui/map_markers.png (strip of MARKER_CELL cells) + ui/map_markers.json (key -> cell).
func _map_markers() -> void:
	var lg: Dictionary[String, Color] = legend({"k": "INK", "w": "CREAM", "r": "RED", "p": "PARCHMENT", "W": "WOOD_LO"})
	var icons: Array[Array] = []
	var arrow: Canvas = canvas(MARKER_CELL, MARKER_CELL)
	arrow.stamp(PLAYER_ARROW, 1, 1, lg)
	# Down, then each quarter turn clockwise: left, up, right.
	for key: String in ["player_down", "player_left", "player_up", "player_right"]:
		var frame: Canvas = canvas(MARKER_CELL, MARKER_CELL)
		frame.blit_image(arrow.img, 0, 0)
		icons.append([key, frame])
		arrow.rotate_cw()
	var home: Canvas = canvas(MARKER_CELL, MARKER_CELL)
	home.stamp(HOME_MARKER, 1, 1, lg)
	icons.append(["home", home])
	for key: String in NPC_BADGES:
		icons.append([key, _badge(NPC_BADGES[key])])
	var lair: Canvas = canvas(MARKER_CELL, MARKER_CELL)
	lair.stamp(LAIR_MARKER, 1, 1, lg)
	icons.append(["lair", lair])
	var cave: Canvas = canvas(MARKER_CELL, MARKER_CELL)
	cave.stamp(ICE_CAVE_MARKER, 1, 0, legend({"k": "INK", "i": "SKY", "b": "BLUE_HI", "c": "CREAM"}))
	icons.append(["ice_cave", cave])
	for late: String in LATE_BADGES:
		icons.append([late, _badge(LATE_BADGES[late])])
	for friend: String in FRIEND_COLORS:
		var dot: Canvas = canvas(MARKER_CELL, MARKER_CELL)
		dot.stamp(FRIEND_MARKER, 1, 1, legend({"k": "INK", "w": "WHITE",
				"t": FRIEND_COLORS[friend][0], "T": FRIEND_COLORS[friend][1]}))
		icons.append([friend, dot])
	icons.append(["alchemist", _badge(["A", "PINK", "WHITE"])])
	for key: String in MORE_MARKERS:
		var more: Canvas = canvas(MARKER_CELL, MARKER_CELL)
		var colors: Dictionary[String, String] = {"k": "INK"}
		colors.merge(MORE_MARKERS[key][1])
		more.stamp(PackedStringArray(MORE_MARKERS[key][0]), 0, 0, legend(colors))
		icons.append([key, more])
	var frames: Array[Canvas] = []
	var coords: Dictionary = {}
	for i: int in icons.size():
		frames.append(icons[i][1])
		coords[icons[i][0]] = [i, 0]
	add_png("ui/map_markers.png", strip(frames), {
		"purpose": "world map markers (%d, %dx%d): player arrow per facing, home, NPC letter badges, lair, ice cave, co-op player dots, treasure X, pet, ping, horse, teleporter, dragon lair; see map_markers.json"
				% [frames.size(), MARKER_CELL, MARKER_CELL],
		"cell": [MARKER_CELL, MARKER_CELL], "columns": frames.size(),
	})
	add_json("ui/map_markers.json", {
		"image": "ui/map_markers.png",
		"tile_size": MARKER_CELL,
		"columns": frames.size(),
		"coords": "atlas coords in cells: [column, row]",
		"icons": coords,
	}, "map marker keys -> atlas coords")


## A 9x11 letter badge centred in a marker cell: INK border, `badge` = [letter, fill,
## letter color] (palette names), the 5x7 glyph inside.
func _badge(badge: Array) -> Canvas:
	var cv: Canvas = canvas(MARKER_CELL, MARKER_CELL)
	var letter: String = badge[0]
	cv.rect(1, 0, 9, 11, c("INK"))
	cv.rect(2, 1, 7, 9, c(badge[1]))
	var ox: int = 3 + (5 - Font5x7.width(letter)) / 2
	Font5x7.draw_text(cv, ox, 2, letter, c(badge[2]))
	return cv


func _cooldown() -> void:
	var cv: Canvas = canvas(16, 16)
	var col: Color = c("UI_EDGE")
	col.a = 0.7
	cv.rect(0, 0, 16, 16, col)
	add_png("ui/cooldown_overlay.png", cv, {
		"purpose": "skill cooldown overlay (UI_EDGE at 70% alpha) for the 16x16 slot interior; use as a radial TextureProgressBar fill for the sweep",
	})


# --- Logo --------------------------------------------------------------------------

## ui/logo.png: LOGO_TEXT in LOGO_GLYPHS (see the constants), centred in its image.
func _logo() -> void:
	var cells_w: int = 0
	var cells_h: int = 0
	var placements: Array[Array] = []
	for i: int in LOGO_TEXT.length():
		var ch: String = LOGO_TEXT[i]
		if ch == " ":
			cells_w += LOGO_WORD_GAP - LOGO_LETTER_GAP
			continue
		if not LOGO_GLYPHS.has(ch):
			errors.append("logo: no glyph for '%s'" % ch)
			continue
		var glyph: PackedStringArray = PackedStringArray(LOGO_GLYPHS[ch])
		placements.append([glyph, cells_w])
		cells_w += glyph[0].length() + LOGO_LETTER_GAP
		cells_h = maxi(cells_h, glyph.size())
	cells_w -= LOGO_LETTER_GAP
	var letters: Canvas = canvas(cells_w * LOGO_CELL + 2 + LOGO_SHADOW.x, cells_h * LOGO_CELL + 2 + LOGO_SHADOW.y)
	for p: Array in placements:
		var glyph: PackedStringArray = p[0]
		var cx: int = p[1]
		for gy: int in glyph.size():
			for gx: int in glyph[gy].length():
				if glyph[gy][gx] != "#":
					continue
				for sy: int in LOGO_CELL:
					var y: int = gy * LOGO_CELL + sy
					var band: String = "GOLD"
					if y >= LOGO_ORANGE_FROM:
						band = "ORANGE"
					elif y >= LOGO_AMBER_FROM:
						band = "AMBER"
					letters.hline(1 + (cx + gx) * LOGO_CELL, (cx + gx + 1) * LOGO_CELL, 1 + y, c(band))
	letters.outline(c("INK"), true)
	var cv: Canvas = canvas(letters.w, letters.h)
	var shadow: Color = c("UI_EDGE")
	for y: int in letters.h:
		for x: int in letters.w:
			if letters.solid(x, y):
				cv.px(x + LOGO_SHADOW.x, y + LOGO_SHADOW.y, shadow)
	cv.blit_image(letters.img, 0, 0)
	add_png("ui/logo.png", cv, {
		"purpose": "\"%s\" title logo: chunky %d px letters, GOLD / AMBER / ORANGE bands, 1 px INK outline, UI_EDGE drop shadow %d,%d px"
				% [LOGO_TEXT, cells_h * LOGO_CELL, LOGO_SHADOW.x, LOGO_SHADOW.y],
	})

# --- Skill icons -------------------------------------------------------------------

func _skill_icons() -> void:
	var icons: Array[Canvas] = [_power_strike(), _lunge(), _spin_slash(), _second_wind()]
	var more: UiMore = UiMore.new(pal)
	for late: String in SKILL_ICON_KEYS.slice(icons.size()):
		icons.append(more.skill_icon(late))
	var coords: Dictionary = {}
	for i: int in SKILL_ICON_KEYS.size():
		coords[SKILL_ICON_KEYS[i]] = [i, 0]
	add_png("ui/skill_icons.png", strip(icons), {
		"purpose": "skill icon atlas (%d icons, 16x16, item icon style); see skill_icons.json" % icons.size(),
		"cell": [16, 16], "columns": icons.size(),
	})
	add_json("ui/skill_icons.json", {
		"image": "ui/skill_icons.png",
		"tile_size": 16,
		"columns": icons.size(),
		"coords": "atlas coords in cells: [column, row]; pixel rect = column*16, row*16, 16, 16",
		"icons": coords,
	}, "skill icon keys (SkillDef.icon) -> atlas coords")


## Sword legend shared by the skill icons: steel blade (h/m/s), gold guard and pommel,
## wooden grip.
func _sword_legend() -> Dictionary[String, Color]:
	return legend({
		"h": "CREAM", "m": "STEEL", "s": "STONE", "g": "GOLD", "p": "GOLD", "d": "WOOD", "e": "WOOD_LO",
	})


func _power_strike() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.stamp(POWER_STRIKE_SWORD, 0, 0, _sword_legend())
	cv.outline(c("INK"))
	# The burst is light on the dark slot well; no outline, so its rays stay thin.
	cv.stamp(POWER_STRIKE_BURST, 0, 0, legend({"r": "AMBER", "y": "GOLD", "w": "CREAM"}))
	return cv


func _lunge() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.stamp(LUNGE_SWORD, 0, 0, _sword_legend())
	cv.outline(c("INK"))
	cv.stamp(LUNGE_LINES, 0, 0, legend({"l": "TAN"}))
	return cv


## Slash ring: about 1.5 px thick around (7.5, 8.5), 300 degrees running clockwise from
## the tail (STONE, top-right) to the head (CREAM), with an arrow tip at the head.
func _spin_slash() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var center: Vector2 = Vector2(7.5, 8.5)
	var tail: Array[Color] = ramp(PackedStringArray(["STONE", "STEEL", "PARCHMENT", "CREAM"]))
	for y: int in range(16):
		for x: int in range(16):
			var d: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5) - center
			var r: float = d.length()
			if r < 4.8 or r > 6.2:
				continue
			# Angle clockwise from 12 o'clock, 0..360.
			var a: float = fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)
			var t: float = fposmod(a - 60.0, 360.0) / 300.0
			if t > 1.0:
				continue
			cv.px(x, y, tail[mini(int(t * float(tail.size())), tail.size() - 1)])
	# Arrow tip at the head (12 o'clock, pointing right: clockwise).
	for p: Vector2i in [Vector2i(8, 1), Vector2i(8, 2), Vector2i(8, 3), Vector2i(8, 4), Vector2i(9, 2), Vector2i(9, 3)]:
		cv.px(p.x, p.y, c("CREAM"))
	cv.stamp(SPIN_SLASH_SWORD, 0, 1, _sword_legend())
	cv.outline(c("INK"))
	return cv


## Green cross (3 px arms, lit from the top-left: CREAM-tinted top/left edges, GRASS
## shade on the bottom/right edges) with a CREAM wind curl.
func _second_wind() -> Canvas:
	var cv: Canvas = canvas(16, 16)
	var cross: Rect2i = Rect2i(5, 1, 9, 9)
	var arm: int = 3
	var solid: Dictionary[Vector2i, bool] = {}
	for y: int in range(cross.position.y, cross.end.y):
		for x: int in range(cross.position.x, cross.end.x):
			var in_v: bool = x >= cross.position.x + arm and x < cross.position.x + 2 * arm
			var in_h: bool = y >= cross.position.y + arm and y < cross.position.y + 2 * arm
			if in_v or in_h:
				solid[Vector2i(x, y)] = true
	for p: Vector2i in solid:
		var col: Color = c("GRASS_HI")
		if not solid.has(p + Vector2i.RIGHT) or not solid.has(p + Vector2i.DOWN):
			col = c("GRASS")
		elif not solid.has(p + Vector2i.LEFT) or not solid.has(p + Vector2i.UP):
			col = c("OLIVE")
		cv.px(p.x, p.y, col)
	cv.outline(c("INK"))
	cv.stamp(SECOND_WIND_WIND, 0, 0, legend({"w": "CREAM"}))
	return cv


# --- Bitmap font -------------------------------------------------------------------

func _font() -> void:
	var count: int = 126 - 32 + 1
	var rows: int = ceili(float(count) / float(FONT_COLS))
	var cv: Canvas = canvas(FONT_COLS * FONT_CELL.x, rows * FONT_CELL.y)
	# BMFont channels: alpha = glyph (white), red = glyph grown by FONT_OUTLINE px in
	# all 8 directions (the outline layer Godot draws under the glyph). Outline-only
	# pixels are (1, 0, 0, 0); everything else is (0, 0, 0, 0).
	cv.img.fill(Color(0, 0, 0, 0))
	var pad: int = FONT_OUTLINE
	var lines: PackedStringArray = []
	var chars: PackedStringArray = []
	for code: int in range(32, 127):
		var ch: String = String.chr(code)
		var i: int = code - 32
		var gx: int = (i % FONT_COLS) * FONT_CELL.x
		var gy: int = (i / FONT_COLS) * FONT_CELL.y
		var glyph: PackedStringArray = Font5x7.rows(ch)
		var width: int = glyph[0].length()
		var on: Dictionary[Vector2i, bool] = {}
		for ry: int in range(glyph.size()):
			if glyph[ry].length() != width:
				errors.append("font glyph '%s' row %d has width %d, expected %d" % [ch, ry, glyph[ry].length(), width])
			for rx: int in range(glyph[ry].length()):
				if glyph[ry][rx] == "#":
					on[Vector2i(rx, ry)] = true
		for oy: int in range(-pad, Font5x7.CELL_H + pad):
			for ox: int in range(-pad, width + pad):
				var p: Vector2i = Vector2i(gx + pad + ox, gy + pad + oy)
				if on.has(Vector2i(ox, oy)):
					cv.px(p.x, p.y, Color(1, 1, 1, 1))
					continue
				for dy: int in range(-pad, pad + 1):
					for dx: int in range(-pad, pad + 1):
						if on.has(Vector2i(ox + dx, oy + dy)):
							cv.px(p.x, p.y, Color(1, 0, 0, 0))
		chars.append("char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=%d xadvance=%d page=0 chnl=15" % [
			code, gx, gy, width + 2 * pad, Font5x7.CELL_H + 2 * pad, -pad, -pad, Font5x7.advance(ch)])
	lines.append('info face="font_5x7" size=8 bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1 outline=%d' % FONT_OUTLINE)
	lines.append("common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0 alphaChnl=0 redChnl=1 greenChnl=4 blueChnl=4" % [
		Font5x7.LINE_HEIGHT, Font5x7.BASELINE, cv.w, cv.h])
	lines.append('page id=0 file="font_5x7.png"')
	lines.append("chars count=%d" % chars.size())
	lines.append_array(chars)
	add_png("ui/font_5x7.png", cv, {
		"purpose": "5x7 pixel font glyph page (ASCII 32-126): alpha = white glyph, red = 1 px outline mask (8-neighbour); used by font_5x7.fnt",
		"cell": [FONT_CELL.x, FONT_CELL.y], "columns": FONT_COLS,
	})
	add_text("ui/font_5x7.fnt", "\n".join(lines) + "\n", {
		"purpose": "BMFont text descriptor for the 5x7 pixel font; Godot imports it as a FontFile",
		"font_size": 8,
		"line_height": Font5x7.LINE_HEIGHT,
		"ascent": Font5x7.BASELINE,
		"letter_spacing": Font5x7.SPACING,
		"outline": FONT_OUTLINE,
		"glyphs": "ASCII 32-126, proportional 1-5 px wide (digits 5 px), caps 7 px, descenders 2 px",
		"note": "use font size 8 (the font's fixed size) for 1:1 pixels; outline_size >= 1 draws the baked 1 px outline in font_outline_color",
	})
