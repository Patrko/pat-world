class_name JoinPanel
extends PanelContainer
## Join Game screen (task 27b, SPEC 11.1): the fields "Your name" and "Code", which takes a
## friend code (FriendCode.parse) or an address (both filled with what was used last, but never
## with a code: it is new every time), a muted hint, a status line, and Join and Back. Enter in a field presses
## Join. While joining (set_joining(true)) the fields and Join are off, the status line
## shows the progress and Back reads "Cancel". A failure (set_error()) shows in the warning
## colour and leaves the fields as typed. Reports join_requested(name, code or address),
## back_requested and cancel_requested; the main menu talks to GameServer.
##
## The status line always keeps its two lines, so nothing moves when a text appears.

signal join_requested(player_name: String, address: String)
signal back_requested
signal cancel_requested

const TITLE: String = "Join Game"
const NAME_LABEL: String = "Your name"
const ADDRESS_LABEL: String = "Code"
const HINT: String = "Ask your friend for the code in their game. On the same Wi-Fi the address works too."
const JOIN_TEXT: String = "Join"
const BACK_TEXT: String = "Back"
const CANCEL_TEXT: String = "Cancel"
const FIELD_WIDTH: int = 166
const LABEL_WIDTH: int = 48
const TEXT_WIDTH: int = FIELD_WIDTH + LABEL_WIDTH + 4
const BUTTON_WIDTH: int = 56
const STATUS_LINES: int = 2

var name_field: LineEdit = null
var address_field: LineEdit = null
var hint_label: Label = null
var status_label: Label = null
var join_button: Button = null
## Back, or Cancel while joining.
var back_button: Button = null

var _joining: bool = false


func _init() -> void:
	name = "JoinPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = MenuUi.vbox(3)
	column.name = "Column"
	add_child(column)
	column.add_child(MenuUi.label(TITLE, &"LabelTitle"))
	var grid: GridContainer = GridContainer.new()
	grid.name = "Fields"
	grid.columns = 2
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override(&"h_separation", 4)
	grid.add_theme_constant_override(&"v_separation", 3)
	column.add_child(grid)
	name_field = _field("Name", Presence.NAME_MAX_LENGTH)
	PlayerNames.set_up_field(name_field)
	address_field = _field("Address", FriendCode.MAX_TEXT)
	for pair: Array in [[NAME_LABEL, name_field], [ADDRESS_LABEL, address_field]]:
		var caption: Label = MenuUi.label(str(pair[0]))
		caption.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
		caption.size_flags_vertical = SIZE_SHRINK_CENTER
		grid.add_child(caption)
		grid.add_child(pair[1] as LineEdit)
	hint_label = MenuUi.label(TextWrap.wrap(HINT, TextWrap.theme_font(), TextWrap.theme_font_size(), TEXT_WIDTH), &"LabelMuted")
	hint_label.name = "Hint"
	column.add_child(hint_label)
	status_label = MenuUi.label("")
	status_label.name = "Status"
	status_label.custom_minimum_size = Vector2(TEXT_WIDTH, STATUS_LINES * TextWrap.theme_font().get_height(TextWrap.theme_font_size()))
	column.add_child(status_label)
	var row: HBoxContainer = MenuUi.hbox(4)
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(row)
	join_button = MenuUi.button(JOIN_TEXT, BUTTON_WIDTH)
	join_button.pressed.connect(_on_join)
	row.add_child(join_button)
	back_button = MenuUi.button(BACK_TEXT, BUTTON_WIDTH)
	back_button.pressed.connect(_on_back)
	row.add_child(back_button)


## Resets the screen, with the name and address used last ("" = none).
func open(player_name: String, address: String) -> void:
	name_field.text = PlayerNames.typed(player_name)
	address_field.text = address
	set_joining(false)
	_show_status("", false)


func is_joining() -> bool:
	return _joining


## Turns the fields and Join off and Back into Cancel (`on`), or back.
func set_joining(on: bool) -> void:
	_joining = on
	for field: LineEdit in [name_field, address_field]:
		field.editable = not on
		field.focus_mode = FOCUS_NONE if on else FOCUS_ALL
		if on:
			field.deselect()
	join_button.disabled = on
	join_button.focus_mode = FOCUS_NONE if on else FOCUS_ALL
	back_button.text = CANCEL_TEXT if on else BACK_TEXT
	if on and back_button.is_inside_tree() and is_visible_in_tree():
		back_button.grab_focus()


## The progress of joining (GameServer.joining).
func set_progress(stage: StringName, progress: float) -> void:
	_show_status(CoopTexts.joining_text(stage, progress), false)


func clear_status() -> void:
	_show_status("", false)


## Joining failed: `text` in the warning colour, the fields as typed and usable again.
func set_error(text: String) -> void:
	set_joining(false)
	_show_status(text, true)


## The control to focus when the screen opens: the first empty field, else Join.
func focus_target() -> Control:
	if name_field.text.strip_edges().is_empty():
		return name_field
	if address_field.text.strip_edges().is_empty():
		return address_field
	return join_button


func _field(field_name: String, max_length: int) -> LineEdit:
	var field: LineEdit = LineEdit.new()
	field.name = field_name
	field.custom_minimum_size = Vector2(FIELD_WIDTH, 0)
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.max_length = max_length
	field.context_menu_enabled = false
	# Enter on something that cannot be: one types on in the field at once.
	field.keep_editing_on_text_submit = true
	field.text_submitted.connect(func(_text: String) -> void: _on_join())
	return field


func _show_status(text: String, warning: bool) -> void:
	status_label.theme_type_variation = &"LabelWarning" if warning else &""
	status_label.text = TextWrap.wrap(text, TextWrap.theme_font(), TextWrap.theme_font_size(), TEXT_WIDTH)


## Checks what needs no connection, so a missing name or address answers at once and puts
## the cursor where it is missing.
func _on_join() -> void:
	if _joining:
		return
	var player_name: String = SettingsModel.valid_name(name_field.text)
	var address: String = FriendCode.parse(address_field.text)
	if address.is_empty():
		address = SettingsModel.valid_address(address_field.text)
	if player_name.is_empty():
		_refuse(NetProtocol.REASON_NAME, name_field)
	elif address.is_empty():
		_refuse(NetProtocol.REASON_ADDRESS, address_field)
	else:
		join_requested.emit(player_name, address)


func _refuse(reason: StringName, field: LineEdit) -> void:
	_show_status(CoopTexts.reason_text(reason), true)
	if field.is_inside_tree():
		field.grab_focus()


func _on_back() -> void:
	if _joining:
		cancel_requested.emit()
	else:
		back_requested.emit()
