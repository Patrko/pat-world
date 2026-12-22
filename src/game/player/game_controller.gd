class_name GameController
extends PlayerController
## The PlayerController of the game scene (task 27b): with `movement_blocked` the walking,
## sprint and dodge keys do nothing. Main sets it while the pause menu is open: in co-op the
## world runs on behind it, and the arrow keys that walk through the menu would walk the
## player too (and out of bed).

var movement_blocked: bool = false


func _read_input() -> TickInput:
	var input: TickInput = super()
	if movement_blocked:
		input.move_dir = Vector2i.ZERO
		input.shift_down = false
	return input
