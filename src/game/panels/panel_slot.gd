class_name PanelSlot
extends Control
## One slot in a panel (task 10): an ItemSlot (item_slot.tscn) showing the stack at
## `ref`, reporting its mouse input and hover to its panel through signals; the
## PanelManager turns them into commands (SlotActions). View only.
##
## `hotbar_selected` (the selected hotbar slot, as in the HUD) and `drop_target` (the
## slot under a drag) both show the ItemSlot's highlight frame; `drag_source` fades its
## icon and count.

signal slot_input(slot: PanelSlot, event: InputEvent)
signal hover_changed(slot: PanelSlot, inside: bool)

const ITEM_SLOT_SCENE: PackedScene = preload("res://src/game/ui/item_slot.tscn")
const SIZE: int = 18

var ref: SlotRef = null
## What the slot shows (a copy), or null when empty.
var stack: ItemStack = null
var item_slot: ItemSlot = null

var hotbar_selected: bool = false:
	set(value):
		hotbar_selected = value
		_refresh_frame()
var drop_target: bool = false:
	set(value):
		drop_target = value
		_refresh_frame()
var drag_source: bool = false:
	set(value):
		drag_source = value
		item_slot.faded = value


func _init(p_ref: SlotRef = null) -> void:
	ref = p_ref
	name = "Slot%d" % (0 if p_ref == null else p_ref.index)
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = MOUSE_FILTER_STOP
	item_slot = ITEM_SLOT_SCENE.instantiate() as ItemSlot
	item_slot.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(item_slot)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func _gui_input(event: InputEvent) -> void:
	slot_input.emit(self, event)


## Shows `p_stack` (null = empty). Unchanged stacks are skipped.
func show_stack(p_stack: ItemStack) -> void:
	if _same(stack, p_stack):
		return
	stack = null if p_stack == null else p_stack.copy()
	if stack == null:
		item_slot.clear()
	else:
		item_slot.set_item(ItemInfo.icon_of(stack.item_id), stack.count)


## The slot's rect on the screen (canvas layer coordinates), whole pixels.
func screen_rect() -> Rect2i:
	return Rect2i(Vector2i(get_global_rect().position.round()), Vector2i(SIZE, SIZE))


func _refresh_frame() -> void:
	item_slot.selected = hotbar_selected or drop_target


func _on_mouse_entered() -> void:
	hover_changed.emit(self, true)


func _on_mouse_exited() -> void:
	hover_changed.emit(self, false)


static func _same(a: ItemStack, b: ItemStack) -> bool:
	if a == null or b == null:
		return a == null and b == null
	return a.item_id == b.item_id and a.count == b.count and a.data == b.data
