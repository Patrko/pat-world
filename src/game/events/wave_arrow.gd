class_name WaveArrow
extends Control
## The arrow at the edge of the screen toward the side a wave of the blood moon comes from,
## for the first 3 s of the wave (MoonLook.arrow_age). It pushes outward again and again
## instead of blinking. View only: point() every frame.

const RED: Color = Color("ff4d4d")
const LIGHT: Color = Color("fff6e0")
const DEEP: Color = Color("a8281c")
const INK: Color = Color("1a1230")
const PUSH_SECONDS: float = 0.5
const PUSH_PX: float = 5.0
const FADE_PART: float = 0.12

var direction: Vector2 = Vector2.ZERO
var at: Vector2 = Vector2.ZERO
var _age: float = 0.0
var _drawn: Array = []


func _init() -> void:
	name = "WaveArrow"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	visible = false


## `age` 0..1 (-1 = no arrow) toward `p_direction` on a screen of `screen` px whose places
## `taken` belong to the HUD.
func point(age: float, p_direction: Vector2, screen: Vector2i, taken: Array[Rect2i]) -> void:
	visible = age >= 0.0
	if not visible:
		return
	_age = age
	direction = p_direction.normalized()
	at = PingOverlay.place_on_screen(Vector2(screen) * 0.5 + direction * 4000.0, screen, taken)["at"]
	var seconds: float = age * float(MoonLook.ARROW_TICKS) / float(ClockState.TICKS_PER_SECOND)
	var push: float = roundf((1.0 - fposmod(seconds, PUSH_SECONDS) / PUSH_SECONDS) * PUSH_PX)
	var now: Array = [at, direction, push, alpha()]
	if now != _drawn:
		_drawn = now
		queue_redraw()


func alpha() -> float:
	return clampf(minf(_age, 1.0 - _age) / FADE_PART, 0.0, 1.0)


func _draw() -> void:
	var push: float = _drawn[2]
	var fade: float = alpha()
	# A big head, and a small one behind it.
	_head(at - direction * (push + 14.0), 5.0, Color(DEEP, fade), Color(INK, fade))
	_head(at - direction * push, 10.0, Color(RED, fade), Color(INK, fade))
	_head(at - direction * (push + 1.0), 4.0, Color(LIGHT, fade), Color(RED, fade))


## A filled arrow head with a notch at the back, `reach` px to each side.
func _head(center: Vector2, reach: float, color: Color, ink: Color) -> void:
	for grow: float in [2.0, 0.0]:
		var side: Vector2 = direction.orthogonal() * (reach + grow)
		var points: PackedVector2Array = PackedVector2Array([
			center + direction * (reach * 0.8 + grow * 1.5), center - direction * (reach * 0.7 + grow) + side,
			center - direction * (reach * 0.3 + grow * 0.7), center - direction * (reach * 0.7 + grow) - side,
		])
		draw_colored_polygon(points, ink if grow > 0.0 else color)
