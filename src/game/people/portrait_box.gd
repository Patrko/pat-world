class_name PortraitBox
extends NinePatchRect
## An NPC's face in a frame, in the talk and trade windows. View only: show_face(), then
## advance() every frame; the face is PortraitMood's.

const FRAME: Texture2D = preload("res://assets/placeholder/ui/slot.png")
const BORDER: int = 1
const SIZE: int = Portraits.CELL + 2 * BORDER

var face: TextureRect = null

var _npc_id: StringName = &""
var _mood: StringName = Portraits.NEUTRAL
var _frame: StringName = &""
var _seconds: float = 0.0


func _init() -> void:
	name = "Portrait"
	texture = FRAME
	patch_margin_left = 1
	patch_margin_top = 2
	patch_margin_right = 1
	patch_margin_bottom = 1
	custom_minimum_size = Vector2(SIZE, SIZE)
	size_flags_vertical = SIZE_SHRINK_BEGIN
	mouse_filter = MOUSE_FILTER_IGNORE
	face = TextureRect.new()
	face.name = "Face"
	face.position = Vector2(BORDER, BORDER)
	face.size = Vector2(Portraits.CELL, Portraits.CELL)
	face.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(face)


## Shows NPC `npc_id` with `mood` (PortraitMood.mood_of()).
func show_face(npc_id: StringName, mood: StringName) -> void:
	if npc_id == _npc_id and mood == _mood:
		return
	if npc_id != _npc_id:
		_seconds = 0.0
	_npc_id = npc_id
	_mood = mood
	_frame = &""
	advance(0.0, false)


func advance(delta: float, typing: bool) -> void:
	_seconds += delta
	var now: StringName = PortraitMood.frame_at(_mood, typing, _seconds)
	if now == _frame:
		return
	_frame = now
	face.texture = Portraits.texture(_npc_id, now)


func mood() -> StringName:
	return _mood


## The Portraits frame shown now.
func frame() -> StringName:
	return _frame
