class_name PuddlesView
extends Node2D
## Puddles on natural ground while it rains and for a while after (WeatherFade.wetness): always
## on the same tiles, picked by a hash of the tile. One node, drawn again when the camera
## reaches new tiles or the ripples change. View only.

## One tile in this many.
const RARITY: int = 41
const ALPHA: float = 0.6
const GROUNDS: Array[int] = [Terrain.GRASS, Terrain.DIRT, Terrain.FOREST, Terrain.ROCKY]
const CHECK_SECONDS: float = 1.0
const TILE: int = WorldMap.TILE_SIZE

var _window: Rect2i = Rect2i()
var _places: Array[Vector2i] = []
var _check: float = 0.0
var _time: float = 0.0
var _step: int = -1


func _init() -> void:
	name = "Puddles"
	visible = false
	light_mask = 0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func update(state: GameState, wetness: float, view: Rect2, delta: float) -> void:
	visible = wetness > 0.0
	if not visible:
		return
	# In steps: they grow in and dry up without a smooth ghost.
	modulate.a = ALPHA * ceilf(wetness * 5.0) / 5.0
	_time += delta
	_check -= delta
	var first: Vector2i = WorldMap.world_to_tile(view.position) - Vector2i(2, 2)
	var window: Rect2i = Rect2i(first, WorldMap.world_to_tile(view.end) + Vector2i(3, 3) - first)
	var step: int = int(_time * 2.0)
	if window != _window or _check <= 0.0:
		_window = window
		_check = CHECK_SECONDS
		_places = places_in(state, window)
	elif step == _step:
		return
	_step = step
	queue_redraw()


func count() -> int:
	return _places.size()


## Tiles of `window` with a puddle. Pure.
static func places_in(state: GameState, window: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(window.position.y, window.end.y):
		for x: int in range(window.position.x, window.end.x):
			var tile: Vector2i = Vector2i(x, y)
			if hash(tile) % RARITY == 0 and _is_open(state, tile) and _is_open(state, tile + Vector2i.LEFT) \
					and _is_open(state, tile + Vector2i.RIGHT):
				out.append(tile)
	return out


## Ground without anything on it, all around too (no puddle over a shore).
static func _is_open(state: GameState, tile: Vector2i) -> bool:
	var world: WorldState = state.world
	if not world.map.in_bounds(tile) or world.structures.has(tile) or world.floors.has(tile) \
			or world.tile_overrides.has(tile) or world.roofs.has(tile) or world.map.is_solid_footprint(tile) \
			or not world.node_id_at(tile).is_empty():
		return false
	var ground: int = world.map.terrain_at(tile)
	return GROUNDS.has(ground) and world.map.terrain_at(tile + Vector2i.UP) == ground \
			and world.map.terrain_at(tile + Vector2i.DOWN) == ground


func _draw() -> void:
	var sheet: FxSheet = FxSheet.of(&"puddle")
	for tile: Vector2i in _places:
		var kind: int = posmod(hash(tile) >> 8, 3)
		var at: Vector2 = Vector2(tile * TILE) + Vector2(8, 9) - Vector2(sheet.anchor)
		draw_texture_rect_region(sheet.texture, Rect2(at, Vector2(sheet.cell)),
				sheet.region(kind * 2 + posmod(_step + tile.x, 2)))
