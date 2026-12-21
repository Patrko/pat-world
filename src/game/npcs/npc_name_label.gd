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

var text: String = ""
var alpha: float = 0.0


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


## Opacity 0..1 (0 hides).
func set_alpha(a: float) -> void:
	alpha = clampf(a, 0.0, 1.0)
	visible = alpha > 0.0 and not text.is_empty()
	modulate.a = alpha


func _draw() -> void:
	if text.is_empty():
		return
	var size: Vector2 = FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var left: float = -roundf(ceilf(size.x) * 0.5)
	var baseline: Vector2 = Vector2(left, 0.0)
	draw_string_outline(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, INK)
	draw_string(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
