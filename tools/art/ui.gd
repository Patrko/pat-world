extends "res://tools/art/art_module.gd"
## UI pieces (ui/) in the docs/SPEC.md section 8 palette: 9-slice panel and its button /
## inset / focus variants, slots, bars, slider knob (task 21), 8x8 icons, cursor, skill
## slot, cooldown overlay, world map markers, and the 5x7 bitmap font (font_5x7.png + BMFont text
## font_5x7.fnt, imported by Godot as a FontFile). The font page carries a baked 1 px
## outline in its red channel so Label/Button `outline_size` >= 1 draws it (outline
## color from the theme).

const Font5x7 := preload("res://tools/art/font_5x7.gd")

const FONT_COLS: int = 16
## Glyph cell on the font page: widest glyph (5) and CELL_H (9) plus the 1 px outline
## ring on every side, rounded up.
const FONT_CELL: Vector2i = Vector2i(8, 12)
const FONT_OUTLINE: int = 1

const ICONS: Dictionary[String, String] = {
	"heart": ".kk.kk.,krrkrrk,krwrrrk,krrrrrk,.krrrk.,..kRk..,...k...",
	"hunger": "...kkkk.,..kawaak,.kaaaaak,.kaaaaWk,.kkaaWk.,.kckkk..,kck.....,kk......",
	"stamina": "....kkk.,...kggk.,..kggk..,.kgggkkk,.kkkgggk,...kggk.,..kggk..,..kkk...",
	"sun": "a..a..a,..kkk..,.kgggk.,akgwgka,.kgggk.,..kkk..,a..a..a",
	"moon": "..kkk..,.kppk..,kppk...,kppk...,kppk...,.kppkk.,..kkk..",
	"quest": ".kkk.,.kgk.,.kgk.,.kgk.,.kkk.,.kgk.,.kkk.",
	"npc_marker": ".kkkk.,krrrrk,krwwrk,krrrrk,.krrk.,..kk..",
	"cursor": "kk......,kwk.....,kwwk....,kwwwk...,kwwwwk..,kwkkkk..,kk......",
	"coin": "..kkk..,.kwyyk.,kwyyyak,kyyayak,kyyyaak,.kaaak.,..kkk..",
	"track": "kk...,kyk..,kyyk.,kyyyk,kyyk.,kyk..,kk...",
}

## Map markers (task 19a), 11x11 cells in ui/map_markers.png: the player arrow per facing
## (CREAM, INK outline), home (red roof), one letter badge per NPC (bright fill, INK
## border and letter; the trader's letter CREAM) and the troll lair skull.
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
## Slider knob (task 21, the settings' volume slider): 5x9, INK outline, lit from the
## top-left (light column left, shade right and bottom). `l` light, `m` mid, `s` shade.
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
## Badge key -> [letter, fill color, letter color].
const NPC_BADGES: Dictionary[String, Array] = {
	"hermit": ["H", "GRASS_HI", "INK"],
	"smith": ["S", "STEEL", "INK"],
	"farmer": ["F", "GOLD", "INK"],
	"trader": ["T", "PURPLE", "CREAM"],
}


## Skill icons (task 17b), 16x16 in the item icon style (1 px INK outline on the solid
## shapes, light from the top-left); keys = SkillDef.icon, in unlock order.
const SKILL_ICON_KEYS: Array[String] = [
	"skill_power_strike", "skill_lunge", "skill_spin_slash", "skill_second_wind",
]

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
	_bars()
	_slider()
	_icons()
	_cooldown()
	_skill_icons()
	_map_markers()
	_font()


# --- Frames ------------------------------------------------------------------------

## 16x16 panel frame: INK edge, 1 px `border` ring with INK corner pixels, UMBER fill.
func _frame(border: String) -> Canvas:
	var cv: Canvas = canvas(16, 16)
	cv.rect(1, 1, 14, 14, c("INK"))
	cv.hline(1, 14, 0, c("INK"))
	cv.hline(1, 14, 15, c("INK"))
	cv.vline(0, 1, 14, c("INK"))
	cv.vline(15, 1, 14, c("INK"))
	cv.frame_rect(1, 1, 14, 14, c(border))
	for p: Vector2i in [Vector2i(1, 1), Vector2i(14, 1), Vector2i(1, 14), Vector2i(14, 14)]:
		cv.px(p.x, p.y, c("INK"))
	cv.rect(2, 2, 12, 12, c("UMBER"))
	return cv


