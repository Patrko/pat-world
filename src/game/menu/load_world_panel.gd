class_name LoadWorldPanel
extends PanelContainer
## Load World screen (task 21, SPEC 4.12, 4.13): the saved worlds (WorldListModel rows,
## newest first) as WorldRows in a scrolling list well, one selected at a time; Load
## (off for a broken save or no selection), Delete (asks first: the main menu's
## ConfirmDialog) and Back; a warning line for a failed load. With no world the list
## says so. Double-clicking a loadable row loads it. Reports load_requested(slug),
## delete_requested(slug, name) and back_requested; the main menu acts on them.

signal load_requested(slug: String)
signal delete_requested(slug: String, world_name: String)
signal back_requested

const TITLE: String = "Load World"
const EMPTY_TEXT: String = "No saved worlds yet"
const LIST_SIZE: Vector2i = Vector2i(252, 112)
## Room the vertical scroll bar takes beside the rows.
const SCROLLBAR_ROOM: int = 6
const BUTTON_WIDTH: int = 56

var scroll: ScrollContainer = null
var list_box: VBoxContainer = null
var empty_label: Label = null
var error_label: Label = null
var load_button: Button = null
var delete_button: Button = null
var back_button: Button = null
var rows: Array[WorldRow] = []
## Slug of the selected row ("" = none).
var selected_slug: String = ""

var _group: ButtonGroup = ButtonGroup.new()


func _init() -> void:
	name = "LoadWorldPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = MenuUi.vbox(3)
	column.name = "Column"
	add_child(column)
	column.add_child(MenuUi.label(TITLE, &"LabelTitle"))
	var well: PanelContainer = PanelContainer.new()
	well.name = "ListWell"
	well.theme_type_variation = &"InsetPanel"
	well.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(well)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(LIST_SIZE)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	well.add_child(scroll)
	list_box = MenuUi.vbox(1)
	list_box.name = "Rows"
	list_box.mouse_filter = MOUSE_FILTER_PASS
	scroll.add_child(list_box)
	empty_label = MenuUi.label(EMPTY_TEXT, &"LabelMuted")
	empty_label.name = "Empty"
	list_box.add_child(empty_label)
	error_label = MenuUi.label("", &"LabelWarning")
	error_label.name = "Error"
	error_label.visible = false
	column.add_child(error_label)
	var buttons: HBoxContainer = MenuUi.hbox(4)
	buttons.name = "Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(buttons)
	load_button = MenuUi.button("Load", BUTTON_WIDTH)
	load_button.pressed.connect(_on_load)
	buttons.add_child(load_button)
	delete_button = MenuUi.button("Delete", BUTTON_WIDTH)
	delete_button.pressed.connect(_on_delete)
	buttons.add_child(delete_button)
	back_button = MenuUi.button("Back", BUTTON_WIDTH)
	back_button.pressed.connect(_on_back)
	buttons.add_child(back_button)


## Shows `row_list` (WorldListModel.rows()); keeps the selection when its world is still
## listed, else selects the first loadable world (else the first one).
func set_rows(row_list: Array[Dictionary]) -> void:
	for old: WorldRow in rows:
		list_box.remove_child(old)
		old.queue_free()
	rows.clear()
	var width: int = LIST_SIZE.x - SCROLLBAR_ROOM
	for r: Dictionary in row_list:
		var row: WorldRow = WorldRow.new()
		row.button_group = _group
		row.set_row(r, width)
		row.pressed.connect(_on_row_pressed.bind(row))
		row.gui_input.connect(_on_row_input.bind(row))
		list_box.add_child(row)
		rows.append(row)
	empty_label.visible = rows.is_empty()
	var keep: String = selected_slug if row_button(selected_slug) != null else ""
	if keep.is_empty():
		var first: Dictionary = WorldListModel.continue_row(row_list)
		keep = str(first.get("slug", "")) if not first.is_empty() else (rows[0].slug() if not rows.is_empty() else "")
	select(keep)


## Selects the row of world `slug` ("" = none) and updates the buttons.
func select(slug: String) -> void:
	selected_slug = slug if row_button(slug) != null else ""
	for row: WorldRow in rows:
		row.set_pressed_no_signal(row.slug() == selected_slug)
	var row: WorldRow = row_button(selected_slug)
	load_button.disabled = row == null or row.is_broken()
	delete_button.disabled = row == null
	if row != null:
		scroll.ensure_control_visible(row)


## The row of world `slug`, or null.
func row_button(slug: String) -> WorldRow:
	if slug.is_empty():
		return null
	for row: WorldRow in rows:
		if row.slug() == slug:
			return row
	return null


## Shows `text` (a failed load) in the warning line, wrapped to the list width.
func set_error(text: String) -> void:
	error_label.text = TextWrap.wrap(text, TextWrap.theme_font(), TextWrap.theme_font_size(), LIST_SIZE.x)
	error_label.visible = not text.is_empty()


## The control to focus when the screen opens.
func focus_target() -> Control:
	var row: WorldRow = row_button(selected_slug)
	return row if row != null else back_button


func _on_row_pressed(row: WorldRow) -> void:
	select(row.slug())


func _on_row_input(event: InputEvent, row: WorldRow) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.double_click and click.button_index == MOUSE_BUTTON_LEFT and not row.is_broken():
		select(row.slug())
		load_requested.emit(row.slug())


func _on_load() -> void:
	var row: WorldRow = row_button(selected_slug)
	if row != null and not row.is_broken():
		load_requested.emit(row.slug())


func _on_delete() -> void:
	var row: WorldRow = row_button(selected_slug)
	if row != null:
		delete_requested.emit(row.slug(), str(row.row["name"]))


func _on_back() -> void:
	back_requested.emit()
