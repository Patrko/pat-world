extends Control
## Style gallery for src/game/ui/theme.tres: every theme style on one 480x270 screen,
## for screenshots and visual review. States are shown statically: the "Hover" button
## gets the hover style as its normal style, "Focus" holds keyboard focus, "Pressed"
## is a pressed toggle and "Disabled" is disabled.

## Hotbar sample: [icon key, count] per filled slot, left to right; the rest stay empty.
const SLOT_SAMPLES: Array[Array] = [
	[&"wood", 24], [&"stone_axe", 1], [&"stone", 12], [&"berries", 5], [&"torch", 3],
]
const SELECTED_SLOT: int = 1
const SELECTED_LIST_ITEM: int = 1

@onready var _hover_button: Button = %HoverButton
@onready var _focus_button: Button = %FocusButton
@onready var _list: ItemList = %List
@onready var _slots: HBoxContainer = %Slots


func _ready() -> void:
	_hover_button.add_theme_stylebox_override(&"normal", _hover_button.get_theme_stylebox(&"hover"))
	_focus_button.grab_focus()
	_list.select(SELECTED_LIST_ITEM)
	var slots: Array[Node] = _slots.get_children()
	for i: int in range(slots.size()):
		var slot: ItemSlot = slots[i] as ItemSlot
		if i < SLOT_SAMPLES.size():
			var key: StringName = SLOT_SAMPLES[i][0]
			var count: int = SLOT_SAMPLES[i][1]
			slot.set_item(key, count)
		else:
			slot.clear()
		slot.selected = i == SELECTED_SLOT
