class_name HudMessage
extends PanelContainer
## A short HUD message in a panel (one line of text), e.g. the fainted notice
## "You passed out...". Purely visual: set_text(); the HUD places and shows it. Twice as big
## with "Bigger messages" (AccessOptions).

var label: Label = null
var _text: String = ""
var _big: bool = false


func _init() -> void:
	name = "Message"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	label = Label.new()
	label.name = "Text"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(label)


func set_text(text: String) -> void:
	if text == _text and _big == AccessOptions.big_messages:
		return
	_text = text
	_big = AccessOptions.big_messages
	AccessOptions.show_message(label, text)
	reset_size()


func text() -> String:
	return _text
