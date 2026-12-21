class_name SettingsPanel
extends PanelContainer
## Settings screen (task 21, SPEC 4.13), shared by the main menu and the pause menu: one
## row per setting, its name left and its control right. Window mode and the on/off
## settings are buttons showing the current value; a click moves to the next value
## (window mode: Windowed -> Fullscreen -> Borderless). Master volume is a slider
## (VOLUME_STEP steps) with its percentage. Every change goes to the GameSettings
## autoload (`settings_node` in tests), which applies and saves it at once. Back
## reports back_requested.

signal back_requested

const TITLE: String = "Settings"
## Slider 65 px: 60 px of travel, 3 px per VOLUME_STEP.
const SLIDER_WIDTH: int = 65
const VOLUME_TEXT_WIDTH: int = 24
## Value buttons are as wide as the slider row.
const VALUE_WIDTH: int = SLIDER_WIDTH + 4 + VOLUME_TEXT_WIDTH
const NAME_WIDTH: int = 72
const BUTTON_WIDTH: int = 56
const ROW_WINDOW: String = "Window mode"
const ROW_SCALE: String = "Integer scale"
const ROW_VOLUME: String = "Master volume"
const ROW_FPS: String = "Show FPS"

## The node holding `settings` and update() (the GameSettings autoload; tests pass a
## fresh one).
var settings_node: Node = null
var window_button: Button = null
var scale_button: Button = null
var fps_button: Button = null
var volume_slider: HSlider = null
var volume_label: Label = null
var back_button: Button = null

var _refreshing: bool = false


func _init() -> void:
	name = "SettingsPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = MenuUi.vbox(3)
	column.name = "Column"
	add_child(column)
	column.add_child(MenuUi.label(TITLE, &"LabelTitle"))
	var grid: GridContainer = GridContainer.new()
	grid.name = "Rows"
	grid.columns = 2
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override(&"h_separation", 6)
	grid.add_theme_constant_override(&"v_separation", 3)
	column.add_child(grid)
	window_button = _value_button(grid, ROW_WINDOW, _on_window_pressed)
	scale_button = _value_button(grid, ROW_SCALE, _on_scale_pressed)
	_row_label(grid, ROW_VOLUME)
	var volume_row: HBoxContainer = MenuUi.hbox(4)
	volume_row.name = "Volume"
	grid.add_child(volume_row)
	volume_slider = HSlider.new()
	volume_slider.name = "VolumeSlider"
	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.step = SettingsModel.VOLUME_STEP
	volume_slider.custom_minimum_size = Vector2(SLIDER_WIDTH, 0)
	volume_slider.size_flags_vertical = SIZE_SHRINK_CENTER
	volume_slider.value_changed.connect(_on_volume_changed)
	volume_row.add_child(volume_slider)
	volume_label = MenuUi.label("", &"LabelMuted")
	volume_label.name = "VolumeText"
	volume_label.custom_minimum_size = Vector2(VOLUME_TEXT_WIDTH, 0)
	volume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	volume_row.add_child(volume_label)
	fps_button = _value_button(grid, ROW_FPS, _on_fps_pressed)
	var buttons: HBoxContainer = MenuUi.hbox(4)
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(buttons)
	back_button = MenuUi.button("Back", BUTTON_WIDTH)
	back_button.pressed.connect(func() -> void: back_requested.emit())
	buttons.add_child(back_button)


func _ready() -> void:
	refresh()


## Shows the current settings.
func refresh() -> void:
	var s: SettingsModel = current()
	_refreshing = true
	window_button.text = SettingsModel.window_mode_label(s.window_mode)
	scale_button.text = SettingsModel.on_off_text(s.integer_scale)
	fps_button.text = SettingsModel.on_off_text(s.show_fps)
	volume_slider.set_value_no_signal(s.master_volume)
	volume_label.text = SettingsModel.volume_text(s.master_volume)
	_refreshing = false


## The settings shown (a copy is changed and handed to update()).
func current() -> SettingsModel:
	var node: Node = _settings_node()
	var s: Variant = null if node == null else node.get(&"settings")
	return s as SettingsModel if s is SettingsModel else SettingsModel.new()


## The first control (keyboard focus when the screen opens).
func focus_target() -> Control:
	return window_button


func _settings_node() -> Node:
	if settings_node != null:
		return settings_node
	return GameSettings if is_instance_valid(GameSettings) else null


func _change(changed: SettingsModel) -> void:
	var node: Node = _settings_node()
	if node != null:
		node.call(&"update", changed)
	refresh()


func _value_button(grid: GridContainer, row_name: String, on_pressed: Callable) -> Button:
	_row_label(grid, row_name)
	var button: Button = MenuUi.button("", VALUE_WIDTH)
	button.name = row_name.replace(" ", "")
	button.pressed.connect(on_pressed)
	grid.add_child(button)
	return button


func _row_label(grid: GridContainer, row_name: String) -> void:
	var caption: Label = MenuUi.label(row_name)
	caption.custom_minimum_size = Vector2(NAME_WIDTH, 0)
	caption.size_flags_vertical = SIZE_SHRINK_CENTER
	grid.add_child(caption)


func _on_window_pressed() -> void:
	var s: SettingsModel = current().copy()
	s.window_mode = SettingsModel.next_window_mode(s.window_mode)
	_change(s)


func _on_scale_pressed() -> void:
	var s: SettingsModel = current().copy()
	s.integer_scale = not s.integer_scale
	_change(s)


func _on_fps_pressed() -> void:
	var s: SettingsModel = current().copy()
	s.show_fps = not s.show_fps
	_change(s)


func _on_volume_changed(value: float) -> void:
	if _refreshing:
		return
	var s: SettingsModel = current().copy()
	s.master_volume = SettingsModel.snap_volume(value)
	_change(s)
