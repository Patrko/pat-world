class_name ShelterMask
extends RefCounted
## The room or roof the player is under (Weather.is_sheltered), as a picture with one pixel per
## tile, for the weather shaders: nothing falls there while he is in it, so he sees the rain
## outside of the walls. `inside` fades 0..1. For a player in the open it costs one question per
## tile walked. View only.

const SIZE: int = 48
const FADE_SECONDS: float = 0.4
## Walls and roofs change: asked again this often.
const CHECK_SECONDS: float = 0.5
const MAX_TILES: int = 600

var inside: float = 0.0
var is_sheltered: bool = false
var origin: Vector2i = Vector2i.ZERO
var tiles: Dictionary[Vector2i, bool] = {}
var _tile: Vector2i = Vector2i(-9999, -9999)
var _check: float = 0.0
var _image: Image = null
var _texture: ImageTexture = null
var _known: bool = false


## One frame with the player's feet on `tile`.
func update(state: GameState, tile: Vector2i, delta: float) -> void:
	_check -= delta
	if tile != _tile or _check <= 0.0:
		_tile = tile
		_check = CHECK_SECONDS
		is_sheltered = Weather.is_sheltered(state, tile)
		if is_sheltered:
			var now: Dictionary[Vector2i, bool] = covered_tiles(state, tile)
			if now != tiles:
				tiles = now
				origin = tile - Vector2i(SIZE, SIZE) / 2
				_paint()
	var target: float = 1.0 if is_sheltered else 0.0
	inside = move_toward(inside, target, delta / FADE_SECONDS) if _known else target
	_known = true


## The next update() shows what is there without a fade.
func forget() -> void:
	_known = false
	_check = 0.0


func apply_to(look: ShaderMaterial) -> void:
	look.set_shader_parameter(&"inside", inside)
	if inside > 0.0:
		look.set_shader_parameter(&"mask", _texture)
		look.set_shader_parameter(&"mask_origin", Vector2(origin))
		look.set_shader_parameter(&"mask_size", float(SIZE))


## Tiles that stay dry around a player on the sheltered `tile`: the roof over him as far as it
## goes, and the room he is in with its walls. Pure.
static func covered_tiles(state: GameState, tile: Vector2i) -> Dictionary[Vector2i, bool]:
	var out: Dictionary[Vector2i, bool] = {}
	if state.world.roofs.has(tile):
		_spread(tile, out, func(at: Vector2i) -> bool: return state.world.roofs.has(at))
	if Shelter.is_in_room(state, tile):
		var room: Dictionary[Vector2i, bool] = {}
		_spread(tile, room, func(at: Vector2i) -> bool: return not _is_wall(state, at))
		for at: Vector2i in room:
			out[at] = true
			for y: int in range(-1, 2):
				for x: int in range(-1, 2):
					out[at + Vector2i(x, y)] = true
	return out


static func _is_wall(state: GameState, at: Vector2i) -> bool:
	return Building.is_wall_at(state.world, at) or state.world.map.is_solid_footprint(at)


static func _spread(from: Vector2i, out: Dictionary[Vector2i, bool], takes: Callable) -> void:
	out[from] = true
	var open: Array[Vector2i] = [from]
	while not open.is_empty() and out.size() < MAX_TILES:
		var at: Vector2i = open.pop_back()
		for step: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = at + step
			if not out.has(next) and takes.call(next):
				out[next] = true
				open.append(next)


func _paint() -> void:
	if _image == null:
		_image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_L8)
	_image.fill(Color.BLACK)
	for at: Vector2i in tiles:
		var cell: Vector2i = at - origin
		if cell.x >= 0 and cell.y >= 0 and cell.x < SIZE and cell.y < SIZE:
			_image.set_pixelv(cell, Color.WHITE)
	if _texture == null:
		_texture = ImageTexture.create_from_image(_image)
	else:
		_texture.update(_image)
