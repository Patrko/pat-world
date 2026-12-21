class_name DashedTileOutline
extends Node2D
## A 1 px dashed outline (DASH on, DASH off, clockwise so corners stay round) around one
## tile in `color`, drawn as single pixels like TargetOutline, unshaded (the night tint
## and lights leave it at full colour). Used by BuildPreview for the hammer's removal
## target. show_tile() / visible = false. View only.

const DASH: int = 2
const Z_INDEX: int = 5

var color: Color = Color("ff4d4d") # RED (SPEC 9.1)

const _TILE: int = WorldMap.TILE_SIZE


func _init() -> void:
	name = "DashedTileOutline"
	visible = false
	z_index = Z_INDEX
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


## Shows the outline around `tile`.
func show_tile(tile: Vector2i) -> void:
	var p: Vector2 = Vector2(tile * _TILE)
	if p != position or not visible:
		position = p
		visible = true
		queue_redraw()


## Pixels of the dashed border of a TILE px square (relative to its top-left).
static func dash_pixels() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var last: int = _TILE - 1
	var perimeter: int = 4 * last
	for i: int in perimeter:
		@warning_ignore("integer_division")
		if (i / DASH) % 2 != 0:
			continue
		if i < last:
			out.append(Vector2i(i, 0))
		elif i < 2 * last:
			out.append(Vector2i(last, i - last))
		elif i < 3 * last:
			out.append(Vector2i(last - (i - 2 * last), last))
		else:
			out.append(Vector2i(0, last - (i - 3 * last)))
	return out


func _draw() -> void:
	for p: Vector2i in dash_pixels():
		draw_rect(Rect2(Vector2(p), Vector2.ONE), color)
