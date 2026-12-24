class_name UpdateBanner
extends PanelContainer
## The line at the bottom of the main menu when a newer version is ready (SPEC 11.2):
## "Update 2.1.0 is ready" and the buttons Update now, What's new and Later. Purely visual;
## UpdateMenu shows it and acts on the presses.

signal update_pressed
signal notes_pressed
signal later_pressed

var text_label: Label = null
var update_button: Button = null
var notes_button: Button = null
var later_button: Button = null


func _init() -> void:
	name = "UpdateBanner"
	mouse_filter = MOUSE_FILTER_STOP
	theme_type_variation = &"SmallPanel"
	var row: HBoxContainer = MenuUi.hbox(4)
	row.name = "Row"
	add_child(row)
	text_label = MenuUi.label("", &"LabelHighlight")
	text_label.name = "Text"
	text_label.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(text_label)
	update_button = _button(row, UpdateTexts.UPDATE_NOW, "UpdateNow")
	update_button.pressed.connect(update_pressed.emit)
	notes_button = _button(row, UpdateTexts.WHATS_NEW, "WhatsNew")
	notes_button.pressed.connect(notes_pressed.emit)
	later_button = _button(row, UpdateTexts.LATER, "Later")
	later_button.pressed.connect(later_pressed.emit)


func set_version(version: String) -> void:
	text_label.text = UpdateTexts.ready(version)


func _button(row: HBoxContainer, text: String, node_name: String) -> Button:
	var button: Button = MenuUi.button(text)
	button.name = node_name
	button.theme_type_variation = &"SmallButton"
	row.add_child(button)
	return button
