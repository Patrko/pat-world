class_name BuildCell
extends Control
## One piece in the grid of the build menu: a 24x24 slot with the piece's 16x16 icon, dimmed
## while it cannot be paid, and "x3" when the player carries finished ones. An empty cell is
## a faint slot. View only; reports the mouse.

signal pointed
signal chosen

const CELL: int = 24
const FRAME: Texture2D = preload("res://assets/placeholder/ui/slot.png")
const FRAME_SELECTED: Texture2D = preload("res://assets/placeholder/ui/slot_selected.png")
const FRAME_MARGIN: int = 4
const DIM_ALPHA: float = 0.38
const EMPTY_ALPHA: float = 0.3

var structure_id: StringName = &""
var is_picked: bool = false:
	set(value):
		if value != is_picked:
			is_picked = value
			_refresh()

var _frame: NinePatchRect = null
var _icon: TextureRect = null
var _count: Label = null


func _init() -> void:
	custom_minimum_size = Vector2(CELL, CELL)
	size = custom_minimum_size
	mouse_filter = MOUSE_FILTER_IGNORE
	_frame = NinePatchRect.new()
	_frame.name = "Frame"
	_frame.size = Vector2(CELL, CELL)
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	_frame.patch_margin_left = FRAME_MARGIN
	_frame.patch_margin_top = FRAME_MARGIN
	_frame.patch_margin_right = FRAME_MARGIN
	_frame.patch_margin_bottom = FRAME_MARGIN
	add_child(_frame)
	_icon = TextureRect.new()
	_icon.name = "Icon"
	_icon.position = Vector2(4, 4)
	_icon.size = Vector2(16, 16)
	_icon.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_icon)
	_count = Label.new()
	_count.name = "Count"
	_count.theme_type_variation = &"LabelOutlined"
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.position = Vector2(1, CELL - 10)
	_count.size = Vector2(CELL - 2, 9)
	_count.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_count)
	_refresh()


## Shows `cell` of BuildMenuModel.cells(); {} empties it.
func show_cell(cell: Dictionary) -> void:
	structure_id = cell.get("id", &"")
	mouse_filter = MOUSE_FILTER_IGNORE if structure_id.is_empty() else MOUSE_FILTER_STOP
	if structure_id.is_empty():
		_icon.texture = null
		_count.text = ""
		_refresh()
		return
	var icon: StringName = cell["icon"]
	var owned: int = cell["owned"]
	var affordable: bool = cell["affordable"]
	_icon.texture = UiAssets.item_icon(icon)
	_icon.modulate.a = 1.0 if affordable else DIM_ALPHA
	_count.text = "x%d" % owned if owned > 0 else ""
	_refresh()


func _refresh() -> void:
	_frame.texture = FRAME_SELECTED if is_picked else FRAME
	_frame.modulate.a = EMPTY_ALPHA if structure_id.is_empty() else 1.0


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and motion.relative != Vector2.ZERO:
		pointed.emit()
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		chosen.emit()
