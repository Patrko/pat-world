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
	s.music_volume = 0.15
	s.effects_volume = 0.95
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
	assert_almost_eq(loaded.music_volume, 0.15)
	assert_almost_eq(loaded.effects_volume, 0.95)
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


## A settings.cfg written before there was sound (only a master volume).
func test_an_old_file_gets_the_default_music_and_effects_volume() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(SettingsModel.SECTION_AUDIO, "master_volume", 0.5)
	cfg.save(_path)
	var s: SettingsModel = SettingsModel.load_from(_path)
	assert_almost_eq(s.master_volume, 0.5)
	assert_almost_eq(s.music_volume, 0.6)
	assert_almost_eq(s.effects_volume, 0.8)
	cfg.set_value(SettingsModel.SECTION_AUDIO, "music_volume", "loud")
	cfg.set_value(SettingsModel.SECTION_AUDIO, "effects_volume", -2)
	s = SettingsModel.from_config(cfg)
	assert_almost_eq(s.music_volume, 0.6, 0.00001, "not a number: default")
	assert_eq(s.effects_volume, 0.0, "clamped to 0..1")


## Task 27b: the co-op name and the last address.
func test_coop_name_and_address_round_trip() -> void:
	var s: SettingsModel = _sample()
	s.coop_name = "Zo\u00eb Ann"
	s.coop_address = "my-pc.tail1234.ts.net:24600"
	assert_eq(s.save(_path), OK)
	var loaded: SettingsModel = SettingsModel.load_from(_path)
	assert_eq(loaded.coop_name, "Zo\u00eb Ann")
	assert_eq(loaded.coop_address, "my-pc.tail1234.ts.net:24600")
	assert_true(loaded.equals(s) and loaded.equals(s.copy()))
	s.coop_name = "Ben"
	assert_false(loaded.equals(s), "a changed name is a change")


func test_a_file_without_a_coop_section_and_bad_coop_values() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(SettingsModel.SECTION_AUDIO, "master_volume", 0.5)
	cfg.save(_path)
	var s: SettingsModel = SettingsModel.load_from(_path)
	assert_eq([s.coop_name, s.coop_address], ["", ""], "a file from before co-op")
	assert_almost_eq(s.master_volume, 0.5, 0.00001, "the rest is read as ever")
	for bad: Variant in ["   ", "A name of more than 16", "tab\there", 7, true, ["x"]]:
		cfg.set_value(SettingsModel.SECTION_COOP, "name", bad)
		assert_eq(SettingsModel.from_config(cfg).coop_name, SettingsModel.valid_name(str(bad)) if bad is String else "",
				"name %s" % str(bad))
	assert_eq(SettingsModel.valid_name("   "), "")
	for bad: Variant in ["two words", "a/b", "x\ny", "a".repeat(81), 24565, null]:
		cfg.set_value(SettingsModel.SECTION_COOP, "address", bad)
		assert_eq(SettingsModel.from_config(cfg).coop_address, "", "address %s" % str(bad))
	for good: String in ["192.168.1.20", "100.101.102.103:24600", "[fd7a::1]:24565", "my-pc"]:
		cfg.set_value(SettingsModel.SECTION_COOP, "address", " %s " % good)
		assert_eq(SettingsModel.from_config(cfg).coop_address, good, "trimmed")


func test_remember_coop_saves_and_keeps_the_rest() -> void:
	var node: Node = _settings_node()
	node.call("update", _sample())
	assert_true(node.call("remember_coop", "Ann", "192.168.1.20"))
	assert_true(node.call("remember_coop", "Ben", ""), "no address (opening the own world)")
	var loaded: SettingsModel = SettingsModel.load_from(_path)
	assert_eq([loaded.coop_name, loaded.coop_address], ["Ben", "192.168.1.20"], "the address used last stays")
	assert_almost_eq(loaded.master_volume, 0.35)
	assert_eq(loaded.window_mode, SettingsModel.BORDERLESS)


func test_volumes_are_applied_to_the_buses() -> void:
	var node: Node = _settings_node()
	var s: SettingsModel = _sample()
	s.effects_volume = 0.0
	node.call("update", s)
	var music: int = AudioServer.get_bus_index(SoundBank.BUS_MUSIC)
	var effects: int = AudioServer.get_bus_index(SoundBank.BUS_SFX)
	assert_true(music > 0 and effects > 0, "the buses exist")
	assert_eq(AudioServer.get_bus_send(music), SoundBank.BUS_MASTER)
	assert_eq(AudioServer.get_bus_send(effects), SoundBank.BUS_MASTER)
	assert_almost_eq(db_to_linear(AudioServer.get_bus_volume_db(music)), 0.15, 0.0001)
	assert_false(AudioServer.is_bus_mute(music))
	assert_true(AudioServer.is_bus_mute(effects), "0 mutes")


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
	assert_eq(panel.music_label.text, "60%")
	assert_eq(panel.effects_label.text, "80%")
	panel.music_slider.value_changed.emit(0.25)
	panel.effects_slider.value_changed.emit(1.0)
	held = node.get("settings")
	assert_almost_eq(held.master_volume, 0.5, 0.00001, "each slider changes its own volume")
	assert_almost_eq(held.music_volume, 0.25)
	assert_almost_eq(held.effects_volume, 1.0)
	assert_eq(panel.music_label.text, "25%")
	assert_eq(panel.effects_label.text, "100%")
	assert_true(SettingsModel.load_from(_path).equals(held), "every change saved")
	panel.free()
