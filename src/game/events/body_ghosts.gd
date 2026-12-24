class_name BodyGhosts
extends Node2D
## Fading copies of bodies on the ground layer: the trail of swift enemies and what is left of
## one that goes up in smoke. One node draws them all and sleeps while there are none.
## View only.

const MAX: int = 48


class Ghost:
	var texture: Texture2D = null
	var rect: Rect2 = Rect2()
	var color: Color = Color.WHITE
	var age: float = 0.0
	var life: float = 0.3


var ghosts: Array[Ghost] = []


func _init() -> void:
	name = "BodyGhosts"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## A copy of how `body` looks now, standing at `feet`.
func add(body: AnimatedCharacter, feet: Vector2, color: Color, life: float) -> void:
	var picture: Texture2D = body.current_texture()
	if picture == null:
		return
	if ghosts.size() >= MAX:
		ghosts.pop_front()
	var ghost: Ghost = Ghost.new()
	ghost.texture = picture
	var factor: float = body.body_scale()
	ghost.rect = Rect2((InterpolatedBody.pixel_round(feet) + body.frame_offset() * factor).round(), picture.get_size() * factor)
	ghost.color = color
	ghost.life = life
	ghosts.append(ghost)


func advance(delta: float) -> void:
	if ghosts.is_empty():
		return
	for i: int in range(ghosts.size() - 1, -1, -1):
		ghosts[i].age += delta
		if ghosts[i].age >= ghosts[i].life:
			ghosts.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for ghost: Ghost in ghosts:
		draw_texture_rect(ghost.texture, ghost.rect, false, Color(ghost.color, ghost.color.a * (1.0 - ghost.age / ghost.life)))
