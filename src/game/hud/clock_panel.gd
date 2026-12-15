class_name ClockPanel
extends PanelContainer
## HUD clock panel (SPEC 8, top right): the sun or moon icon and "Day N HH:MM" (text
## from HudModel.clock_text()). Purely visual: set_clock() each frame is fine; it only
## changes the nodes when the text or icon changes.

const ICON_SUN: Texture2D = preload("res://assets/placeholder/ui/icon_sun.png")
const ICON_MOON: Texture2D = preload("res://assets/placeholder/ui/icon_moon.png")

var icon: TextureRect = null
var label: Label = null


func _init() -> void:
	name = "Clock"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 3)
	add_child(row)
	icon = TextureRect.new()
	icon.name = "Icon"
	icon.texture = ICON_SUN
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	label = Label.new()
	label.name = "Text"
	label.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(label)


## Shows `text` with the moon icon when `moon`, else the sun.
func set_clock(text: String, moon: bool) -> void:
	if label.text != text:
		label.text = text
	var tex: Texture2D = ICON_MOON if moon else ICON_SUN
	if icon.texture != tex:
		icon.texture = tex
