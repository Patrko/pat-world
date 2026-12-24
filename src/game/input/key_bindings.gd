class_name KeyBindings
extends RefCounted
## The player's controls (SPEC 11.9, 11.10): which key or mouse button starts each action.
## Every action has SLOTS places, a first and a second key. A key is stored as a code:
## "key:<physical keycode>" or "mouse:<button index>"; "" = none. The defaults are the
## input map of project.godot, read from the project settings, so they stay known after the
## running InputMap was changed.
##
## `custom` (SettingsModel.key_bindings) holds only the actions that differ from their
## defaults: action -> PackedStringArray of SLOTS codes. resolved() gives every action's
## codes: a key the player chose for one action is taken off the actions that only have it
## by default, so an action added in a later version never steals a key.
##
## apply() writes them into the InputMap; actions that did not change keep their events.
## FIXED actions (Esc) and Godot's own ui_* actions (menu navigation) are never touched, and
## RESERVED keys cannot be given to anything. Static and pure, except apply().

const SLOTS: int = 2
const KEY_PREFIX: String = "key:"
const MOUSE_PREFIX: String = "mouse:"
const NONE: String = ""

const GROUP_MOVE: String = "Moving"
const GROUP_ACT: String = "Doing things"
const GROUP_HOTBAR: String = "Hotbar"
const GROUP_WINDOWS: String = "Windows"
## [group, its actions], in the order the Controls tab lists them.
const GROUPS: Array[Array] = [
	[GROUP_MOVE, [&"move_up", &"move_down", &"move_left", &"move_right", &"sprint_dodge"]],
	[GROUP_ACT, [&"attack", &"secondary", &"interact", &"skill_1", &"skill_2", &"ping"]],
	[GROUP_HOTBAR, [&"hotbar_1", &"hotbar_2", &"hotbar_3", &"hotbar_4", &"hotbar_5", &"hotbar_6", &"hotbar_7",
			&"hotbar_8", &"hotbar_next", &"hotbar_prev"]],
	[GROUP_WINDOWS, [&"pause", &"inventory", &"crafting", &"character", &"quests", &"map", &"build_menu"]],
]
const LABELS: Dictionary[StringName, String] = {
	&"move_up": "Walk up",
	&"move_down": "Walk down",
	&"move_left": "Walk left",
	&"move_right": "Walk right",
	&"sprint_dodge": "Sprint / dodge",
	&"attack": "Attack / use item",
	&"secondary": "Raise shield",
	&"interact": "Interact",
	&"skill_1": "Skill 1",
	&"skill_2": "Skill 2",
	&"ping": "Mark a place",
	&"hotbar_1": "Slot 1",
	&"hotbar_2": "Slot 2",
	&"hotbar_3": "Slot 3",
	&"hotbar_4": "Slot 4",
	&"hotbar_5": "Slot 5",
	&"hotbar_6": "Slot 6",
	&"hotbar_7": "Slot 7",
	&"hotbar_8": "Slot 8",
	&"hotbar_next": "Next slot",
	&"hotbar_prev": "Previous slot",
	&"inventory": "Inventory",
	&"crafting": "Crafting",
	&"character": "Character",
	&"quests": "Quests",
	&"map": "Map",
	&"build_menu": "Build menu",
	&"pause": "Menu / close",
}
## Always the same key: the way out of everything.
const FIXED: Array[StringName] = [&"pause"]
## Esc (the way out), F3 (debug info) and the Windows key.
const RESERVED: Array[Key] = [KEY_ESCAPE, DebugOverlay.TOGGLE_KEY, KEY_META]


## Every action of GROUPS that can be changed, in order.
static func actions() -> Array[StringName]:
	var out: Array[StringName] = []
	for group: Array in GROUPS:
		var listed: Array = group[1]
		for action: StringName in listed:
			if not FIXED.has(action):
				out.append(action)
	return out


static func label(action: StringName) -> String:
	return LABELS.get(action, String(action).capitalize())


static func is_fixed(action: StringName) -> bool:
	return FIXED.has(action)


