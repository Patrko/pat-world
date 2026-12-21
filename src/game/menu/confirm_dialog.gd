class_name ConfirmDialog
extends Control
## A yes/no question over the whole screen (task 21: "Delete <name>? This cannot be
## undone."): a dim layer that takes every click, and a centred panel with the wrapped
## text and two buttons, the confirm button first and Cancel focused (the safe answer
## for Enter). Esc cancels (the owner calls answer(false)). Reports confirmed /
## cancelled once per ask().

signal confirmed
signal cancelled

const TEXT_WIDTH: int = 176
const BUTTON_WIDTH: int = 56

var dim: ColorRect = null
var panel: PanelContainer = null
var text_label: Label = null
var confirm_button: Button = null
var cancel_button: Button = null


func _init() -> void:
	name = "ConfirmDialog"
	visible = false
	mouse_filter = MOUSE_FILTER_STOP
	set_anchors_preset(PRESET_FULL_RECT)
	dim = ColorRect.new()
	dim.name = "Dim"
	dim.color = MenuUi.DIM_COLOR
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(PRESET_FULL_RECT)
	add_child(dim)
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(panel)
	var column: VBoxContainer = MenuUi.vbox(5)
	column.name = "Column"
	panel.add_child(column)
	text_label = MenuUi.label("")
	text_label.name = "Text"
	column.add_child(text_label)
	var row: HBoxContainer = MenuUi.hbox(4)
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(row)
	confirm_button = MenuUi.button("OK", BUTTON_WIDTH)
	confirm_button.name = "Confirm"
	confirm_button.pressed.connect(answer.bind(true))
	row.add_child(confirm_button)
	cancel_button = MenuUi.button("Cancel", BUTTON_WIDTH)
	cancel_button.pressed.connect(answer.bind(false))
	row.add_child(cancel_button)


## Shows `text` with a `confirm_text` button and Cancel.
func ask(text: String, confirm_text: String) -> void:
	text_label.text = TextWrap.wrap(text, TextWrap.theme_font(), TextWrap.theme_font_size(), TEXT_WIDTH)
	confirm_button.text = confirm_text
	show()
	_layout()
	if cancel_button.is_inside_tree():
		cancel_button.grab_focus()


func is_asking() -> bool:
	return visible


## Closes the dialog and reports `yes` (confirmed / cancelled).
func answer(yes: bool) -> void:
	if not visible:
		return
	hide()
	if yes:
		confirmed.emit()
	else:
		cancelled.emit()


func _layout() -> void:
	MenuUi.place(panel, MenuUi.screen_of(self))
