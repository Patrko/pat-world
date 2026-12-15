class_name ArcFlash
extends Node2D
## A quick arc or ring flash drawn in code (the fx art has no slash strips): a melee
## swing or skill shows the hit area the core uses (centre = the player's feet centre,
## radius = reach, `arc_degrees` wide around the aim; >= 360 = a full ring), sweeping
## across the arc in the first SWEEP_PART of its life and fading out over the rest; a
## ring can grow (radius_from -> radius_to, e.g. the heal). Drawn at the viewport's
## pixel resolution without antialiasing, so lines stay pixel-hard. Frees itself.

## Part of the duration spent sweeping across the arc.
const SWEEP_PART: float = 0.4

var radius_from: float = 10.0
var radius_to: float = 10.0
var arc_degrees: float = 90.0
## Centre direction of the arc (radians, screen y down).
var angle: float = 0.0
var color: Color = Color.WHITE
var width: float = 1.0
## Alpha of the filled sector (0 = outline only).
var fill_alpha: float = 0.0
var duration: float = 0.15
var _elapsed: float = 0.0


## A swing arc at `origin` along `aim` (normalized).
static func swing(parent: Node, origin: Vector2, aim: Vector2, p_arc_degrees: float, reach: float,
		p_color: Color, p_width: float, p_duration: float, p_fill_alpha: float = 0.0) -> ArcFlash:
	var flash: ArcFlash = ArcFlash.new()
	flash.angle = aim.angle() if aim != Vector2.ZERO else 0.0
	flash.arc_degrees = p_arc_degrees
	flash.radius_from = reach
	flash.radius_to = reach
	flash.color = p_color
	flash.width = p_width
	flash.duration = p_duration
	flash.fill_alpha = p_fill_alpha
	return _add(parent, flash, origin)


## A ring at `origin` growing from `r_from` to `r_to`.
static func ring(parent: Node, origin: Vector2, r_from: float, r_to: float, p_color: Color, p_width: float,
		p_duration: float) -> ArcFlash:
	var flash: ArcFlash = ArcFlash.new()
	flash.arc_degrees = 360.0
	flash.radius_from = r_from
	flash.radius_to = r_to
	flash.color = p_color
	flash.width = p_width
	flash.duration = p_duration
	return _add(parent, flash, origin)


static func _add(parent: Node, flash: ArcFlash, origin: Vector2) -> ArcFlash:
	flash.name = "ArcFlash"
	flash.position = InterpolatedBody.pixel_round(origin)
	flash.z_index = 1
	if parent != null:
		parent.add_child(flash)
	return flash


func _process(delta: float) -> void:
	advance(delta)


## Advances the flash; frees it when done. Returns false once done.
func advance(delta: float) -> bool:
	_elapsed += delta
	if _elapsed >= duration:
		queue_free()
		return false
	queue_redraw()
	return true


## 0..1 through the flash's life.
func progress() -> float:
	return clampf(_elapsed / duration, 0.0, 1.0) if duration > 0.0 else 1.0


func _draw() -> void:
	var t: float = progress()
	var alpha: float = 1.0 if t <= SWEEP_PART else 1.0 - (t - SWEEP_PART) / (1.0 - SWEEP_PART)
	var r: float = roundf(lerpf(radius_from, radius_to, t))
	if r <= 0.0 or alpha <= 0.0:
		return
	var c: Color = Color(color, color.a * alpha)
	if arc_degrees >= 360.0:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, maxi(16, int(r * 1.5)), c, width, false)
		return
	var half: float = deg_to_rad(arc_degrees * 0.5)
	var sweep: float = clampf(t / SWEEP_PART, 0.0, 1.0)
	var a0: float = angle - half
	var a1: float = a0 + 2.0 * half * sweep
	if a1 - a0 <= 0.001:
		return
	var points: int = maxi(4, int(r * (a1 - a0) * 0.75))
	if fill_alpha > 0.0:
		var poly: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
		for i: int in points + 1:
			poly.append(Vector2.from_angle(lerpf(a0, a1, float(i) / float(points))) * r)
		draw_colored_polygon(poly, Color(color, fill_alpha * alpha))
	draw_arc(Vector2.ZERO, r, a0, a1, points + 1, c, width, false)
