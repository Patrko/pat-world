extends TestCase
## The settings screen (SPEC 11.9): the rows of SettingsTabs and what they do, and
## SettingsPanel sending changes, switching tabs and changing keys. The panel works on a
## fresh GameSettings instance saving to a temporary file, off the tree.

const GameSettingsScript: GDScript = preload("res://src/game/autoload/game_settings.gd")
const SCREEN: Vector2i = SettingsModel.DEFAULT_WINDOW_SIZE

var _path: String = ""
var _node: Node = null
var _panel: SettingsPanel = null


func before_each() -> void:
	_path = "user://_test_settings_panel_%d.cfg" % Time.get_ticks_usec()
	_node = GameSettingsScript.new()
	_node.set("path", _path)
	_panel = SettingsPanel.new()
	_panel.settings_node = _node
	_panel.refresh()


func after_each() -> void:
	_panel.free()
	_node.free()
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	GameSettings.apply()


func _held() -> SettingsModel:
	return _node.get("settings")


static func _key(keycode: Key, pressed: bool = true) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = pressed
	return event


static func _button(index: MouseButton) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = index
	event.pressed = true
	return event


# --- SettingsTabs ---


## Every setting has a row (a new field must not be forgotten), and every row a setting.
func test_every_setting_has_a_row() -> void:
	var listed: Array[StringName] = [&"coop_name", &"coop_address", &"key_bindings"]
	for tab: StringName in SettingsTabs.TABS:
		assert_true(SettingsTabs.TITLES.has(tab))
		for row: Array in SettingsTabs.ROWS[tab]:
			assert_false(listed.has(row[0]), "%s listed twice" % row[0])
			listed.append(row[0])
	for property: Dictionary in SettingsModel.new().get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var field: StringName = StringName(property["name"])
			assert_true(listed.has(field), "%s has a row" % field)
			listed.erase(field)
	assert_eq(listed, [] as Array[StringName], "rows without a setting")


func test_choices_stop_at_the_ends_or_go_round() -> void:
	var s: SettingsModel = SettingsModel.new()
	s = SettingsTabs.stepped(s, &"camera_zoom", 1, SCREEN)
	assert_eq(s.camera_zoom, 1.5)
	s = SettingsTabs.stepped(SettingsTabs.stepped(s, &"camera_zoom", 1, SCREEN), &"camera_zoom", 1, SCREEN)
	assert_eq(s.camera_zoom, 2.0, "the arrow stops at the last")
	assert_eq(SettingsTabs.stepped(s, &"camera_zoom", 1, SCREEN, true).camera_zoom, 1.0, "Enter goes round")
	assert_eq(SettingsTabs.stepped(s, &"frame_limit", -1, SCREEN).frame_limit, 144)
	assert_eq(SettingsTabs.stepped(s, &"vsync", 1, SCREEN).vsync, false)
	assert_eq(SettingsTabs.stepped(s, &"sprint_toggle", 1, SCREEN).sprint_toggle, true)
	var small: Vector2i = Vector2i(1500, 900)
	assert_eq(SettingsTabs.value_text(s, &"window_size", small), "1440x810", "what fits on this monitor")
	assert_eq(SettingsTabs.stepped(s, &"window_size", -1, small).window_size, Vector2i(960, 540))


func test_every_choice_has_its_own_text() -> void:
	for tab: StringName in SettingsTabs.TABS:
		for row: Array in SettingsTabs.ROWS[tab]:
			var id: StringName = row[0]
			var texts: Array[String] = []
			var s: SettingsModel = SettingsModel.new()
			for value: Variant in SettingsTabs.choices(id, SCREEN):
				s.set(id, value)
				var text: String = SettingsTabs.value_text(s, id, SCREEN)
				assert_false(text.is_empty() or texts.has(text), "%s: \"%s\"" % [id, text])
				texts.append(text)
			assert_eq(row[2] == SettingsTabs.KIND_CHOICE, texts.size() > 1, "%s: kind %s" % [id, row[2]])


