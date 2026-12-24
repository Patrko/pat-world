class_name DamageNumbers
extends Node2D
## Floating texts in the world (SPEC 8, 9.3): damage in the 5x7 pixel font (7 px
## glyphs), white; a crit in the highlight colour (GOLD). Every text (damage, "+N XP",
## the "+N item" lines of WorldFeedback) has the font's 1 px UI_EDGE outline, so it
## reads on any ground; boxes include it (1 px all round). Each rises RISE_PX linearly
## over LIFE_SECONDS, fully opaque for the first half, then fading out. "+N XP"
## (add_xp) floats the same way, slower, in the muted text colour.
##
## Stacking: a new number starts at the first of stack_offsets() (relative to its
## anchor, in steps of its own box size: up one line, to either side, up two, ...) where
## its box overlaps no number still showing. All numbers rise at the same speed, so ones
## that start apart stay apart.
##
## Drawn above the world sprites (z_index) with an unshaded material, so the night tint
## leaves them readable, like the HUD. Positions are whole pixels. Add it to the world
## canvas (not y-sorted); anchors are world positions (bottom centre of the text).
## View only.

const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
const LIFE_SECONDS: float = 0.6
const RISE_PX: float = 8.0
## Part of the life spent fully opaque.
const HOLD_PART: float = 0.5
const XP_LIFE_SECONDS: float = 1.0
const XP_RISE_PX: float = 10.0
const Z_INDEX: int = 20
## SPEC 9.1 palette: WHITE, GOLD, UI_MUTED, UI_EDGE (outline).
const WHITE: Color = Color(1.0, 1.0, 1.0)
const HIGHLIGHT: Color = Color("ffd23f")
const MUTED: Color = Color("b8a8e8")
const INK: Color = Color("0e0a1c")
## Start offsets tried in order (px from the anchor).
## Stacking candidates in box units (x: box width + STACK_GAP_PX, y: box height),
## tried in order.
const STACK_CELLS: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -2), Vector2i(-1, -1),
	Vector2i(1, -1), Vector2i(0, -3), Vector2i(-1, -2), Vector2i(1, -2),
]
## Horizontal gap between side-by-side numbers (px).
const STACK_GAP_PX: int = 1


## One floating text.
class Entry:
	extends RefCounted
	var text: String = ""
	var color: Color = Color.WHITE
	## Bottom centre at the start, offset included (world, whole pixels).
	var start: Vector2 = Vector2.ZERO
	var size: Vector2 = Vector2.ZERO
	var age: float = 0.0
	var life: float = LIFE_SECONDS
	var rise: float = RISE_PX

	## Box (world) at its current age: whole pixels.
	func rect() -> Rect2:
		var y_off: float = -floorf(rise * clampf(age / life, 0.0, 1.0))
		var top_left: Vector2 = Vector2(roundf(start.x - size.x * 0.5), start.y - size.y + y_off)
		return Rect2(top_left, size)

	func alpha() -> float:
		var t: float = clampf(age / life, 0.0, 1.0)
		if t <= HOLD_PART:
			return 1.0
		return 1.0 - (t - HOLD_PART) / (1.0 - HOLD_PART)


## The damage numbers setting: off = add_damage() shows nothing (XP and other texts stay).
var show_damage: bool = true

var _entries: Array[Entry] = []


func _init() -> void:
	name = "DamageNumbers"
	z_index = Z_INDEX
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


## Size of `text` in the font, its 1 px outline included.
static func text_size(text: String) -> Vector2:
	var s: Vector2 = FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	s = Vector2(ceilf(s.x), ceilf(FONT.get_height(FONT_SIZE)))
	return s + Vector2(2, 2)


## Candidate start offsets for a box of `size` (whole pixels), in the order tried.
static func stack_offsets(size: Vector2) -> Array[Vector2]:
	var step: Vector2 = Vector2(ceilf(size.x) + STACK_GAP_PX, ceilf(size.y))
	var out: Array[Vector2] = []
	for cell: Vector2i in STACK_CELLS:
		out.append(Vector2(cell) * step)
	return out


## Start offset for a box of `size` whose bottom centre would be at `anchor`: the first
## of stack_offsets() whose box overlaps none of `live`, else the last one.
static func stack_offset(anchor: Vector2, size: Vector2, live: Array[Rect2]) -> Vector2:
	var offsets: Array[Vector2] = stack_offsets(size)
	for offset: Vector2 in offsets:
		var p: Vector2 = anchor + offset
		var box: Rect2 = Rect2(Vector2(roundf(p.x - size.x * 0.5), p.y - size.y), size)
		var free: bool = true
		for other: Rect2 in live:
			if box.intersects(other):
				free = false
				break
		if free:
			return offset
	return offsets[offsets.size() - 1]


## A damage number at `anchor` (white; crit: highlight); null while `show_damage` is off.
func add_damage(amount: int, crit: bool, anchor: Vector2) -> Entry:
	if not show_damage:
		return null
	return add_text(str(amount), EffectHits.number_color(HIGHLIGHT if crit else WHITE), anchor, LIFE_SECONDS, RISE_PX)


## "+N XP" at `anchor` (muted text, slower).
func add_xp(amount: int, anchor: Vector2) -> Entry:
	return add_text("+%d XP" % amount, MUTED, anchor, XP_LIFE_SECONDS, XP_RISE_PX)


## Any floating text (outlined); stacked away from the texts still showing.
func add_text(text: String, color: Color, anchor: Vector2, life: float, rise: float) -> Entry:
	var e: Entry = Entry.new()
	e.text = text
	e.color = color
	e.size = text_size(text)
	e.life = maxf(life, 0.01)
	e.rise = rise
	var a: Vector2 = InterpolatedBody.pixel_round(anchor)
	e.start = a + stack_offset(a, e.size, live_rects())
	_entries.append(e)
	queue_redraw()
	return e


## Boxes of the texts showing now.
func live_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for e: Entry in _entries:
		out.append(e.rect())
	return out


func entries() -> Array[Entry]:
	return _entries


func _process(delta: float) -> void:
	advance(delta)


## Ages every text by `delta` and drops the finished ones.
func advance(delta: float) -> void:
	if _entries.is_empty():
		return
	var kept: Array[Entry] = []
	for e: Entry in _entries:
		e.age += delta
		if e.age < e.life:
			kept.append(e)
	_entries = kept
	queue_redraw()


func _draw() -> void:
	var ascent: float = FONT.get_ascent(FONT_SIZE)
	for e: Entry in _entries:
		var r: Rect2 = e.rect()
		var a: float = e.alpha()
		var baseline: Vector2 = r.position + Vector2(1.0, 1.0 + ascent)
		draw_string_outline(FONT, baseline, e.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, Color(INK, a))
		draw_string(FONT, baseline, e.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(e.color, a))
