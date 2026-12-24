class_name SkyCanvas
extends Node2D
## The screen as a place in the world: what hangs in it is drawn in whole pixels of the screen
## (or in blocks of pixel_size() of them at zoom 2 and up) at every camera zoom, but still takes
## the day/night tint and sorts below the health bars. fit() every frame after the camera
## moved. It also tells the weather shaders where the world and the shelter are. View only.

const Z_INDEX: int = 5

var mask: ShelterMask = ShelterMask.new()
var _screen: Vector2 = Vector2(480, 270)
var _zoom: float = 1.0
var _pixel: int = 1
## World position of the top left corner of the screen.
var _origin: Vector2 = Vector2.ZERO
var _known: bool = false


func _init() -> void:
	name = "Sky"
	z_index = Z_INDEX
	top_level = true


## The camera's picture: `to_screen` from the world to a screen of `screen` px. Returns how
## far the world moved on the screen since the last frame, in pixels of this canvas.
func fit(to_screen: Transform2D, screen: Vector2) -> Vector2:
	_screen = screen
	var zoom: float = maxf(to_screen.get_scale().x, 0.01)
	var origin: Vector2 = to_screen.affine_inverse() * Vector2.ZERO
	var moved: Vector2 = (_origin - origin) * zoom / float(maxi(floori(zoom + 0.01), 1))
	if not _known or not is_equal_approx(zoom, _zoom) or moved.length() > screen.x:
		moved = Vector2.ZERO
	_known = true
	_zoom = zoom
	_pixel = maxi(floori(zoom + 0.01), 1)
	_origin = origin
	transform = to_screen.affine_inverse() * Transform2D(0.0, Vector2.ONE * float(_pixel), 0.0, Vector2.ZERO)
	return moved


## Screen pixels per pixel of this canvas: 1 at zoom 1 and 1.5, 2 at zoom 2.
func pixel_size() -> int:
	return _pixel


## Size of the screen in pixels of this canvas.
func area() -> Vector2:
	return (_screen / float(_pixel)).ceil()


func world_per_pixel() -> float:
	return float(_pixel) / _zoom


## The part of the world on the screen.
func world_rect() -> Rect2:
	return Rect2(_origin, _screen / _zoom)


func apply_to(look: ShaderMaterial) -> void:
	look.set_shader_parameter(&"world_origin", _origin)
	look.set_shader_parameter(&"world_per_pixel", world_per_pixel())
	mask.apply_to(look)
