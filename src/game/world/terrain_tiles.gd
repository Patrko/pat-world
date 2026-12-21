class_name TerrainTiles
extends RefCounted
## The terrain TileSet, built in code from assets/placeholder/terrain/terrain.png and
## terrain.json. Deterministic: the same files always give the same TileSet. Built once
## per run and shared (shared()).
##
## One atlas source (SOURCE_ID) on the imported terrain.png, with the atlas layout of
## terrain.json:
## - row 0 and the last row: base tiles and their variants. Deep and shallow water (and
##   their sparkle variants) play their 2 frames as a tile animation,
##   WATER_FRAME_SECONDS per frame.
## - rows 1..: the dual-grid transition sets, mask m at column m. The art leaves each
##   tile's lower-material area transparent, so a layer only adds its upper material and
##   its edge shading, and the layers below show through. deep_over_shallow animates in
##   step with the water base tiles (frame 1 one atlas row below frame 0).
##
## Variants are picked by a stable hash of the tile (variant_index()), weighted by
## terrain.json "variant_weights" (e.g. grass: mostly plain, a tuft, a soft patch or a
## single flower now and then): a variant of weight w appears w times in the option
## lists. A variant may be the first frame of an animation (water sparkles).

const TERRAIN_JSON: String = "res://assets/placeholder/terrain/terrain.json"
const SOURCE_ID: int = 0
const TILE: int = 16
const WATER_FRAME_SECONDS: float = 0.8

## Transition set (terrain.json "transitions") drawn by each DualGrid layer, in
## DualGrid.LAYER_* order.
const TRANSITION_SETS: Array[String] = [
	"deep_over_shallow", "sand_over_water", "grass_over_sand", "dirt_over_grass",
	"forest_over_grass", "rocky_over_grass",
]

## Base-layer material per terrain id: a terrain.json tile, variant group or animation.
const GROUND_MATERIALS: Dictionary = {
	Terrain.WATER_DEEP: "water_deep",
	Terrain.WATER_SHALLOW: "water_shallow",
	Terrain.SAND: "sand",
	Terrain.GRASS: "grass",
	Terrain.FOREST: "forest_floor",
	Terrain.DIRT: "dirt",
	Terrain.ROCKY: "rocky",
}

var tile_set: TileSet = null
## terrain.json tile name -> atlas coords.
var coords: Dictionary[StringName, Vector2i] = {}
## Per terrain id: Array of atlas coords, one entry per unit of variant weight (see
## variant_index()).
var ground: Array[Array] = []
## Base tile under land tiles at a border (DualGrid "edge" tiles): the lower material
## of the first transition set (shallow water, the root of the material tree), which
## the layers then cover.
var edge_ground: Vector2i = Vector2i.ZERO
## Atlas row of each DualGrid layer's transition set (frame 0).
var transition_rows: PackedInt32Array = PackedInt32Array()
## Per DualGrid layer: Array of atlas coords drawn (by variant_index() of the display
## cell) where the layer's mask is full: the set's "fill" from terrain.json.
var layer_fills: Array[Array] = []
## Problems found while building (logged once by shared()).
var errors: PackedStringArray = PackedStringArray()

var _variants: Dictionary = {}
var _weights: Dictionary = {}
var _animations: Dictionary = {}

static var _shared: TerrainTiles = null


## The TileSet for this run, built on first use.
static func shared() -> TerrainTiles:
	if _shared == null:
		_shared = build_from(TERRAIN_JSON)
		for problem: String in _shared.errors:
			push_error("TerrainTiles: %s" % problem)
	return _shared


## Builds the tiles from a terrain.json. Its "image" path is relative to the art root,
## the folder above the json (assets/placeholder/). Problems go to `errors`, not the log.
static func build_from(json_path: String) -> TerrainTiles:
	var tiles: TerrainTiles = TerrainTiles.new()
	tiles._build(json_path)
	return tiles


## Stable variant for `tile` among `count` variants: the same tile always gets the same
## variant, whatever the build order.
static func variant_index(tile: Vector2i, count: int) -> int:
	if count <= 1:
		return 0
	var h: int = ((tile.x * 73856093) ^ (tile.y * 19349663)) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return h % count


## Atlas coords of the base tile for terrain id `terrain` on `tile`.
func ground_coords(terrain: int, tile: Vector2i) -> Vector2i:
	var options: Array = ground[terrain] if terrain >= 0 and terrain < ground.size() else ground[0]
	var picked: Vector2i = options[variant_index(tile, options.size())]
	return picked


## Atlas coords for display cell `cell` of DualGrid layer `layer` with `mask` (1..15).
func edge_coords(layer: int, cell: Vector2i, mask: int) -> Vector2i:
	if mask == DualGrid.FULL:
		var options: Array = layer_fills[layer]
		var picked: Vector2i = options[variant_index(cell, options.size())]
		return picked
	return Vector2i(mask, transition_rows[layer])


