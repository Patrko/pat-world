class_name TargetOutline
extends Node2D
## Temporary (task 6b; the HUD task restyles it): a 1 px dashed outline (2 on, 2 off)
## around the interaction target tile, drawn as single pixels so it stays crisp.
## show_tile() / hide(). View only.

## Palette GOLD (tools/gen_placeholder_art.gd), the UI highlight colour.
const COLOR: Color = Color("f5c542")
const DASH: int = 2

const _TILE: int = WorldMap.TILE_SIZE


func _init() -> void:
	name = "TargetOutline"
	visible = false


## Shows the outline around `tile`.
func show_tile(tile: Vector2i) -> void:
	position = Vector2(tile * _TILE)
	visible = true


func _draw() -> void:
	# Walk the 4 * (TILE - 1) border pixels clockwise so the dashes run on round corners.
	var last: int = _TILE - 1
	var perimeter: int = 4 * last
	for i: int in perimeter:
		@warning_ignore("integer_division")
		if (i / DASH) % 2 != 0:
			continue
		var p: Vector2i
		if i < last:
			p = Vector2i(i, 0)
		elif i < 2 * last:
			p = Vector2i(last, i - last)
		elif i < 3 * last:
			p = Vector2i(last - (i - 2 * last), last)
		else:
			p = Vector2i(0, last - (i - 3 * last))
		draw_rect(Rect2(Vector2(p), Vector2.ONE), COLOR)