## Reset puts every row of one tab back and leaves the others and the co-op name alone.
func test_reset_changes_one_tab_only() -> void:
	var changed: SettingsModel = SettingsModel.new()
	changed.screen_shake = 0.2
	changed.vsync = false
	changed.music_volume = 0.0
	changed.big_messages = true
	changed.coop_name = "Ann"
	changed.key_bindings = KeyBindings.with_code({}, &"map", 0, "key:%d" % KEY_F)
	for tab: StringName in SettingsTabs.TABS:
		var reset: SettingsModel = SettingsTabs.reset(changed, tab)
		assert_eq(reset.screen_shake == 1.0, tab == SettingsTabs.GAME, "game, reset %s" % tab)
		assert_eq(reset.vsync, tab == SettingsTabs.DISPLAY, "display, reset %s" % tab)
		assert_eq(reset.music_volume > 0.0, tab == SettingsTabs.SOUND, "sound, reset %s" % tab)
		assert_eq(reset.key_bindings.is_empty(), tab == SettingsTabs.CONTROLS, "controls, reset %s" % tab)
		assert_eq(not reset.big_messages, tab == SettingsTabs.ACCESS, "access, reset %s" % tab)
		assert_eq(reset.coop_name, "Ann")


# --- the panel ---


func test_rows_show_and_send_changes() -> void:
	var mode: SettingsRow = _panel.rows[&"window_mode"]
	assert_eq(mode.value_button.text, "Windowed")
	assert_true(mode.before_button.disabled and not mode.after_button.disabled, "the first choice")
	mode.after_button.pressed.emit()
	assert_eq(_held().window_mode, SettingsModel.FULLSCREEN)
	assert_eq(mode.value_button.text, "Fullscreen")
	mode.value_button.pressed.emit()
	mode.value_button.pressed.emit()
	assert_eq(_held().window_mode, SettingsModel.WINDOWED, "a click on the value goes round")
	_panel.rows[&"show_fps"].value_button.pressed.emit()
	assert_true(_held().show_fps)
	assert_eq(_panel.rows[&"show_fps"].value_button.text, "On")
	# Off the tree the slider does not emit value_changed by itself: send it as a drag would.
	_panel.rows[&"master_volume"].slider.value_changed.emit(0.5)
	_panel.rows[&"brightness"].slider.value_changed.emit(1.2)
	assert_almost_eq(_held().master_volume, 0.5)
	assert_almost_eq(_held().brightness, 1.2)
	assert_eq(_panel.rows[&"master_volume"].percent_label.text, "50%")
	assert_eq(_panel.rows[&"brightness"].percent_label.text, "120%")
	assert_almost_eq(_held().music_volume, 0.6, 0.00001, "each slider changes its own setting")
	assert_true(SettingsModel.load_from(_path).equals(_held()), "every change is saved")


func test_tabs_switch_by_button_and_by_q_and_e() -> void:
	assert_eq(_panel.tab, SettingsTabs.GAME)
	_panel.tab_buttons[SettingsTabs.SOUND].pressed.emit()
	assert_eq(_panel.tab, SettingsTabs.SOUND)
	assert_true(_panel.rows[&"music_volume"].get_parent_control().visible)
	assert_false(_panel.rows[&"camera_zoom"].get_parent_control().visible)
	assert_true(_panel.take_event(_key(KEY_E)))
	assert_eq(_panel.tab, SettingsTabs.CONTROLS)
	_panel.take_event(_key(KEY_E))
	_panel.take_event(_key(KEY_E))
	assert_eq(_panel.tab, SettingsTabs.GAME, "E goes round")
	_panel.take_event(_key(KEY_Q))
	assert_eq(_panel.tab, SettingsTabs.ACCESS, "Q goes back")
	assert_false(_panel.take_event(_key(KEY_ESCAPE)), "Esc is the menu's")
	assert_false(_panel.take_event(_button(MOUSE_BUTTON_LEFT)))


func test_a_new_key_is_the_next_one_pressed() -> void:
	_panel.show_tab(SettingsTabs.CONTROLS)
	var row: KeyRow = _panel.key_rows[&"map"]
	row.key_buttons[0].pressed.emit()
	assert_true(_panel.is_waiting())
	assert_eq(row.key_buttons[0].text, "Press a key")
	assert_true(_panel.take_event(_key(KEY_F, false)), "a key let go does not count")
	assert_true(_panel.is_waiting())
	assert_true(_panel.take_event(_key(KEY_F)))
	assert_false(_panel.is_waiting() or _panel.is_asking())
	assert_eq(row.key_buttons[0].text, "F")
	assert_eq(KeyBindings.current_codes(&"map")[0], "key:%d" % KEY_F, "at once in the game")
	assert_true(SettingsModel.load_from(_path).equals(_held()), "saved")
	row.key_buttons[1].pressed.emit()
	assert_true(_panel.take_event(_button(MOUSE_BUTTON_XBUTTON1)), "mouse buttons too")
	assert_eq(row.key_buttons[1].text, "Mouse 4")


