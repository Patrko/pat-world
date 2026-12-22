class_name SettingsPanel
extends PanelContainer
## Settings screen (task 21, SPEC 4.13), shared by the main menu and the pause menu: one
## row per setting, its name left and its control right. Window mode and the on/off
## settings are buttons showing the current value; a click moves to the next value
## (window mode: Windowed -> Fullscreen -> Borderless). The volumes (master, music,
## effects) are sliders (VOLUME_STEP steps) with their percentage. Every change goes to the GameSettings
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
const ROW_MUSIC: String = "Music volume"
const ROW_EFFECTS: String = "Effects volume"
const ROW_FPS: String = "Show FPS"

## The node holding `settings` and update() (the GameSettings autoload; tests pass a
## fresh one).
var settings_node: Node = null
var window_button: Button = null
var scale_button: Button = null
var fps_button: Button = null
var volume_slider: HSlider = null
var volume_label: Label = null
var music_slider: HSlider = null
var music_label: Label = null
var effects_slider: HSlider = null
var effects_label: Label = null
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
	volume_slider = _volume_slider(grid, ROW_VOLUME, "Volume", _on_volume_changed)
	volume_label = _volume_text(volume_slider)
	music_slider = _volume_slider(grid, ROW_MUSIC, "Music", _on_music_changed)
	music_label = _volume_text(music_slider)
	effects_slider = _volume_slider(grid, ROW_EFFECTS, "Effects", _on_effects_changed)
	effects_label = _volume_text(effects_slider)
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
	music_slider.set_value_no_signal(s.music_volume)
	music_label.text = SettingsModel.volume_text(s.music_volume)
	effects_slider.set_value_no_signal(s.effects_volume)
	effects_label.text = SettingsModel.volume_text(s.effects_volume)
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


## A volume row: its name, and a slider (returned) with room for its percentage.
func _volume_slider(grid: GridContainer, row_name: String, id: String, on_changed: Callable) -> HSlider:
	_row_label(grid, row_name)
	var row: HBoxContainer = MenuUi.hbox(4)
	row.name = id
	grid.add_child(row)
	var slider: HSlider = HSlider.new()
	slider.name = id + "Slider"
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = SettingsModel.VOLUME_STEP
	slider.custom_minimum_size = Vector2(SLIDER_WIDTH, 0)
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.value_changed.connect(on_changed)
	row.add_child(slider)
	return slider


## The percentage right of `slider`.
func _volume_text(slider: HSlider) -> Label:
	var text: Label = MenuUi.label("", &"LabelMuted")
	text.name = String(slider.name).trim_suffix("Slider") + "Text"
	text.custom_minimum_size = Vector2(VOLUME_TEXT_WIDTH, 0)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.get_parent().add_child(text)
	return text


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


func _on_music_changed(value: float) -> void:
	if _refreshing:
		return
	var s: SettingsModel = current().copy()
	s.music_volume = SettingsModel.snap_volume(value)
	_change(s)


func _on_effects_changed(value: float) -> void:
	if _refreshing:
		return
	var s: SettingsModel = current().copy()
	s.effects_volume = SettingsModel.snap_volume(value)
	_change(s)
