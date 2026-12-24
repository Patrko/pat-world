class_name BurningGroundView
extends Node2D
## The burning tiles of the ground (BurningGround): a flame picture on each, every tile in its
## own rhythm; the last second they burn low and go out in steps. One node draws them all,
## under everything that stands. centers() gives the few places that throw light at night.
## View only.

const ID: StringName = &"burning_ground"
const FPS: float = 8.0
const LOW_TICKS: int = 24
const LIGHT_CELL: int = 48
const MAX_LIGHTS: int = 3

var _tiles: Array[Vector3i] = []
var _was_drawn: bool = false
var _time: float = 0.0
var _step: int = -1


func _init() -> void:
	name = "BurningGround"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = light


func update(state: GameState, view: Rect2, delta: float) -> void:
	_time += delta
	_tiles.clear()
	for tile: Vector2i in state.world.burning_ground:
		if not view.has_point(Vector2(tile * WorldMap.TILE_SIZE)):
			continue
		var left: int = state.world.burning_ground[tile].x - state.tick
		if left > 0:
			_tiles.append(Vector3i(tile.x, tile.y, left))
	if not _tiles.is_empty() or _was_drawn:
		_was_drawn = not _tiles.is_empty()
		queue_redraw()


## Tiles drawn now.
func count() -> int:
	return _tiles.size()


## Middles of the largest groups of flames, at most MAX_LIGHTS.
func centers() -> Array[Vector2]:
	var sums: Dictionary[Vector2i, Vector3] = {}
	for tile: Vector3i in _tiles:
		var at: Vector2 = Vector2(tile.x, tile.y) * WorldMap.TILE_SIZE + Vector2(8, 8)
		var cell: Vector2i = Vector2i(at) / LIGHT_CELL
		sums[cell] = sums.get(cell, Vector3.ZERO) + Vector3(at.x, at.y, 1.0)
	var groups: Array[Vector3] = sums.values()
	groups.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
	var out: Array[Vector2] = []
	for i: int in mini(groups.size(), MAX_LIGHTS):
		out.append(Vector2(groups[i].x, groups[i].y) / groups[i].z)
	return out


func _draw() -> void:
	var start: int = Time.get_ticks_usec()
	var sheet: FxSheet = FxSheet.of(ID)
	for tile: Vector3i in _tiles:
		var kind: int = TerrainTiles.variant_index(Vector2i(tile.x, tile.y), 8)
		var frame: int = (kind & 1) * 4 + (int(_time * FPS) + kind) % 4
		var alpha: float = 1.0 if tile.z > LOW_TICKS else ceilf(float(tile.z) / float(LOW_TICKS) * 3.0) / 3.0
		draw_texture_rect_region(sheet.texture, Rect2(Vector2(tile.x, tile.y) * WorldMap.TILE_SIZE, Vector2(sheet.cell)),
				sheet.region(frame), Color(1.0, 1.0, 1.0, alpha))
	FxCanvas.draw_usec += Time.get_ticks_usec() - start
