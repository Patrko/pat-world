class_name CraftingPanel
extends GamePanel
## Crafting panel (task 10, SPEC 4.6): the recipe list on the left, the selected
## recipe on the right. View only: shows CraftingModel results and asks for a
## CraftCommand (command_requested) when a Craft button is pressed.
##
## List (an ItemList in an InsetPanel, scrolling): CraftingModel.groups(): a heading per
## station (highlight color when the station is in range, muted when not; not
## selectable), then its recipes as output icon + name, muted when they cannot be
## crafted now. The selected row uses the theme's list selection.
## Details: output slot (with the output count) + name (highlight) and category
## (muted); one row per input: icon, name and have/need (health red when short); the
## station line (muted when the station is not in range); Craft x1 / Craft x5 buttons,
## disabled when Crafting.check() fails, with the reason in muted text below.
## bind() rebuilds the list only when the groups changed and the details only when
## they changed, so it can run every tick (inventory changes, walking in/out of a
## station's range, stations placed or removed). Mouse only: the list and buttons take
## no keyboard focus (the arrow keys keep moving the player).

const TITLE: String = "Crafting"
const LIST_SIZE: Vector2i = Vector2i(118, 156)
const DETAILS_WIDTH: int = 128
const COLUMN_GAP: int = 6
const ROW_GAP: int = 2
const ICON_SIZE: int = 16
## SPEC 9.3 palette: text CREAM, highlight GOLD, muted UI_MUTED (list rows and headings).
const TEXT_COLOR: Color = Color("fff6e0")
const HIGHLIGHT_COLOR: Color = Color("ffd23f")
const MUTED_COLOR: Color = Color("b8a8e8")

var list: ItemList = null
var output_slot: ItemSlot = null
var name_label: Label = null
var category_label: Label = null
var inputs_box: VBoxContainer = null
var station_label: Label = null
var buttons: Array[Button] = []
var reason_label: Label = null

## Recipe shown in the details (&"" = none).
var selected: StringName = &""

var _state: GameState = null
var _groups: Array[Dictionary] = []
var _details: Dictionary = {}
## List row -> recipe id (&"" for headings).
var _row_ids: Array[StringName] = []
## List row -> the recipe cannot be crafted now (false for headings).
var _row_muted: Array[bool] = []


func _init() -> void:
	name = "CraftingPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", ROW_GAP)
	add_child(column)
	column.add_child(_label(TITLE, &"LabelTitle"))
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", COLUMN_GAP)
	column.add_child(body)
	body.add_child(_build_list())
	body.add_child(_build_details())


func _build_list() -> Control:
	var well: PanelContainer = PanelContainer.new()
	well.name = "ListWell"
	well.theme_type_variation = &"InsetPanel"
	well.mouse_filter = MOUSE_FILTER_IGNORE
	list = ItemList.new()
	list.name = "Recipes"
	list.custom_minimum_size = Vector2(LIST_SIZE)
	list.fixed_icon_size = Vector2i(ICON_SIZE, ICON_SIZE)
	list.select_mode = ItemList.SELECT_SINGLE
	list.focus_mode = FOCUS_NONE
	list.item_selected.connect(_on_item_selected)
	well.add_child(list)
	return well


func _build_details() -> Control:
	var details: VBoxContainer = VBoxContainer.new()
	details.name = "Details"
	details.custom_minimum_size = Vector2(DETAILS_WIDTH, 0)
	details.mouse_filter = MOUSE_FILTER_IGNORE
	details.add_theme_constant_override(&"separation", ROW_GAP)
	var header: HBoxContainer = HBoxContainer.new()
	header.name = "Header"
	header.mouse_filter = MOUSE_FILTER_IGNORE
	header.add_theme_constant_override(&"separation", 4)
	details.add_child(header)
	output_slot = PanelSlot.ITEM_SLOT_SCENE.instantiate() as ItemSlot
	output_slot.name = "Output"
	output_slot.mouse_filter = MOUSE_FILTER_IGNORE
	header.add_child(output_slot)
	var names: VBoxContainer = VBoxContainer.new()
	names.name = "Names"
	names.mouse_filter = MOUSE_FILTER_IGNORE
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	names.add_theme_constant_override(&"separation", 0)
	header.add_child(names)
	name_label = _fitted_label(&"LabelHighlight")
	names.add_child(name_label)
	category_label = _fitted_label(&"LabelMuted")
	names.add_child(category_label)
	inputs_box = VBoxContainer.new()
	inputs_box.name = "Inputs"
	inputs_box.mouse_filter = MOUSE_FILTER_IGNORE
	inputs_box.add_theme_constant_override(&"separation", 1)
	details.add_child(inputs_box)
	station_label = _fitted_label(&"")
	details.add_child(station_label)
	var spacer: Control = Control.new()
	spacer.name = "Spacer"
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	details.add_child(spacer)
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Buttons"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 2)
	details.add_child(row)
	for times: int in CraftingModel.TIMES:
		var button: Button = Button.new()
		button.name = "Craft%d" % times
		button.text = "Craft x%d" % times
		button.focus_mode = FOCUS_NONE
		button.pressed.connect(_on_craft_pressed.bind(times))
		row.add_child(button)
		buttons.append(button)
	reason_label = _fitted_label(&"LabelMuted")
	details.add_child(reason_label)
	return details


func bind(state: GameState) -> void:
	_state = state
	var groups: Array[Dictionary] = [] if state == null else CraftingModel.groups(state, player_id)
	if groups != _groups:
		_groups = groups
		_rebuild_list()
	select(CraftingModel.selection(_groups, selected))


