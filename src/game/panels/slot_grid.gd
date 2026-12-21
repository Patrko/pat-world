class_name SlotGrid
extends VBoxContainer
## A block of PanelSlots for one container (task 10), re-emitting their signals. View
## only: bind() shows an Inventory.
##
## for_player(): the player's Inventory.SIZE slots: the backpack (slots HOTBAR_SIZE..)
## in rows of HOTBAR_SIZE on top, then SECTION_GAP px lower the hotbar row (slots
## 0..HOTBAR_SIZE - 1) with its key numbers 1..8 in muted text KEY_ROW_SEPARATION px
## above it, its slots spaced like the HUD hotbar's (Hotbar.SLOT_GAP) and its selected
## slot in the highlight frame. for_chest(): a chest's slots in rows of `columns`.

signal slot_input(slot: PanelSlot, event: InputEvent)
signal hover_changed(slot: PanelSlot, inside: bool)

## Gap between the backpack rows and the hotbar's key row.
const SECTION_GAP: int = 3
## Line height of the pixel font (SPEC 8): the key row's height.
const LINE_HEIGHT: int = 9
## Space between the key numbers and the hotbar row (-1: the font's empty descender rows
## overlap the slots' top).
const KEY_ROW_SEPARATION: int = -1
## Rows of the backpack in for_player().
@warning_ignore("integer_division")
const BACKPACK_ROWS: int = (Inventory.SIZE - Inventory.HOTBAR_SIZE) / Inventory.HOTBAR_SIZE


## Top of the hotbar row inside for_player(), for aligning things beside it.
static func player_hotbar_row_y() -> int:
	return BACKPACK_ROWS * PanelSlot.SIZE + (BACKPACK_ROWS - 1) * Hotbar.SLOT_GAP + SECTION_GAP \
			+ LINE_HEIGHT + KEY_ROW_SEPARATION

var slots: Array[PanelSlot] = []
## Slots that mark the selected hotbar slot (the hotbar row; empty for chests).
var hotbar_slots: Array[PanelSlot] = []


## The player's inventory (see the class comment).
static func for_player() -> SlotGrid:
	var grid: SlotGrid = SlotGrid.new()
	grid.name = "PlayerSlots"
	grid.add_theme_constant_override(&"separation", SECTION_GAP)
	var backpack: VBoxContainer = grid._column("Backpack", Hotbar.SLOT_GAP)
	var row: HBoxContainer = null
	for i: int in range(Inventory.HOTBAR_SIZE, Inventory.SIZE):
		if (i - Inventory.HOTBAR_SIZE) % Inventory.HOTBAR_SIZE == 0:
			row = grid._row(backpack, "Row%d" % backpack.get_child_count())
		grid._add_slot(row, SlotRef.player_slot(i))
	var hotbar: VBoxContainer = grid._column("Hotbar", KEY_ROW_SEPARATION)
	var keys: HBoxContainer = grid._row(hotbar, "Keys")
	var hotbar_row: HBoxContainer = grid._row(hotbar, "Slots")
	for i: int in Inventory.HOTBAR_SIZE:
		var key: Label = Label.new()
		key.name = "Key%d" % (i + 1)
		key.text = str(i + 1)
		key.theme_type_variation = &"LabelMuted"
		key.custom_minimum_size = Vector2(Hotbar.SLOT_WIDTH, 0)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.mouse_filter = MOUSE_FILTER_IGNORE
		keys.add_child(key)
		grid.hotbar_slots.append(grid._add_slot(hotbar_row, SlotRef.player_slot(i)))
	return grid


## The `count` slots of the chest on `tile`, `columns` per row.
static func for_chest(tile: Vector2i, count: int, columns: int) -> SlotGrid:
	var grid: SlotGrid = SlotGrid.new()
	grid.name = "ChestSlots"
	grid.add_theme_constant_override(&"separation", Hotbar.SLOT_GAP)
	var row: HBoxContainer = null
	for i: int in count:
		if i % maxi(columns, 1) == 0:
			row = grid._row(grid, "Row%d" % grid.get_child_count())
		grid._add_slot(row, SlotRef.chest_slot(tile, i))
	return grid


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## Shows `inventory` (null = all empty) and highlights hotbar slot `hotbar_index`
## (-1 = none).
func bind(inventory: Inventory, hotbar_index: int = -1) -> void:
	for slot: PanelSlot in slots:
		slot.show_stack(null if inventory == null else inventory.get_slot(slot.ref.index))
	for i: int in hotbar_slots.size():
		hotbar_slots[i].hotbar_selected = i == hotbar_index


## The slot showing `ref`, or null.
func find(ref: SlotRef) -> PanelSlot:
	for slot: PanelSlot in slots:
		if slot.ref.equals(ref):
			return slot
	return null


func _column(column_name: String, separation: int) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.name = column_name
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", separation)
	add_child(column)
	return column


func _row(parent: Control, row_name: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = row_name
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", Hotbar.SLOT_GAP)
	parent.add_child(row)
	return row


func _add_slot(row: HBoxContainer, ref: SlotRef) -> PanelSlot:
	var slot: PanelSlot = PanelSlot.new(ref)
	slot.slot_input.connect(_on_slot_input)
	slot.hover_changed.connect(_on_hover_changed)
	row.add_child(slot)
	slots.append(slot)
	return slot


func _on_slot_input(slot: PanelSlot, event: InputEvent) -> void:
	slot_input.emit(slot, event)


func _on_hover_changed(slot: PanelSlot, inside: bool) -> void:
	hover_changed.emit(slot, inside)
