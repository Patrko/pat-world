extends TestCase
## SettingsModel and the GameSettings autoload (task 21): ConfigFile round trip, bad or
## missing values, what applying does. The screen: test_settings_panel.gd. A fresh GameSettings instance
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
	s.camera_zoom = 1.5
	s.screen_shake = 0.3
	s.damage_numbers = false
	s.tutorial_hints = false
	s.autosave_minutes = 20
	s.text_speed = SettingsModel.TEXT_FAST
	s.check_for_updates = false
	s.window_size = Vector2i(960, 540)
	s.vsync = false
	s.frame_limit = 120
	s.brightness = 1.25
	s.ambience_volume = 0.45
	s.mute_in_background = true
	s.colour_blind_markers = true
	s.reduce_flashing = true
	s.big_messages = true
	s.sprint_toggle = true
	s.key_bindings = KeyBindings.with_code({}, &"interact", 0, "key:%d" % KEY_Q)
	return s


## The names of all fields of SettingsModel.
static func _fields() -> Array[StringName]:
	var out: Array[StringName] = []
	for property: Dictionary in SettingsModel.new().get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.append(StringName(property["name"]))
	return out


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


## Every field, also one added later: _sample() must change it, and it has to come back.
func test_every_field_is_saved_copied_and_compared() -> void:
	var sample: SettingsModel = _sample()
	sample.coop_name = "Ann"
	sample.coop_address = "my-pc"
	var defaults: SettingsModel = SettingsModel.new()
	assert_eq(sample.save(_path), OK)
	var loaded: SettingsModel = SettingsModel.load_from(_path)
	for field: StringName in _fields():
		assert_ne(sample.get(field), defaults.get(field), "_sample() changes %s" % field)
		_assert_same(loaded.get(field), sample.get(field), "%s is saved" % field)
		_assert_same(sample.copy().get(field), sample.get(field), "%s is copied" % field)
		var other: SettingsModel = sample.copy()
		other.set(field, defaults.get(field))
		assert_false(other.equals(sample), "%s is compared" % field)


func _assert_same(actual: Variant, expected: Variant, what: String) -> void:
	if expected is float:
		assert_almost_eq(actual, expected, 0.00001, what)
	else:
		assert_eq(actual, expected, what)


## The settings.cfg of version 1.0.0 loads as it was; everything new has its default.
func test_a_file_of_version_1_loads_unchanged() -> void:
	var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	file.store_string("[display]\n\nwindow_mode=\"borderless\"\ninteger_scale=false\nshow_fps=true\n\n"
			+ "[audio]\n\nmaster_volume=0.5\nmusic_volume=0.25\neffects_volume=0.1\n\n"
			+ "[coop]\n\nname=\"Ann\"\naddress=\"192.168.1.20\"\n")
	file.close()
	var expected: SettingsModel = SettingsModel.new()
	expected.window_mode = SettingsModel.BORDERLESS
	expected.integer_scale = false
	expected.show_fps = true
	expected.master_volume = 0.5
	expected.music_volume = 0.25
	expected.effects_volume = 0.1
	expected.coop_name = "Ann"
	expected.coop_address = "192.168.1.20"
	assert_true(SettingsModel.load_from(_path).equals(expected))
	assert_true(expected.check_for_updates and expected.tutorial_hints and expected.damage_numbers)
	assert_eq([expected.camera_zoom, expected.autosave_minutes, expected.frame_limit], [1.0, 10, 0])


func test_bad_values_of_the_new_settings_fall_back() -> void:
	var bad: Dictionary[String, Array] = {
		"game/camera_zoom": [3.0, "2", null], "game/screen_shake": ["strong"], "game/damage_numbers": [1, "no"],
		"game/tutorial_hints": ["on"], "game/autosave_minutes": [0, 7, 10.5, "5"],
		"game/text_speed": ["warp", 3], "game/check_for_updates": [0, "false"],
		"display/window_size": [Vector2i(500, 270), Vector2i(480, 270), Vector2i(0, 0), "1920x1080"],
		"display/vsync": [1], "display/frame_limit": [45, "60", -1], "display/brightness": ["bright"],
		"audio/ambience_volume": ["loud"], "audio/mute_in_background": ["yes"],
		"access/colour_blind_markers": [1], "access/reduce_flashing": [1], "access/big_messages": [1],
		"access/sprint_toggle": ["toggle"],
		"controls/interact": ["key:70", 70, [], ["key:%d" % KEY_ESCAPE], ["key:70", "key:70"]],
		"controls/pause": [["key:70", ""]], "controls/fly": [["key:70", ""]],
	}
	for key: String in bad:
		for value: Variant in bad[key]:
			var cfg: ConfigFile = ConfigFile.new()
			cfg.set_value(key.get_slice("/", 0), key.get_slice("/", 1), value)
			assert_true(SettingsModel.from_config(cfg).equals(SettingsModel.new()), "%s = %s" % [key, value])
	var far: ConfigFile = ConfigFile.new()
	far.set_value(SettingsModel.SECTION_GAME, "screen_shake", 7)
	far.set_value(SettingsModel.SECTION_GAME, "camera_zoom", 2)
	far.set_value(SettingsModel.SECTION_DISPLAY, "brightness", 0.0)
	var s: SettingsModel = SettingsModel.from_config(far)
	assert_eq([s.screen_shake, s.camera_zoom, s.brightness], [1.0, 2.0, SettingsModel.MIN_BRIGHTNESS],
			"numbers out of range are clamped, whole numbers are fine")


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
	var ambience: int = AudioServer.get_bus_index(SoundBank.BUS_AMBIENCE)
	assert_true(ambience > 0, "the ambience bus exists")
	var player: EffectPlayer = EffectPlayer.new()
	var loops: int = 0
	var on_effects: int = 0
	for voice: Node in player.find_children("*", "AudioStreamPlayer2D", true, false):
		loops += 1 if voice.get("bus") == SoundBank.BUS_AMBIENCE else 0
		on_effects += 1 if voice.get("bus") == SoundBank.BUS_SFX else 0
	assert_eq(loops, EffectPlayer.FIRST_THING_LOOP, "campfires and other loops of a place play on it")
	assert_eq(on_effects, EffectPlayer.VOICES + EffectPlayer.LOOPS - EffectPlayer.FIRST_THING_LOOP,
			"the loops of a thing (boomerang, fuse, whirlwind) are effects")
	player.free()
	assert_eq(AudioServer.get_bus_send(ambience), SoundBank.BUS_MASTER)
	assert_almost_eq(db_to_linear(AudioServer.get_bus_volume_db(ambience)), 0.45, 0.0001)