func _panel() -> void:
	add_png("ui/panel.png", _frame("PARCHMENT"), {
		"purpose": "panel frame, 9-slice: dark INK edge, 1 px PARCHMENT border with rounded corners, UMBER fill",
		"nine_slice_margins": [4, 4, 4, 4],
	})


## Button states and the focus ring, all in the panel frame's 16x16 9-slice layout.
## Light comes from the top-left: hover adds a lit inner top/left line, the inset
## (pressed button, text field, list well) an INK shadow there instead.
func _button_states() -> void:
	var hover: Canvas = _frame("CREAM")
	hover.hline(2, 13, 2, c("WOOD_LO"))
	hover.vline(2, 2, 13, c("WOOD_LO"))
	add_png("ui/button_hover.png", hover, {
		"purpose": "hovered button, 9-slice: panel frame with a brighter CREAM border and a 1 px WOOD_LO highlight inside the top/left",
		"nine_slice_margins": [4, 4, 4, 4],
	})
	var inset: Canvas = _frame("PARCHMENT")
	inset.hline(2, 13, 2, c("INK"))
	inset.vline(2, 2, 13, c("INK"))
	add_png("ui/panel_inset.png", inset, {
		"purpose": "sunken panel, 9-slice: panel frame with a 1 px INK shadow inside the top/left; pressed button, text field, list well",
		"nine_slice_margins": [4, 4, 4, 4],
	})
	add_png("ui/button_disabled.png", _frame("TAN"), {
		"purpose": "disabled button, 9-slice: panel frame with a muted TAN border",
		"nine_slice_margins": [4, 4, 4, 4],
	})
	var ring: Canvas = canvas(16, 16)
	ring.frame_rect(1, 1, 14, 14, c("GOLD"))
	for p: Vector2i in [Vector2i(1, 1), Vector2i(14, 1), Vector2i(1, 14), Vector2i(14, 14)]:
		ring.px(p.x, p.y, Canvas.CLEAR)
	add_png("ui/focus_ring.png", ring, {
		"purpose": "keyboard focus overlay, 9-slice: 1 px GOLD ring over the panel frame's border (transparent elsewhere)",
		"nine_slice_margins": [4, 4, 4, 4],
	})


## 18x18 slot: rounded corners, 1 px border, inset shadow on the top/left, UMBER well.
func _slot(border: String, studs: bool) -> Canvas:
	var cv: Canvas = canvas(18, 18)
	cv.rect(1, 1, 16, 16, c("UMBER"))
	cv.hline(1, 16, 0, c(border))
	cv.hline(1, 16, 17, c(border))
	cv.vline(0, 1, 16, c(border))
	cv.vline(17, 1, 16, c(border))
	cv.hline(1, 16, 1, c("INK"))
	cv.vline(1, 1, 16, c("INK"))
	if studs:
		for p: Vector2i in [Vector2i(0, 0), Vector2i(16, 0), Vector2i(0, 16), Vector2i(16, 16)]:
			cv.box(p.x, p.y, p.x + 1, p.y + 1, c("PARCHMENT"))
			cv.px(p.x, p.y, c("CREAM"))
	return cv


func _slots() -> void:
	add_png("ui/slot.png", _slot("TAN", false), {"purpose": "inventory/hotbar slot 18x18 (16x16 icon area inside), normal (muted #c9b894 border)", "content_rect": [1, 1, 16, 16]})
	add_png("ui/slot_selected.png", _slot("GOLD", false), {"purpose": "inventory/hotbar slot 18x18, selected (GOLD #f5c542 border)", "content_rect": [1, 1, 16, 16]})
	add_png("ui/skill_slot.png", _slot("TAN", true), {"purpose": "Q/R skill slot frame 18x18 (same style as slots, with corner studs)", "content_rect": [1, 1, 16, 16]})
	add_png("ui/skill_slot_selected.png", _slot("GOLD", true), {"purpose": "skill slot frame 18x18, selected (GOLD #f5c542 border, corner studs): the picked skill in the character panel", "content_rect": [1, 1, 16, 16]})


