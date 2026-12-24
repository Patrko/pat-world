class_name DialogueBox
extends GamePanel
## Dialogue box (task 19a, SPEC 4.11): the conversation of the local player with an
## NPC. View only: shows DialogueModel.view() and asks for a DialogueChoiceCommand
## (command_requested) when a choice is picked; PanelManager opens and closes it.
##
## Layout (WIDTH px wide; PanelManager puts it at the bottom of the screen, over the
## HUD hotbar, whose number keys pick choices while it is open): the speaker's
## portrait on the left (PORTRAIT_REGION of the NPC sheet's down-facing idle frame at
## 2x in a slot frame), then the speaker's name in the highlight colour, the text
## (word-wrapped to TEXT_WIDTH, TextWrap) and the offered choices as a numbered list
## ("1." muted, the text wrapped with a hanging indent). The box's size is that of the
## whole text from the start, so it never grows while the text types out.
##
## Typewriter: the text appears at DialogueModel.CHARS_PER_SECOND (advance(), called
## every frame); a click on the box, E or Space (skip_reveal(), from PanelManager)
## shows it all at once. The choices appear when the text is complete; hovering one
## highlights it, a click or its number key (press_key()) picks it. After a pick the
## box waits for the next node (or AWAIT_TICKS, e.g. after a rejection) before it
## takes another, so a double click never sends a stale choice.

const WIDTH: int = 400
## At least this tall, so it always covers the HUD hotbar (28 px) it sits on.
const MIN_HEIGHT: int = 44
const PORTRAIT_SCALE: int = 2
## Head and shoulders of the 16x24 character cell.
const PORTRAIT_REGION: Rect2i = Rect2i(0, 4, 16, 16)
const PORTRAIT_FRAME: Texture2D = preload("res://assets/placeholder/ui/slot.png")
const SHEET_PATH: String = "res://assets/placeholder/chars/%s.png"
const COLUMN_GAP: int = 6
## Panel content margins (theme PanelContainer: 5 px each side).
const PANEL_MARGIN: int = 5
## Portrait frame size: the scaled crop plus a 1 px border.
const FRAME_SIZE: int = 16 * PORTRAIT_SCALE + 2
const TEXT_WIDTH: int = WIDTH - 2 * PANEL_MARGIN - FRAME_SIZE - COLUMN_GAP
const NUMBER_WIDTH: int = 10
const CHOICE_GAP: int = 2
const CHOICE_TEXT_WIDTH: int = TEXT_WIDTH - NUMBER_WIDTH - CHOICE_GAP
## Ticks a pick waits for the next node before another pick is taken.
const AWAIT_TICKS: int = 10

var portrait: TextureRect = null
var speaker_label: Label = null
var text_label: Label = null
var choices_box: VBoxContainer = null
## One row per offered choice, in order.
var choice_rows: Array[PanelContainer] = []

## Typing speed (the text speed setting; 0 = the whole text at once).
var chars_per_second: float = DialogueModel.CHARS_PER_SECOND

var _state: GameState = null
var _view: Dictionary = {}
var _full_text: String = ""
var _elapsed: float = 0.0
var _shown: int = -1
var _hovered: int = -1
## Tick the last pick was sent at; -1 = none pending.
var _awaiting_tick: int = -1

static var _portraits: Dictionary[StringName, AtlasTexture] = {}
static var _no_style: StyleBoxEmpty = null


func _init() -> void:
	name = "DialogueBox"
	mouse_filter = MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(WIDTH, MIN_HEIGHT)
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", COLUMN_GAP)
	add_child(body)
	body.add_child(_build_portrait())
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 2)
	body.add_child(column)
	speaker_label = _label("", &"LabelHighlight")
	speaker_label.name = "Speaker"
	column.add_child(speaker_label)
	text_label = _label("", &"")
	text_label.name = "Text"
	column.add_child(text_label)
	choices_box = VBoxContainer.new()
	choices_box.name = "Choices"
	choices_box.mouse_filter = MOUSE_FILTER_IGNORE
	choices_box.add_theme_constant_override(&"separation", 0)
	column.add_child(choices_box)
	gui_input.connect(_on_box_input)


