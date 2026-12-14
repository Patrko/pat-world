class_name TerrainTiles
extends RefCounted
## The terrain TileSet, built in code from assets/placeholder/terrain/terrain.png and
## terrain.json. Deterministic: the same files always give the same TileSet. Built once
## per run and shared (shared()).
##
## One atlas source (SOURCE_ID) with the atlas layout of terrain.json:
## - row 0: base tiles. Deep and shallow water play their 2 frames as a tile animation,
##   WATER_FRAME_SECONDS per frame.
## - rows 1-4: the dual-grid transition sets, mask m at column m.
##
## The art draws every transition tile opaque: the upper material plus the lower one.
## Here each transition pixel that equals the lower material's base tile at the same
## spot is made transparent, so a transition tile only adds the upper material and its
## edge details (foam, shadows, specks) and lets the layers below show through. That
## keeps cells where three materials meet (water, sand and grass, say) correct, and
## animated water shows under the shoreline.

const TERRAIN_JSON: String = "res://assets/placeholder/terrain/terrain.json"
const SOURCE_ID: int = 0
const TILE: int = 16
const WATER_FRAME_SECONDS: float = 0.8

## Transition set (terrain.json "transitions") drawn by each DualGrid layer.
const TRANSITION_SETS: Array[String] = [
	"sand_over_water", "grass_over_sand", "forest_over_grass", "rocky_over_grass",
]

## Base-layer material per terrain id: a terrain.json tile, variant group or animation.
## Dirt shows grass on the base layer; the dirt layer draws it on top.
const GROUND_MATERIALS: Dictionary = {
	Terrain.WATER_DEEP: "water_deep",
	Terrain.WATER_SHALLOW: "water_shallow",
	Terrain.SAND: "sand",
	Terrain.GRASS: "grass",
	Terrain.FOREST: "forest_floor",
	Terrain.DIRT: "grass",
	Terrain.ROCKY: "rocky",
}
const DIRT_TILE: StringName = &"dirt"

var tile_set: TileSet = null
## terrain.json tile name -> atlas coords.
var coords: Dictionary[StringName, Vector2i] = {}
## Per terrain id: Array of atlas coords, one per variant (see variant_index()).
var ground: Array[Array] = []
## Atlas coords of the plain dirt tile.
var dirt: Vector2i = Vector2i.ZERO
## Base tile under land tiles at a border (DualGrid "edge" tiles): the lower material
## of the first transition set (shallow water), which the layers then cover.
var edge_ground: Vector2i = Vector2i.ZERO
## Atlas row of each DualGrid layer's transition set.
var transition_rows: PackedInt32Array = PackedInt32Array()
## Per DualGrid layer: Array of atlas coords of its upper material's base tiles, drawn
## (by variant_index() of the display cell) where the layer's mask is full.
var layer_fills: Array[Array] = []
## Problems found while building (logged once by shared()).
var errors: PackedStringArray = PackedStringArray()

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
	var animations: Dictionary = info.get("animations", {})
	var variants: Dictionary = info.get("variants", {})
	var transitions: Dictionary = info.get("transitions", {})

	for terrain: int in Terrain.COUNT:
		ground.append(_material_tiles(str(GROUND_MATERIALS[terrain]), variants, animations))
	dirt = _tile(DIRT_TILE)

	var image_path: String = json_path.get_base_dir().get_base_dir().path_join(str(info.get("image", "")))
	var texture: Texture2D = load(image_path) as Texture2D
	if texture == null:
		errors.append("cannot load %s" % image_path)
		return
	var image: Image = texture.get_image()
	image.convert(Image.FORMAT_RGBA8)

	for set_name: String in TRANSITION_SETS:
		if not transitions.has(set_name):
			errors.append("missing transition set %s" % set_name)
			transition_rows.append(0)
			layer_fills.append([Vector2i.ZERO])
			continue
		var set_info: Dictionary = transitions[set_name]
		var row: int = int(set_info.get("row", 0))
		transition_rows.append(row)
		layer_fills.append(_material_tiles(str(set_info.get("upper", "")), variants, animations))
		var lower: Array = _material_tiles(str(set_info.get("lower", "")), variants, animations)
		var lower_tile: Vector2i = lower[0]
		if transition_rows.size() == 1:
			edge_ground = lower_tile
		_key_lower_material(image, row, lower_tile)

	var source: TileSetAtlasSource = TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = Vector2i(TILE, TILE)
	# Animation frames after the first must stay free cells in the atlas.
	var frame_cells: Dictionary[Vector2i, bool] = {}
	var animated: Dictionary[Vector2i, int] = {}
	for anim_name: String in animations:
		var frames: Array = animations[anim_name]
		var first: Vector2i = _tile(StringName(str(frames[0])))
		for i: int in range(1, frames.size()):
			var frame: Vector2i = _tile(StringName(str(frames[i])))
			if frame != first + Vector2i(i, 0):
				errors.append("animation %s: frame %d is not next to frame 0" % [anim_name, i])
			frame_cells[frame] = true
		animated[first] = frames.size()
	for tile_name: StringName in coords:
		var c: Vector2i = coords[tile_name]
		if not frame_cells.has(c) and not source.has_tile(c):
			source.create_tile(c)
	for first: Vector2i in animated:
		source.set_tile_animation_columns(first, 0)
		source.set_tile_animation_frames_count(first, animated[first])
		for i: int in animated[first]:
			source.set_tile_animation_frame_duration(first, i, WATER_FRAME_SECONDS)

	tile_set = TileSet.new()
	tile_set.tile_size = Vector2i(TILE, TILE)
	tile_set.add_source(source, SOURCE_ID)


## Makes every pixel of transition row `row` that equals the same pixel of the base
## tile at `lower_tile` transparent.
func _key_lower_material(image: Image, row: int, lower_tile: Vector2i) -> void:
	var width: int = image.get_width()
	var data: PackedByteArray = image.get_data()
	var stride: int = width * 4
	for mask: int in 16:
		for y: int in TILE:
			var a_row: int = (row * TILE + y) * stride + mask * TILE * 4
			var b_row: int = (lower_tile.y * TILE + y) * stride + lower_tile.x * TILE * 4
			for x: int in TILE:
				var a: int = a_row + x * 4
				var b: int = b_row + x * 4
				if data[a] == data[b] and data[a + 1] == data[b + 1] and data[a + 2] == data[b + 2]:
					data[a + 3] = 0
	image.set_data(width, image.get_height(), false, Image.FORMAT_RGBA8, data)


## Atlas coords of a material: its variants, the first frame of its animation, or the
## tile of that name.
func _material_tiles(material: String, variants: Dictionary, animations: Dictionary) -> Array:
	var names: Array = []
	if variants.has(material):
		names = variants[material]
	elif animations.has(material):
		var frames: Array = animations[material]
		names = [frames[0]]
	else:
		names = [material]
	var out: Array = []
	for tile_name: Variant in names:
		out.append(_tile(StringName(str(tile_name))))
	return out


func _tile(tile_name: StringName) -> Vector2i:
	if not coords.has(tile_name):
		errors.append("unknown tile %s" % tile_name)
		return Vector2i.ZERO
	return coords[tile_name]
