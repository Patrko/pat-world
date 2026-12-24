class_name NpcNameLabel
extends Node2D
## An NPC's name above its head (task 19b), in the 5x7 pixel font: text colour with a
## 1 px INK outline (the font's outline channel), centred on whole pixels. A child of the
## NpcView (origin = the feet); the view sets the centred baseline (`set_baseline`;
## descenders and the outline reach below it) and the fade (`alpha`, via modulate: no
## redraw while fading). Unshaded, like the HUD text.
## View only.

const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
## SPEC 9.1: CREAM text, UI_EDGE outline.
const TEXT: Color = Color("fff6e0") # CREAM (SPEC 9.1)
const INK: Color = Color("0e0a1c") # UI_EDGE
const Z_INDEX: int = 15
const BADGE_GAP: int = 2

var text: String = ""
var alpha: float = 0.0
## A small mark in front of the name (null = none), e.g. a friend's shape.
var badge: Texture2D = null:
	set(value):
		if value != badge:
			badge = value
			queue_redraw()


func _init() -> void:
	name = "NameLabel"
	z_index = Z_INDEX
	visible = false
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


func set_text(p_text: String) -> void:
	if p_text != text:
		text = p_text
		queue_redraw()


## Puts the centred baseline of the text at `baseline` (feet-relative, whole pixels).
func set_baseline(baseline: Vector2) -> void:
	position = baseline.round()


## Pixels the text and the badge take, without the outline.
func width() -> int:
	return TextWrap.text_width(text, FONT, FONT_SIZE) + (0 if badge == null else badge.get_width() + BADGE_GAP)


## Opacity 0..1 (0 hides).
func set_alpha(a: float) -> void:
	alpha = clampf(a, 0.0, 1.0)
	visible = alpha > 0.0 and not text.is_empty()
	modulate.a = alpha


func _draw() -> void:
	if text.is_empty():
		return
	var left: float = -roundf(width() * 0.5)
	if badge != null:
		draw_texture(badge, Vector2(left, -badge.get_height() + 2))
		left += badge.get_width() + BADGE_GAP
	var baseline: Vector2 = Vector2(left, 0.0)
	draw_string_outline(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, INK)
	draw_string(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
