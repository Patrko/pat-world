class_name SettingsPanel
extends PanelContainer
## The settings screen (SPEC 11.9), shared by the main menu and the pause menu: tabs across
## the top (SettingsTabs), one row per setting (SettingsRow) in a list that scrolls, a plain
## line about the row under the mouse or the keyboard, and "Reset this tab" and "Back". The
## Controls tab has a KeyRow per action instead. Every change goes to the GameSettings
## autoload (`settings_node` in tests), which applies and saves it at once. Back reports
## back_requested.
##
## Keyboard: up and down between the rows, left and right change a value (or go to the next
## tab while a tab has the focus), Q and E switch tabs from anywhere.
##
## Changing a key: start_waiting() (a press on a key), then the next key or mouse button is
## the new one; Esc cancels. A key another action has is only taken after a question, which
## stands in place of the hint and the buttons: the two actions swap keys. "Reset this tab"
## asks the same way in the Controls tab. While the panel waits for a key or an answer it
## takes the events before the menu around it (_input()), so Esc never closes the menu then.

signal back_requested
## Another tab is shown (the dev captures and the sounds).
signal tab_changed(tab: StringName)

const WIDTH: int = 296
## The longer Controls list scrolls by whole rows, so none is cut in half.
const LIST_ROWS: int = 10
const ROW_STEP: int = SettingsRow.HEIGHT + SettingsRow.ROW_GAP
const LIST_HEIGHT: int = LIST_ROWS * ROW_STEP - SettingsRow.ROW_GAP
const HINT_LINES: int = 2
const TAB_GAP: int = 2
const RESET_TEXT: String = "Reset this tab"
const BACK_TEXT: String = "Back"
const CANCEL_TEXT: String = "Cancel"
const BUTTON_WIDTH: int = 72
const TAB_BACK_KEY: Key = KEY_Q
const TAB_ON_KEY: Key = KEY_E
const WAITING_HINT: String = "Press the new key or mouse button for \"%s\". Esc cancels."
const RESERVED_HINT: String = "%s can't be changed. Press another key, or Esc to cancel."
const SWAP_QUESTION: String = "%s is the key for \"%s\". Swap them? \"%s\" then gets %s."
const TAKE_QUESTION: String = "%s is the key for \"%s\". Use it here instead?"
const LAST_QUESTION: String = "%s is the only key for \"%s\". Use it here anyway?"
const RESET_KEYS_QUESTION: String = "Put all keys back to how they were at the start?"

## The node holding `settings` and update() (the GameSettings autoload; tests pass a
## fresh one).
var settings_node: Node = null
var tab: StringName = SettingsTabs.GAME
var tab_buttons: Dictionary[StringName, Button] = {}
## Setting id -> its row.
var rows: Dictionary[StringName, SettingsRow] = {}
## Action -> its row in the Controls tab.
var key_rows: Dictionary[StringName, KeyRow] = {}
var scroll: ScrollContainer = null
var hint_label: Label = null
var reset_button: Button = null
var back_button: Button = null
## The answers to a question (instead of Reset and Back).
var yes_button: Button = null
var cancel_button: Button = null

var _tab_bar: Control = null
var _lists: Dictionary[StringName, VBoxContainer] = {}
var _hint: String = ""
## The action and place a key is pressed for (&"" = none).
var _waiting: StringName = &""
var _waiting_slot: int = -1
var _question: String = ""
var _on_yes: Callable = Callable()
## Where the focus goes after the question.
var _asked_from: Control = null


