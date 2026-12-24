class_name DialogueBox
extends GamePanel
## Dialogue box (task 19a, SPEC 4.11): the conversation of the local player with an
## NPC. View only: shows DialogueModel.view() and asks for a DialogueChoiceCommand
## (command_requested) when a choice is picked; PanelManager opens and closes it.
##
## Layout (WIDTH px wide; PanelManager puts it at the bottom of the screen, over the
## HUD hotbar, whose number keys pick choices while it is open): the speaker's
## portrait on the left (PortraitBox: it talks, blinks, smiles and frowns), then the
## speaker's name in the highlight colour with the friendship hearts beside it
## (HeartsRow; asked, they tell what they are worth right of them), the text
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
##
## Gifts (SPEC 11.8): below the choices of a talk's first node stands "Give a gift"
## (GiftModel.offer(); muted with the reason when there is none to give today). It puts the
## GiftStrip in place of the choices; a thing picked there is a GiveGiftCommand, and Esc
## (close_gifts(), from PanelManager) goes back to the choices.

const WIDTH: int = 400
## At least this tall, so it always covers the HUD hotbar (28 px) it sits on.
const MIN_HEIGHT: int = 44
const COLUMN_GAP: int = 6
## Panel content margins (theme PanelContainer: 5 px each side).
const PANEL_MARGIN: int = 5
const TEXT_WIDTH: int = WIDTH - 2 * PANEL_MARGIN - PortraitBox.SIZE - COLUMN_GAP
## Between the name, the hearts and what they are worth.
const HEAD_GAP: int = 6
const NUMBER_WIDTH: int = 10
const CHOICE_GAP: int = 2
const CHOICE_TEXT_WIDTH: int = TEXT_WIDTH - NUMBER_WIDTH - CHOICE_GAP
## Ticks a pick waits for the next node before another pick is taken.
const AWAIT_TICKS: int = 10

var portrait: PortraitBox = null
var speaker_label: Label = null
var hearts: HeartsRow = null
## What the hearts are worth, while asked.
var hearts_label: Label = null
var gift_strip: GiftStrip = null
## The "Give a gift" row (null = not offered here).
var gift_row: PanelContainer = null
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
	portrait = PortraitBox.new()
	body.add_child(portrait)
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 2)
	body.add_child(column)
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "Head"
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.add_theme_constant_override(&"separation", HEAD_GAP)
	column.add_child(head)
	speaker_label = _label("", &"LabelHighlight")
	speaker_label.name = "Speaker"
	head.add_child(speaker_label)
	hearts = HeartsRow.new()
	hearts.info_changed.connect(_on_hearts_asked)
	head.add_child(hearts)
	hearts_label = _label("", &"LabelMuted")
	hearts_label.name = "HeartsText"
	head.add_child(hearts_label)
	text_label = _label("", &"")
	text_label.name = "Text"
	column.add_child(text_label)
	choices_box = VBoxContainer.new()
	choices_box.name = "Choices"
	choices_box.mouse_filter = MOUSE_FILTER_IGNORE
	choices_box.add_theme_constant_override(&"separation", 0)
	column.add_child(choices_box)
	gift_strip = GiftStrip.new()
	gift_strip.visible = false
	gift_strip.picked.connect(give)
	gift_strip.page_changed.connect(_bind_gifts)
	gift_strip.hover_changed.connect(_on_hover_changed)
	column.add_child(gift_strip)
	gui_input.connect(_on_box_input)


func bind(state: GameState) -> void:
	_state = state
	var view: Dictionary = {} if state == null else DialogueModel.view(state, player_id)
	if _awaiting_tick >= 0 and state != null and state.tick - _awaiting_tick > AWAIT_TICKS:
		_awaiting_tick = -1
	if view == _view:
		return
	var restart: bool = view.get("npc") != _view.get("npc") or view.get("node") != _view.get("node")
	_view = view
	if restart:
		close_gifts()
	_rebuild()
	if gifts_open():
		_bind_gifts()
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
	hearts.advance(delta)
	portrait.advance(delta, not is_revealed())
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
## that choice, or that thing while the gifts are open. Returns the command sent (null =
## none, or a gift, which command_requested has).
func press_key(key_index: int) -> Command:
	if not is_revealed():
		skip_reveal()
		return null
	if gifts_open():
		gift_strip.press_key(key_index)
		return null
	if key_index == DialogueModel.gift_number(_view) - 1 and key_index < DialogueModel.MAX_KEYS:
		open_gifts()
		return null
	return choose(key_index)


## E or Space: completes the text; when it is complete, the hearts tell what they are worth.
func press_interact() -> void:
	if is_revealed():
		hearts.tell()
	else:
		skip_reveal()


func gifts_open() -> bool:
	return gift_strip.visible