func _build_portrait() -> Control:
	var frame: NinePatchRect = NinePatchRect.new()
	frame.name = "Portrait"
	frame.texture = PORTRAIT_FRAME
	frame.patch_margin_left = 1
	frame.patch_margin_top = 2
	frame.patch_margin_right = 1
	frame.patch_margin_bottom = 1
	frame.custom_minimum_size = Vector2(FRAME_SIZE, FRAME_SIZE)
	frame.size_flags_vertical = SIZE_SHRINK_BEGIN
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	portrait = TextureRect.new()
	portrait.name = "Face"
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	portrait.position = Vector2(1, 1)
	portrait.size = Vector2(16 * PORTRAIT_SCALE, 16 * PORTRAIT_SCALE)
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	frame.add_child(portrait)
	return frame


func bind(state: GameState) -> void:
	_state = state
	var view: Dictionary = {} if state == null else DialogueModel.view(state, player_id)
	if _awaiting_tick >= 0 and state != null and state.tick - _awaiting_tick > AWAIT_TICKS:
		_awaiting_tick = -1
	if view == _view:
		return
	var restart: bool = view.get("npc") != _view.get("npc") or view.get("node") != _view.get("node")
	_view = view
	_rebuild()
	if restart:
		self.restart()


## The whole (wrapped) text of the node, as it shows once typed out.
func full_text() -> String:
	return _full_text


## The view shown (DialogueModel.view()).
func view() -> Dictionary:
	return _view


## Starts the typewriter over (a new node, or the same node entered again).
func restart() -> void:
	_elapsed = 0.0
	_awaiting_tick = -1
	_apply_reveal()


## Advances the typewriter by `delta` seconds.
func advance(delta: float) -> void:
	if is_revealed():
		return
	_elapsed += delta
	_apply_reveal()


## True when the whole text shows (the choices can be picked).
func is_revealed() -> bool:
	return DialogueModel.revealed_count(_full_text.length(), _elapsed, chars_per_second) >= _full_text.length()


## Shows the whole text at once.
func skip_reveal() -> void:
	_elapsed = float(_full_text.length()) / maxf(chars_per_second, 1.0) + 1.0
	_apply_reveal()


## Number key `key_index` (0 = key 1): completes the text while it types, else picks
## that choice. Returns the command sent (null = none).
func press_key(key_index: int) -> Command:
	if not is_revealed():
		skip_reveal()
		return null
	return choose(key_index)


## Picks the choice of number key `key_index` (needs the text complete and no pick
## pending). Returns the command sent (null = none).
func choose(key_index: int) -> Command:
	if not is_revealed() or _awaiting_tick >= 0:
		return null
	var cmd: DialogueChoiceCommand = DialogueModel.choice_command(_view, key_index, player_id)
	if cmd == null:
		return null
	_awaiting_tick = _state.tick if _state != null else 0
	command_requested.emit(cmd)
	return cmd


## Index (0-based) of the hovered choice, or -1.
func hovered_choice() -> int:
	return _hovered


## Highlights choice row `index` as hovered (-1 = none), as the mouse does.
func hover_choice(index: int) -> void:
	_hovered = index if index >= 0 and index < choice_rows.size() else -1
	for i: int in choice_rows.size():
		_style_row(choice_rows[i], i == _hovered)


