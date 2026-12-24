class_name InventoryPanel
extends GamePanel
## Inventory + equipment panel (task 10, SPEC 4.13): title, the equipment slots
## (weapon, shield, armor: SlotRef.EQUIP_SLOTS, each labelled in muted text) left of
## the player's 24 slots (SlotGrid.for_player(): backpack above the hotbar row, which
## carries the HUD's key numbers and selected-slot frame), and the key hint below.
## View only. The equipment slots show PlayerState.equipment with tooltips and are live
## (task 17b, SlotActions): drag an item onto its slot or right-click it to equip; drag
## an equipped item into the inventory, click or right-click it to unequip.

const TITLE: String = "Inventory"
const EQUIP_LABELS: Array[String] = ["Weapon", "Shield", "Armor"]
## Gap between the equipment column and the slot grid.
const COLUMN_GAP: int = 8
## Gap between an equipment slot and its label.
const LABEL_GAP: int = 3
## Vertical gap between the title, the body and the hint.
const ROW_GAP: int = 2

var grid: SlotGrid = null
var equipment_slots: Array[PanelSlot] = []


func _init() -> void:
	name = "InventoryPanel"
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
	var equipment: VBoxContainer = VBoxContainer.new()
	equipment.name = "Equipment"
	equipment.mouse_filter = MOUSE_FILTER_IGNORE
	equipment.add_theme_constant_override(&"separation", 0)
	body.add_child(equipment)
	var row_tops: Array[int] = equipment_row_tops()
	var bottom: int = 0
	for i: int in SlotRef.EQUIP_SLOTS.size():
		var spacer: Control = Control.new()
		spacer.name = "Gap%d" % i
		spacer.custom_minimum_size = Vector2(0, row_tops[i] - bottom)
		spacer.mouse_filter = MOUSE_FILTER_IGNORE
		equipment.add_child(spacer)
		bottom = row_tops[i] + PanelSlot.SIZE
		var row: HBoxContainer = HBoxContainer.new()
		row.name = String(SlotRef.EQUIP_SLOTS[i]).capitalize()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", LABEL_GAP)
		equipment.add_child(row)
		var slot: PanelSlot = PanelSlot.new(SlotRef.equipment_slot(i))
		row.add_child(slot)
		_add_extra_slot(slot)
		equipment_slots.append(slot)
		var label: Label = _label(EQUIP_LABELS[i], &"LabelMuted")
		label.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(label)
	grid = SlotGrid.for_player()
	body.add_child(grid)
	_add_grid(grid)
	column.add_child(KeyLabel.new(SLOT_HINT, &"LabelMuted", true))


## Top of each equipment row inside the body, so they line up with the slot rows
## beside them: the backpack rows, then the hotbar row (SlotGrid.player_hotbar_row_y()).
static func equipment_row_tops() -> Array[int]:
	var out: Array[int] = []
	for i: int in SlotRef.EQUIP_SLOTS.size():
		if i < SlotGrid.BACKPACK_ROWS:
			out.append(i * (PanelSlot.SIZE + Hotbar.SLOT_GAP))
		else:
			out.append(SlotGrid.player_hotbar_row_y() + (i - SlotGrid.BACKPACK_ROWS) * (PanelSlot.SIZE + Hotbar.SLOT_GAP))
	return out


func bind(state: GameState) -> void:
	if state == null or not state.players.has(player_id):
		grid.bind(null)
		for slot: PanelSlot in equipment_slots:
			slot.show_stack(null)
		return
	var player: PlayerState = state.players[player_id]
	grid.bind(player.inventory, player.hotbar_index)
	for slot: PanelSlot in equipment_slots:
		slot.show_stack(slot.ref.stack_in(state, player_id))
