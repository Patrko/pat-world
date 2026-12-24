class_name ShootingStars
extends Node2D
## Shooting stars across the top of the picture in a night with a meteor shower (SPEC 11.7):
## at most MAX at a time, a bright head and a tail of a few pixels, drawn by one node that does
## nothing in every other night. It lives in SkyCanvas's place on the screen but takes no tint.
## View only.

const MAX: int = 3
const GAP: Vector2 = Vector2(0.5, 2.2)
const SPEED: Vector2 = Vector2(-250, 92)
const TAIL: int = 26
const TOP_PART: float = 0.3
const HEAD: Color = Color("ffffff")
const NEAR: Color = Color("ffc8ff")
const FAR: Color = Color("a050ff")


class Star:
	var at: Vector2 = Vector2.ZERO
	var age: float = 0.0
	var life: float = 0.6


var stars: Array[Star] = []
var _wait: float = 0.3
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	name = "ShootingStars"
	visible = false
	light_mask = 0
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = light


## True in the dusk and night of a meteor shower while meteors are still to come. Pure.
static func is_night_of(state: GameState) -> bool:
	return state.world.events.meteors_left > 0


func update(shows: bool, area: Vector2, delta: float) -> void:
	if not shows and stars.is_empty():
		visible = false
		return
	visible = true
	_wait -= delta
	if shows and _wait <= 0.0 and stars.size() < MAX:
		_wait = _rng.randf_range(GAP.x, GAP.y)
		var star: Star = Star.new()
		star.at = Vector2(_rng.randf_range(0.25, 1.1) * area.x, _rng.randf_range(0.0, TOP_PART) * area.y - 20.0)
		star.life = _rng.randf_range(0.45, 0.8)
		stars.append(star)
	for i: int in range(stars.size() - 1, -1, -1):
		stars[i].age += delta
		stars[i].at += SPEED * delta
		if stars[i].age >= stars[i].life:
			stars.remove_at(i)
	queue_redraw()


func _draw() -> void:
	var back: Vector2 = -SPEED.normalized()
	for star: Star in stars:
		var fade: float = clampf(minf(star.age * 8.0, (star.life - star.age) * 5.0), 0.0, 1.0)
		for i: int in range(TAIL, 0, -2):
			var part: float = float(i) / float(TAIL)
			draw_rect(Rect2((star.at + back * float(i)).floor(), Vector2(2, 1)), Color(NEAR.lerp(FAR, part), fade * (1.0 - part)))
		var head: Vector2 = star.at.floor()
		draw_rect(Rect2(head - Vector2(1, 0), Vector2(3, 1)), Color(HEAD, fade))
		draw_rect(Rect2(head - Vector2(0, 1), Vector2(1, 3)), Color(HEAD, fade))
