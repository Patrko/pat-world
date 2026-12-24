class_name ChargePips
extends Control
## The shots left in each staff of the hotbar, as small marks at the bottom of its slot, and
## the shake of a slot whose staff is empty. A staff that is not loaded shows all marks while
## the player has a crystal for it, none without. Lies over the Hotbar and is as big. Purely
## visual.

const PER_ROW: int = 6
const PIP: Vector2 = Vector2(1, 2)
const STEP: Vector2 = Vector2(2, 3)
const INK: Color = Color("1a1230")
const OFF: Color = Color("525c84")
const EMPTY: Color = Color("ff4d4d")
const SHAKE_SECONDS: float = 0.3
const SHAKE_OFFSETS: Array[int] = [2, -2, 2, -1, 1, 0]

var hotbar: Hotbar = null
## Per slot [lit, all, colour]; all 0 = no staff.
var _slots: Array[Array] = []
var _shake_slot: int = -1
var _shake_left: float = 0.0
var _selected: int = -1


func _init(p_hotbar: Hotbar) -> void:
	name = "ChargePips"
	hotbar = p_hotbar
	mouse_filter = MOUSE_FILTER_IGNORE


## [lit marks, all marks, colour] for slot `index` of `player`; all 0 = no staff there.
static func charges_of(player: PlayerState, index: int) -> Array:
	var stack: ItemStack = player.inventory.get_slot(index)
	var def: ItemDef = ContentDB.item(stack.item_id) if stack != null else null
	if def == null or def.charge_shots <= 0:
		return [0, 0, OFF]
	var loaded: int = SerialUtil.to_int(stack.data.get(SpecialWeapons.KEY_CHARGES), 0)
	if loaded <= 0 and player.inventory.count_of(def.charge_item) > 0:
		loaded = def.charge_shots
	return [clampi(loaded, 0, def.charge_shots), def.charge_shots, WeaponFx.STAFF_COLORS.get(def.attack_style, EMPTY)]


func update_from(player: PlayerState) -> void:
	var now: Array[Array] = []
	for i: int in Hotbar.SLOT_COUNT:
		now.append(charges_of(player, i))
	if now != _slots:
		_slots = now
		queue_redraw()


## Shakes slot `index`: its staff is empty.
func shake(index: int) -> void:
	_put_back()
	_shake_slot = index
	_shake_left = SHAKE_SECONDS


func is_shaking() -> bool:
	return _shake_left > 0.0


func _process(delta: float) -> void:
	if hotbar.selected() != _selected:
		_selected = hotbar.selected()
		queue_redraw()
	advance(delta)


func advance(delta: float) -> void:
	if _shake_left <= 0.0:
		return
	_shake_left -= delta
	if _shake_left <= 0.0:
		_put_back()
	queue_redraw()
	if _shake_slot >= 0 and _shake_slot < hotbar.slots.size():
		hotbar.slots[_shake_slot].position.x = float(Hotbar.slot_x(_shake_slot) + _offset())


func _put_back() -> void:
	if _shake_slot >= 0 and _shake_slot < hotbar.slots.size():
		hotbar.slots[_shake_slot].position.x = float(Hotbar.slot_x(_shake_slot))
	_shake_slot = -1


func _offset() -> int:
	if _shake_left <= 0.0:
		return 0
	return SHAKE_OFFSETS[clampi(int((1.0 - _shake_left / SHAKE_SECONDS) * SHAKE_OFFSETS.size()), 0, SHAKE_OFFSETS.size() - 1)]


func _draw() -> void:
	for i: int in _slots.size():
		var all: int = _slots[i][1]
		if all <= 0:
			continue
		var lit: int = _slots[i][0]
		var slot: Vector2 = hotbar.slots[i].position
		var rows: int = ceili(float(all) / float(PER_ROW))
		var width: float = float(mini(all, PER_ROW)) * STEP.x + 1.0
		var origin: Vector2 = slot + Vector2(roundf((Hotbar.SLOT_WIDTH - width) * 0.5), Hotbar.SLOT_WIDTH - 1 - rows * STEP.y - 1)
		draw_rect(Rect2(origin, Vector2(width, rows * STEP.y + 1.0)), INK)
		if i == _shake_slot:
			draw_rect(Rect2(slot, Vector2.ONE * Hotbar.SLOT_WIDTH), EMPTY, false, 1.0)
		for k: int in all:
			@warning_ignore("integer_division")
			var cell: Vector2 = Vector2(k % PER_ROW, k / PER_ROW)
			draw_rect(Rect2(origin + Vector2.ONE + cell * STEP, PIP), _slots[i][2] as Color if k < lit else OFF)
