class_name Hotbar
extends Control
## HUD hotbar (SPEC 8, bottom centre): a panel of Inventory.HOTBAR_SIZE ItemSlots (the
## player's inventory slots 0..7) with the selected slot's highlight frame and stack
## counts bottom right (ItemSlot), and the key numbers 1..8 in muted text centred above
## the slots (inside the panel, so they never cover an icon); a second panel right of it
## holds the Q and R SkillSlots (SPEC 4.13) with their keys above them the same way.
## Purely visual: the HUD binds it with set_slots() (HudModel.hotbar_slots()) and
## set_selected(). The node's origin is the hotbar panel's top-left; items_width() is
## that panel's width, for centring it on the screen.

const ITEM_SLOT_SCENE: PackedScene = preload("res://src/game/ui/item_slot.tscn")
const SLOT_COUNT: int = Inventory.HOTBAR_SIZE
const SLOT_GAP: int = 2
## Gap between the hotbar panel and the Q/R panel.
const SKILLS_GAP: int = 2
const SKILL_KEYS: Array[String] = ["Q", "R"]
## Vertical separation of the key row and the slot row: the key label's 2 px descender
## area overlaps the gap, leaving 1 px between the digits and the slot frames.
const KEY_ROW_SEPARATION: int = -1
const SLOT_WIDTH: int = 18

var items_panel: PanelContainer = null
var skills_panel: PanelContainer = null
var slots: Array[ItemSlot] = []
## Q, R.
var skills: Array[SkillSlot] = []

var _selected: int = -1


func _init() -> void:
	name = "Hotbar"
	mouse_filter = MOUSE_FILTER_IGNORE
	items_panel = _panel("Items")
	for i: int in SLOT_COUNT:
		var slot: ItemSlot = ITEM_SLOT_SCENE.instantiate() as ItemSlot
		slot.name = "Slot%d" % (i + 1)
		slot.mouse_filter = MOUSE_FILTER_IGNORE
		_add_slot(items_panel, slot, str(i + 1))
		slots.append(slot)
	skills_panel = _panel("Skills")
	for key_text: String in SKILL_KEYS:
		var skill: SkillSlot = SkillSlot.new()
		skill.name = "Skill" + key_text
		_add_slot(skills_panel, skill, key_text)
		skills.append(skill)
	set_selected(0)


func _ready() -> void:
	items_panel.minimum_size_changed.connect(_layout)
	skills_panel.minimum_size_changed.connect(_layout)
	_layout()


## Binds every slot: `slot_views[i]` = {"icon": StringName (&"" = empty), "count": int}
## (HudModel.hotbar_slot()). Missing entries clear their slot.
func set_slots(slot_views: Array[Dictionary]) -> void:
	for i: int in slots.size():
		if i < slot_views.size():
			set_slot(i, SerialUtil.to_string_name(slot_views[i].get("icon")),
					SerialUtil.to_int(slot_views[i].get("count"), 0))
		else:
			slots[i].clear()


## Shows item icon `icon` (&"" = empty) with `count` in slot `index`.
func set_slot(index: int, icon: StringName, count: int) -> void:
	if index < 0 or index >= slots.size():
		return
	if icon.is_empty():
		slots[index].clear()
	else:
		slots[index].set_item(icon, count)


## Highlights slot `index` (0-based); out of range = none.
func set_selected(index: int) -> void:
	_selected = index
	for i: int in slots.size():
		slots[i].selected = i == index


func selected() -> int:
	return _selected


## The Q skill slot.
func skill_q() -> SkillSlot:
	return skills[0]


## The R skill slot.
func skill_r() -> SkillSlot:
	return skills[1]


## Width of the hotbar panel (without the Q/R panel).
func items_width() -> int:
	return int(items_panel.get_combined_minimum_size().x)


func _layout() -> void:
	var items_size: Vector2 = items_panel.get_combined_minimum_size()
	var skills_size: Vector2 = skills_panel.get_combined_minimum_size()
	items_panel.position = Vector2.ZERO
	items_panel.size = items_size
	skills_panel.position = Vector2(items_size.x + SKILLS_GAP, 0)
	skills_panel.size = skills_size
	size = Vector2(items_size.x + SKILLS_GAP + skills_size.x, maxf(items_size.y, skills_size.y))


## A panel with a key row above a slot row: PanelContainer > Column > Keys, Slots.
func _panel(panel_name: String) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = panel_name
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", KEY_ROW_SEPARATION)
	panel.add_child(column)
	for row_name: String in ["Keys", "Slots"]:
		var row: HBoxContainer = HBoxContainer.new()
		row.name = row_name
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", SLOT_GAP)
		column.add_child(row)
	return panel


## Adds `slot` to `panel`'s slot row and its key `key_text` (muted, centred) above it.
func _add_slot(panel: PanelContainer, slot: Control, key_text: String) -> void:
	var key: Label = Label.new()
	key.name = "Key" + key_text
	key.text = key_text
	key.theme_type_variation = &"LabelMuted"
	key.custom_minimum_size = Vector2(SLOT_WIDTH, 0)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.mouse_filter = MOUSE_FILTER_IGNORE
	panel.get_node(^"Column/Keys").add_child(key)
	panel.get_node(^"Column/Slots").add_child(slot)
