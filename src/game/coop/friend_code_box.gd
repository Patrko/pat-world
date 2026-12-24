class_name FriendCodeBox
extends VBoxContainer
## The friend code part of the host's "Friends" screen (SPEC 11.1): "Making your code..." with
## the time it has taken, then the code, large, with Copy code; or why there is none, with
## Try again. Shows GameServer.friend_code_status(); gone while there is nothing to say.
##
## This is the only place that shows the code. It goes to the clipboard only on a click.

signal retry_requested

const TITLE: String = "Friend code"
const COPY_TEXT: String = "Copy code"
const COPIED_TEXT: String = "Copied"
const RETRY_TEXT: String = "Try again"
const SEND_HINT: String = "Send this to your friend."
const BUTTON_WIDTH: int = 72
const COPIED_SECONDS: float = 1.2
## The code is written twice as large as other text when it then takes at most so many lines.
const MAX_LARGE_LINES: int = 3

## (text: String) -> void
var clipboard: Callable = DisplayServer.clipboard_set

var title: Label = null
var code_label: Label = null
var note_label: Label = null
var button: Button = null
var send_hint: Label = null

var _width: int = 0
var _code: String = ""
var _copied_left: float = 0.0


func _init(text_width: int) -> void:
	name = "FriendCode"
	_width = text_width
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 2)
	title = MenuUi.label(TITLE)
	add_child(title)
	code_label = MenuUi.label("", &"LabelHighlight")
	code_label.name = "Code"
	code_label.custom_minimum_size = Vector2(text_width, 0)
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(code_label)
	note_label = MenuUi.label("", &"LabelMuted")
	note_label.name = "Note"
	add_child(note_label)
	var row: HBoxContainer = MenuUi.hbox(6)
	add_child(row)
	button = MenuUi.button(COPY_TEXT, BUTTON_WIDTH)
	button.pressed.connect(_on_pressed)
	row.add_child(button)
	send_hint = MenuUi.label(SEND_HINT, &"LabelMuted")
	send_hint.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(send_hint)
	hide()


func _process(delta: float) -> void:
	if _copied_left > 0.0:
		_copied_left -= delta
		if _copied_left <= 0.0 and not _code.is_empty():
			button.text = COPY_TEXT


## Shows `status` (GameServer.friend_code_status()).
func show_status(status: Dictionary) -> void:
	var state: StringName = status.get("state", GameServer.CODE_OFF)
	visible = state != GameServer.CODE_OFF
	var code: String = status.get("code", "")
	if code != _code:
		_code = code
		_copied_left = 0.0
		_write_code()
	var note: String = ""
	if state == GameServer.CODE_MAKING:
		note = CoopTexts.code_making_text(status.get("seconds", 0.0))
	elif state == GameServer.CODE_FAILED:
		note = CoopTexts.code_problem_text(status.get("problem", &""))
	note_label.visible = not note.is_empty()
	note_label.text = TextWrap.wrap(note, TextWrap.theme_font(), TextWrap.theme_font_size(), _width)
	note_label.theme_type_variation = &"LabelWarning" if state == GameServer.CODE_FAILED else &"LabelMuted"
	code_label.visible = not code.is_empty()
	send_hint.visible = code_label.visible
	button.visible = code_label.visible or (state == GameServer.CODE_FAILED and CoopTexts.can_retry_code(status.get("problem", &"")))
	if _copied_left <= 0.0:
		button.text = COPY_TEXT if code_label.visible else RETRY_TEXT


func _write_code() -> void:
	var size: int = TextWrap.theme_font_size() * 2
	var lines: PackedStringArray = code_lines(_code, size, _width)
	if lines.size() > MAX_LARGE_LINES:
		size = TextWrap.theme_font_size()
		lines = code_lines(_code, size, _width)
	code_label.add_theme_font_size_override(&"font_size", size)
	code_label.text = "\n".join(lines)


## `code` in lines no wider than `width` px, broken after its dashes only.
static func code_lines(code: String, font_size: int, width: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var line: String = ""
	for part: String in code.replace("-", "- ").split(" ", false):
		if not line.is_empty() and TextWrap.text_width(line + part, TextWrap.theme_font(), font_size) > width:
			out.append(line)
			line = ""
		line += part
	if not line.is_empty():
		out.append(line)
	return out


func _on_pressed() -> void:
	if _code.is_empty():
		retry_requested.emit()
		return
	clipboard.call(_code)
	button.text = COPIED_TEXT
	_copied_left = COPIED_SECONDS
