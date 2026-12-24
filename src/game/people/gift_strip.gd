class_name GiftStrip
extends VBoxContainer
## What the player can give away (SPEC 11.8), in the talk window in place of the choices:
## one row of slots with the number keys above them, and with more than fits, "More" on the
## last key (the mouse wheel turns the pages too). View only: bind() shows GiftModel's
## slots; a click or press_key() asks with `picked`.

signal picked(slot_index: int)
signal page_changed

const TITLE: String = "What do you give?"
## In place of the title while the mouse is over a thing (its name).
const ASK: String = "Give %s?"
const BACK: String = "{pause}: back"
const MORE: String = "More"
const SLOT_GAP: int = 2

var slots: Array[PanelSlot] = []
var more_button: Button = null
var title_label: Label = null

var _keys: Array[Label] = []
var _cells: Array[VBoxContainer] = []
var _more_cell: VBoxContainer = null
var _all: Array[int] = []
var _page: int = 0


func _init() -> void:
	name = "GiftStrip"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 0)
	var head: HBoxContainer = HBoxContainer.new()
	head.name = "Head"
	head.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(head)
	title_label = GamePanel._label(TITLE, &"LabelHighlight")
	title_label.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title_label)
	head.add_child(KeyLabel.new(BACK, &"LabelMuted"))
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", SLOT_GAP)
	add_child(row)
	for i: int in GiftModel.PAGE:
		var slot: PanelSlot = PanelSlot.new(SlotRef.player_slot(i))
		slot.slot_input.connect(_on_slot_input)
		slot.hover_changed.connect(_on_slot_hover)
		slots.append(slot)
		_cells.append(_cell(row, slot))
	more_button = Button.new()
	more_button.name = "More"
	more_button.text = MORE
	more_button.theme_type_variation = &"SmallButton"
	more_button.focus_mode = FOCUS_NONE
	more_button.size_flags_vertical = SIZE_SHRINK_CENTER
	more_button.pressed.connect(turn_page.bind(1))
	_more_cell = _cell(row, more_button)
	_keys[GiftModel.PAGE].text = str(GiftModel.PAGE)


func _cell(row: HBoxContainer, content: Control) -> VBoxContainer:
	var cell: VBoxContainer = VBoxContainer.new()
	cell.mouse_filter = MOUSE_FILTER_IGNORE
	cell.add_theme_constant_override(&"separation", SlotGrid.KEY_ROW_SEPARATION)
	var key: Label = GamePanel._label("", &"LabelMuted")
	key.name = "Key"
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(key)
	_keys.append(key)
	content.name = "Content"
	content.mouse_filter = MOUSE_FILTER_STOP
	cell.add_child(content)
	row.add_child(cell)
	return cell


## Shows the first page of what `player` carries.
func start(player: PlayerState) -> void:
	_page = 0
	_unhover()
	bind(player)


func bind(player: PlayerState) -> void:
	_all = GiftModel.slots(player) if player != null else []
	var shown: Array[int] = GiftModel.page_of(_all, _page)
	for i: int in slots.size():
		_cells[i].visible = i < shown.size()
		if i < shown.size():
			slots[i].ref = SlotRef.player_slot(shown[i])
			slots[i].show_stack(player.inventory.get_slot(shown[i]))
			_keys[i].text = KeyNames.short(StringName("hotbar_%d" % (i + 1)))
		else:
			slots[i].show_stack(null)
	_more_cell.visible = GiftModel.page_count(_all.size()) > 1
	_keys[GiftModel.PAGE].text = KeyNames.short(StringName("hotbar_%d" % GiftModel.PAGE))


## Number key `key_index` (0 = key 1): asks for that thing, or turns the page.
func press_key(key_index: int) -> void:
	if key_index == GiftModel.PAGE - 1 and _more_cell.visible:
		turn_page(1)
	elif key_index >= 0 and key_index < slots.size() and _cells[key_index].visible:
		picked.emit(slots[key_index].ref.index)


func turn_page(by: int) -> void:
	_page = posmod(_page + by, GiftModel.page_count(_all.size()))
	_unhover()
	page_changed.emit()


func page() -> int:
	return _page


func _on_slot_input(slot: PanelSlot, event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	match button.button_index:
		MOUSE_BUTTON_LEFT:
			picked.emit(slot.ref.index)
		MOUSE_BUTTON_WHEEL_DOWN:
			turn_page(1)
		MOUSE_BUTTON_WHEEL_UP:
			turn_page(-1)
	slot.accept_event()


func _unhover() -> void:
	title_label.text = TITLE
	for slot: PanelSlot in slots:
		slot.drop_target = false


func _on_slot_hover(slot: PanelSlot, inside: bool) -> void:
	_unhover()
	var def: ItemDef = null if slot.stack == null else ContentDB.item(slot.stack.item_id)
	if not inside or def == null:
		return
	slot.drop_target = true
	title_label.text = ASK % def.display_name
