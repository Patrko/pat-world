class_name SkillSlot
extends Control
## 18x18 Q/R skill slot (SPEC 4.13, 8), in the slot frame style (skill_slot.png): an
## optional 16x16 skill icon and a dark cooldown sweep over the well. Empty state (no
## skill yet): the frame and an empty well. The key letter is drawn by the Hotbar above
## the slot. Purely visual; combat (task 15+) drives it.
##
## set_cooldown(fraction): fraction of the cooldown still to run, 0..1. 0 = ready (no
## overlay); 1 = the whole well dark; in between the dark part is a wedge that clears
## clockwise from 12 o'clock as the cooldown runs out (cooldown_overlay.png as the
## radial fill of a TextureProgressBar, drawn at 1:1 so its edge stays pixel-hard).

const FRAME: Texture2D = preload("res://assets/placeholder/ui/skill_slot.png")
const OVERLAY: Texture2D = preload("res://assets/placeholder/ui/cooldown_overlay.png")
const SLOT_SIZE: Vector2i = Vector2i(18, 18)
## The 16x16 well inside the frame (slot content_rect).
const WELL: Rect2i = Rect2i(1, 1, 16, 16)

var frame: TextureRect = null
var icon: TextureRect = null
var sweep: TextureProgressBar = null


func _init() -> void:
	custom_minimum_size = Vector2(SLOT_SIZE)
	size = Vector2(SLOT_SIZE)
	mouse_filter = MOUSE_FILTER_IGNORE
	frame = TextureRect.new()
	frame.name = "Frame"
	frame.texture = FRAME
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(frame)
	icon = TextureRect.new()
	icon.name = "Icon"
	icon.position = Vector2(WELL.position)
	icon.size = Vector2(WELL.size)
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(icon)
	sweep = TextureProgressBar.new()
	sweep.name = "Cooldown"
	sweep.texture_progress = OVERLAY
	sweep.fill_mode = TextureProgressBar.FILL_COUNTER_CLOCKWISE
	sweep.min_value = 0.0
	sweep.max_value = 1.0
	sweep.step = 0.0
	sweep.value = 0.0
	sweep.position = Vector2(WELL.position)
	sweep.size = Vector2(WELL.size)
	sweep.mouse_filter = MOUSE_FILTER_IGNORE
	sweep.visible = false
	add_child(sweep)


## Shows `texture` (16x16) as the skill icon; null = empty slot.
func set_icon(texture: Texture2D) -> void:
	icon.texture = texture


func is_empty() -> bool:
	return icon.texture == null


## Cooldown still to run, 0 (ready) .. 1 (just used); see the class description.
func set_cooldown(fraction: float) -> void:
	var f: float = clampf(fraction, 0.0, 1.0)
	sweep.value = f
	sweep.visible = f > 0.0


func cooldown() -> float:
	return sweep.value if sweep.visible else 0.0
