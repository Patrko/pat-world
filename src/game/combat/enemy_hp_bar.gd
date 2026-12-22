class_name EnemyHpBar
extends Node2D
## Enemy HP bar (SPEC 8): a WIDTH x HEIGHT px bar centred over the enemy, GAP_PX above
## the top of its visible art, shown only once the enemy has been damaged (is_shown()).
## Track in the bar-track colour, fill in the health colour from the left, at least one
## pixel while HP is left. Drawn above the world (z_index) and unshaded, so the night
## tint does not touch it, like the rest of the HUD. Child of an EnemyView (origin =
## the feet). View only.

const WIDTH: int = 16
const HEIGHT: int = 2
## Empty pixels between the bar and the top of the sprite.
const GAP_PX: int = 3
## SPEC 9.1 palette: UI_TRACK bar track, RED health.
const TRACK_COLOR: Color = Color("150e26")
const FILL_COLOR: Color = Color("ff4d4d")
const Z_INDEX: int = 10

var hp: int = 0
var max_hp: int = 1


func _init() -> void:
	name = "HpBar"
	z_index = Z_INDEX
	visible = false
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


## True when the bar shows: alive and damaged at least once (`was_hit`, or below full
## HP, e.g. after loading a save).
static func is_shown(p_hp: int, p_max_hp: int, was_hit: bool) -> bool:
	return p_hp > 0 and (was_hit or p_hp < p_max_hp)


## Filled pixels of the WIDTH px bar: proportional, rounded up, at least 1 while
## `p_hp` > 0, 0 at 0 HP.
static func fill_width(p_hp: int, p_max_hp: int) -> int:
	if p_hp <= 0 or p_max_hp <= 0:
		return 0
	return clampi(ceili(float(WIDTH) * float(p_hp) / float(p_max_hp)), 1, WIDTH)


## Top-left of the bar relative to the feet for art `art_height` px tall.
static func offset_for(art_height: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2(-WIDTH / 2, -art_height - GAP_PX - HEIGHT)


## Places the bar for art `art_height` px tall and shows `p_hp` of `p_max_hp`.
func set_values(p_hp: int, p_max_hp: int, was_hit: bool, art_height: int) -> void:
	position = offset_for(art_height)
	var changed: bool = p_hp != hp or p_max_hp != max_hp
	hp = p_hp
	max_hp = maxi(p_max_hp, 1)
	visible = is_shown(hp, max_hp, was_hit)
	if changed:
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, 0, WIDTH, HEIGHT), TRACK_COLOR)
	var fill: int = fill_width(hp, max_hp)
	if fill > 0:
		draw_rect(Rect2(0, 0, fill, HEIGHT), FILL_COLOR)