## Selects recipe `recipe_id` (list row, scrolled into view, and details).
func select(recipe_id: StringName) -> void:
	selected = recipe_id
	var row: int = _row_ids.find(recipe_id) if not recipe_id.is_empty() else -1
	if row >= 0 and not list.is_selected(row):
		list.select(row)
		_scroll_into_view(row)
	elif row < 0:
		list.deselect_all()
	_apply_row_colors()
	var details: Dictionary = {} if _state == null else CraftingModel.details(_state, player_id, selected)
	if details != _details:
		_details = details
		_show_details()


## The details model shown (CraftingModel.details()).
func details() -> Dictionary:
	return _details


func _rebuild_list() -> void:
	var scroll: float = list.get_v_scroll_bar().value
	list.clear()
	_row_ids.clear()
	_row_muted.clear()
	for group: Dictionary in _groups:
		var heading: int = list.add_item(str(group["title"]), null, false)
		list.set_item_custom_fg_color(heading, HIGHLIGHT_COLOR if group["in_range"] else MUTED_COLOR)
		list.set_item_tooltip_enabled(heading, false)
		_row_ids.append(&"")
		_row_muted.append(false)
		var recipes: Array = group["recipes"]
		for recipe: Dictionary in recipes:
			var icon: Texture2D = UiAssets.item_icon(SerialUtil.to_string_name(recipe["icon"]))
			var row: int = list.add_item(str(recipe["name"]), icon)
			list.set_item_tooltip_enabled(row, false)
			_row_ids.append(SerialUtil.to_string_name(recipe["recipe_id"]))
			_row_muted.append(not recipe["craftable"])
	list.force_update_list_size()
	list.get_v_scroll_bar().value = scroll


## Recipe rows: the selected one in the highlight color, the others muted when they
## cannot be crafted, else the text color. (A row's custom color replaces the theme's
## selected color, so the selected row sets it too.)
func _apply_row_colors() -> void:
	for row: int in _row_ids.size():
		if _row_ids[row].is_empty():
			continue
		var color: Color = TEXT_COLOR
		if _row_ids[row] == selected:
			color = HIGHLIGHT_COLOR
		elif _row_muted[row]:
			color = MUTED_COLOR
		list.set_item_custom_fg_color(row, color)


## Scrolls the list so `row` is fully visible when it is not: its group heading at the
## top when both fit, else the row itself (rows start at the top edge, never cut).
func _scroll_into_view(row: int) -> void:
	list.force_update_list_size()
	var bar: VScrollBar = list.get_v_scroll_bar()
	var view: float = list.size.y if list.size.y > 0.0 else float(LIST_SIZE.y)
	var rect: Rect2 = list.get_item_rect(row)
	if rect.position.y >= bar.value and rect.end.y <= bar.value + view:
		return
	var heading: int = row
	while heading > 0 and not _row_ids[heading].is_empty():
		heading -= 1
	var top: float = list.get_item_rect(heading).position.y
	if rect.end.y - top > view:
		top = rect.position.y
	bar.value = top


func _show_details() -> void:
	for child: Node in inputs_box.get_children():
		inputs_box.remove_child(child)
		child.queue_free()
	if _details.is_empty():
		output_slot.clear()
		for label: Label in [name_label, category_label, station_label, reason_label]:
			label.text = ""
		for button: Button in buttons:
			button.disabled = true
		return
	output_slot.set_item(SerialUtil.to_string_name(_details["icon"]), SerialUtil.to_int(_details["count"], 1))
	name_label.text = str(_details["name"])
	category_label.text = str(_details["category"])
	var inputs: Array = _details["inputs"]
	for input: Dictionary in inputs:
		inputs_box.add_child(_input_row(input))
	station_label.text = str(_details["station_text"])
	station_label.theme_type_variation = &"" if _details["station_in_range"] else &"LabelMuted"
	var states: Array = _details["buttons"]
	for i: int in mini(states.size(), buttons.size()):
		var button_state: Dictionary = states[i]
		buttons[i].disabled = not button_state["enabled"]
		buttons[i].tooltip_text = str(button_state["reason"])
	reason_label.text = str(_details["reason"])


func _input_row(input: Dictionary) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Input_%s" % input["item_id"]
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 3)
	var icon: TextureRect = TextureRect.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon.texture = UiAssets.item_icon(SerialUtil.to_string_name(input["icon"]))
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var item_name: Label = _fitted_label(&"")
	item_name.text = str(input["name"])
	item_name.size_flags_horizontal = SIZE_EXPAND_FILL
	item_name.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(item_name)
	var count: Label = _label(CraftingModel.count_text(SerialUtil.to_int(input["have"], 0), SerialUtil.to_int(input["need"], 0)),
			&"LabelWarning" if input["missing"] else &"")
	count.name = "Count"
	count.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(count)
	return row


## A label that cuts overlong text instead of widening the panel (the pixel font has
## no ellipsis glyph).
func _fitted_label(variation: StringName) -> Label:
	var label: Label = _label("", variation)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	return label


func _on_item_selected(row: int) -> void:
	if row < 0 or row >= _row_ids.size() or _row_ids[row].is_empty():
		select(selected)
		return
	select(_row_ids[row])


func _on_craft_pressed(times: int) -> void:
	if selected.is_empty():
		return
	var cmd: CraftCommand = CraftCommand.new(selected, times)
	cmd.player_id = player_id
	command_requested.emit(cmd)
