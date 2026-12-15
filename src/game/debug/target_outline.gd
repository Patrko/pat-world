class_name TargetOutline
extends Node2D
## The interaction target outline of the HUD (SPEC 8): a 1 px dashed line (2 on, 2 off)
## around the target tile, drawn as single pixels so it stays crisp. It lives in the
## world (main.gd moves it to the target) but uses an unshaded material, so the night
## tint (NightTint, a CanvasModulate) and 2D lights leave it at full colour like the
## rest of the HUD. Only this outline is drawn; the HUD's prompt sits next to it.
## show_tile() / hide(). View only.

## Palette GOLD (tools/gen_placeholder_art.gd), the UI highlight colour.
const COLOR: Color = Color("f5c542")
const DASH: int = 2

const _TILE: int = WorldMap.TILE_SIZE


func _init() -> void:
	name = "TargetOutline"
	visible = false
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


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
