class_name MenuItemButton
extends Button
## A menu item of the title screen and the pause menu (SPEC 9.3): cream outlined text
## without a box (theme MenuItem); focused, a small panel with gold text
## (MenuItemFocused) and the gold pointer arrows (ui/menu_pointer_*.png) POINTER_GAP px
## outside both ends, vertically centred. Hovering with the mouse moves the focus to
## it, so the keyboard and the mouse share one highlight. Leave POINTER_GAP + the
## arrow's width (7 px) free on both sides for the arrows.

const POINTER_RIGHT: Texture2D = preload("res://assets/placeholder/ui/menu_pointer_right.png")
const POINTER_LEFT: Texture2D = preload("res://assets/placeholder/ui/menu_pointer_left.png")
const POINTER_GAP: int = 2
const STYLE: StringName = &"MenuItem"
const STYLE_FOCUSED: StringName = &"MenuItemFocused"

var _focused: bool = false


func _init(label: String = "", min_width: int = 0) -> void:
	text = label
	if not label.is_empty():
		name = label.replace(" ", "")
	custom_minimum_size = Vector2(min_width, 0)
	size_flags_horizontal = SIZE_SHRINK_CENTER
	theme_type_variation = STYLE
	focus_entered.connect(_set_focused.bind(true))
	focus_exited.connect(_set_focused.bind(false))
	mouse_entered.connect(_on_mouse_entered)


## Width the arrows take outside one end of the item.
static func pointer_room() -> int:
	return POINTER_GAP + POINTER_RIGHT.get_width()


func _set_focused(on: bool) -> void:
	_focused = on
	theme_type_variation = STYLE_FOCUSED if on else STYLE
	queue_redraw()


func _on_mouse_entered() -> void:
	if focus_mode != FOCUS_NONE and is_visible_in_tree():
		grab_focus()


func _draw() -> void:
	if not _focused:
		return
	var y: int = floori((size.y - POINTER_RIGHT.get_height()) / 2.0)
	draw_texture(POINTER_RIGHT, Vector2(-pointer_room(), y))
	draw_texture(POINTER_LEFT, Vector2(int(size.x) + POINTER_GAP, y))
