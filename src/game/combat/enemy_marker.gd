class_name EnemyMarker
extends Node2D
## A small pop above an enemy (task 16b), a child of its EnemyView (origin = the feet),
## so it follows the enemy; frees itself after its life. Whole pixels, drawn in code.
## - KIND_NOTICE: "!" in the 5x7 pixel font, highlight colour with the font's 1 px INK
##   outline, unshaded (readable at night like the HP bar); it pops (1 px overshoot up,
##   then settles), holds and fades.
## - KIND_SWEAT: a light-blue drop by the head that slides down 3 px and fades (flee).
## View only.

const KIND_NOTICE: StringName = &"notice"
const KIND_SWEAT: StringName = &"sweat"
const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
## SPEC 9.1: GOLD highlight, UI_EDGE outline, SKY sweat.
const HIGHLIGHT: Color = Color("ffd23f") # GOLD (SPEC 9.1)
const INK: Color = Color("0e0a1c") # UI_EDGE
## Palette WATER_HI and CREAM.
const SWEAT: Color = Color("6fd0ff") # SKY
const SWEAT_SHINE: Color = Color("ffffff") # WHITE
const NOTICE_LIFE_SECONDS: float = 0.7
const NOTICE_FADE_SECONDS: float = 0.2
## Pop: starts POP_FROM_PX below, overshoots 1 px above, settles (seconds per step).
const POP_STEP_SECONDS: float = 0.05
const POP_FROM_PX: int = 3
const SWEAT_LIFE_SECONDS: float = 0.45
const SWEAT_FALL_PX: float = 3.0
const Z_INDEX: int = 15

var kind: StringName = KIND_NOTICE
var age: float = 0.0
## Bottom centre (notice) / top-left (sweat), relative to the parent.
var anchor: Vector2 = Vector2.ZERO


static func notice(p_anchor: Vector2) -> EnemyMarker:
	return _make(KIND_NOTICE, p_anchor)


static func sweat(p_anchor: Vector2) -> EnemyMarker:
	return _make(KIND_SWEAT, p_anchor)


static func _make(p_kind: StringName, p_anchor: Vector2) -> EnemyMarker:
	var m: EnemyMarker = EnemyMarker.new()
	m.kind = p_kind
	m.anchor = p_anchor.round()
	m.name = "Marker_%s" % p_kind
	m.z_index = Z_INDEX
	if p_kind == KIND_NOTICE:
		var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
		unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		m.material = unshaded
	return m


func life() -> float:
	return NOTICE_LIFE_SECONDS if kind == KIND_NOTICE else SWEAT_LIFE_SECONDS


## Vertical pop offset of the "!" at `t` seconds (whole pixels): POP_FROM_PX below, then
## 1 px above, then 0.
static func pop_offset(t: float) -> int:
	if t < POP_STEP_SECONDS:
		return POP_FROM_PX
	if t < 2.0 * POP_STEP_SECONDS:
		return -1
	return 0


func alpha() -> float:
	var l: float = life()
	if kind == KIND_NOTICE:
		var fade_from: float = l - NOTICE_FADE_SECONDS
		return 1.0 if age <= fade_from else clampf(1.0 - (age - fade_from) / NOTICE_FADE_SECONDS, 0.0, 1.0)
	return clampf(1.0 - age / l, 0.0, 1.0)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> bool:
	age += delta
	if age >= life():
		queue_free()
		return false
	queue_redraw()
	return true


func _draw() -> void:
	var a: float = alpha()
	if kind == KIND_NOTICE:
		var size: Vector2 = FONT.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
		var height: float = ceilf(FONT.get_height(FONT_SIZE))
		var left: float = anchor.x - roundf(ceilf(size.x) * 0.5)
		var baseline: Vector2 = Vector2(left, anchor.y - height + float(pop_offset(age)) + FONT.get_ascent(FONT_SIZE))
		draw_string_outline(FONT, baseline, "!", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, Color(INK, a))
		draw_string(FONT, baseline, "!", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(HIGHLIGHT, a))
		return
	var y: float = floorf(SWEAT_FALL_PX * clampf(age / SWEAT_LIFE_SECONDS, 0.0, 1.0))
	var p: Vector2 = anchor + Vector2(0, y)
	draw_rect(Rect2(p + Vector2(0, 0), Vector2(1, 1)), Color(SWEAT, a))
	draw_rect(Rect2(p + Vector2(-1, 1), Vector2(2, 2)), Color(SWEAT, a))
	draw_rect(Rect2(p + Vector2(-1, 1), Vector2(1, 1)), Color(SWEAT_SHINE, a))
