extends TestCase
## SettingsModel and the GameSettings autoload (task 21): ConfigFile round trip, bad or
## missing values, the settings panel sending changes. A fresh GameSettings instance
## (not the autoload) saving to a temporary file.

const GameSettingsScript: GDScript = preload("res://src/game/autoload/game_settings.gd")

var _path: String = ""
var _nodes: Array[Node] = []


func before_each() -> void:
	_path = "user://_test_settings_%d.cfg" % Time.get_ticks_usec()


func after_each() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	# The fresh instances set the Master bus: put the real settings back.
	GameSettings.apply()


static func _sample() -> SettingsModel:
	var s: SettingsModel = SettingsModel.new()
	s.window_mode = SettingsModel.BORDERLESS
	s.integer_scale = false
	s.master_volume = 0.35
	s.show_fps = true
	return s


func _settings_node() -> Node:
	var node: Node = GameSettingsScript.new()
	node.set("path", _path)
	_nodes.append(node)
	return node


func test_round_trip_through_a_file() -> void:
	var s: SettingsModel = _sample()
	assert_eq(s.save(_path), OK)
	var loaded: SettingsModel = SettingsModel.load_from(_path)
	assert_true(loaded.equals(s), "every field survives the file")
	assert_eq(loaded.window_mode, SettingsModel.BORDERLESS)
	assert_false(loaded.integer_scale)
	assert_almost_eq(loaded.master_volume, 0.35)
	assert_true(loaded.show_fps)


func test_defaults_and_bad_values() -> void:
	var defaults: SettingsModel = SettingsModel.load_from("user://_no_such_settings.cfg")
	assert_true(defaults.equals(SettingsModel.new()), "missing file: defaults")
	assert_eq(defaults.window_mode, SettingsModel.WINDOWED)
	assert_true(defaults.integer_scale)
	assert_eq(defaults.master_volume, 1.0)
	assert_false(defaults.show_fps)
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(SettingsModel.SECTION_DISPLAY, "window_mode", "huge")
	cfg.set_value(SettingsModel.SECTION_DISPLAY, "integer_scale", "yes")
	cfg.set_value(SettingsModel.SECTION_DISPLAY, "show_fps", 1)
	cfg.set_value(SettingsModel.SECTION_AUDIO, "master_volume", 3)
	var s: SettingsModel = SettingsModel.from_config(cfg)
	assert_eq(s.window_mode, SettingsModel.WINDOWED, "unknown mode: windowed")
	assert_true(s.integer_scale, "not a bool: default")
	assert_false(s.show_fps, "not a bool: default")
	assert_eq(s.master_volume, 1.0, "clamped to 0..1")
	cfg.set_value(SettingsModel.SECTION_AUDIO, "master_volume", 0.33)
	assert_almost_eq(SettingsModel.from_config(cfg).master_volume, 0.35, 0.00001, "snapped to the step")
	cfg.set_value(SettingsModel.SECTION_AUDIO, "master_volume", "loud")
	assert_eq(SettingsModel.from_config(cfg).master_volume, 1.0, "not a number: default")


func test_texts_and_cycling() -> void:
	assert_eq(SettingsModel.next_window_mode(SettingsModel.WINDOWED), SettingsModel.FULLSCREEN)
	assert_eq(SettingsModel.next_window_mode(SettingsModel.FULLSCREEN), SettingsModel.BORDERLESS)
	assert_eq(SettingsModel.next_window_mode(SettingsModel.BORDERLESS), SettingsModel.WINDOWED)
	assert_eq(SettingsModel.next_window_mode(&"odd"), SettingsModel.WINDOWED)
	assert_eq(SettingsModel.window_mode_label(SettingsModel.FULLSCREEN), "Fullscreen")
	assert_eq(SettingsModel.volume_text(0.8), "80%")
	assert_eq(SettingsModel.volume_text(0.0), "0%")
	assert_eq(SettingsModel.on_off_text(true), "On")
	assert_eq(GameSettingsScript.call("fps_text", 59.6), "60 FPS")
	assert_eq(GameSettingsScript.call("window_mode_of", SettingsModel.BORDERLESS), Window.MODE_FULLSCREEN,
			"borderless: Godot's non-exclusive fullscreen")
	assert_eq(GameSettingsScript.call("window_mode_of", SettingsModel.FULLSCREEN), Window.MODE_EXCLUSIVE_FULLSCREEN)


func test_update_saves_and_copies() -> void:
	var node: Node = _settings_node()
	var changed: Array = []
	node.connect("changed", func(s: SettingsModel) -> void: changed.append(s))
	var s: SettingsModel = _sample()
	assert_true(node.call("update", s))
	assert_eq(changed.size(), 1, "changed emitted")
	var held: SettingsModel = node.get("settings")
	assert_true(held.equals(s))
	s.show_fps = false
	assert_true(held.show_fps, "update keeps a copy")
	assert_true(SettingsModel.load_from(_path).equals(_sample()), "saved to its path")
	var fps_label: Label = node.get("fps_label")
	assert_true(fps_label.visible, "FPS counter shown")


func test_settings_panel_sends_changes() -> void:
	var node: Node = _settings_node()
	var panel: SettingsPanel = SettingsPanel.new()
	panel.settings_node = node
	panel.refresh()
	assert_eq(panel.window_button.text, "Windowed")
	assert_eq(panel.fps_button.text, "Off")
	assert_eq(panel.volume_label.text, "100%")
	panel.window_button.pressed.emit()
	assert_eq((node.get("settings") as SettingsModel).window_mode, SettingsModel.FULLSCREEN)
	assert_eq(panel.window_button.text, "Fullscreen")
	panel.fps_button.pressed.emit()
	panel.scale_button.pressed.emit()
	# Off the tree the slider does not emit value_changed by itself: send it as a drag would.
	panel.volume_slider.set_value_no_signal(0.5)
	panel.volume_slider.value_changed.emit(0.5)
	var held: SettingsModel = node.get("settings")
	assert_true(held.show_fps)
	assert_false(held.integer_scale)
	assert_almost_eq(held.master_volume, 0.5)
	assert_eq(panel.volume_label.text, "50%")
	assert_true(SettingsModel.load_from(_path).equals(held), "every change saved")
	panel.free()