func test_mute_in_background_is_silent_until_the_window_is_back() -> void:
	var node: Node = _settings_node()
	var master: int = AudioServer.get_bus_index(SoundBank.BUS_MASTER)
	node.call("update", _sample())
	node.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_true(AudioServer.is_bus_mute(master))
	node.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_false(AudioServer.is_bus_mute(master))
	assert_almost_eq(db_to_linear(AudioServer.get_bus_volume_db(master)), 0.35, 0.0001)
	var s: SettingsModel = _sample()
	s.mute_in_background = false
	node.call("update", s)
	node.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(AudioServer.is_bus_mute(master), "off: the game plays on")


func test_keys_brightness_and_access_options_are_applied() -> void:
	var node: Node = _settings_node()
	node.call("update", _sample())
	assert_eq(KeyBindings.current_codes(&"interact")[0], "key:%d" % KEY_Q)
	assert_true((node.get("brightness_layer") as CanvasLayer).visible)
	assert_eq(((node.get("brightness_rect") as ColorRect).material as ShaderMaterial).get_shader_parameter(&"brightness"),
			1.25)
	assert_true(AccessOptions.colour_blind_markers and AccessOptions.big_messages)
	assert_false(AccessOptions.allows_flashing())
	node.call("update", SettingsModel.new())
	assert_eq(KeyBindings.current_codes(&"interact")[0], "key:%d" % KEY_E)
	assert_false((node.get("brightness_layer") as CanvasLayer).visible, "100 %: the picture is left alone")
	assert_true(AccessOptions.allows_flashing())
	assert_eq(AccessOptions.message_font_size(), TextWrap.theme_font_size())


## 480x270 with whole camera zooms; at 1.5x the world needs the window's own pixels.
func test_the_picture_stays_sharp_at_every_zoom() -> void:
	assert_eq(GameSettingsScript.call("content_mode_of", 1.0), Window.CONTENT_SCALE_MODE_VIEWPORT)
	assert_eq(GameSettingsScript.call("content_mode_of", 1.5), Window.CONTENT_SCALE_MODE_CANVAS_ITEMS)
	assert_eq(GameSettingsScript.call("content_mode_of", 2.0), Window.CONTENT_SCALE_MODE_VIEWPORT)


func test_window_sizes_fit_the_monitor() -> void:
	var full_hd: Vector2i = Vector2i(1904, 993)
	assert_eq(SettingsModel.window_sizes(full_hd), [Vector2i(960, 540), Vector2i(1440, 810)] as Array[Vector2i])
	assert_eq(SettingsModel.window_sizes(Vector2i(3824, 2100))[-1], Vector2i(3360, 1890))
	assert_eq(SettingsModel.window_sizes(Vector2i(800, 600)), [Vector2i(960, 540)] as Array[Vector2i], "never empty")
	assert_eq(SettingsModel.fitting_size(Vector2i(1920, 1080), full_hd), Vector2i(1440, 810), "too big: the biggest")
	assert_eq(SettingsModel.fitting_size(Vector2i(960, 540), full_hd), Vector2i(960, 540))
	for size: Vector2i in SettingsModel.window_sizes(Vector2i(20000, 20000)):
		assert_true(SettingsModel.is_window_size(size), "%s can be stored" % size)


## The checks start the game with --resolution: that size stays.
func test_a_size_from_the_command_line_is_noticed() -> void:
	var room: Vector2i = Vector2i(1904, 993)
	assert_false(GameSettingsScript.call("size_was_given", Vector2i(1920, 1080), Vector2i(2544, 1353)), "as usual")
	assert_false(GameSettingsScript.call("size_was_given", Vector2i(1920, 1061), room), "cut to a full HD monitor")
	assert_false(GameSettingsScript.call("size_was_given", Vector2i(1366, 749), Vector2i(1350, 689)), "a small one")
	assert_true(GameSettingsScript.call("size_was_given", Vector2i(960, 540), room))
	assert_true(GameSettingsScript.call("size_was_given", Vector2i(2880, 1620), Vector2i(3824, 2073)))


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
