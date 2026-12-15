class_name HudMessage
extends PanelContainer
## A short HUD message in a panel (one line of text), e.g. the fainted notice
## "You passed out...". Purely visual: set_text(); the HUD places and shows it.

var label: Label = null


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
	if label.text == text:
		return
	label.text = text
	reset_size()


func text() -> String:
	return label.text
