class_name BuildMenuPanel
extends GamePanel
## The build menu (SPEC 11.5, 9): a row of tabs with picture and name, below it the pieces of
## the open tab in a grid on the left and the picked piece on the right: name, one sentence, a
## large picture, its price with have/need (red when missing) and what else it needs. What
## cannot be paid is dimmed but can be picked all the same: build mode says what is missing.
##
## Mouse: a tab opens on click, a piece is picked when the mouse moves over it and chosen
## with a click, the wheel over the panel steps through the tabs. Keys (the PanelManager
## passes them on, handle_key()): `skill_1` / `interact` (Q / E) step the tabs, the move keys
## the pick, Enter or `attack` on the keyboard chooses. The model remembers tab and piece.
##
## bind() draws only what changed, so it can run every tick. View only: it asks to build with
## piece_chosen, never with a command.

signal piece_chosen(id: StringName)

const ROWS: int = 5
const CELL_GAP: int = 1
const COLUMN_GAP: int = 6
const ROW_GAP: int = 3
const DETAILS_WIDTH: int = 218
const COST_WIDTH: int = 114
const HINT: String = "{skill_1} {interact}: tabs    Arrows: pick    Enter: build    {build_menu}: close"
const TAB_ICONS_PNG: String = "res://assets/placeholder/ui/build_tabs.png"
const TAB_ICONS_JSON: String = "res://assets/placeholder/ui/build_tabs.json"
const MOVES: Dictionary[StringName, Vector2i] = {
	&"move_left": Vector2i.LEFT, &"move_right": Vector2i.RIGHT, &"move_up": Vector2i.UP, &"move_down": Vector2i.DOWN,
}

static var _tab_icons: UiAssets.IconAtlas = null

var model: BuildMenuModel = BuildMenuModel.new()
var tab_buttons: Dictionary[StringName, Button] = {}
var cells: Array[BuildCell] = []
var name_label: Label = null
var about_label: Label = null
var picture: PiecePicture = null
var costs_box: VBoxContainer = null
var notes_box: VBoxContainer = null

var _state: GameState = null
var _shown_tab: StringName = &""
var _shown_cells: Array[Dictionary] = []
var _shown_details: Dictionary = {}
var _first_row: int = 0


func _init() -> void:
	name = "BuildMenuPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", ROW_GAP)
	add_child(column)
	column.add_child(_build_tabs())
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", COLUMN_GAP)
	column.add_child(body)
	body.add_child(_build_grid())
	body.add_child(_build_details())
	var hint: KeyLabel = KeyLabel.new(HINT, &"LabelMuted")
	hint.name = "Hint"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)


func _build_tabs() -> Control:
	var bar: HBoxContainer = HBoxContainer.new()
	bar.name = "Tabs"
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.add_theme_constant_override(&"separation", 1)
	for tab: StringName in BuildMenuModel.tabs():
		var button: Button = Button.new()
		button.name = String(tab).capitalize()
		button.theme_type_variation = &"TabButton"
		button.toggle_mode = true
		button.focus_mode = FOCUS_NONE
		button.text = BuildTexts.tab_name(tab)
		button.icon = tab_icon(tab)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.add_theme_constant_override(&"h_separation", 3)
		button.pressed.connect(open_tab.bind(tab))
		bar.add_child(button)
		tab_buttons[tab] = button
	return bar


func _build_grid() -> Control:
	var well: PanelContainer = PanelContainer.new()
	well.name = "GridWell"
	well.theme_type_variation = &"InsetPanel"
	well.mouse_filter = MOUSE_FILTER_IGNORE
	var grid: GridContainer = GridContainer.new()
	grid.name = "Grid"
	grid.columns = BuildMenuModel.COLUMNS
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override(&"h_separation", CELL_GAP)
	grid.add_theme_constant_override(&"v_separation", CELL_GAP)
	well.add_child(grid)
	for i: int in ROWS * BuildMenuModel.COLUMNS:
		var cell: BuildCell = BuildCell.new()
		cell.name = "Cell%d" % i
		cell.pointed.connect(_on_cell_pointed.bind(cell))
		cell.chosen.connect(_on_cell_chosen.bind(cell))
		grid.add_child(cell)
		cells.append(cell)
	return well


func _build_details() -> Control:
	var details: VBoxContainer = VBoxContainer.new()
	details.name = "Details"
	details.custom_minimum_size = Vector2(DETAILS_WIDTH, 0)
	details.mouse_filter = MOUSE_FILTER_IGNORE
	details.add_theme_constant_override(&"separation", 2)
	name_label = _label("", &"LabelTitle")
	details.add_child(name_label)
	about_label = _label("")
	about_label.custom_minimum_size = Vector2(0, 20)
	about_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	details.add_child(about_label)
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "PictureAndCost"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", COLUMN_GAP)
	details.add_child(row)
	var frame: PanelContainer = PanelContainer.new()
	frame.name = "PictureWell"
	frame.theme_type_variation = &"InsetPanel"
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = SIZE_SHRINK_BEGIN
	picture = PiecePicture.new()
	frame.add_child(picture)
	row.add_child(frame)
	var side: VBoxContainer = VBoxContainer.new()
	side.name = "Side"
	side.mouse_filter = MOUSE_FILTER_IGNORE
	side.size_flags_horizontal = SIZE_EXPAND_FILL
	side.add_theme_constant_override(&"separation", 1)
	row.add_child(side)
	costs_box = VBoxContainer.new()
	costs_box.name = "Costs"
	costs_box.mouse_filter = MOUSE_FILTER_IGNORE
	costs_box.add_theme_constant_override(&"separation", 1)
	side.add_child(costs_box)
	notes_box = VBoxContainer.new()
	notes_box.name = "Notes"
	notes_box.mouse_filter = MOUSE_FILTER_IGNORE
	notes_box.add_theme_constant_override(&"separation", 1)
	details.add_child(notes_box)
	return details


