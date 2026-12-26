class_name UpdateDialog
extends Control
## The window about an update over the whole main menu (SPEC 11.2), one page at a time: what
## is new (a scrolling plain text, before and after an update), the progress of the download
## with Cancel, or why it failed. A dim layer takes every click beside it. Purely visual:
## UpdateMenu calls the show_*() methods and acts on `chosen`.
##
## Keyboard: Left and Right move between the buttons, Enter presses, Up, Down, Page Up and
## Page Down scroll the text, Esc chooses the way out (CLOSE or CANCEL).

signal chosen(action: StringName)

const UPDATE: StringName = &"update"
const CLOSE: StringName = &"close"
const CANCEL: StringName = &"cancel"
const PAGE: StringName = &"page"
const NOTES_SIZE: Vector2i = Vector2i(252, 108)
## Room for the scroll bar beside the text.
const SCROLLBAR_ROOM: int = 8
const TEXT_WIDTH: int = 200
const BAR_SIZE: Vector2i = Vector2i(TEXT_WIDTH, 7)
const BUTTON_WIDTH: int = 56
const BULLET_INDENT: String = "   "

var panel: PanelContainer = null
var title_label: Label = null
var well: PanelContainer = null
var scroll: ScrollContainer = null
var notes_label: Label = null
var bar: ProgressBar = null
var text_label: Label = null
var update_button: Button = null
var page_button: Button = null
var close_button: Button = null

## What Esc chooses; &"" = nothing (the new version is being started).
var _way_out: StringName = CLOSE


func _init() -> void:
	name = "UpdateDialog"
	visible = false
	mouse_filter = MOUSE_FILTER_STOP
	set_anchors_preset(PRESET_FULL_RECT)
	var dim: ColorRect = ColorRect.new()
	dim.name = "Dim"
	dim.color = MenuUi.DIM_COLOR
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(PRESET_FULL_RECT)
	add_child(dim)
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(panel)
	var column: VBoxContainer = MenuUi.vbox(4)
	column.name = "Column"
	panel.add_child(column)
	title_label = MenuUi.label("", &"LabelTitle")
	title_label.name = "Title"
	column.add_child(title_label)
	well = PanelContainer.new()
	well.name = "NotesWell"
	well.theme_type_variation = &"InsetPanel"
	well.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(well)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(NOTES_SIZE)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	well.add_child(scroll)
	notes_label = MenuUi.label("")
	notes_label.name = "Notes"
	scroll.add_child(notes_label)
	bar = ProgressBar.new()
	bar.name = "Bar"
	bar.theme_type_variation = &"StaminaBar"
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.0
	bar.custom_minimum_size = Vector2(BAR_SIZE)
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(bar)
	text_label = MenuUi.label("")
	text_label.name = "Text"
	text_label.custom_minimum_size = Vector2(TEXT_WIDTH, 0)
	column.add_child(text_label)
	var row: HBoxContainer = MenuUi.hbox(4)
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(row)
	update_button = MenuUi.button(UpdateTexts.UPDATE_NOW, BUTTON_WIDTH)
	update_button.name = "Update"
	update_button.pressed.connect(chosen.emit.bind(UPDATE))
	row.add_child(update_button)
	page_button = MenuUi.button(UpdateTexts.OPEN_PAGE, BUTTON_WIDTH)
	page_button.name = "Page"
	page_button.pressed.connect(chosen.emit.bind(PAGE))
	row.add_child(page_button)
	close_button = MenuUi.button(UpdateTexts.CLOSE, BUTTON_WIDTH)
	close_button.name = "Close"
	close_button.pressed.connect(_leave)
	row.add_child(close_button)


## What is new in an update that is ready.
func show_notes(version: String, notes: String) -> void:
	_show_notes_page(UpdateTexts.whats_new_title(version), notes)
	_set_buttons(UpdateTexts.UPDATE_NOW, false, UpdateTexts.CLOSE, CLOSE)
	_open(update_button)


## What came with the version that is running, and those before it.
func show_about(version: String, notes: String) -> void:
	_show_notes_page(UpdateTexts.whats_new_title(version), notes)
	_set_buttons("", false, UpdateTexts.CLOSE, CLOSE)
	_open(close_button)


