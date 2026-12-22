class_name StructureLooks
extends RefCounted
## How each placeable structure looks (art under assets/placeholder/structures/), shared
## by WorldView and PlacementGhost. View only: static lookups and sprite setup, no state.
##
## Object-layer structures are Sprite2Ds standing bottom-centre on their tile (the art's
## anchor convention) and sorting at the tile's bottom edge, where they meet the ground:
## a character north of the tile is drawn behind, one south of it in front. Taller art
## (the 16x24 furnace) reaches up into the tile above. Floors are tiles of a TileMapLayer
## (floor_tile_set()).
##
## Frames, per KIND_*:
## - KIND_AUTOTILE: 16-frame connection sets, frame = mask (N=1, E=2, S=4, W=8; see
##   WorldChanges.connect_mask()).
## - KIND_DOOR: 0 closed / 1 open in an east-west wall run, 2 closed / 3 open in a
##   north-south run (WorldChanges.door_runs_north_south()).
## - KIND_LOOP: frames `loop` .. `loop` + `loop_frames` - 1 play in a loop,
##   LOOP_FRAME_SECONDS each, each tile starting at its own frame (loop_frame()).
## - KIND_STILL: always frame 0 (the chest's frame 1 "open" is not drawn yet).

const ART: String = "res://assets/placeholder/structures/"
const KIND_STILL: StringName = &"still"
const KIND_AUTOTILE: StringName = &"autotile"
const KIND_DOOR: StringName = &"door"
const KIND_LOOP: StringName = &"loop"

## Structure id -> look: "path" (sheet, frames left to right), "frames" (frame count),
## "kind" (KIND_*), and for KIND_LOOP "loop" (first frame) and "loop_frames".
const LOOKS: Dictionary = {
	&"wall": {"path": ART + "wood_wall.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"fence": {"path": ART + "wood_fence.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"door": {"path": ART + "wood_door.png", "frames": 4, "kind": KIND_DOOR},
	&"chest": {"path": ART + "chest.png", "frames": 2, "kind": KIND_STILL},
	&"workbench": {"path": ART + "workbench.png", "frames": 1, "kind": KIND_STILL},
	&"bed": {"path": ART + "bed.png", "frames": 1, "kind": KIND_STILL},
	# Light sources burn all the time: their lit loops.
	&"campfire": {"path": ART + "campfire.png", "frames": 4, "kind": KIND_LOOP, "loop": 1, "loop_frames": 3},
	&"furnace": {"path": ART + "furnace.png", "frames": 3, "kind": KIND_LOOP, "loop": 1, "loop_frames": 2},
	&"torch": {"path": ART + "torch.png", "frames": 3, "kind": KIND_LOOP, "loop": 0, "loop_frames": 3},
	&"lantern": {"path": ART + "lantern.png", "frames": 3, "kind": KIND_LOOP, "loop": 0, "loop_frames": 3},
}
## Floor-layer structure id -> tile art (16x16, seamless).
const FLOOR_ART: Dictionary = {
	&"floor": ART + "wood_floor.png",
}
const LOOP_FRAME_SECONDS: float = 0.15
const TILE: int = WorldMap.TILE_SIZE

static var _textures: Dictionary[String, Texture2D] = {}
static var _floor_tile_set: TileSet = null
static var _floor_sources: Dictionary[StringName, int] = {}


## True when structure `id` has object-layer art.
static func has_look(id: StringName) -> bool:
	return LOOKS.has(id)


## The KIND_* of structure `id` (KIND_STILL when unknown).
static func kind_of(id: StringName) -> StringName:
	var look: Dictionary = LOOKS.get(id, {})
	return look.get("kind", KIND_STILL)


## True when structure `id` animates (KIND_LOOP).
static func is_animated(id: StringName) -> bool:
	return kind_of(id) == KIND_LOOP


## Frame of structure `id` for its state: autotile `mask` (walls, fences; for doors the
## mask decides the wall run), door `open`, and for loops `step` (animation steps since
## start, see loop_frame()) on `tile`.
static func frame_for(id: StringName, mask: int, open: bool, step: int = 0, tile: Vector2i = Vector2i.ZERO) -> int:
	match kind_of(id):
		KIND_AUTOTILE:
			return mask & 15
		KIND_DOOR:
			return (2 if WorldChanges.door_runs_north_south(mask) else 0) + (1 if open else 0)
		KIND_LOOP:
			return loop_frame(id, step, tile)
	return 0


## Frame of the loop of structure `id` at animation step `step` on `tile`: each tile
## starts at its own frame (stable hash), so neighbouring flames do not flicker in step.
static func loop_frame(id: StringName, step: int, tile: Vector2i) -> int:
	var look: Dictionary = LOOKS.get(id, {})
	var first: int = look.get("loop", 0)
	var count: int = look.get("loop_frames", 1)
	if count <= 1:
		return first
	return first + posmod(step + TerrainTiles.variant_index(tile, count), count)


## Sets up `sprite` to show structure `id` at `frame` on `tile`: sheet, frame and the
## bottom-centre placement, with the sprite's position at the sort point (the tile's
## bottom edge). Unknown ids show nothing.
static func apply(sprite: Sprite2D, id: StringName, tile: Vector2i, frame: int) -> void:
	if not LOOKS.has(id):
		sprite.texture = null
		return
	var look: Dictionary = LOOKS[id]
	var texture: Texture2D = texture_at(str(look["path"]))
	var frames: int = maxi(int(look["frames"]), 1)
	sprite.centered = false
	sprite.texture = texture
	sprite.hframes = frames
	sprite.vframes = 1
	sprite.frame = clampi(frame, 0, frames - 1)
	@warning_ignore("integer_division")
	var cell: Vector2i = Vector2i(texture.get_width() / frames, texture.get_height())
	var center_x: int = tile.x * TILE + (TILE >> 1)
	var bottom: int = (tile.y + 1) * TILE
	var sort_point: Vector2i = Vector2i(center_x, bottom)
	sprite.position = Vector2(sort_point)
	sprite.offset = Vector2(Vector2i(-(cell.x >> 1), -cell.y))


## TileSet for the floor layer: one atlas source per FLOOR_ART id (floor_source()).
## Built once per run.
static func floor_tile_set() -> TileSet:
	if _floor_tile_set == null:
		_floor_tile_set = TileSet.new()
		_floor_tile_set.tile_size = Vector2i(TILE, TILE)
		var source_id: int = 0
		for id: StringName in FLOOR_ART:
			var source: TileSetAtlasSource = TileSetAtlasSource.new()
			source.texture = texture_at(str(FLOOR_ART[id]))
			source.texture_region_size = Vector2i(TILE, TILE)
			source.create_tile(Vector2i.ZERO)
			_floor_tile_set.add_source(source, source_id)
			_floor_sources[id] = source_id
			source_id += 1
	return _floor_tile_set


## Atlas source of floor `id` in floor_tile_set(); -1 when it has no art.
static func floor_source(id: StringName) -> int:
	floor_tile_set()
	return _floor_sources.get(id, -1)


## The texture at `path`, loaded once (a placeholder texture and an error when missing).
static func texture_at(path: String) -> Texture2D:
	if not _textures.has(path):
		var texture: Texture2D = load(ArtStandIns.file(path)) as Texture2D
		if texture == null:
			push_error("StructureLooks: cannot load %s" % path)
			texture = PlaceholderTexture2D.new()
		_textures[path] = texture
	return _textures[path]
