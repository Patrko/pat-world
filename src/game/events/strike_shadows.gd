class_name StrikeShadows
extends Node2D
## The shadows of the meteors that are about to land (WorldEvents.strikes), under everything
## that stands: they appear SECONDS before and grow to the hit. Filled anew every frame:
## show_all(). View only.

const SECONDS: float = 1.5
const INK: Color = Color("1a1230")
## Part of the marked circle the shadow fills at the end.
const PART: float = 0.5

## [position, radius] of each.
var _shadows: Array[Vector3] = []


func _init() -> void:
	name = "StrikeShadows"


func show_all(shadows: Array[Vector3]) -> void:
	if shadows == _shadows:
		return
	_shadows = shadows
	queue_redraw()


func count() -> int:
	return _shadows.size()


## x, y = place, z = half width of the shadow of a meteor that hits a circle of `radius` px in
## `seconds`; z = 0: none yet. Pure.
static func shadow_of(at: Vector2, radius: float, seconds: float) -> Vector3:
	var grown: float = clampf(1.0 - seconds / SECONDS, 0.0, 1.0)
	return Vector3(roundf(at.x), roundf(at.y), roundf(radius * PART * grown))


func _draw() -> void:
	for shadow: Vector3 in _shadows:
		var half: int = int(shadow.z)
		# Rows of an ellipse half as high as wide, in whole pixels.
		var high: int = ceili(float(half) * 0.5)
		for y: int in range(-high, high + 1):
			var x: float = roundf(float(half) * sqrt(maxf(1.0 - pow(float(y) / (float(high) + 0.5), 2.0), 0.0)))
			draw_rect(Rect2(shadow.x - x, shadow.y + float(y), x * 2.0, 1.0), Color(INK, 0.5))