## The first start after an update.
func show_updated(version: String, notes: String) -> void:
	_show_notes_page(UpdateTexts.updated(version), notes)
	_set_buttons("", false, UpdateTexts.OK_TEXT, CLOSE)
	_open(close_button)


## The download of `version`; set_progress() moves it.
func show_progress(version: String) -> void:
	title_label.text = UpdateTexts.updating(version)
	_show_parts(false, true)
	set_progress(0.0, UpdateTexts.CONNECTING)
	_set_buttons("", false, UpdateTexts.CANCEL, CANCEL)
	_open(close_button)


## `share` 0..1 of the bar, and the line under it. `can_cancel` false: too late to stop.
func set_progress(share: float, text: String, can_cancel: bool = true) -> void:
	bar.value = clampf(share, 0.0, 1.0)
	text_label.text = text
	close_button.disabled = not can_cancel
	_way_out = CANCEL if can_cancel else &""


## Why it failed; `with_page` adds the button to the download page.
func show_failure(text: String, with_page: bool) -> void:
	title_label.text = UpdateTexts.FAILED_TITLE
	_show_parts(false, false)
	text_label.text = TextWrap.wrap(text, TextWrap.theme_font(), TextWrap.theme_font_size(), TEXT_WIDTH)
	_set_buttons(UpdateTexts.TRY_AGAIN, with_page, UpdateTexts.CLOSE, CLOSE)
	_open(page_button if with_page else update_button)


## `notes` broken into lines no wider than `width`, the lines of a bullet indented, without
## the characters the font cannot draw.
static func notes_text(notes: String, width: int) -> String:
	var font: Font = TextWrap.theme_font()
	var font_size: int = TextWrap.theme_font_size()
	var drawable: String = ""
	for i: int in notes.length():
		var code: int = notes.unicode_at(i)
		if code == 0x0a or font.has_char(code):
			drawable += notes[i]
	if drawable.strip_edges().is_empty():
		drawable = UpdateTexts.NO_NOTES
	var out: PackedStringArray = PackedStringArray()
	for paragraph: String in drawable.split("\n"):
		var bullet: bool = paragraph.begins_with(ReleaseNotes.BULLET)
		var room: int = width - (TextWrap.text_width(BULLET_INDENT, font, font_size) if bullet else 0)
		var lines: PackedStringArray = TextWrap.lines(paragraph, font, font_size, room)
		for i: int in lines.size():
			out.append(BULLET_INDENT + lines[i] if bullet and i > 0 else lines[i])
	return "\n".join(out)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()
	elif well.visible and _scroll_by(event):
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible:
		_layout()


func _scroll_by(event: InputEvent) -> bool:
	var line: int = roundi(TextWrap.theme_font().get_height(TextWrap.theme_font_size()))
	var by: int = 0
	if event.is_action_pressed(&"ui_down", true):
		by = line * 2
	elif event.is_action_pressed(&"ui_up", true):
		by = -line * 2
	elif event.is_action_pressed(&"ui_page_down", true):
		by = NOTES_SIZE.y - line
	elif event.is_action_pressed(&"ui_page_up", true):
		by = line - NOTES_SIZE.y
	scroll.scroll_vertical += by
	return by != 0


func _leave() -> void:
	if not _way_out.is_empty():
		chosen.emit(_way_out)


func _show_notes_page(title: String, notes: String) -> void:
	title_label.text = title
	_show_parts(true, false)
	notes_label.text = notes_text(notes, NOTES_SIZE.x - SCROLLBAR_ROOM)
	scroll.scroll_vertical = 0


func _show_parts(with_notes: bool, with_bar: bool) -> void:
	well.visible = with_notes
	bar.visible = with_bar
	text_label.visible = not with_notes


func _set_buttons(update_text: String, with_page: bool, close_text: String, way_out: StringName) -> void:
	update_button.visible = not update_text.is_empty()
	update_button.text = update_text
	page_button.visible = with_page
	close_button.text = close_text
	close_button.disabled = false
	_way_out = way_out


func _open(focus: Button) -> void:
	show()
	_layout()
	if focus.is_inside_tree():
		focus.grab_focus()


func _layout() -> void:
	MenuUi.place(panel, MenuUi.screen_of(self))
