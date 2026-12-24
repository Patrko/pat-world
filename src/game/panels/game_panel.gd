class_name GamePanel
extends PanelContainer
## Base of the panels the PanelManager opens (task 10). A panel shows `player_id`'s
## part of a GameState passed to bind() (GameServer.state in the game, a sample state
## in the gallery), reports slot input and hover from its SlotGrids (slot_input,
## hover_changed) and asks for other commands with command_requested. View only:
## never changes state and never submits commands itself.

signal slot_input(slot: PanelSlot, event: InputEvent)
signal hover_changed(slot: PanelSlot, inside: bool)
signal command_requested(cmd: Command)

## Muted key hint (a KeyLabel) under the inventory and chest grids.
const SLOT_HINT: String = "Right-click: split/equip   Drag out: drop   {hotbar_1}-{hotbar_8}: hotbar"

var player_id: int = GameServer.local_player_id

var _grids: Array[SlotGrid] = []
var _extra_slots: Array[PanelSlot] = []


## Shows `state` (null = nothing to show). Called on open and after every tick.
func bind(_state: GameState) -> void:
	pass


## Every slot of the panel.
func panel_slots() -> Array[PanelSlot]:
	var out: Array[PanelSlot] = []
	for grid: SlotGrid in _grids:
		out.append_array(grid.slots)
	out.append_array(_extra_slots)
	return out


## The slot whose screen rect contains `point` (canvas layer coordinates), or null.
func slot_at(point: Vector2) -> PanelSlot:
	for slot: PanelSlot in panel_slots():
		if slot.is_visible_in_tree() and slot.get_global_rect().has_point(point):
			return slot
	return null


## The slot showing `ref`, or null.
func find_slot(ref: SlotRef) -> PanelSlot:
	for slot: PanelSlot in panel_slots():
		if slot.ref.equals(ref):
			return slot
	return null


## The panel's rect on the screen (canvas layer coordinates).
func screen_rect() -> Rect2:
	return get_global_rect()


func _add_grid(grid: SlotGrid) -> void:
	_grids.append(grid)
	grid.slot_input.connect(_on_slot_input)
	grid.hover_changed.connect(_on_hover_changed)


func _add_extra_slot(slot: PanelSlot) -> void:
	_extra_slots.append(slot)
	slot.slot_input.connect(_on_slot_input)
	slot.hover_changed.connect(_on_hover_changed)


func _remove_grid(grid: SlotGrid) -> void:
	_grids.erase(grid)


static func _label(text: String, variation: StringName = &"") -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.mouse_filter = MOUSE_FILTER_IGNORE
	return label


func _on_slot_input(slot: PanelSlot, event: InputEvent) -> void:
	slot_input.emit(slot, event)


func _on_hover_changed(slot: PanelSlot, inside: bool) -> void:
	hover_changed.emit(slot, inside)
