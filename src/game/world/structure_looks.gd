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
	# Version 2.0 (docs/SPEC.md 11.5, 11.7). What the frames mean: manifest.json "frame_names".
	&"stone_wall": {"path": ART + "stone_wall.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"brick_wall": {"path": ART + "brick_wall.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"iron_wall": {"path": ART + "iron_wall.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"window_wall": {"path": ART + "window_wall.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"brick_window": {"path": ART + "brick_window.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"hedge": {"path": ART + "hedge.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"stone_door": {"path": ART + "stone_door.png", "frames": 4, "kind": KIND_DOOR},
	&"iron_door": {"path": ART + "iron_door.png", "frames": 4, "kind": KIND_DOOR},
	&"fence_gate": {"path": ART + "fence_gate.png", "frames": 4, "kind": KIND_DOOR},
	&"thatch_roof": {"path": ART + "thatch_roof.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"tile_roof": {"path": ART + "tile_roof.png", "frames": 16, "kind": KIND_AUTOTILE},
	&"table": {"path": ART + "table.png", "frames": 1, "kind": KIND_STILL},
	&"chair": {"path": ART + "chair.png", "frames": 1, "kind": KIND_STILL},
	&"bookshelf": {"path": ART + "bookshelf.png", "frames": 1, "kind": KIND_STILL},
	&"flower_pot": {"path": ART + "flower_pot.png", "frames": 1, "kind": KIND_STILL},
	&"painting": {"path": ART + "painting.png", "frames": 1, "kind": KIND_STILL},
	&"banner_red": {"path": ART + "banner_red.png", "frames": 3, "kind": KIND_LOOP, "loop": 0, "loop_frames": 3},
	&"banner_blue": {"path": ART + "banner_blue.png", "frames": 3, "kind": KIND_LOOP, "loop": 0, "loop_frames": 3},
	&"big_chest": {"path": ART + "big_chest.png", "frames": 2, "kind": KIND_STILL},
	&"barrel": {"path": ART + "barrel.png", "frames": 2, "kind": KIND_STILL},
	&"armor_stand": {"path": ART + "armor_stand.png", "frames": 1, "kind": KIND_STILL},
	&"trophy_troll": {"path": ART + "trophy_troll.png", "frames": 1, "kind": KIND_STILL},
	&"trophy_yeti": {"path": ART + "trophy_yeti.png", "frames": 1, "kind": KIND_STILL},
	&"trophy_dragon": {"path": ART + "trophy_dragon.png", "frames": 1, "kind": KIND_STILL},
	&"scarecrow": {"path": ART + "scarecrow.png", "frames": 1, "kind": KIND_STILL},
	&"sprinkler": {"path": ART + "sprinkler.png", "frames": 4, "kind": KIND_STILL},
	&"beehive": {"path": ART + "beehive.png", "frames": 3, "kind": KIND_STILL},
	&"well": {"path": ART + "well.png", "frames": 1, "kind": KIND_STILL},
	&"feeding_trough": {"path": ART + "feeding_trough.png", "frames": 2, "kind": KIND_STILL},
	&"spike_trap": {"path": ART + "spike_trap.png", "frames": 2, "kind": KIND_STILL},
	&"ballista": {"path": ART + "ballista.png", "frames": 16, "kind": KIND_STILL},
	&"cannon": {"path": ART + "cannon.png", "frames": 16, "kind": KIND_STILL},
	&"alarm_bell": {"path": ART + "alarm_bell.png", "frames": 3, "kind": KIND_STILL},
	&"wall_torch": {"path": ART + "wall_torch.png", "frames": 9, "kind": KIND_LOOP, "loop": 0, "loop_frames": 3},
	&"street_lamp": {"path": ART + "street_lamp.png", "frames": 3, "kind": KIND_LOOP, "loop": 0, "loop_frames": 3},
	&"brazier": {"path": ART + "brazier.png", "frames": 4, "kind": KIND_LOOP, "loop": 1, "loop_frames": 3},
	&"star_lamp": {"path": ART + "star_lamp.png", "frames": 4, "kind": KIND_LOOP, "loop": 0, "loop_frames": 4},
	&"teleporter": {"path": ART + "teleporter.png", "frames": 20, "kind": KIND_LOOP, "loop": 1, "loop_frames": 4},
	&"cauldron": {"path": ART + "cauldron.png", "frames": 4, "kind": KIND_LOOP, "loop": 1, "loop_frames": 3},
	&"moon_chest": {"path": ART + "moon_chest.png", "frames": 3, "kind": KIND_STILL},
	&"dragon_egg": {"path": ART + "dragon_egg.png", "frames": 5, "kind": KIND_STILL},
}
## Floor-layer structure id -> tile art (16x16, seamless).
const FLOOR_ART: Dictionary = {
	&"floor": ART + "wood_floor.png",
	&"stone_floor": ART + "stone_floor.png",
	&"brick_floor": ART + "brick_floor.png",
	&"checker_floor": ART + "checker_floor.png",
	# These three are 16-frame connection sets; the first tile is a single piece with all its edges.
	&"gravel_path": ART + "gravel_path.png",
	&"carpet_red": ART + "carpet_red.png",
	&"carpet_blue": ART + "carpet_blue.png",
}
## Pieces without a wall behind them that people walk over: they sort at the top edge of
## their tile (and so does everything that hangs on a wall, see is_underfoot()).
const UNDERFOOT: Array[StringName] = [&"spike_trap", &"teleporter", &"chair"]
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


## True when a character on the tile of structure `id` is drawn in front of it.
static func is_underfoot(id: StringName) -> bool:
	if id in UNDERFOOT:
		return true
	var def: StructureDef = ContentDB.structure(id)
	return def != null and def.needs_wall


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
## bottom edge; for is_underfoot() pieces one pixel below its top edge, in front of the
## wall they hang on). Unknown ids show nothing.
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
	var sort_point: Vector2i = Vector2i(center_x, tile.y * TILE + 1 if is_underfoot(id) else bottom)
	sprite.position = Vector2(sort_point)
	sprite.offset = Vector2(Vector2i(-(cell.x >> 1), bottom - sort_point.y - cell.y))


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
			for column: int in range(1, floor_columns(id)):
				source.create_tile(Vector2i(column, 0))
			_floor_tile_set.add_source(source, source_id)
			_floor_sources[id] = source_id
			source_id += 1
	return _floor_tile_set


## Atlas source of floor `id` in floor_tile_set(); -1 when it has no art.
static func floor_source(id: StringName) -> int:
	floor_tile_set()
	return _floor_sources.get(id, -1)


## Tiles in the sheet of floor `id`: 1, or 16 for the ones that join (is_joined_floor()).
static func floor_columns(id: StringName) -> int:
	if not FLOOR_ART.has(id):
		return 0
	@warning_ignore("integer_division")
	return maxi(texture_at(str(FLOOR_ART[id])).get_width() / TILE, 1)


## True when floor `id` has edges where it ends (gravel path, carpets): its tile is the mask
## of the same floor on the neighbours.
static func is_joined_floor(id: StringName) -> bool:
	return floor_columns(id) == 16


## The texture at `path`, loaded once (a placeholder texture and an error when missing).
static func texture_at(path: String) -> Texture2D:
	if not _textures.has(path):
		var texture: Texture2D = load(ArtStandIns.file(path)) as Texture2D
		if texture == null:
			push_error("StructureLooks: cannot load %s" % path)
			texture = PlaceholderTexture2D.new()
		_textures[path] = texture
	return _textures[path]