## The codes of `action` in project.godot, always SLOTS of them.
static func default_codes(action: StringName) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var setting: Variant = ProjectSettings.get_setting("input/" + String(action), {})
	if setting is Dictionary:
		var events: Variant = (setting as Dictionary).get("events", [])
		if events is Array:
			for event: Variant in events as Array:
				var code: String = code_of(event as InputEvent) if event is InputEvent else NONE
				if not code.is_empty() and out.size() < SLOTS:
					out.append(code)
	while out.size() < SLOTS:
		out.append(NONE)
	return out


## The code of a key or mouse button event; "" for anything else.
static func code_of(event: InputEvent) -> String:
	var key: InputEventKey = event as InputEventKey
	if key != null:
		var keycode: int = int(key.physical_keycode)
		if keycode == 0:
			keycode = int(key.keycode)
		return KEY_PREFIX + str(keycode) if keycode != 0 else NONE
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.button_index > 0:
		return MOUSE_PREFIX + str(int(button.button_index))
	return NONE


## The input event of a code; null for "" or a bad one.
static func event_of(code: String) -> InputEvent:
	if code.begins_with(KEY_PREFIX):
		var keycode: int = code.trim_prefix(KEY_PREFIX).to_int()
		if keycode <= 0:
			return null
		var key: InputEventKey = InputEventKey.new()
		key.device = -1
		key.physical_keycode = keycode as Key
		return key
	if code.begins_with(MOUSE_PREFIX):
		var index: int = code.trim_prefix(MOUSE_PREFIX).to_int()
		if index <= 0 or index > MOUSE_BUTTON_XBUTTON2:
			return null
		var button: InputEventMouseButton = InputEventMouseButton.new()
		button.device = -1
		button.button_index = index as MouseButton
		return button
	return null


## True for a code an action can have: a known kind, a real number and not RESERVED.
static func is_usable(code: String) -> bool:
	var event: InputEvent = event_of(code)
	if event == null or code_of(event) != code:
		return false
	var key: InputEventKey = event as InputEventKey
	return key == null or not RESERVED.has(key.physical_keycode)


## `value` (from the settings file) as the SLOTS codes of an action, or [] when it is not an
## array of 1 to SLOTS different codes, each usable or "" (all "" = the action has no key).
static func parse(value: Variant) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var texts: Array = []
	if value is PackedStringArray:
		texts = Array(value as PackedStringArray)
	elif value is Array:
		texts = value
	if texts.is_empty() or texts.size() > SLOTS:
		return out
	for text: Variant in texts:
		if not text is String:
			return PackedStringArray()
		var code: String = text
		if not code.is_empty() and (not is_usable(code) or out.has(code)):
			return PackedStringArray()
		out.append(code)
	while out.size() < SLOTS:
		out.append(NONE)
	return out


## Every changeable action's codes with `custom` in place (class comment).
static func resolved(custom: Dictionary[StringName, PackedStringArray]) -> Dictionary[StringName, PackedStringArray]:
	var out: Dictionary[StringName, PackedStringArray] = {}
	var chosen: Dictionary[String, bool] = {}
	for action: StringName in custom:
		for code: String in custom[action]:
			if not code.is_empty():
				chosen[code] = true
	for action: StringName in actions():
		if custom.has(action):
			out[action] = custom[action].duplicate()
			continue
		var codes: PackedStringArray = default_codes(action)
		for i: int in codes.size():
			if chosen.has(codes[i]):
				codes[i] = NONE
		out[action] = codes
	return out


## The action (other than `except`) that has `code`; &"" = none.
static func owner_of(custom: Dictionary[StringName, PackedStringArray], code: String,
		except: StringName = &"") -> StringName:
	if code.is_empty():
		return &""
	var all: Dictionary[StringName, PackedStringArray] = resolved(custom)
	for action: StringName in all:
		if action != except and all[action].has(code):
			return action
	return &""


