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
## Tile coordinate -> terrain id (Terrain.*), for tiles that differ from the generated
## terrain: tilled soil (Terrain.TILLED_DRY / TILLED_WET). Removing the entry restores
## the generated terrain.
var tile_overrides: Dictionary[Vector2i, int] = {}
## Tile coordinate -> structure data: {"id": <structure id>, ...} (placeholder until
## base building; "blocks": true makes it block movement). Values must be JSON-native:
## numbers come back from a save as float.
var structures: Dictionary[Vector2i, Dictionary] = {}
## Tile coordinate -> crop growing there (always on tilled soil), see make_crop_entry():
## {"crop_id": StringName, "stage": int, "progress_days": int, "watered": bool}.
var crops: Dictionary[Vector2i, Dictionary] = {}
## Tilled tile without a crop -> in-game days it has stayed so (FarmingSystem reverts
## it to its generated terrain after Farming.TILLED_REVERT_DAYS). Tiles with a crop or
## not counted yet have no entry.
var tilled_idle_days: Dictionary[Vector2i, int] = {}
## Last ClockState.day FarmingSystem processed; -1 = not yet (it then starts counting
## from the current day).
var farm_day: int = -1
## Tile coordinate -> what happened to the resource node there (only nodes that were
## hit or depleted have an entry): {"hits_taken": int, "depleted": bool,
## "regrow_tick": int}. regrow_tick is a ClockState.total_ticks() value; RegrowSystem
## removes the entry when the node regrows.
var node_state: Dictionary[Vector2i, Dictionary] = {}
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


## Terrain id on `tile`: its override (tilled soil) if any, else the generated terrain;
## Terrain.WATER_DEEP outside the map or without a map.
func terrain_at(tile: Vector2i) -> int:
	if tile_overrides.has(tile):
		return tile_overrides[tile]
	if map == null:
		return Terrain.WATER_DEEP
	return map.terrain_at(tile)


## True when `tile` is tilled soil (dry or wet).
func is_tilled(tile: Vector2i) -> bool:
	return Terrain.is_tilled(terrain_at(tile))


## Structure data on `tile` ({"id": ..., ...}), or an empty Dictionary when there is
## none. The returned Dictionary is the stored one: do not change it outside commands.
func structure_at(tile: Vector2i) -> Dictionary:
	return structures.get(tile, {})


## Tiles of structures with id `id` (&"" = any id) whose tile centre is within `radius`
## pixels of `pos`, row by row.
func structures_near(pos: Vector2, radius: float, id: StringName = &"") -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for tile: Vector2i in structures:
		if not id.is_empty() and SerialUtil.to_string_name(structures[tile].get("id")) != id:
			continue
		if tile_center(tile).distance_to(pos) <= radius:
			out.append(tile)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


## Id of the generated resource node on `tile`, depleted or not; &"" when none.
func node_id_at(tile: Vector2i) -> StringName:
	if map == null:
		return &""
	return map.node_at(tile)


## True when the node on `tile` is depleted (stump, picked bush, or gone).
func is_node_depleted(tile: Vector2i) -> bool:
	if not node_state.has(tile):
		return false
	return SerialUtil.to_bool(node_state[tile].get("depleted"), false)


## Id of the node on `tile` if it is there and not depleted (can be gathered);
## &"" otherwise.
func live_node_at(tile: Vector2i) -> StringName:
	if is_node_depleted(tile):
		return &""
	return node_id_at(tile)


## True when the node on `tile` blocks movement in its current state: a live node
## blocks when its definition does; a depleted one when its depleted_blocks is set.
func node_blocks(tile: Vector2i) -> bool:
	var id: StringName = node_id_at(tile)
	if id.is_empty():
		return false
	var def: NodeDef = ContentDB.node(id)
	if def == null:
		return false
	if is_node_depleted(tile):
		return def.depleted_blocks
	return def.blocks_movement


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
		"crops": _crops_to_dict(crops),
		"tilled_idle_days": _int_map_to_dict(tilled_idle_days),
		"farm_day": farm_day,
		"node_state": _node_state_to_dict(node_state),
	}