func test_esc_cancels_and_reserved_keys_are_refused() -> void:
	_panel.show_tab(SettingsTabs.CONTROLS)
	_panel.start_waiting(&"map", 0)
	assert_true(_panel.take_event(_key(DebugOverlay.TOGGLE_KEY)), "used up")
	assert_true(_panel.is_waiting(), "still waiting for another key")
	assert_true(_panel.hint_label.text.contains("can't be changed"), _panel.hint_label.text)
	assert_true(_panel.take_event(_key(KEY_ESCAPE)), "the menu does not see this Esc")
	assert_false(_panel.is_waiting())
	assert_true(_held().key_bindings.is_empty(), "nothing changed")
	_panel.start_waiting(&"map", 0)
	_panel.show_tab(SettingsTabs.GAME)
	assert_false(_panel.is_waiting(), "another tab cancels too")


func test_a_taken_key_asks_before_it_swaps() -> void:
	_panel.show_tab(SettingsTabs.CONTROLS)
	_panel.start_waiting(&"interact", 0)
	_panel.take_event(_key(KEY_Q))
	assert_true(_panel.is_asking())
	assert_true(_panel.hint_label.text.replace("\n", " ").contains("\"Skill 1\""), "says who has it")
	assert_true(_panel.yes_button.visible and _panel.cancel_button.visible and not _panel.back_button.visible)
	assert_true(_held().key_bindings.is_empty(), "nothing yet")
	assert_false(_panel.take_event(_key(KEY_E)), "no tab change while asking")
	assert_true(_panel.take_event(_key(KEY_ESCAPE)), "Esc = no")
	assert_true(_held().key_bindings.is_empty() and _panel.back_button.visible)
	_panel.start_waiting(&"interact", 0)
	_panel.take_event(_key(KEY_Q))
	_panel.yes_button.pressed.emit()
	assert_eq(_panel.key_rows[&"interact"].key_buttons[0].text, "Q")
	assert_eq(_panel.key_rows[&"skill_1"].key_buttons[0].text, "E")
	_panel.key_rows[&"interact"].reset_button.pressed.emit()
	assert_true(_held().key_bindings.is_empty(), "reset of the row swaps back")


func test_resetting_all_keys_asks_first() -> void:
	_panel.show_tab(SettingsTabs.CONTROLS)
	_panel.start_waiting(&"map", 0)
	_panel.take_event(_key(KEY_F))
	_panel.reset_button.pressed.emit()
	assert_true(_panel.is_asking())
	_panel.cancel_button.pressed.emit()
	assert_false(_held().key_bindings.is_empty())
	_panel.reset_button.pressed.emit()
	_panel.yes_button.pressed.emit()
	assert_true(_held().key_bindings.is_empty())
	assert_eq(_panel.key_rows[&"map"].key_buttons[0].text, "M")
	_panel.show_tab(SettingsTabs.GAME)
	_panel.rows[&"damage_numbers"].value_button.pressed.emit()
	_panel.reset_button.pressed.emit()
	assert_true(_held().damage_numbers, "the other tabs reset at once")


## No text of the screen may be cut off: hints and questions in two lines, names and
## values inside their columns.
func test_every_text_fits() -> void:
	var font: Font = TextWrap.theme_font()
	var size: int = TextWrap.theme_font_size()
	var hints: Array[String] = [SettingsPanel.RESET_KEYS_QUESTION]
	for tab: StringName in SettingsTabs.TABS:
		for row: Array in SettingsTabs.ROWS[tab]:
			hints.append(KeyNames.fill(str(row[3])))
			assert_true(font.get_string_size(str(row[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
					<= SettingsRow.NAME_WIDTH, str(row[1]))
	for action: StringName in KeyBindings.actions():
		var label: String = KeyBindings.label(action)
		hints.append(SettingsPanel.WAITING_HINT % label)
		hints.append(SettingsPanel.SWAP_QUESTION % ["Middle click", label, label, "Middle click"])
		hints.append(SettingsPanel.TAKE_QUESTION % ["Middle click", label])
		hints.append(SettingsPanel.LAST_QUESTION % ["Middle click", label])
	for hint: String in hints:
		var wrapped: String = TextWrap.wrap(hint, font, size, SettingsPanel.WIDTH)
		assert_true(wrapped.split("\n").size() <= SettingsPanel.HINT_LINES, wrapped)
