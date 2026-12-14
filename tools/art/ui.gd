extends "res://tools/art/art_module.gd"
## UI pieces (ui/) in the docs/SPEC.md section 8 palette: 9-slice panel and its button /
## inset / focus variants, slots, bars, 8x8 icons, cursor, skill slot, cooldown overlay,
## and the 5x7 bitmap font (font_5x7.png + BMFont text font_5x7.fnt, imported by Godot
## as a FontFile). The font page carries a baked 1 px outline in its red channel so
## Label/Button `outline_size` >= 1 draws it (outline color from the theme).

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
}


func build() -> void:
	_panel()
	_button_states()
	_slots()
	_bars()
	_icons()
	_cooldown()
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


func _icons() -> void:
	var lg: Dictionary[String, Color] = legend({
		"k": "INK", "r": "RED", "R": "RED_LO", "w": "CREAM", "a": "AMBER", "W": "WOOD",
		"c": "CREAM", "g": "GRASS_HI", "p": "PARCHMENT",
	})
	var purposes: Dictionary[String, String] = {
		"heart": "health label icon", "hunger": "hunger label icon (drumstick)",
		"stamina": "stamina label icon (lightning)", "sun": "clock icon, day", "moon": "clock icon, night",
		"quest": "quest marker (above NPCs with a quest, quest tracker)", "npc_marker": "map marker for a found NPC",
		"cursor": "mouse cursor, hotspot at (0, 0)",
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


func _cooldown() -> void:
	var cv: Canvas = canvas(16, 16)
	var col: Color = c("INK")
	col.a = 0.7
	cv.rect(0, 0, 16, 16, col)
	add_png("ui/cooldown_overlay.png", cv, {
		"purpose": "skill cooldown overlay (INK at 70% alpha) for the 16x16 slot interior; use as a radial TextureProgressBar fill for the sweep",
	})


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
