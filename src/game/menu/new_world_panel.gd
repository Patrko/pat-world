class_name NewWorldPanel
extends PanelContainer
## New World screen (task 21, SPEC 4.13): a name field (pre-filled with the unique
## default "World N", selected so typing replaces it) and an optional seed field (empty
## = the random seed rolled when the screen opened), the seed that will be used in a
## muted line under the fields, the difficulty (a button that goes to the next one, SPEC 11.7,
## with a muted line about it), why Create is off (NewWorldModel.name_error(), warning
## colour), then Create and Back. Enter in a field presses Create. Reports
## create_requested(name, seed, difficulty) / back_requested; the main menu starts the game.
## set_error() shows a failure (the first save of the world) in the warning line.

signal create_requested(world_name: String, world_seed: int, difficulty: StringName)
signal back_requested

const TITLE: String = "New World"
const NAME_LABEL: String = "Name"
const SEED_LABEL: String = "Seed"
const DIFFICULTY_LABEL: String = "Difficulty"
const SEED_PLACEHOLDER: String = "Random"
const FIELD_WIDTH: int = 150
const LABEL_WIDTH: int = 42
const TEXT_WIDTH: int = FIELD_WIDTH + LABEL_WIDTH + 4
const BUTTON_WIDTH: int = 56
const MAX_SEED_LENGTH: int = 24

var name_field: LineEdit = null
var seed_field: LineEdit = null
var seed_label: Label = null
var difficulty_button: Button = null
var difficulty_label: Label = null
var error_label: Label = null
var create_button: Button = null
var back_button: Button = null

var _difficulty: StringName = Difficulty.NORMAL
var _worlds: Array[Dictionary] = []
var _random_seed: int = 1
var _error: String = ""


func _init() -> void:
	name = "NewWorldPanel"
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
	name_field = _field("Name", NewWorldModel.MAX_NAME_LENGTH, "")
	seed_field = _field("Seed", MAX_SEED_LENGTH, SEED_PLACEHOLDER)
	for pair: Array in [[NAME_LABEL, name_field], [SEED_LABEL, seed_field]]:
		var caption: Label = MenuUi.label(str(pair[0]))
		caption.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
		caption.size_flags_vertical = SIZE_SHRINK_CENTER
		grid.add_child(caption)
		grid.add_child(pair[1] as LineEdit)
	seed_label = MenuUi.label("", &"LabelMuted")
	seed_label.name = "SeedText"
	column.add_child(seed_label)
	var difficulty_row: HBoxContainer = MenuUi.hbox(4)
	difficulty_row.name = "DifficultyRow"
	column.add_child(difficulty_row)
	var difficulty_caption: Label = MenuUi.label(DIFFICULTY_LABEL)
	difficulty_caption.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	difficulty_caption.size_flags_vertical = SIZE_SHRINK_CENTER
	difficulty_row.add_child(difficulty_caption)
	difficulty_button = MenuUi.button("", BUTTON_WIDTH)
	difficulty_button.name = "Difficulty"
	difficulty_button.pressed.connect(_on_difficulty)
	difficulty_row.add_child(difficulty_button)
	difficulty_label = MenuUi.label("", &"LabelMuted")
	difficulty_label.name = "DifficultyText"
	column.add_child(difficulty_label)
	error_label = MenuUi.label("", &"LabelWarning")
	error_label.name = "Error"
	error_label.custom_minimum_size = Vector2(TEXT_WIDTH, 0)
	column.add_child(error_label)
	var row: HBoxContainer = MenuUi.hbox(4)
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(row)
	create_button = MenuUi.button("Create", BUTTON_WIDTH)
	create_button.pressed.connect(_on_create)
	row.add_child(create_button)
	back_button = MenuUi.button("Back", BUTTON_WIDTH)
	back_button.pressed.connect(_on_back)
	row.add_child(back_button)


## Resets the screen for `worlds` (SaveStore.list_worlds()) with `random_seed` for an
## empty seed field.
func open(worlds: Array[Dictionary], random_seed: int) -> void:
	_worlds = worlds
	_random_seed = random_seed
	_error = ""
	name_field.text = NewWorldModel.default_name(worlds)
	seed_field.text = ""
	_difficulty = Difficulty.NORMAL
	_refresh()


## Focuses the name field with its text selected.
func focus_name() -> void:
	if not name_field.is_inside_tree():
		return
	name_field.grab_focus()
	name_field.select_all()
	name_field.caret_column = name_field.text.length()


func world_name() -> String:
	return name_field.text.strip_edges()


## The seed Create uses (NewWorldModel.parse_seed()).
func world_seed() -> int:
	return NewWorldModel.parse_seed(seed_field.text, _random_seed)


## The chosen difficulty (Difficulty.IDS).
func difficulty() -> StringName:
	return _difficulty


## Why Create is off ("" = it is on).
func blocked_reason() -> String:
	return NewWorldModel.name_error(name_field.text, _worlds)


## Shows `text` (a failure) in the warning line until a field changes.
func set_error(text: String) -> void:
	_error = text
	_refresh()


func _field(field_name: String, max_length: int, placeholder: String) -> LineEdit:
	var field: LineEdit = LineEdit.new()
	field.name = field_name
	field.custom_minimum_size = Vector2(FIELD_WIDTH, 0)
	field.max_length = max_length
	field.placeholder_text = placeholder
	field.text_changed.connect(_on_text_changed)
	field.text_submitted.connect(_on_submitted)
	return field


func _refresh() -> void:
	var random: bool = seed_field.text.strip_edges().is_empty()
	seed_label.text = NewWorldModel.seed_text(world_seed(), random)
	difficulty_button.text = Difficulty.title(_difficulty)
	difficulty_label.text = Difficulty.text(_difficulty)
	var reason: String = blocked_reason()
	error_label.text = TextWrap.wrap(_error if not _error.is_empty() else reason, TextWrap.theme_font(),
			TextWrap.theme_font_size(), TEXT_WIDTH)
	error_label.visible = not error_label.text.is_empty()
	create_button.disabled = not reason.is_empty()


func _on_text_changed(_text: String) -> void:
	_error = ""
	_refresh()


func _on_difficulty() -> void:
	_difficulty = Difficulty.next(_difficulty)
	_refresh()


func _on_submitted(_text: String) -> void:
	_on_create()


func _on_create() -> void:
	if not blocked_reason().is_empty():
		return
	create_requested.emit(world_name(), world_seed(), difficulty())


func _on_back() -> void:
	back_requested.emit()
