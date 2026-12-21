class_name ClockPanel
extends PanelContainer
## HUD clock (SPEC 9.3, top right): a 13 px tall pill (theme ClockPill) with the sun
## (GOLD) or moon icon, then "Day N" in the muted colour and "HH:MM" in the text colour
## (text from HudModel.clock_text(), split at its last space). Purely visual:
## set_clock() each frame is fine; it only changes the nodes when the text or icon
## changes.

const ICON_SUN: Texture2D = preload("res://assets/placeholder/ui/icon_sun.png")
const ICON_MOON: Texture2D = preload("res://assets/placeholder/ui/icon_moon.png")
## Gap between the icon, the day and the time (the font's space is 3 px).
const GAP: int = 3

var icon: TextureRect = null
## "Day N" (muted).
var day_label: Label = null
## "HH:MM".
var time_label: Label = null


func _init() -> void:
	name = "Clock"
	theme_type_variation = &"ClockPill"
	mouse_filter = MOUSE_FILTER_IGNORE
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", GAP)
	add_child(row)
	icon = TextureRect.new()
	icon.name = "Icon"
	icon.texture = ICON_SUN
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon)
	day_label = Label.new()
	day_label.name = "Day"
	day_label.theme_type_variation = &"LabelMuted"
	day_label.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(day_label)
	time_label = Label.new()
	time_label.name = "Time"
	time_label.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(time_label)


## Shows `text` ("Day N HH:MM") with the moon icon when `moon`, else the sun.
func set_clock(text: String, moon: bool) -> void:
	var split: int = text.rfind(" ")
	var day_text: String = text.left(split) if split >= 0 else ""
	var time_text: String = text.substr(split + 1) if split >= 0 else text
	if day_label.text != day_text:
		day_label.text = day_text
		day_label.visible = not day_text.is_empty()
	if time_label.text != time_text:
		time_label.text = time_text
	var tex: Texture2D = ICON_MOON if moon else ICON_SUN
	if icon.texture != tex:
		icon.texture = tex


## The text shown ("Day N HH:MM").
func text() -> String:
	return ("%s %s" % [day_label.text, time_label.text]).strip_edges()
