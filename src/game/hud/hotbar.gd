class_name Hotbar
extends Control
## HUD hotbar (SPEC 9.3, bottom centre): Inventory.HOTBAR_SIZE separate 18x18 ItemSlots
## (the player's inventory slots 0..7) SLOT_GAP px apart on the world, no panel and no
## number row; the selected slot is raised RAISE px with the GOLD frame and UI_SELECT
## fill (ItemSlot.selected); stack counts bottom right in outlined cream (ItemSlot).
## The Q and R SkillSlots (SPEC 4.13) sit SKILLS_GAP px to the right, the key letter
## muted (outlined, on the world) above each, the dark sweep on cooldown.
## Purely visual: the HUD binds it with set_slots() (HudModel.hotbar_slots()) and
## set_selected(). Whole-pixel layout in code: the slot row's top is at SLOTS_TOP (the
## key letters and the raised slot use the rows above it); the node's size covers
## everything; items_width() is the width of the item slots alone, for centring them on
## the screen.

const ITEM_SLOT_SCENE: PackedScene = preload("res://src/game/ui/item_slot.tscn")
const SLOT_COUNT: int = Inventory.HOTBAR_SIZE
const SLOT_WIDTH: int = 18
const SLOT_GAP: int = 2
## Gap between the last item slot and the Q slot.
const SKILLS_GAP: int = 6
## How far the selected slot is raised.
const RAISE: int = 2
const SKILL_KEYS: Array[String] = ["Q", "R"]
## Top of the slot row: the key letters' caps start 1 px below the node's top (their
## outline on row 0) and end 2 px above the slots (outline, then 1 clear row).
const SLOTS_TOP: int = 10
const KEY_TOP: int = 1

var slots: Array[ItemSlot] = []
## Q, R.
var skills: Array[SkillSlot] = []
## Q, R key letters.
var keys: Array[Label] = []

var _selected: int = -1


func _init() -> void:
	name = "Hotbar"
	mouse_filter = MOUSE_FILTER_IGNORE
	for i: int in SLOT_COUNT:
		var slot: ItemSlot = ITEM_SLOT_SCENE.instantiate() as ItemSlot
		slot.name = "Slot%d" % (i + 1)
		slot.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(slot)
		slots.append(slot)
	for key_text: String in SKILL_KEYS:
		var skill: SkillSlot = SkillSlot.new()
		skill.name = "Skill" + key_text
		add_child(skill)
		skills.append(skill)
		var key: Label = Label.new()
		key.name = "Key" + key_text
		key.text = key_text
		key.theme_type_variation = &"LabelOutlinedMuted"
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(key)
		keys.append(key)
	set_selected(0)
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


## Highlights and raises slot `index` (0-based); out of range = none.
func set_selected(index: int) -> void:
	_selected = index
	for i: int in slots.size():
		slots[i].selected = i == index
		slots[i].position = Vector2(slot_x(i), SLOTS_TOP - (RAISE if i == index else 0))


func selected() -> int:
	return _selected


## The Q skill slot.
func skill_q() -> SkillSlot:
	return skills[0]


## The R skill slot.
func skill_r() -> SkillSlot:
	return skills[1]


## Width of the item slots (without the Q/R slots).
func items_width() -> int:
	return SLOT_COUNT * SLOT_WIDTH + (SLOT_COUNT - 1) * SLOT_GAP


## Left edge of item slot `index`, px from the node's left.
static func slot_x(index: int) -> int:
	return index * (SLOT_WIDTH + SLOT_GAP)


## Left edge of skill slot `index` (0 = Q), px from the node's left.
func skill_x(index: int) -> int:
	return items_width() + SKILLS_GAP + index * (SLOT_WIDTH + SLOT_GAP)


func _layout() -> void:
	for i: int in skills.size():
		var x: int = skill_x(i)
		skills[i].position = Vector2(x, SLOTS_TOP)
		keys[i].position = Vector2(x, KEY_TOP)
		keys[i].size = Vector2(SLOT_WIDTH, 0)
	var width: int = skill_x(skills.size() - 1) + SLOT_WIDTH
	custom_minimum_size = Vector2(width, SLOTS_TOP + SLOT_WIDTH)
	size = custom_minimum_size