func _rebuild() -> void:
	var font: Font = TextWrap.theme_font()
	var font_size: int = TextWrap.theme_font_size()
	speaker_label.text = str(_view.get("speaker", ""))
	portrait.texture = portrait_texture(SerialUtil.to_string_name(_view.get("sheet")))
	_full_text = TextWrap.wrap(str(_view.get("text", "")), font, font_size, TEXT_WIDTH)
	var line_count: int = _full_text.count("\n") + 1 if not _full_text.is_empty() else 0
	text_label.custom_minimum_size = Vector2(TEXT_WIDTH, line_count * _line_height(font, font_size))
	for row: PanelContainer in choice_rows:
		choices_box.remove_child(row)
		row.queue_free()
	choice_rows.clear()
	_hovered = -1
	var choices: Array = _view.get("choices", [])
	for i: int in choices.size():
		var choice: Dictionary = choices[i]
		var row: PanelContainer = _choice_row(i, SerialUtil.to_int(choice.get("number"), i + 1),
				TextWrap.wrap(str(choice.get("text", "")), font, font_size, CHOICE_TEXT_WIDTH))
		choices_box.add_child(row)
		choice_rows.append(row)
	_shown = -1
	_apply_reveal()


func _choice_row(index: int, number: int, text: String) -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.name = "Choice%d" % number
	row.mouse_filter = MOUSE_FILTER_STOP
	var line: HBoxContainer = HBoxContainer.new()
	line.name = "Line"
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", CHOICE_GAP)
	row.add_child(line)
	var number_label: Label = _label(DialogueModel.number_text(number), &"LabelMuted")
	number_label.name = "Number"
	number_label.custom_minimum_size = Vector2(NUMBER_WIDTH, 0)
	number_label.size_flags_vertical = SIZE_SHRINK_BEGIN
	line.add_child(number_label)
	var text_part: Label = _label(text, &"")
	text_part.name = "Text"
	text_part.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(text_part)
	_style_row(row, false)
	row.mouse_entered.connect(_on_choice_hover.bind(index, true))
	row.mouse_exited.connect(_on_choice_hover.bind(index, false))
	row.gui_input.connect(_on_choice_input.bind(index))
	return row


func _style_row(row: PanelContainer, hovered: bool) -> void:
	if _no_style == null:
		_no_style = StyleBoxEmpty.new()
	var style: StyleBox = get_theme_stylebox(&"selected", &"ItemList") if hovered else _no_style
	row.add_theme_stylebox_override(&"panel", style)
	var variation: StringName = &"LabelHighlight" if hovered else &""
	var line: Node = row.get_node(^"Line")
	(line.get_node(^"Number") as Label).theme_type_variation = &"LabelHighlight" if hovered else &"LabelMuted"
	(line.get_node(^"Text") as Label).theme_type_variation = variation


## Shows the revealed part of the text; the choices once it is complete.
func _apply_reveal() -> void:
	var count: int = DialogueModel.revealed_count(_full_text.length(), _elapsed, chars_per_second)
	if count == _shown:
		return
	_shown = count
	text_label.text = _full_text.left(count)
	var revealed: bool = count >= _full_text.length()
	for row: PanelContainer in choice_rows:
		row.modulate.a = 1.0 if revealed else 0.0
		row.mouse_filter = MOUSE_FILTER_STOP if revealed else MOUSE_FILTER_IGNORE
	if not revealed and _hovered >= 0:
		hover_choice(-1)


static func _line_height(font: Font, font_size: int) -> int:
	return ceili(font.get_height(font_size)) if font != null else 9


## Portrait of character sheet `sheet` (cached), or null when it does not exist.
static func portrait_texture(sheet: StringName) -> AtlasTexture:
	if sheet.is_empty():
		return null
	if _portraits.has(sheet):
		return _portraits[sheet]
	var path: String = SHEET_PATH % sheet
	if not ResourceLoader.exists(path):
		return null
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = load(path) as Texture2D
	atlas.region = Rect2(PORTRAIT_REGION)
	_portraits[sheet] = atlas
	return atlas


func _on_box_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		if not is_revealed():
			skip_reveal()
		accept_event()


func _on_choice_hover(index: int, inside: bool) -> void:
	if inside:
		hover_choice(index)
	elif _hovered == index:
		hover_choice(-1)


func _on_choice_input(event: InputEvent, index: int) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		choose(index)
		accept_event()
