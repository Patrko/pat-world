class_name NameTag
extends Node2D
## A name over a body, in the small font with a dark rim, in whole pixels and untouched by the
## night. View only.

const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
const INK: Color = Color("0e0a1c")

var text: String = ""
var color: Color = Color.WHITE
## The place of the text with its rim, seen from this node.
var box: Rect2 = Rect2()


func _init(p_text: String = "", p_color: Color = Color.WHITE) -> void:
	name = "NameTag"
	text = p_text
	color = p_color
	box = Rect2(Vector2(-floorf(float(TextWrap.text_width(text, FONT, FONT_SIZE)) / 2.0) - 1.0, -FONT.get_ascent(FONT_SIZE) - 1.0),
			DamageNumbers.text_size(text))
	z_index = EnemyHpBar.Z_INDEX
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = light


func _draw() -> void:
	var at: Vector2 = Vector2(-floorf(float(TextWrap.text_width(text, FONT, FONT_SIZE)) / 2.0), 0.0)
	draw_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, INK)
	draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