## The 12x12 picture of tab `tab`.
static func tab_icon(tab: StringName) -> Texture2D:
	if _tab_icons == null:
		_tab_icons = UiAssets.IconAtlas.new(TAB_ICONS_PNG, TAB_ICONS_JSON)
	return _tab_icons.icon(tab, "build tab")


func bind(state: GameState) -> void:
	_state = state
	model.refresh(state, player_id)
	if model.tab != _shown_tab:
		_shown_tab = model.tab
		_first_row = 0
		_shown_cells = []
		for tab: StringName in tab_buttons:
			tab_buttons[tab].set_pressed_no_signal(tab == model.tab)
	_show_cells(model.cells())
	var details: Dictionary = model.details(state, player_id)
	if details != _shown_details:
		_shown_details = details
		_show_details(details)


## The piece picked now.
func selected() -> StringName:
	return model.selected()


func open_tab(tab: StringName) -> void:
	model.open_tab(tab)
	bind(_state)


func select(id: StringName) -> void:
	if model.select(id):
		bind(_state)


## One key while the menu is open; true when it did something here.
func handle_key(event: InputEvent) -> bool:
	if event is InputEventMouse:
		return _handle_wheel(event as InputEventMouseButton)
	if event.is_action_pressed(&"skill_1") or event.is_action_pressed(&"interact"):
		model.step_tab(-1 if event.is_action_pressed(&"skill_1") else 1)
		bind(_state)
		return true
	for action: StringName in MOVES:
		if event.is_action_pressed(action, true):
			model.move(MOVES[action])
			bind(_state)
			return true
	if event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"attack"):
		choose(selected())
		return true
	return false


func _handle_wheel(button: InputEventMouseButton) -> bool:
	if button == null or not button.pressed:
		return false
	if button.button_index == MOUSE_BUTTON_WHEEL_UP or button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		model.step_tab(-1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		bind(_state)
		return true
	return false


func choose(id: StringName) -> void:
	if not id.is_empty():
		select(id)
		piece_chosen.emit(id)


func _show_cells(list: Array[Dictionary]) -> void:
	var index: int = maxi(model.index_of(model.selected()), 0)
	@warning_ignore("integer_division")
	var row: int = index / BuildMenuModel.COLUMNS
	var first: int = clampi(_first_row, row - ROWS + 1, row)
	if list != _shown_cells or first != _first_row:
		_shown_cells = list
		_first_row = first
		for i: int in cells.size():
			var at: int = i + _first_row * BuildMenuModel.COLUMNS
			cells[i].show_cell(list[at] if at < list.size() else {})
	for cell: BuildCell in cells:
		cell.is_picked = not cell.structure_id.is_empty() and cell.structure_id == model.selected()


func _show_details(details: Dictionary) -> void:
	for box: VBoxContainer in [costs_box, notes_box]:
		for child: Node in box.get_children():
			box.remove_child(child)
			child.queue_free()
	name_label.text = str(details.get("name", ""))
	about_label.text = TextWrap.wrap(str(details.get("about", "")), TextWrap.theme_font(), TextWrap.theme_font_size(),
			DETAILS_WIDTH)
	picture.show_piece(SerialUtil.to_string_name(details.get("id", &"")))
	var costs: Array = details.get("costs", [])
	for cost: Dictionary in costs:
		costs_box.add_child(cost_row(cost))
	var notes: Array = details.get("notes", [])
	for note: Dictionary in notes:
		notes_box.add_child(_label(str(note["text"]), &"LabelWarning" if note["warn"] else &"LabelMuted"))


## One material of a price: icon, name and have/need, red when it is not enough.
static func cost_row(cost: Dictionary) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 3)
	var icon: TextureRect = TextureRect.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(16, 16)
	icon.texture = UiAssets.item_icon(SerialUtil.to_string_name(cost["icon"]))
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var title: Label = _label(str(cost["name"]))
	title.name = "Name"
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(title)
	var count: Label = _label(CraftingModel.count_text(SerialUtil.to_int(cost["have"], 0), SerialUtil.to_int(cost["need"], 0)),
			&"LabelWarning" if cost["missing"] else &"")
	count.name = "Count"
	count.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(count)
	return row


func _on_cell_pointed(cell: BuildCell) -> void:
	if cell.structure_id != selected():
		select(cell.structure_id)


func _on_cell_chosen(cell: BuildCell) -> void:
	choose(cell.structure_id)
