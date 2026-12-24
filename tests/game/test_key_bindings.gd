extends TestCase
## The player's keys (SPEC 11.9, 11.10): KeyBindings (defaults, swapping, resetting, bad
## values, the InputMap) and KeyNames / KeyLabel (every text shows the key that is set).

const E_KEY: String = "key:69"
const F_KEY: String = "key:70"
const Q_KEY: String = "key:81"
const R_KEY: String = "key:82"


func after_each() -> void:
	# Tests write into the running InputMap: put the real keys back.
	GameSettings.apply()


static func _keys(action: StringName, codes: Array[String]) -> Dictionary[StringName, PackedStringArray]:
	return {action: PackedStringArray(codes)}


static func _key_event(keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	return event


# --- the list of actions ---


## A new action in project.godot has to appear in the Controls tab.
func test_every_action_of_the_game_is_listed_once_with_a_name() -> void:
	var listed: Array[StringName] = []
	for group: Array in KeyBindings.GROUPS:
		for action: StringName in group[1]:
			assert_false(listed.has(action), "%s listed twice" % action)
			assert_true(KeyBindings.LABELS.has(action), "%s has a name" % action)
			assert_true(InputMap.has_action(action), "%s exists" % action)
			listed.append(action)
	for property: Dictionary in ProjectSettings.get_property_list():
		var path: String = property["name"]
		if path.begins_with("input/") and not path.begins_with("input/ui_"):
			assert_true(listed.has(StringName(path.trim_prefix("input/"))), "%s is in the Controls tab" % path)


func test_defaults_are_the_input_map_of_the_project() -> void:
	assert_eq(KeyBindings.default_codes(&"interact"), PackedStringArray([E_KEY, ""]))
	assert_eq(KeyBindings.default_codes(&"attack"), PackedStringArray(["mouse:1", "key:32"]))
	assert_eq(KeyBindings.default_codes(&"build_menu"), PackedStringArray(["key:66", ""]))
	assert_eq(KeyBindings.default_codes(&"ping"), PackedStringArray(["mouse:3", ""]))
	assert_eq(KeyBindings.default_codes(&"no_such_action"), PackedStringArray(["", ""]))
	for action: StringName in KeyBindings.actions():
		assert_false(KeyBindings.is_unbound(KeyBindings.default_codes(action)), "%s has a key" % action)
	var used: Dictionary[String, StringName] = {}
	for action: StringName in KeyBindings.actions():
		for code: String in KeyBindings.default_codes(action):
			if not code.is_empty():
				assert_false(used.has(code), "%s: %s and %s" % [code, action, used.get(code, &"")])
				used[code] = action


func test_the_way_out_stays() -> void:
	assert_true(KeyBindings.is_fixed(&"pause"))
	assert_false(KeyBindings.actions().has(&"pause"))
	for keycode: Key in KeyBindings.RESERVED:
		assert_false(KeyBindings.is_usable("key:%d" % keycode), "%s cannot be taken" % OS.get_keycode_string(keycode))
	assert_eq(KeyBindings.with_code({}, &"interact", 0, "key:%d" % KEY_ESCAPE), {}, "Esc is not given away")
	KeyBindings.apply(_keys(&"pause", [F_KEY, ""]))
	assert_true(InputMap.event_is_action(_key_event(KEY_ESCAPE), &"pause"), "Esc still opens the menu")
	assert_false(InputMap.event_is_action(_key_event(KEY_F), &"pause"))


# --- codes ---


func test_codes_of_events_and_back() -> void:
	assert_eq(KeyBindings.code_of(_key_event(KEY_E)), E_KEY)
	for code: String in [E_KEY, "key:%d" % KEY_SHIFT, "mouse:1", "mouse:9"]:
		assert_true(KeyBindings.is_usable(code), code)
		assert_eq(KeyBindings.code_of(KeyBindings.event_of(code)), code)
	for bad: String in ["", "key:", "key:0", "key:-3", "key:E", "mouse:0", "mouse:77", "joy:1", "69", "key:69x"]:
		assert_false(KeyBindings.is_usable(bad), "\"%s\"" % bad)
	assert_eq(KeyBindings.code_of(InputEventMouseMotion.new()), "")


func test_bad_stored_values_are_refused() -> void:
	assert_eq(KeyBindings.parse([F_KEY]), PackedStringArray([F_KEY, ""]), "a missing second key")
	assert_eq(KeyBindings.parse(["", ""]), PackedStringArray(["", ""]), "no key at all is allowed")
	for bad: Variant in [null, "key:70", 70, [], [70], [F_KEY, F_KEY], [F_KEY, "x"], [F_KEY, "", ""],
			["key:%d" % KEY_ESCAPE]]:
		assert_eq(KeyBindings.parse(bad), PackedStringArray(), str(bad))


# --- changing keys ---


func test_a_free_key_is_simply_taken() -> void:
	var custom: Dictionary[StringName, PackedStringArray] = KeyBindings.with_code({}, &"interact", 0, F_KEY)
	assert_eq(custom, _keys(&"interact", [F_KEY, ""]), "only what changed is stored")
	assert_eq(KeyBindings.owner_of(custom, E_KEY), &"", "the old key is free")
	custom = KeyBindings.with_code(custom, &"interact", 1, E_KEY)
	assert_eq(custom[&"interact"], PackedStringArray([F_KEY, E_KEY]))
	assert_eq(KeyBindings.with_code(custom, &"interact", 0, E_KEY)[&"interact"], PackedStringArray([E_KEY, F_KEY]),
			"the own other key: the two change places")


func test_a_taken_key_swaps_the_two_actions() -> void:
	assert_eq(KeyBindings.owner_of({}, Q_KEY, &"interact"), &"skill_1")
	var custom: Dictionary[StringName, PackedStringArray] = KeyBindings.with_code({}, &"interact", 0, Q_KEY)
	var all: Dictionary[StringName, PackedStringArray] = KeyBindings.resolved(custom)
	assert_eq(all[&"interact"], PackedStringArray([Q_KEY, ""]))
	assert_eq(all[&"skill_1"], PackedStringArray([E_KEY, ""]))
	assert_eq(all.size(), KeyBindings.actions().size(), "every action is there")
	assert_eq(KeyBindings.with_code(custom, &"interact", 0, E_KEY), {}, "swapped back: all default again")


## Taking the only key of an action for an empty place: the action must not end up without
## a key when its own default is free.
func test_an_action_that_lost_its_last_key_gets_its_default_back_when_it_is_free() -> void:
	var custom: Dictionary[StringName, PackedStringArray] = KeyBindings.with_code({}, &"skill_1", 0, F_KEY)
	custom = KeyBindings.with_code(custom, &"interact", 1, F_KEY)
	var all: Dictionary[StringName, PackedStringArray] = KeyBindings.resolved(custom)
	assert_eq(all[&"interact"], PackedStringArray([E_KEY, F_KEY]))
	assert_eq(all[&"skill_1"], PackedStringArray([Q_KEY, ""]))
	custom = KeyBindings.with_code({}, &"interact", 1, Q_KEY)
	assert_true(KeyBindings.is_unbound(KeyBindings.resolved(custom)[&"skill_1"]), "its default was the key taken")


func test_reset_of_one_action_takes_its_keys_back() -> void:
	var custom: Dictionary[StringName, PackedStringArray] = KeyBindings.with_code({}, &"interact", 0, Q_KEY)
	custom = KeyBindings.with_code(custom, &"map", 0, F_KEY)
	assert_false(KeyBindings.is_default(custom, &"skill_1"))
	custom = KeyBindings.without(custom, &"skill_1")
	assert_eq(custom, _keys(&"map", [F_KEY, ""]), "interact swapped back too; the map key stays")
	assert_true(KeyBindings.is_default(custom, &"interact") and KeyBindings.is_default(custom, &"skill_1"))
	assert_eq(KeyBindings.without({}, &"interact"), {})


## An action of a later version whose default the player already uses gets no key, instead
## of doing two things with one press.
func test_a_chosen_key_is_never_shared_with_a_default() -> void:
	var all: Dictionary[StringName, PackedStringArray] = KeyBindings.resolved(_keys(&"interact", ["key:66", ""]))
	assert_eq(all[&"interact"], PackedStringArray(["key:66", ""]))
	assert_true(KeyBindings.is_unbound(all[&"build_menu"]))


func test_no_key_ever_does_two_things() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var pool: Array[String] = [E_KEY, F_KEY, Q_KEY, R_KEY, "mouse:1", "mouse:3", "key:32", "key:66", "key:87"]
	var actions: Array[StringName] = KeyBindings.actions()
	var custom: Dictionary[StringName, PackedStringArray] = {}
	for i: int in 300:
		var action: StringName = actions[rng.randi_range(0, actions.size() - 1)]
		if rng.randf() < 0.2:
			custom = KeyBindings.without(custom, action)
			assert_true(KeyBindings.is_default(custom, action), "reset %s" % action)
		else:
			var code: String = pool[rng.randi_range(0, pool.size() - 1)]
			custom = KeyBindings.with_code(custom, action, rng.randi_range(0, 1), code)
			assert_true(KeyBindings.resolved(custom)[action].has(code), "%s has %s" % [action, code])
		var used: Dictionary[String, bool] = {}
		var all: Dictionary[StringName, PackedStringArray] = KeyBindings.resolved(custom)
		for other: StringName in all:
			for code: String in all[other]:
				if not code.is_empty() and not assert_false(used.has(code), "step %d: %s twice" % [i, code]):
					return
				used[code] = true


# --- the running game ---


func test_apply_changes_what_the_keys_do_and_back() -> void:
	KeyBindings.apply(_keys(&"interact", [F_KEY, "mouse:8"]))
	assert_true(InputMap.event_is_action(_key_event(KEY_F), &"interact"))
	assert_false(InputMap.event_is_action(_key_event(KEY_E), &"interact"))
	var button: InputEventMouseButton = InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_XBUTTON1
	assert_true(InputMap.event_is_action(button, &"interact"))
	assert_eq(KeyBindings.current_codes(&"interact"), PackedStringArray([F_KEY, "mouse:8"]))
	KeyBindings.apply({})
	assert_true(InputMap.event_is_action(_key_event(KEY_E), &"interact"))
	assert_false(InputMap.event_is_action(_key_event(KEY_F), &"interact"))


# --- names ---


func test_names_follow_the_keys() -> void:
	assert_eq([KeyNames.of(&"interact"), KeyNames.prompt(&"interact"), KeyNames.short(&"interact")], ["E", "[E]", "E"])
	assert_eq([KeyNames.of(&"attack"), KeyNames.short(&"attack")], ["Left click", "LMB"])
	assert_eq(KeyNames.fill("{build_menu}: build, {no_such}"), "B: build, {no_such}")
	KeyBindings.apply(_keys(&"interact", ["key:%d" % KEY_SHIFT, ""]))
	assert_eq([KeyNames.of(&"interact"), KeyNames.short(&"interact")], ["Shift", "Shf"])
	assert_eq(KeyNames.fill("[{interact}]", true), "[Shf]")
	KeyBindings.apply(_keys(&"interact", ["", ""]))
	assert_eq([KeyNames.of(&"interact"), KeyNames.short(&"interact")], ["no key", "-"])


func test_every_name_fits_and_can_be_written() -> void:
	var font: Font = TextWrap.theme_font()
	var codes: Array[String] = []
	for keycode: int in range(KEY_SPACE, KEY_ASCIITILDE + 1):
		codes.append("key:%d" % keycode)
	for keycode: int in KeyNames.KEYS:
		codes.append("key:%d" % keycode)
	for keycode: int in range(KEY_F1, KEY_F12 + 1):
		codes.append("key:%d" % keycode)
	for index: int in KeyNames.BUTTONS:
		codes.append("mouse:%d" % index)
	for code: String in codes:
		var full: String = KeyNames.name_of(code)
		assert_false(full.is_empty(), "%s has a name" % code)
		assert_true(KeyNames.short_name_of(code).length() <= KeyNames.SHORT_LENGTH, "%s short" % code)
		assert_true(font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, TextWrap.theme_font_size()).x
				<= KeyRow.KEY_WIDTH - 4, "%s fits its button" % full)
		for i: int in full.length():
			assert_true(font.has_char(full.unicode_at(i)), "%s: the font has \"%s\"" % [code, full[i]])


func test_a_key_label_writes_the_new_key() -> void:
	var label: KeyLabel = KeyLabel.new("Press {map}")
	assert_eq(label.text, "Press M")
	KeyBindings.apply(_keys(&"map", [F_KEY, ""]))
	label.refresh()
	assert_eq(label.text, "Press F")
	label.free()


## Texts of the game never name a key themselves: the player may have changed it.
func test_no_script_writes_a_key_letter_in_brackets() -> void:
	var pattern: RegEx = RegEx.create_from_string("\"[^\"]*(\\[[A-Z]\\]|\\([A-Z]\\)|(Press|press) [A-Z]\\b)[^\"]*\"")
	for path: String in _scripts("res://src/game"):
		if path.contains("/dev/"):
			continue
		for line: String in FileAccess.get_file_as_string(path).split("\n"):
			if not line.strip_edges().begins_with("#"):
				assert_true(pattern.search(line) == null, "%s: %s" % [path, line.strip_edges()])


static func _scripts(folder: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "gd":
			out.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder.path_join(sub)))
	return out
