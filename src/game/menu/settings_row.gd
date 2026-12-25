class_name SettingsRow
extends HBoxContainer
## One line of the settings screen: the name on the left, the control on the right (all
## controls end at the same edge). A toggle is a button, a choice shows its value between
## two arrows, a slider its value in percent. `control` is what takes the keyboard: left and
## right change it, Enter goes to the next value. Its name is gold while it has the focus.
## Reports changes; SettingsPanel makes them and writes the new value with show_value().

## Go `step` values on; `wrap` = from the last to the first (Enter, a click on the value).
signal step_requested(id: StringName, step: int, wrap: bool)
signal slide_requested(id: StringName, value: float)
## The keyboard or the mouse is on this row.
signal noticed(row: Control)

const NAME_WIDTH: int = 148
const CONTROL_WIDTH: int = 126
const TOGGLE_WIDTH: int = 40
const ARROW_WIDTH: int = 14
const PERCENT_WIDTH: int = 28
const GAP: int = 2
## Every row of the list is this high (a button), with ROW_GAP between them.
const HEIGHT: int = 16
const ROW_GAP: int = 1

var id: StringName = &""
var kind: StringName = &""
var hint: String = ""
var name_label: Label = null
var control: Control = null
## The toggle or the choice's value.
var value_button: Button = null
var before_button: Button = null
var after_button: Button = null
var slider: HSlider = null
var percent_label: Label = null


func _init(row: Array) -> void:
	id = row[0]
	kind = row[2]
	hint = row[3]
	name = String(id).to_pascal_case()
	mouse_filter = MOUSE_FILTER_PASS
	mouse_entered.connect(func() -> void: noticed.emit(self))
	add_theme_constant_override(&"separation", GAP)
	name_label = MenuUi.label(str(row[1]))
	name_label.custom_minimum_size = Vector2(NAME_WIDTH, 0)
	custom_minimum_size = Vector2(0, HEIGHT)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(name_label)
	match kind:
		SettingsTabs.KIND_CHOICE:
			before_button = _arrow("<", -1)
			value_button = _value(CONTROL_WIDTH - 2 * (ARROW_WIDTH + GAP))
			after_button = _arrow(">", 1)
		SettingsTabs.KIND_SLIDER:
			_build_slider()
		_:
			value_button = _value(TOGGLE_WIDTH)
	control = slider if slider != null else value_button
	control.focus_entered.connect(_on_focus.bind(true))
	control.focus_exited.connect(_on_focus.bind(false))


## Shows `settings`.
func show_value(settings: SettingsModel, screen: Vector2i) -> void:
	var text: String = SettingsTabs.value_text(settings, id, screen)
	if slider != null:
		slider.set_value_no_signal(settings.get(id))
		percent_label.text = text
	elif kind == SettingsTabs.KIND_CHOICE:
		show_choice(text, SettingsTabs.choice_index(settings, id, screen), SettingsTabs.choices(id, screen).size())
	else:
		value_button.text = text


## Shows `text`, value `index` of the `count` values of this choice.
func show_choice(text: String, index: int, count: int) -> void:
	value_button.text = text
	before_button.disabled = index <= 0
	after_button.disabled = index >= count - 1


func _value(width: int) -> Button:
	var button: Button = MenuUi.button("", width)
	button.name = "Value"
	button.pressed.connect(func() -> void: step_requested.emit(id, 1, true))
	button.gui_input.connect(_on_value_input)
	_add_control(button)
	return button


func _arrow(text: String, step: int) -> Button:
	var button: Button = MenuUi.button(text, ARROW_WIDTH)
	button.name = "Before" if step < 0 else "After"
	button.focus_mode = FOCUS_NONE
	button.pressed.connect(func() -> void: step_requested.emit(id, step, false))
	_add_control(button)
	return button


func _build_slider() -> void:
	var bounds: Array[float] = SettingsTabs.slider_range(id)
	slider = HSlider.new()
	slider.name = "Slider"
	slider.min_value = bounds[0]
	slider.max_value = bounds[1]
	slider.step = bounds[2]
	# The wheel scrolls the list.
	slider.scrollable = false
	slider.custom_minimum_size = Vector2(CONTROL_WIDTH - PERCENT_WIDTH - GAP, 0)
	slider.value_changed.connect(func(value: float) -> void: slide_requested.emit(id, value))
	_add_control(slider)
	percent_label = MenuUi.label("")
	percent_label.name = "Percent"
	percent_label.custom_minimum_size = Vector2(PERCENT_WIDTH, 0)
	percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	percent_label.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(percent_label)


func _add_control(part: Control) -> void:
	part.size_flags_vertical = SIZE_SHRINK_CENTER
	part.mouse_entered.connect(func() -> void: noticed.emit(self))
	add_child(part)


## Left and right change the value instead of moving the focus. The arrow button's own
## signal does it, so it sounds like a click.
func _on_value_input(event: InputEvent) -> void:
	var step: int = 0
	if event.is_action_pressed(&"ui_left", true):
		step = -1
	elif event.is_action_pressed(&"ui_right", true):
		step = 1
	if step == 0:
		return
	value_button.accept_event()
	if kind != SettingsTabs.KIND_CHOICE:
		value_button.pressed.emit()
		return
	var arrow: Button = before_button if step < 0 else after_button
	if not arrow.disabled:
		arrow.pressed.emit()


func _on_focus(on: bool) -> void:
	name_label.theme_type_variation = &"LabelHighlight" if on else &""
	if on:
		noticed.emit(self)
