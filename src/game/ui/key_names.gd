class_name KeyNames
extends RefCounted
## The names of the keys the player has set (SPEC 11.9): every text in the game that names
## a key asks here, so a rebound key shows everywhere. Read from the running InputMap.
##
##   KeyNames.of(&"interact")              "E"
##   KeyNames.prompt(&"interact")          "[E]"
##   KeyNames.short(&"skill_1")            "Q", at most SHORT_LENGTH characters ("LMB")
##   KeyNames.fill("Press {build_menu}")   "Press B"
##
## KeyLabel is a label that does this by itself.
##
## An action with two keys is named after its first. Letters follow the keyboard layout
## (the key in the place of W is called Z on a French keyboard). A key the pixel font
## cannot write gets its name on a US keyboard. Texts that stay on the screen are written
## again when GameSettings.changed comes. Static only.

const SHORT_LENGTH: int = 3
## Name of an action without a key.
const UNBOUND: String = "no key"
const UNBOUND_SHORT: String = "-"
## [name, short name] of the keys that are not a plain character.
const KEYS: Dictionary[int, Array] = {
	KEY_ESCAPE: ["Esc", "Esc"],
	KEY_TAB: ["Tab", "Tab"],
	KEY_BACKSPACE: ["Backspace", "Bsp"],
	KEY_ENTER: ["Enter", "Ent"],
	KEY_KP_ENTER: ["Num Enter", "NEn"],
	KEY_INSERT: ["Insert", "Ins"],
	KEY_DELETE: ["Delete", "Del"],
	KEY_PAUSE: ["Pause", "Pau"],
	KEY_PRINT: ["Print", "Prt"],
	KEY_HOME: ["Home", "Hom"],
	KEY_END: ["End", "End"],
	KEY_LEFT: ["Arrow left", "Lft"],
	KEY_RIGHT: ["Arrow right", "Rgt"],
	KEY_UP: ["Arrow up", "Up"],
	KEY_DOWN: ["Arrow down", "Dwn"],
	KEY_PAGEUP: ["Page up", "PgU"],
	KEY_PAGEDOWN: ["Page down", "PgD"],
	KEY_SHIFT: ["Shift", "Shf"],
	KEY_CTRL: ["Ctrl", "Ctl"],
	KEY_ALT: ["Alt", "Alt"],
	KEY_CAPSLOCK: ["Caps Lock", "Cap"],
	KEY_NUMLOCK: ["Num Lock", "NmL"],
	KEY_SCROLLLOCK: ["Scroll Lock", "ScL"],
	KEY_MENU: ["Menu key", "Mnu"],
	KEY_SPACE: ["Space", "Spc"],
	KEY_KP_MULTIPLY: ["Num *", "N*"],
	KEY_KP_DIVIDE: ["Num /", "N/"],
	KEY_KP_SUBTRACT: ["Num -", "N-"],
	KEY_KP_ADD: ["Num +", "N+"],
	KEY_KP_PERIOD: ["Num .", "N."],
}
const BUTTONS: Dictionary[int, Array] = {
	MOUSE_BUTTON_LEFT: ["Left click", "LMB"],
	MOUSE_BUTTON_RIGHT: ["Right click", "RMB"],
	MOUSE_BUTTON_MIDDLE: ["Middle click", "MMB"],
	MOUSE_BUTTON_WHEEL_UP: ["Wheel up", "WhU"],
	MOUSE_BUTTON_WHEEL_DOWN: ["Wheel down", "WhD"],
	MOUSE_BUTTON_WHEEL_LEFT: ["Wheel left", "WhL"],
	MOUSE_BUTTON_WHEEL_RIGHT: ["Wheel right", "WhR"],
	MOUSE_BUTTON_XBUTTON1: ["Mouse 4", "M4"],
	MOUSE_BUTTON_XBUTTON2: ["Mouse 5", "M5"],
}


## The key of `action`: "E", "Left click"; UNBOUND when it has none.
static func of(action: StringName) -> String:
	var code: String = _first_code(action)
	return UNBOUND if code.is_empty() else name_of(code)


## of() in square brackets, as the prompts on the world write it: "[E]".
static func prompt(action: StringName) -> String:
	return "[%s]" % of(action)


## of() in at most SHORT_LENGTH characters, for labels as small as a slot.
static func short(action: StringName) -> String:
	var code: String = _first_code(action)
	return UNBOUND_SHORT if code.is_empty() else short_name_of(code)


## `text` with every "{action}" replaced by of(action), or short(action) with `use_short`;
## other braces stay.
static func fill(text: String, use_short: bool = false) -> String:
	if not text.contains("{"):
		return text
	var out: String = text
	for action: StringName in InputMap.get_actions():
		var mark: String = "{%s}" % action
		if out.contains(mark):
			out = out.replace(mark, short(action) if use_short else of(action))
	return out


## Name of a KeyBindings code: "key:69" -> "E"; "" for none or a bad one.
static func name_of(code: String) -> String:
	return _name(code, 0)


static func short_name_of(code: String) -> String:
	return _name(code, 1).left(SHORT_LENGTH)


static func _first_code(action: StringName) -> String:
	for code: String in KeyBindings.current_codes(action):
		if not code.is_empty():
			return code
	return ""


static func _name(code: String, which: int) -> String:
	var event: InputEvent = KeyBindings.event_of(code)
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null:
		return str(BUTTONS[button.button_index][which]) if BUTTONS.has(button.button_index) \
				else "M%d" % button.button_index
	var key: InputEventKey = event as InputEventKey
	if key == null:
		return ""
	var physical: int = int(key.physical_keycode)
	if KEYS.has(physical):
		return str(KEYS[physical][which])
	if physical >= KEY_KP_0 and physical <= KEY_KP_9:
		return ("N%d" if which == 1 else "Num %d") % (physical - KEY_KP_0)
	if physical >= KEY_0 and physical <= KEY_9:
		return str(physical - KEY_0)
	var shown: int = physical
	if DisplayServer.get_name() != "headless":
		shown = int(DisplayServer.keyboard_get_keycode_from_physical(physical as Key))
	if _is_plain(shown):
		return char(shown)
	return char(physical) if _is_plain(physical) else OS.get_keycode_string(physical as Key)


## A key that writes one character the pixel font has.
static func _is_plain(keycode: int) -> bool:
	return keycode > KEY_SPACE and keycode < KEY_DELETE and keycode < 0xFFFF \
			and TextWrap.theme_font().has_char(keycode)