func _build(json_path: String) -> void:
	var text: String = FileAccess.get_file_as_string(json_path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		errors.append("cannot read %s" % json_path)
		return
	var info: Dictionary = parsed
	var tiles_info: Dictionary = info.get("tiles", {})
	for tile_name: String in tiles_info:
		var pair: Array = tiles_info[tile_name]
		coords[StringName(tile_name)] = Vector2i(int(pair[0]), int(pair[1]))
	_animations = info.get("animations", {})
	_variants = info.get("variants", {})
	_weights = info.get("variant_weights", {})
	var transitions: Dictionary = info.get("transitions", {})

	for terrain: int in Terrain.COUNT:
		ground.append(_material_tiles(str(GROUND_MATERIALS[terrain])))

	if TRANSITION_SETS.size() != DualGrid.LAYER_COUNT:
		errors.append("%d transition sets for %d DualGrid layers" % [TRANSITION_SETS.size(),
				DualGrid.LAYER_COUNT])
	for set_name: String in TRANSITION_SETS:
		if not transitions.has(set_name):
			errors.append("missing transition set %s" % set_name)
			transition_rows.append(0)
			layer_fills.append([Vector2i.ZERO])
			continue
		var set_info: Dictionary = transitions[set_name]
		transition_rows.append(int(set_info.get("row", 0)))
		layer_fills.append(_material_tiles(str(set_info.get("fill", set_info.get("upper", "")))))
		if transition_rows.size() == 1:
			var lower: Array = _material_tiles(str(set_info.get("lower", "")))
			edge_ground = lower[0]

	var image_path: String = json_path.get_base_dir().get_base_dir().path_join(str(info.get("image", "")))
	var texture: Texture2D = load(image_path) as Texture2D
	if texture == null:
		errors.append("cannot load %s" % image_path)
		return

	var source: TileSetAtlasSource = TileSetAtlasSource.new()
	source.texture = texture
	source.texture_region_size = Vector2i(TILE, TILE)
	# Animation frames after the first must stay free cells in the atlas. Frames lie left
	# to right (animation columns 0) or top to bottom (1 column).
	var frame_cells: Dictionary[Vector2i, bool] = {}
	var animated: Dictionary[Vector2i, Vector2i] = {} # first frame -> (frames, columns)
	for anim_name: String in _animations:
		var frames: Array = _animations[anim_name]
		var first: Vector2i = _tile(StringName(str(frames[0])))
		var step: Vector2i = Vector2i(1, 0)
		if frames.size() > 1:
			step = _tile(StringName(str(frames[1]))) - first
			if step != Vector2i(1, 0) and step != Vector2i(0, 1):
				errors.append("animation %s: frame 1 is not right of or below frame 0" % anim_name)
		for i: int in range(1, frames.size()):
			var frame: Vector2i = _tile(StringName(str(frames[i])))
			if frame != first + step * i:
				errors.append("animation %s: frame %d is not next to frame %d" % [anim_name, i, i - 1])
			frame_cells[frame] = true
		animated[first] = Vector2i(frames.size(), 1 if step == Vector2i(0, 1) else 0)
	for tile_name: StringName in coords:
		var c: Vector2i = coords[tile_name]
		if not frame_cells.has(c) and not source.has_tile(c):
			source.create_tile(c)
	for first: Vector2i in animated:
		var frames_count: int = animated[first].x
		source.set_tile_animation_columns(first, animated[first].y)
		source.set_tile_animation_frames_count(first, frames_count)
		for i: int in frames_count:
			source.set_tile_animation_frame_duration(first, i, WATER_FRAME_SECONDS)

	tile_set = TileSet.new()
	tile_set.tile_size = Vector2i(TILE, TILE)
	tile_set.add_source(source, SOURCE_ID)


## Atlas coords of a material: its variants (each repeated by its weight), the first
## frame of its animation, or the tile of that name.
func _material_tiles(material: String) -> Array:
	var names: Array = []
	var repeat: Array = []
	if _variants.has(material):
		names = _variants[material]
		repeat = _weights.get(material, [])
		if not repeat.is_empty() and repeat.size() != names.size():
			errors.append("variant_weights of %s: %d weights for %d variants" % [material, repeat.size(),
					names.size()])
			repeat = []
	elif _animations.has(material):
		var frames: Array = _animations[material]
		names = [frames[0]]
	else:
		names = [material]
	var out: Array = []
	for i: int in names.size():
		var c: Vector2i = _tile(StringName(str(names[i])))
		var times: int = int(repeat[i]) if not repeat.is_empty() else 1
		for _n: int in maxi(times, 1):
			out.append(c)
	return out


func _tile(tile_name: StringName) -> Vector2i:
	if not coords.has(tile_name):
		errors.append("unknown tile %s" % tile_name)
		return Vector2i.ZERO
	return coords[tile_name]
