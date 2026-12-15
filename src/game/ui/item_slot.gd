class_name ItemSlot
extends Control
## 18x18 inventory/hotbar slot: frame (normal or selected), a 16x16 item icon from the
## items atlas (via UiAssets) and the stack count bottom-right in the outlined pixel
## font. Purely visual: callers decide what it shows.

const FRAME: Texture2D = preload("res://assets/placeholder/ui/slot.png")
const FRAME_SELECTED: Texture2D = preload("res://assets/placeholder/ui/slot_selected.png")
## Icon and count opacity of a faded slot.
const FADED_ALPHA: float = 0.35

## Selected slots use the highlight (GOLD) frame.
@export var selected: bool = false:
	set(value):
		selected = value
		if is_node_ready():
			_refresh()

## Draws the icon and count faded (the frame stays), e.g. the source slot of a drag.
@export var faded: bool = false:
	set(value):
		faded = value
		if is_node_ready():
			_refresh()

## False draws the icon and count without the frame (e.g. a dragged stack).
@export var framed: bool = true:
	set(value):
		framed = value
		if is_node_ready():
			_refresh()

var _icon_key: StringName = &""
var _count: int = 0

@onready var _frame_rect: TextureRect = $Frame
@onready var _icon_rect: TextureRect = $Icon
@onready var _count_label: Label = $Count


func _ready() -> void:
	_refresh()


## Shows the icon named `icon_key` in items.json; the count is drawn for stacks of 2+.
func set_item(icon_key: StringName, count: int) -> void:
	_icon_key = icon_key
	_count = count
	if is_node_ready():
		_refresh()


## Empties the slot (frame only).
func clear() -> void:
	set_item(&"", 0)


func _refresh() -> void:
	_frame_rect.texture = FRAME_SELECTED if selected else FRAME
	_frame_rect.visible = framed
	var tint: Color = Color(1.0, 1.0, 1.0, FADED_ALPHA if faded else 1.0)
	_icon_rect.modulate = tint
	_count_label.modulate = tint
	if _icon_key == &"":
		_icon_rect.texture = null
		_count_label.text = ""
		return
	_icon_rect.texture = UiAssets.item_icon(_icon_key)
	_count_label.text = str(_count) if _count > 1 else ""