func _init() -> void:
	name = "SettingsPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = MenuUi.vbox(4)
	column.name = "Column"
	column.custom_minimum_size = Vector2(WIDTH, 0)
	add_child(column)
	_build_tabs(column)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(WIDTH, LIST_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.scroll_vertical_custom_step = 2 * ROW_STEP
	scroll.get_v_scroll_bar().step = ROW_STEP
	column.add_child(scroll)
	var lists: VBoxContainer = MenuUi.vbox(0)
	lists.name = "Lists"
	lists.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(lists)
	for which: StringName in SettingsTabs.TABS:
		_build_list(lists, which)
	hint_label = MenuUi.label("", &"LabelMuted")
	hint_label.name = "Hint"
	hint_label.custom_minimum_size = Vector2(WIDTH, HINT_LINES * TextWrap.theme_font().get_height(TextWrap.theme_font_size()))
	column.add_child(hint_label)
	_build_buttons(column)
	_chain_focus()
	_show_tab()


func _ready() -> void:
	refresh()


## Shows the current settings.
func refresh() -> void:
	var s: SettingsModel = current()
	var screen: Vector2i = _monitor()
	for id: StringName in rows:
		rows[id].show_value(s, screen)
	var keys: Dictionary[StringName, PackedStringArray] = KeyBindings.resolved(s.key_bindings)
	for action: StringName in key_rows:
		if not KeyBindings.is_fixed(action):
			key_rows[action].show_keys(keys[action], _waiting_slot if action == _waiting else -1)
	_show_hint()


## The settings shown (a copy is changed and handed to update()).
func current() -> SettingsModel:
	var node: Node = _settings_node()
	var s: Variant = null if node == null else node.get(&"settings")
	return s as SettingsModel if s is SettingsModel else SettingsModel.new()


## The first control of the tab (keyboard focus when the screen opens).
func focus_target() -> Control:
	var first: Array[Control] = _controls(tab)
	return first[0] if not first.is_empty() else back_button


## Shows tab `which` from its top and focuses its first row.
func show_tab(which: StringName) -> void:
	if which == tab or not SettingsTabs.TABS.has(which):
		return
	stop_waiting()
	tab = which
	_show_tab()
	_hint = ""
	refresh()
	tab_changed.emit(tab)


func is_waiting() -> bool:
	return not _waiting.is_empty()


func is_asking() -> bool:
	return _on_yes.is_valid()


## The next key or mouse button is the new one for place `slot` of `action`.
func start_waiting(action: StringName, slot: int) -> void:
	stop_waiting()
	_waiting = action
	_waiting_slot = slot
	refresh()


## Ends waiting for a key or an answer without changing anything. False when it did not.
func stop_waiting() -> bool:
	var stopped: bool = is_waiting() or is_asking()
	_waiting = &""
	_waiting_slot = -1
	if is_asking():
		_end_question()
	elif stopped:
		refresh()
	return stopped


## Does what `event` means for this screen (class comment); true = it is used up.
func take_event(event: InputEvent) -> bool:
	if is_waiting():
		return _take_new_key(event)
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	if is_asking() and key.physical_keycode == KEY_ESCAPE:
		return stop_waiting()
	if is_asking() or (key.physical_keycode != TAB_BACK_KEY and key.physical_keycode != TAB_ON_KEY):
		return false
	show_tab(SettingsTabs.next_tab(tab, 1 if key.physical_keycode == TAB_ON_KEY else -1))
	_focus(focus_target())
	return true


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and take_event(event):
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() and back_button != null:
		stop_waiting()


func _settings_node() -> Node:
	if settings_node != null:
		return settings_node
	return GameSettings if is_instance_valid(GameSettings) else null


func _monitor() -> Vector2i:
	var node: Node = _settings_node()
	return node.call(&"screen_size") if node != null and node.has_method(&"screen_size") \
			else SettingsModel.DEFAULT_WINDOW_SIZE


func _change(changed: SettingsModel) -> void:
	var node: Node = _settings_node()
	if node != null:
		node.call(&"update", changed)
	refresh()


# --- building ----------------------------------------------------------------------------


func _build_tabs(column: VBoxContainer) -> void:
	var bar: HBoxContainer = MenuUi.hbox(TAB_GAP)
	bar.name = "Tabs"
	column.add_child(bar)
	_tab_bar = bar
	var group: ButtonGroup = ButtonGroup.new()
	for which: StringName in SettingsTabs.TABS:
		var button: Button = MenuUi.button(SettingsTabs.TITLES[which])
		button.theme_type_variation = &"TabButton"
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(show_tab.bind(which))
		button.gui_input.connect(_on_tab_input.bind(which))
		bar.add_child(button)
		tab_buttons[which] = button


func _build_list(parent: Control, which: StringName) -> void:
	var list: VBoxContainer = MenuUi.vbox(SettingsRow.ROW_GAP)
	list.name = String(which).to_pascal_case()
	parent.add_child(list)
	_lists[which] = list
	for data: Array in SettingsTabs.ROWS[which]:
		var row: SettingsRow = SettingsRow.new(data)
		row.step_requested.connect(_on_step)
		row.slide_requested.connect(_on_slide)
		row.noticed.connect(_on_noticed)
		list.add_child(row)
		rows[row.id] = row
	if which != SettingsTabs.CONTROLS:
		return
	for group: Array in KeyBindings.GROUPS:
		var title: Label = MenuUi.label(str(group[0]), &"LabelMuted")
		title.custom_minimum_size = Vector2(0, SettingsRow.HEIGHT)
		title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		list.add_child(title)
		for action: StringName in group[1]:
			var row: KeyRow = KeyRow.new(action)
			row.key_requested.connect(start_waiting)
			row.reset_requested.connect(_on_key_reset)
			row.noticed.connect(_on_noticed)
			list.add_child(row)
			key_rows[action] = row


func _build_buttons(column: VBoxContainer) -> void:
	var bar: HBoxContainer = MenuUi.hbox(4)
	bar.name = "Buttons"
	bar.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(bar)
	reset_button = MenuUi.button(RESET_TEXT, BUTTON_WIDTH)
	reset_button.pressed.connect(_on_reset)
	bar.add_child(reset_button)
	back_button = MenuUi.button(BACK_TEXT, BUTTON_WIDTH)
	back_button.pressed.connect(func() -> void: back_requested.emit())
	bar.add_child(back_button)
	yes_button = MenuUi.button("Swap", BUTTON_WIDTH)
	yes_button.name = "Yes"
	yes_button.visible = false
	yes_button.pressed.connect(_on_yes_pressed)
	bar.add_child(yes_button)
	cancel_button = MenuUi.button(CANCEL_TEXT, BUTTON_WIDTH)
	cancel_button.visible = false
	cancel_button.pressed.connect(stop_waiting)
	bar.add_child(cancel_button)


## Up and down: the tabs, the rows of the shown tab, the buttons. Said here because the
## engine's own search would jump from the list to the buttons past the rows below the edge.
func _chain_focus() -> void:
	for which: StringName in SettingsTabs.TABS:
		var above: Array[Control] = [tab_buttons[which]]
		for line: Array in _focus_lines(which):
			for i: int in line.size():
				_link(above[mini(i, above.size() - 1)], line[i] as Control)
			for i: int in range(line.size(), above.size()):
				above[i].focus_neighbor_bottom = above[i].get_path_to(line[-1] as Control)
			above.assign(line)
		for control: Control in above:
			control.focus_neighbor_bottom = control.get_path_to(reset_button)


## The focusable controls of tab `which`, one array per row.
func _focus_lines(which: StringName) -> Array[Array]:
	var out: Array[Array] = []
	for child: Node in _lists[which].get_children():
		var row: SettingsRow = child as SettingsRow
		if row != null:
			out.append([row.control])
		var key_row: KeyRow = child as KeyRow
		if key_row != null and not key_row.key_buttons.is_empty():
			out.append(Array(key_row.key_buttons))
	return out


func _controls(which: StringName) -> Array[Control]:
	var out: Array[Control] = []
	for line: Array in _focus_lines(which):
		for control: Control in line:
			out.append(control)
	return out


func _link(above: Control, below: Control) -> void:
	above.focus_neighbor_bottom = above.get_path_to(below)
	below.focus_neighbor_top = below.get_path_to(above)


func _show_tab() -> void:
	# Back to the top first: after the lists changed, a long list would leave its scroll bar.
	scroll.scroll_vertical = 0
	for which: StringName in SettingsTabs.TABS:
		_lists[which].visible = which == tab
		tab_buttons[which].set_pressed_no_signal(which == tab)
	var controls: Array[Control] = _controls(tab)
	for button: Button in [reset_button, back_button]:
		button.focus_neighbor_top = button.get_path_to(controls[-1])


# --- what the rows ask for ---------------------------------------------------------------


func _on_step(id: StringName, step: int, wrap: bool) -> void:
	_change(SettingsTabs.stepped(current(), id, step, _monitor(), wrap))


func _on_slide(id: StringName, value: float) -> void:
	_change(SettingsTabs.slid(current(), id, value))


func _on_noticed(row: Control) -> void:
	_hint = str(row.get(&"hint"))
	_show_hint()


func _on_tab_input(event: InputEvent, which: StringName) -> void:
	var step: int = 0
	if event.is_action_pressed(&"ui_left", true):
		step = -1
	elif event.is_action_pressed(&"ui_right", true):
		step = 1
	if step == 0:
		return
	tab_buttons[which].accept_event()
	var other: StringName = SettingsTabs.next_tab(which, step)
	show_tab(other)
	_focus(tab_buttons[other])


func _on_reset() -> void:
	if tab == SettingsTabs.CONTROLS and not current().key_bindings.is_empty():
		_ask(RESET_KEYS_QUESTION, "Reset", _reset_tab, reset_button)
		_focus(cancel_button)
		return
	_reset_tab()


func _reset_tab() -> void:
	_change(SettingsTabs.reset(current(), tab))


func _on_key_reset(action: StringName) -> void:
	_set_keys(KeyBindings.without(current().key_bindings, action))
	_focus(key_rows[action].key_buttons[0])


func _set_keys(keys: Dictionary[StringName, PackedStringArray]) -> void:
	var s: SettingsModel = current().copy()
	s.key_bindings = keys
	_change(s)


# --- a new key ---------------------------------------------------------------------------


## Everything goes here while waiting: a key or button that goes down is the new one.
func _take_new_key(event: InputEvent) -> bool:
	var key: InputEventKey = event as InputEventKey
	var button: InputEventMouseButton = event as InputEventMouseButton
	if key == null and button == null:
		return false
	if not event.is_pressed() or event.is_echo():
		return true
	if key != null and key.physical_keycode == KEY_ESCAPE:
		return stop_waiting()
	var code: String = KeyBindings.code_of(event)
	if code.is_empty():
		return true
	if not KeyBindings.is_usable(code):
		_show_hint(RESERVED_HINT % KeyNames.name_of(code))
		return true
	var action: StringName = _waiting
	var slot: int = _waiting_slot
	stop_waiting()
	_offer(action, slot, code)
	return true


## Gives `code` to the action, after a question when another one has it.
func _offer(action: StringName, slot: int, code: String) -> void:
	var before: Dictionary[StringName, PackedStringArray] = current().key_bindings
	var after: Dictionary[StringName, PackedStringArray] = KeyBindings.with_code(before, action, slot, code)
	var other: StringName = KeyBindings.owner_of(before, code, action)
	if other.is_empty():
		_set_keys(after)
		return
	var key: String = KeyNames.name_of(code)
	var given: String = KeyBindings.resolved(before)[action][slot]
	var other_codes: PackedStringArray = KeyBindings.resolved(after)[other]
	var text: String = TAKE_QUESTION % [key, KeyBindings.label(other)]
	var answer: String = "Use it"
	if not given.is_empty() and other_codes.has(given):
		text = SWAP_QUESTION % [key, KeyBindings.label(other), KeyBindings.label(other), KeyNames.name_of(given)]
		answer = "Swap"
	elif KeyBindings.is_unbound(other_codes):
		text = LAST_QUESTION % [key, KeyBindings.label(other)]
	_ask(text, answer, _set_keys.bind(after), key_rows[action].key_buttons[slot])


# --- questions and hints -----------------------------------------------------------------


func _ask(text: String, yes_text: String, on_yes: Callable, asked_from: Control) -> void:
	_question = text
	_on_yes = on_yes
	_asked_from = asked_from
	yes_button.text = yes_text
	_show_buttons()
	_show_hint()
	_focus(yes_button)


func _end_question() -> void:
	_on_yes = Callable()
	_question = ""
	_show_buttons()
	refresh()
	_focus(_asked_from)
	_asked_from = null


func _on_yes_pressed() -> void:
	var on_yes: Callable = _on_yes
	_end_question()
	if on_yes.is_valid():
		on_yes.call()


## The questions take the place of Reset and Back; the rest of the screen waits.
func _show_buttons() -> void:
	var asking: bool = is_asking()
	reset_button.visible = not asking
	back_button.visible = not asking
	yes_button.visible = asking
	cancel_button.visible = asking
	for part: Control in [_tab_bar, scroll]:
		part.modulate.a = 0.5 if asking else 1.0
		part.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED if asking else MOUSE_BEHAVIOR_INHERITED
		part.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if asking else FOCUS_BEHAVIOR_INHERITED


## The question, what to press, `warning`, or the line about the row.
func _show_hint(warning: String = "") -> void:
	var text: String = KeyNames.fill(_hint)
	if is_asking():
		text = _question
	elif not warning.is_empty():
		text = warning
	elif is_waiting():
		text = WAITING_HINT % KeyBindings.label(_waiting)
	hint_label.theme_type_variation = &"" if is_asking() or is_waiting() else &"LabelMuted"
	hint_label.text = TextWrap.wrap(text, TextWrap.theme_font(), TextWrap.theme_font_size(), WIDTH)


func _focus(control: Control) -> void:
	if control != null and control.is_inside_tree() and control.is_visible_in_tree():
		control.grab_focus()