## `custom` after giving `code` to place `slot` of `action`. Another action that has it gets
## the key that was in this place instead (a swap; nothing when the place was empty), and
## the same key in the other place of `action` changes places with it. An action that lost
## its last key this way goes back to its default when nobody uses that.
static func with_code(custom: Dictionary[StringName, PackedStringArray], action: StringName, slot: int,
		code: String) -> Dictionary[StringName, PackedStringArray]:
	var all: Dictionary[StringName, PackedStringArray] = resolved(custom)
	if not all.has(action) or slot < 0 or slot >= SLOTS or not is_usable(code) or all[action][slot] == code:
		return custom
	_put(all, action, slot, code)
	_rescue(all)
	return _only_changed(all)


## `custom` with `action` back on its default keys; an action that has one of them now
## swaps with it like in with_code().
static func without(custom: Dictionary[StringName, PackedStringArray],
		action: StringName) -> Dictionary[StringName, PackedStringArray]:
	var all: Dictionary[StringName, PackedStringArray] = resolved(custom)
	if not all.has(action):
		return custom
	var defaults: PackedStringArray = default_codes(action)
	for slot: int in SLOTS:
		if not defaults[slot].is_empty() and all[action][slot] != defaults[slot]:
			_put(all, action, slot, defaults[slot])
	all[action] = defaults
	_rescue(all)
	return _only_changed(all)


static func _put(all: Dictionary[StringName, PackedStringArray], action: StringName, slot: int, code: String) -> void:
	var before: String = all[action][slot]
	for other: StringName in all:
		var i: int = all[other].find(code)
		if i >= 0:
			_set_code(all, other, i, before)
	_set_code(all, action, slot, code)


## A packed array in a dictionary is a value: change a copy and put it back.
static func _set_code(all: Dictionary[StringName, PackedStringArray], action: StringName, slot: int,
		code: String) -> void:
	var codes: PackedStringArray = all[action]
	codes[slot] = code
	all[action] = codes


static func _rescue(all: Dictionary[StringName, PackedStringArray]) -> void:
	for action: StringName in all:
		if not is_unbound(all[action]):
			continue
		var defaults: PackedStringArray = default_codes(action)
		for slot: int in SLOTS:
			if not _in_use(all, defaults[slot]):
				_set_code(all, action, slot, defaults[slot])


## True when no place of `codes` has a key.
static func is_unbound(codes: PackedStringArray) -> bool:
	for code: String in codes:
		if not code.is_empty():
			return false
	return true


static func is_default(custom: Dictionary[StringName, PackedStringArray], action: StringName) -> bool:
	return resolved(custom).get(action, PackedStringArray()) == default_codes(action)


## Writes the keys into the running InputMap (class comment). Keys held down at that moment
## are let go, so nothing stays pressed.
static func apply(custom: Dictionary[StringName, PackedStringArray]) -> void:
	var all: Dictionary[StringName, PackedStringArray] = resolved(custom)
	for action: StringName in all:
		if not InputMap.has_action(action) or current_codes(action) == all[action]:
			continue
		if Input.is_action_pressed(action):
			Input.action_release(action)
		InputMap.action_erase_events(action)
		for code: String in all[action]:
			var event: InputEvent = event_of(code)
			if event != null:
				InputMap.action_add_event(action, event)


## The codes `action` has in the running InputMap (the first SLOTS).
static func current_codes(action: StringName) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if InputMap.has_action(action):
		for event: InputEvent in InputMap.action_get_events(action):
			var code: String = code_of(event)
			if not code.is_empty() and out.size() < SLOTS:
				out.append(code)
	while out.size() < SLOTS:
		out.append(NONE)
	return out


static func _in_use(all: Dictionary[StringName, PackedStringArray], code: String) -> bool:
	if code.is_empty():
		return false
	for action: StringName in all:
		if all[action].has(code):
			return true
	return false


## The entries of `all` that need storing: resolving the rest gives the same keys.
static func _only_changed(all: Dictionary[StringName, PackedStringArray]) -> Dictionary[StringName, PackedStringArray]:
	var out: Dictionary[StringName, PackedStringArray] = {}
	for action: StringName in all:
		if all[action] != default_codes(action):
			out[action] = all[action]
	return out
