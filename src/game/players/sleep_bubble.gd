class_name SleepBubble
extends Node2D
## The "z z" above a player who waits in bed for the others (task 27b): two small letters
## in the 5x7 pixel font with its 1 px outline, the second one higher, bobbing 1 px like
## the NPCs' quest bubble. A child of the PlayerView (origin = the feet). Unshaded, so it
## reads at night, which is when it shows. View only.

const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
const COLOR: Color = Color("cdd8f5") # STONE_HI (SPEC 9.1)
const INK: Color = Color("0e0a1c") # UI_EDGE
const Z_INDEX: int = 15
const BOB_SECONDS: float = 1.6
## Baseline of the first letter above the top art pixel, and the second letter's offset.
const ABOVE_HEAD_PX: int = 2
const FIRST_AT: Vector2 = Vector2(-5, 0)
const SECOND_AT: Vector2 = Vector2(1, -4)
## Height above the head the bubble takes (letters, step, outline, bob), for what is
## stacked on top of it.
const HEIGHT_PX: int = 13

var _time: float = 0.0


func _init() -> void:
	name = "SleepBubble"
	z_index = Z_INDEX
	visible = false
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


## Shows the bubble above the art row `head_top` (feet-relative), or hides it.
func update(sleeping: bool, head_top: int, delta: float) -> void:
	visible = sleeping
	if not sleeping:
		_time = 0.0
		return
	_time += delta
	position = Vector2(0, head_top - ABOVE_HEAD_PX + NpcRules.bob_offset(_time, BOB_SECONDS, 0.0))


func _draw() -> void:
	for at: Vector2 in [FIRST_AT, SECOND_AT]:
		draw_string_outline(FONT, at, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, INK)
		draw_string(FONT, at, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, COLOR)
