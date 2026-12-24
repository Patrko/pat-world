class_name WorldChanges
extends RefCounted
## Pure view logic for what building and farming change on the map: autotile masks of
## walls and fences, door orientation, crop stage -> frame, and which tiles a GameServer
## event redraws (redraw_for()). Static; reads state, never changes it; no Nodes.

## Autotile mask bits: set when the neighbour in that direction connects.
const N: int = 1
const E: int = 2
const S: int = 4
const W: int = 8
## Neighbour offset of each mask bit, in bit order (N, E, S, W).
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]


## Tiles to redraw after an event, per layer. Each list holds a tile at most once.
class Redraw:
	## Object-layer structures (WorldState.structures).
	var structures: Array[Vector2i] = []
	## Floor layer (WorldState.floors).
	var floors: Array[Vector2i] = []
	## Roof layer (WorldState.roofs).
	var roofs: Array[Vector2i] = []
	## Ground overrides (WorldState.tile_overrides: tilled soil).
	var ground: Array[Vector2i] = []
	## Crops (WorldState.crops).
	var crops: Array[Vector2i] = []

	func is_empty() -> bool:
		return structures.is_empty() and floors.is_empty() and ground.is_empty() and crops.is_empty() \
				and roofs.is_empty()


## Connect group (StructureDef.connect_group) of the object-layer structure on `tile`;
## &"" when there is none or it does not connect.
static func connect_group_at(world: WorldState, tile: Vector2i) -> StringName:
	var def: StructureDef = world.structure_def_at(tile)
	return &"" if def == null else def.connect_group


## Autotile mask of a structure of connect group `group` on `tile`: bit N/E/S/W set when
## the object-layer structure on that neighbour has the same group (doors are in the
## wall group, so walls join doors and doors join walls). 0 for group &"" (no
## autotiling). The tile itself is not read, so this also works for a structure not
## placed yet (the placement ghost).
static func connect_mask(world: WorldState, tile: Vector2i, group: StringName) -> int:
	if group.is_empty():
		return 0
	var mask: int = 0
	for i: int in DIRS.size():
		if connect_group_at(world, tile + DIRS[i]) == group:
			mask |= 1 << i
	return mask


## Mask of a floor `id` on `tile` for the floors with edges (StructureLooks.is_joined_floor()):
## bit set where the neighbour has the same floor. 0 for the others.
static func floor_mask(world: WorldState, tile: Vector2i, id: StringName) -> int:
	var mask: int = 0
	if StructureLooks.is_joined_floor(id):
		for i: int in DIRS.size():
			if world.floor_at(tile + DIRS[i]) == id:
				mask |= 1 << i
	return mask


## True when a door with autotile mask `mask` stands in a north-south wall run: wall
## neighbours above or below and none left or right. Otherwise (east-west run, or no
## wall neighbours) it is drawn for an east-west run.
static func door_runs_north_south(mask: int) -> bool:
	return mask & (E | W) == 0 and mask & (N | S) != 0


## Frame of a crop at growth `stage` (0 .. `stages` - 1) in a strip of `frames` growth
## frames: stage 0 is frame 0 and only the mature (final) stage shows the last frame;
## with as many frames as stages, frame = stage; otherwise the stages before maturity
## spread over the other frames. Stages outside the range are clamped.
static func crop_frame(stage: int, stages: int, frames: int) -> int:
	if frames <= 1 or stages <= 1:
		return 0
	var s: int = clampi(stage, 0, stages - 1)
	if s == stages - 1:
		return frames - 1
	@warning_ignore("integer_division")
	return s * (frames - 1) / (stages - 1)


## What to redraw after event `e` (already applied to `world`), touching only the tiles
## the event changed:
## - structure_placed / structure_removed: a floor redraws its floor tile (and its 4
##   neighbours when it has edges); a roof its roof tile; an object its
##   tile, plus its 4 neighbours when it autotiles (connect group); an unknown id both
##   layers on the tile and its neighbours.
## - door_toggled, campfire_out, campfire_lit: the structure's tile.
## - tile_tilled, crop_watered, soil_reverted: the ground of the tile.
## - crop_planted, crop_grew, crop_harvested: the crop on the tile.
## - rain_watered: the ground of its tiles.
## - day_started: the ground of every tile with an override (wet soil dried).
## Anything else: nothing.
static func redraw_for(world: WorldState, e: GameEvent) -> Redraw:
	var out: Redraw = Redraw.new()
	if e.type == &"day_started":
		out.ground = _sorted(world.tile_overrides.keys())
		return out
	if e.type == &"rain_watered":
		for wet: Variant in SerialUtil.to_array(e.data.get("tiles")):
			if wet is Vector2i:
				out.ground.append(wet)
		return out
	var value: Variant = e.data.get("tile")
	if not value is Vector2i:
		return out
	var tile: Vector2i = value
	match e.type:
		&"structure_placed", &"structure_removed":
			var def: StructureDef = ContentDB.structure(SerialUtil.to_string_name(e.data.get("id")))
			if def != null and def.is_roof():
				out.roofs.append(tile)
				return out
			if def == null or def.is_floor():
				out.floors.append(tile)
				if def != null and StructureLooks.is_joined_floor(def.id):
					for d: Vector2i in DIRS:
						out.floors.append(tile + d)
			if def == null or not def.is_floor():
				out.structures.append(tile)
				if def == null or not def.connect_group.is_empty():
					for d: Vector2i in DIRS:
						out.structures.append(tile + d)
		&"door_toggled", &"campfire_out", &"campfire_lit":
			out.structures.append(tile)
		&"tile_tilled", &"crop_watered", &"soil_reverted":
			out.ground.append(tile)
		&"crop_planted", &"crop_grew", &"crop_harvested":
			out.crops.append(tile)
	return out


## Tiles row by row (stable redraw order).
static func _sorted(keys: Array) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	tiles.assign(keys)
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return tiles