## Shows the player's things in place of the choices (when a gift can be given now).
func open_gifts() -> void:
	var gift: Dictionary = _view.get("gift", {})
	if not is_revealed() or not SerialUtil.to_bool(gift.get("enabled"), false):
		return
	hover_choice(-1)
	gift_strip.start(_player())
	gift_strip.visible = true
	choices_box.visible = false


func close_gifts() -> void:
	gift_strip.visible = false
	choices_box.visible = true


## Gives the thing in inventory slot `slot_index`.
func give(slot_index: int) -> void:
	if _awaiting_tick >= 0 or _view.is_empty():
		return
	var cmd: GiveGiftCommand = GiveGiftCommand.new(SerialUtil.to_int(_view.get("npc"), 0), slot_index)
	cmd.player_id = player_id
	_awaiting_tick = _state.tick if _state != null else 0
	command_requested.emit(cmd)


func _player() -> PlayerState:
	return null if _state == null else _state.players.get(player_id, null)


func _bind_gifts() -> void:
	gift_strip.bind(_player())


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


## Highlights the "Give a gift" row, as the mouse does.
func hover_gift(on: bool) -> void:
	if gift_row != null:
		_style_row(gift_row, on and SerialUtil.to_bool(SerialUtil.to_dict(_view.get("gift")).get("enabled"), false))


func _rebuild() -> void:
	var font: Font = TextWrap.theme_font()
	var font_size: int = TextWrap.theme_font_size()
	speaker_label.text = str(_view.get("speaker", ""))
	portrait.show_face(SerialUtil.to_string_name(_view.get("speaker_id")), SerialUtil.to_string_name(_view.get("mood")))
	hearts.set_friend(SerialUtil.to_string_name(_view.get("npc_id")), SerialUtil.to_int(_view.get("points"), 0))
	_on_hearts_asked()
	_full_text = TextWrap.wrap(str(_view.get("text", "")), font, font_size, TEXT_WIDTH)
	var line_count: int = _full_text.count("\n") + 1 if not _full_text.is_empty() else 0
	text_label.custom_minimum_size = Vector2(TEXT_WIDTH, line_count * _line_height(font, font_size))
	for row: Node in choices_box.get_children():
		choices_box.remove_child(row)
		row.queue_free()
	choice_rows.clear()
	gift_row = null
	_hovered = -1
	var choices: Array = _view.get("choices", [])
	for i: int in choices.size():
		var choice: Dictionary = choices[i]
		var row: PanelContainer = _choice_row(SerialUtil.to_int(choice.get("number"), i + 1),
				TextWrap.wrap(str(choice.get("text", "")), font, font_size, CHOICE_TEXT_WIDTH))
		choices_box.add_child(row)
		choice_rows.append(row)
		row.mouse_entered.connect(_on_choice_hover.bind(i, true))
		row.mouse_exited.connect(_on_choice_hover.bind(i, false))
		row.gui_input.connect(_on_choice_input.bind(i))
	var gift_number: int = DialogueModel.gift_number(_view)
	if gift_number > 0:
		gift_row = _gift_choice(gift_number, _view["gift"])
		choices_box.add_child(gift_row)
	_shown = -1
	_apply_reveal()


## The row that opens the gift strip: a heart in front, muted with the reason behind it
## while there is no gift to give.
func _gift_choice(number: int, gift: Dictionary) -> PanelContainer:
	var enabled: bool = gift["enabled"]
	var row: PanelContainer = _choice_row(number, GiftModel.LABEL if enabled else "%s: %s" % [GiftModel.LABEL,
			String(gift["reason"]).to_lower()])
	row.name = "Gift"
	var line: Node = row.get_node(^"Line")
	var heart: TextureRect = TextureRect.new()
	heart.name = "Heart"
	heart.texture = UiAssets.heart(&"full" if enabled else &"empty")
	heart.size_flags_vertical = SIZE_SHRINK_CENTER
	heart.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_child(heart)
	line.move_child(heart, 1)
	if not enabled:
		(line.get_node(^"Text") as Label).theme_type_variation = &"LabelMuted"
	row.mouse_entered.connect(hover_gift.bind(true))
	row.mouse_exited.connect(hover_gift.bind(false))
	row.gui_input.connect(_on_gift_input)
	return row


func _choice_row(number: int, text: String) -> PanelContainer:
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
	var rows: Array[PanelContainer] = choice_rows.duplicate()
	if gift_row != null:
		rows.append(gift_row)
	for row: PanelContainer in rows:
		row.modulate.a = 1.0 if revealed else 0.0
		row.mouse_filter = MOUSE_FILTER_STOP if revealed else MOUSE_FILTER_IGNORE
	if not revealed and _hovered >= 0:
		hover_choice(-1)


static func _line_height(font: Font, font_size: int) -> int:
	return ceili(font.get_height(font_size)) if font != null else 9


func _on_hearts_asked() -> void:
	hearts_label.text = hearts.info() if hearts.asked else ""


func _on_gift_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		open_gifts()
		accept_event()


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
