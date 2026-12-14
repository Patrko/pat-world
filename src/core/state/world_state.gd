class_name WorldState
extends RefCounted
## The world: its seed and size, plus what changed from the generated terrain.
## The generated base layer (`map`) is not stored; worldgen rebuilds it from `seed`.

const TILE_SIZE: int = 16
const DEFAULT_WIDTH: int = 256
const DEFAULT_HEIGHT: int = 256

@warning_ignore("shadowed_global_identifier")
var seed: int = 0
## Size in tiles.
var width: int = DEFAULT_WIDTH
var height: int = DEFAULT_HEIGHT
## Tile coordinate -> tile id, for tiles that differ from the generated terrain.
var tile_overrides: Dictionary[Vector2i, int] = {}
## Tile coordinate -> structure data (placeholder until base building). Values must be
## JSON-native: numbers come back from a save as float.
var structures: Dictionary[Vector2i, Dictionary] = {}
## Tile coordinate -> crop data (placeholder until farming). Same rules as structures.
var crops: Dictionary[Vector2i, Dictionary] = {}
## Generated base layer for `seed`, `width` and `height`. Cached, not serialized: null
## until regenerate_map() runs. GameState.create() and GameState.from_dict() call it,
## so every game state has its map; WorldState.from_dict() alone does not.
var map: WorldMap = null


func _init(p_seed: int = 0) -> void:
	seed = p_seed


## Rebuilds `map` from `seed`, `width` and `height` (deterministic: the same values
## always give the same map). Call after creating or restoring a world, and after
## changing its seed or size.
func regenerate_map() -> void:
	map = WorldGen.generate(seed, width, height)


## Pixel position of the centre of tile `tile`.
static func tile_center(tile: Vector2i) -> Vector2:
	return Vector2(tile * TILE_SIZE) + Vector2(TILE_SIZE, TILE_SIZE) * 0.5


## Pixel position of the centre of the middle tile of the map.
func center_position() -> Vector2:
	@warning_ignore("integer_division")
	return tile_center(Vector2i(width / 2, height / 2))


func to_dict() -> Dictionary:
	var tiles_out: Dictionary = {}
	for tile: Vector2i in tile_overrides:
		tiles_out[SerialUtil.vec2i_key(tile)] = tile_overrides[tile]
	return {
		"seed": SerialUtil.int64_to_hex(seed),
		"width": width,
		"height": height,
		"tile_overrides": tiles_out,
		"structures": _data_map_to_dict(structures),
		"crops": _data_map_to_dict(crops),
	}


static func from_dict(d: Dictionary) -> WorldState:
	var w: WorldState = WorldState.new(SerialUtil.int64_from_hex(d.get("seed"), 0))
	w.width = SerialUtil.to_int(d.get("width"), DEFAULT_WIDTH)
	w.height = SerialUtil.to_int(d.get("height"), DEFAULT_HEIGHT)
	var tiles: Dictionary = SerialUtil.to_dict(d.get("tile_overrides"))
	for key: Variant in tiles:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		if SerialUtil.vec2i_key(tile) == str(key):
			w.tile_overrides[tile] = SerialUtil.to_int(tiles[key], 0)
	_data_map_from_dict(SerialUtil.to_dict(d.get("structures")), w.structures)
	_data_map_from_dict(SerialUtil.to_dict(d.get("crops")), w.crops)
	return w


static func _data_map_to_dict(map: Dictionary[Vector2i, Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in map:
		out[SerialUtil.vec2i_key(tile)] = map[tile].duplicate(true)
	return out


## Fills `out` from a saved "x,y" -> Dictionary map, skipping malformed entries.
static func _data_map_from_dict(saved: Dictionary, out: Dictionary[Vector2i, Dictionary]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		var value: Variant = saved[key]
		if SerialUtil.vec2i_key(tile) == str(key) and value is Dictionary:
			var entry: Dictionary = value
			out[tile] = entry.duplicate(true)