static func from_dict(d: Dictionary) -> WorldState:
	var w: WorldState = WorldState.new(SerialUtil.int64_from_hex(d.get("seed"), 0))
	w.width = SerialUtil.to_int(d.get("width"), DEFAULT_WIDTH)
	w.height = SerialUtil.to_int(d.get("height"), DEFAULT_HEIGHT)
	_int_map_from_dict(SerialUtil.to_dict(d.get("tile_overrides")), w.tile_overrides)
	_data_map_from_dict(SerialUtil.to_dict(d.get("structures")), w.structures)
	_crops_from_dict(SerialUtil.to_dict(d.get("crops")), w.crops)
	_int_map_from_dict(SerialUtil.to_dict(d.get("tilled_idle_days")), w.tilled_idle_days)
	w.farm_day = SerialUtil.to_int(d.get("farm_day"), -1)
	_node_state_from_dict(SerialUtil.to_dict(d.get("node_state")), w.node_state)
	return w


## A node_state entry with typed values.
static func make_node_entry(hits_taken: int, depleted: bool, regrow_tick: int) -> Dictionary:
	return {"hits_taken": hits_taken, "depleted": depleted, "regrow_tick": regrow_tick}


## A crops entry with typed values.
static func make_crop_entry(crop_id: StringName, stage: int, progress_days: int, watered: bool) -> Dictionary:
	return {"crop_id": crop_id, "stage": stage, "progress_days": progress_days, "watered": watered}


static func _crops_to_dict(entries: Dictionary[Vector2i, Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in entries:
		var e: Dictionary = entries[tile]
		out[SerialUtil.vec2i_key(tile)] = {
			"crop_id": String(SerialUtil.to_string_name(e.get("crop_id"))),
			"stage": SerialUtil.to_int(e.get("stage"), 0),
			"progress_days": SerialUtil.to_int(e.get("progress_days"), 0),
			"watered": SerialUtil.to_bool(e.get("watered"), false),
		}
	return out


## Fills `out` from a saved crops map, skipping malformed keys and entries without a
## crop id, and converting the values back to StringName/int/bool.
static func _crops_from_dict(saved: Dictionary, out: Dictionary[Vector2i, Dictionary]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		var value: Variant = saved[key]
		if SerialUtil.vec2i_key(tile) != str(key) or not value is Dictionary:
			continue
		var e: Dictionary = value
		var crop_id: StringName = SerialUtil.to_string_name(e.get("crop_id"))
		if crop_id.is_empty():
			continue
		out[tile] = make_crop_entry(crop_id, maxi(SerialUtil.to_int(e.get("stage"), 0), 0),
				maxi(SerialUtil.to_int(e.get("progress_days"), 0), 0), SerialUtil.to_bool(e.get("watered"), false))


static func _int_map_to_dict(entries: Dictionary[Vector2i, int]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in entries:
		out[SerialUtil.vec2i_key(tile)] = entries[tile]
	return out


## Fills `out` from a saved "x,y" -> int map, skipping malformed keys.
static func _int_map_from_dict(saved: Dictionary, out: Dictionary[Vector2i, int]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		if SerialUtil.vec2i_key(tile) == str(key):
			out[tile] = SerialUtil.to_int(saved[key], 0)


static func _node_state_to_dict(entries: Dictionary[Vector2i, Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in entries:
		var e: Dictionary = entries[tile]
		out[SerialUtil.vec2i_key(tile)] = make_node_entry(SerialUtil.to_int(e.get("hits_taken"), 0),
				SerialUtil.to_bool(e.get("depleted"), false), SerialUtil.to_int(e.get("regrow_tick"), 0))
	return out


## Fills `out` from a saved node_state map, skipping malformed keys and converting the
## values back to int/bool.
static func _node_state_from_dict(saved: Dictionary, out: Dictionary[Vector2i, Dictionary]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		var value: Variant = saved[key]
		if SerialUtil.vec2i_key(tile) != str(key) or not value is Dictionary:
			continue
		var e: Dictionary = value
		out[tile] = make_node_entry(maxi(SerialUtil.to_int(e.get("hits_taken"), 0), 0),
				SerialUtil.to_bool(e.get("depleted"), false), SerialUtil.to_int(e.get("regrow_tick"), 0))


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