func _bars() -> void:
	var track: Canvas = canvas(8, 5)
	track.rect(0, 0, 8, 5, c("INK"))
	for p: Vector2i in [Vector2i(0, 0), Vector2i(7, 0), Vector2i(0, 4), Vector2i(7, 4)]:
		track.px(p.x, p.y, Canvas.CLEAR)
	add_png("ui/bar_track.png", track, {
		"purpose": "stat bar track (#1e140d), stretch horizontally; fills sit 1 px inside",
		"nine_slice_margins": [2, 2, 2, 2], "fill_inset": 1,
	})
	var fills: Array[Array] = [["health", "RED", "RED_LO"], ["hunger", "AMBER", "COPPER"], ["stamina", "GRASS_HI", "GRASS"]]
	for f: Array in fills:
		var cv: Canvas = canvas(6, 3)
		cv.rect(0, 0, 6, 2, c(f[1]))
		cv.hline(0, 5, 2, c(f[2]))
		add_png("ui/bar_fill_%s.png" % f[0], cv, {
			"purpose": "%s bar fill (%s), stretch horizontally inside the track" % [f[0], "#" + c(f[1]).to_html(false)],
			"nine_slice_margins": [1, 1, 1, 1],
		})


## Volume slider knob, normal (CREAM / PARCHMENT / TAN) and highlighted (hover or
## keyboard focus: GOLD / AMBER / COPPER). The track is bar_track.png; the filled part
## is a flat style in the theme.
func _slider() -> void:
	var looks: Array[Array] = [
		["slider_grabber", ["CREAM", "PARCHMENT", "TAN"], "volume slider knob 5x9 (INK outline, CREAM lit from the top-left)"],
		["slider_grabber_hover", ["GOLD", "AMBER", "COPPER"], "volume slider knob 5x9, hovered or focused (GOLD)"],
	]
	for look: Array in looks:
		var names: Array = look[1]
		var cv: Canvas = canvas(5, 9)
		cv.stamp(SLIDER_KNOB, 0, 0, legend({"k": "INK", "l": names[0], "m": names[1], "s": names[2]}))
		add_png("ui/%s.png" % look[0], cv, {"purpose": look[2]})


func _icons() -> void:
	var lg: Dictionary[String, Color] = legend({
		"k": "INK", "r": "RED", "R": "RED_LO", "w": "CREAM", "a": "AMBER", "W": "WOOD",
		"c": "CREAM", "g": "GRASS_HI", "p": "PARCHMENT", "y": "GOLD",
	})
	var purposes: Dictionary[String, String] = {
		"heart": "health label icon", "hunger": "hunger label icon (drumstick)",
		"stamina": "stamina label icon (lightning)", "sun": "clock icon, day", "moon": "clock icon, night",
		"quest": "quest marker (above NPCs with a quest, quest tracker)", "npc_marker": "map marker for a found NPC",
		"cursor": "mouse cursor, hotspot at (0, 0)",
		"coin": "coin next to prices and the coin count (trade window)",
		"track": "tracked-quest marker (quest log list)",
	}
	for icon_name: String in ICONS:
		var rows: PackedStringArray = ICONS[icon_name].split(",")
		var map_lg: Dictionary[String, Color] = lg.duplicate()
		if icon_name == "sun":
			map_lg["g"] = c("GOLD")
		if icon_name == "quest":
			map_lg["g"] = c("GOLD")
		var cv: Canvas = canvas(8, 8)
		var ox: int = (8 - rows[0].length()) / 2
		var oy: int = (8 - rows.size()) / 2
		if icon_name == "cursor":
			ox = 0
			oy = 0
		cv.stamp(rows, ox, oy, map_lg)
		var file_name: String = "cursor" if icon_name == "cursor" else "icon_" + icon_name
		add_png("ui/%s.png" % file_name, cv, {"purpose": purposes[icon_name]})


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
	var frames: Array[Canvas] = []
	var coords: Dictionary = {}
	for i: int in icons.size():
		frames.append(icons[i][1])
		coords[icons[i][0]] = [i, 0]
	add_png("ui/map_markers.png", strip(frames), {
		"purpose": "world map markers (%d, %dx%d): player arrow per facing, home, NPC letter badges, lair; see map_markers.json"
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
	var col: Color = c("INK")
	col.a = 0.7
	cv.rect(0, 0, 16, 16, col)
	add_png("ui/cooldown_overlay.png", cv, {
		"purpose": "skill cooldown overlay (INK at 70% alpha) for the 16x16 slot interior; use as a radial TextureProgressBar fill for the sweep",
	})


# --- Skill icons -------------------------------------------------------------------

func _skill_icons() -> void:
	var icons: Array[Canvas] = [_power_strike(), _lunge(), _spin_slash(), _second_wind()]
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
