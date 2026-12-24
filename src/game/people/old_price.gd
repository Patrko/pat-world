class_name OldPrice
extends Label
## The normal price beside a friend's lower one, muted and struck through (SPEC 11.8).
## Empty = nothing.


func _init() -> void:
	name = "OldPrice"
	theme_type_variation = &"LabelMuted"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	if text.is_empty():
		return
	var width: int = TextWrap.text_width(text, TextWrap.theme_font(), TextWrap.theme_font_size())
	draw_rect(Rect2(size.x - width - 1, floorf(size.y * 0.5), width + 1, 1), get_theme_color(&"font_color"))
