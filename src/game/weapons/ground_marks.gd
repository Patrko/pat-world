class_name GroundMarks
extends Node2D
## Circles on the ground that say where a player's bomb or meteor comes down, drawn under
## everything that stands. Gold and orange with a broken, turning rim, so they never look like
## an enemy's red one (Telegraph). The owner fills them anew every frame: begin(), add(),
## finish(). View only.

const RIM: Color = Color("ffd23f") # GOLD
const HOT: Color = Color("ff8a1f") # ORANGE
const INK: Color = Color("1a1230")
const AREA_ALPHA: float = 0.12
const FILL_ALPHA: float = 0.26
const DASHES: int = 12
## Turns of the rim per second.
const TURN_SPEED: float = 0.12


class Mark:
	extends RefCounted
	var at: Vector2 = Vector2.ZERO
	var radius: float = 0.0
	var progress: float = 0.0
	var is_hot: bool = false
	var has_cross: bool = false


var _marks: Array[Mark] = []
var _count: int = 0
var _was: int = 0
var _time: float = 0.0


func _init() -> void:
	name = "GroundMarks"
	# As clear at night as by day.
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = light


func begin(delta: float) -> void:
	_time += delta
	_was = _count
	_count = 0


## A circle of `radius` px whose fill has grown to `progress` (0..1); `is_hot` = the rim is
## orange (blinking just before the blast); `has_cross`: something still flies there.
func add(at: Vector2, radius: float, progress: float, is_hot: bool, has_cross: bool) -> void:
	if _count >= _marks.size():
		_marks.append(Mark.new())
	var mark: Mark = _marks[_count]
	_count += 1
	mark.at = InterpolatedBody.pixel_round(at)
	mark.radius = roundf(radius)
	mark.progress = clampf(progress, 0.0, 1.0)
	mark.is_hot = is_hot
	mark.has_cross = has_cross


func finish() -> void:
	if _count > 0 or _was > 0:
		queue_redraw()


func count() -> int:
	return _count


func mark(index: int) -> Mark:
	return _marks[index]


func _draw() -> void:
	# In steps, so the dashes jump from pixel to pixel instead of crawling.
	var turn: float = floorf(_time * 12.0) / 12.0 * TAU * TURN_SPEED
	for i: int in _count:
		var m: Mark = _marks[i]
		var rim: Color = HOT if m.is_hot else RIM
		draw_circle(m.at, m.radius, Color(HOT, AREA_ALPHA), true, -1.0, false)
		var inner: float = roundf(m.radius * m.progress)
		if inner >= 2.0:
			draw_circle(m.at, inner, Color(HOT, FILL_ALPHA), true, -1.0, false)
			FxCanvas.draw_ring(self, m.at, inner, Color(rim, 0.7), 1.0, 0, 0.0)
		FxCanvas.draw_ring(self, m.at, m.radius + 1.0, Color(INK, 0.45), 1.0, DASHES, turn)
		FxCanvas.draw_ring(self, m.at, m.radius, rim, 1.0, DASHES, turn)
		if m.has_cross:
			for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
				draw_rect(Rect2(m.at + side * 3.0, Vector2.ONE + side.abs()), rim)
