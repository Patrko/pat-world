class_name KeyRow
extends HBoxContainer
## One action in the Controls tab: its name, its first and second key as buttons (a press
## asks for a new key), and Reset while it does not have its default keys. A FIXED action
## only shows its key. SettingsPanel listens for the key and writes it with show_keys().

signal key_requested(action: StringName, slot: int)
signal reset_requested(action: StringName)
signal noticed(row: Control)

const NAME_WIDTH: int = 96
const KEY_WIDTH: int = 68
const RESET_WIDTH: int = 34
## Between Reset and the scroll bar.
const EDGE: int = 1
const GAP: int = 2
const WAITING_TEXT: String = "Press a key"
const NO_KEY_TEXT: String = "-"
const RESET_TEXT: String = "Reset"
const FIXED_HINT: String = "Always Esc, so there is a way out of everything."

var action: StringName = &""
var hint: String = ""
var name_label: Label = null
var key_buttons: Array[Button] = []
var reset_button: Button = null


func _init(p_action: StringName) -> void:
	action = p_action
	name = String(action).to_pascal_case()
	mouse_filter = MOUSE_FILTER_PASS
	mouse_entered.connect(func() -> void: noticed.emit(self))
	add_theme_constant_override(&"separation", GAP)
	name_label = MenuUi.label(KeyBindings.label(action))
	name_label.custom_minimum_size = Vector2(NAME_WIDTH, 0)
	custom_minimum_size = Vector2(0, SettingsRow.HEIGHT)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(name_label)
	if KeyBindings.is_fixed(action):
		hint = FIXED_HINT
		var fixed: KeyLabel = KeyLabel.new("{%s}" % action, &"LabelMuted")
		fixed.custom_minimum_size = Vector2(KEY_WIDTH, 0)
		fixed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(fixed)
		add_child(_space(KEY_WIDTH + GAP + RESET_WIDTH + GAP + EDGE))
		return
	hint = "Click a key to change it. The second key is a spare."
	for slot: int in KeyBindings.SLOTS:
		var button: Button = MenuUi.button("", KEY_WIDTH)
		button.name = "Key%d" % (slot + 1)
		button.clip_text = true
		button.pressed.connect(func() -> void: key_requested.emit(action, slot))
		_hook(button)
		key_buttons.append(button)
	var place: Control = _space(RESET_WIDTH)
	reset_button = MenuUi.button(RESET_TEXT, RESET_WIDTH)
	reset_button.theme_type_variation = &"SmallButton"
	reset_button.pressed.connect(func() -> void: reset_requested.emit(action))
	reset_button.focus_entered.connect(_on_focus)
	reset_button.focus_exited.connect(_on_focus)
	reset_button.mouse_entered.connect(func() -> void: noticed.emit(self))
	place.add_child(reset_button)
	add_child(place)
	add_child(_space(EDGE))


## Shows the KeyBindings `codes`; `waiting` = the place a key is pressed for now (-1 = none).
func show_keys(codes: PackedStringArray, waiting: int = -1) -> void:
	for slot: int in key_buttons.size():
		var text: String = KeyNames.name_of(codes[slot])
		key_buttons[slot].text = WAITING_TEXT if slot == waiting else (NO_KEY_TEXT if text.is_empty() else text)
	if reset_button != null:
		reset_button.visible = codes != KeyBindings.default_codes(action)


func _hook(button: Button) -> void:
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.focus_entered.connect(_on_focus)
	button.focus_exited.connect(_on_focus)
	button.mouse_entered.connect(func() -> void: noticed.emit(self))
	add_child(button)


## Room for Reset, so nothing moves when it appears.
func _space(width: int) -> Control:
	var out: Control = Control.new()
	out.custom_minimum_size = Vector2(width, 0)
	out.mouse_filter = MOUSE_FILTER_PASS
	return out


func _on_focus() -> void:
	var on: bool = reset_button.has_focus()
	for button: Button in key_buttons:
		on = on or button.has_focus()
	name_label.theme_type_variation = &"LabelHighlight" if on else &""
	if on:
		noticed.emit(self)
