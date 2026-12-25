class_name WorldState
extends RefCounted
## The world: its seed and size, plus what changed from the generated terrain.
## The generated base layer (`map`) is not stored; worldgen rebuilds it from `seed` and
## `gen_version`.

const TILE_SIZE: int = 16
const DEFAULT_WIDTH: int = 256
const DEFAULT_HEIGHT: int = 256

@warning_ignore("shadowed_global_identifier")
var seed: int = 0
## Version of the world generation rules the map is made with (WorldGen.VERSION_*): the
## current one for a new world, VERSION_ORIGINAL for a save from before there were versions.
var gen_version: int = WorldGen.CURRENT_VERSION
## Size in tiles.
var width: int = DEFAULT_WIDTH
var height: int = DEFAULT_HEIGHT
## Tile coordinate -> terrain id (Terrain.*), for tiles that differ from the generated
## terrain: tilled soil (Terrain.TILLED_DRY / TILLED_WET). Removing the entry restores
## the generated terrain.
var tile_overrides: Dictionary[Vector2i, int] = {}
const KEY_ID: String = "id"
const KEY_OPEN: String = "open"
const KEY_INVENTORY: String = "inventory"
# Whole numbers an entry has only when it needs them (INT_KEYS).
## Health left; only while the structure is damaged (Structures.damage()).
const KEY_HP: String = "hp"
## Player who built it, for structures that fight (StructureDef.has_owner()): gets the XP.
const KEY_OWNER: String = "owner"
## Colour of a teleporter (Teleporters), Teleporters.NO_LINK = none.
const KEY_LINK: String = "link"
## GameState.tick from which a working structure may act again.
const KEY_READY: String = "ready_tick"
## Days a beehive has worked on its next honey, and the honey in it.
const KEY_DAYS: String = "days"
const KEY_STOCK: String = "stock"
## 1 while a campfire is out (Campfires).
const KEY_OUT: String = "out"
const INT_KEYS: Array[String] = [KEY_HP, KEY_OWNER, KEY_LINK, KEY_READY, KEY_DAYS, KEY_STOCK, KEY_OUT]

## Tile coordinate -> object-layer structure (StructureDef with layer object), see
## make_structure_entry(): {"id": StringName} plus "open": bool for doors and
## "inventory": Inventory (StructureDef.container_slots slots) for containers.
## Whether it blocks comes from its StructureDef (structure_blocks()). Add and remove
## entries with put_structure() / erase_structure(), which keep working_structures() right.
var structures: Dictionary[Vector2i, Dictionary] = {}
## Tile coordinate -> floor-layer structure id (StructureDef with layer floor). Floors
## lie under objects: a tile can hold a floor and an object.
var floors: Dictionary[Vector2i, StringName] = {}
## Tile coordinate -> roof-layer structure id (StructureDef with layer roof), above
## objects. Roofs never block; see Shelter.
var roofs: Dictionary[Vector2i, StringName] = {}
## Last ClockState.day StructureSystem processed (sprinklers, beehives); -1 = not yet.
var structure_day: int = -1
## Tiles whose generated resource node is gone for good (a structure was placed on its
## fully depleted remains): node_id_at() reports no node there.
var removed_nodes: Dictionary[Vector2i, bool] = {}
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
## SpawnSystem spawns and despawns enemies around the players (the spawn rules). On for
## every real world; hand-made test maps (MapFixture) turn it off. The lair bosses
## (LairBoss) do not depend on it.
var enemy_spawning: bool = true
## EnemyDef ids of the lair bosses that were ever killed (a set; the values are true), also
## of one that is back since (LairBoss). Read it with is_boss_defeated().
var defeated_bosses: Dictionary[StringName, bool] = {}
## Defeated lair bosses that will be back (EnemyDef.returns_after_days) ->
## ClockState.total_ticks() from which they may be. LairBoss removes the entry then.
var boss_returns: Dictionary[StringName, int] = {}
## Tiles on fire (BurningGround) -> (GameState.tick at which the fire goes out, id of the
## player who lit it; 0 = nobody).
var burning_ground: Dictionary[Vector2i, Vector2i] = {}
## Tile coordinate -> what happened to the resource node there (only nodes that were
## hit or depleted have an entry): {"hits_taken": int, "depleted": bool,
## "regrow_tick": int}. regrow_tick is a ClockState.total_ticks() value; RegrowSystem
## removes the entry when the node regrows. A stump somebody hits with an axe also has
## KEY_STUMP_HITS: int (Stumps; on a picked bush 1 = trodden flat, is_trodden()).
var node_state: Dictionary[Vector2i, Dictionary] = {}
const KEY_STUMP_HITS: String = "stump_hits"
## Later than any moment of the game (next_regrow_tick()).
const MAX_TICK: int = 9223372036854775807
## Trees planted by players (Stumps): tile -> {"node_id": StringName, "planted_tick": int
## (ClockState.total_ticks()), "grown": bool}. Such a node is like a generated one
## everywhere (node_id_at() reports it); until it is grown it is a sapling: depleted in
## node_state, waiting for its regrow_tick.
var planted: Dictionary[Vector2i, Dictionary] = {}
## Dragon eggs by tile (Pets): {"owner": player id, "warm_since": total ticks or -1}.
var eggs: Dictionary[Vector2i, Dictionary] = {}
## Last ClockState.day AnimalSystem processed; -1 = not yet.
var animal_day: int = -1
## Weather, blood moon, meteors and difficulty.
var events: WorldEvents = WorldEvents.new()
## Generated base layer for `seed`, `gen_version`, `width` and `height`. Cached, not serialized: null
## until regenerate_map() runs. GameState.create() and GameState.from_dict() call it,
## so every game state has its map; WorldState.from_dict() alone does not.
var map: WorldMap = null

## Which structures do something on their own; a cache of `structures`, never saved.
var _working: StructureIndex = StructureIndex.new()
## The earliest regrow_tick in `node_state` and the number of entries it was looked up for
## (-1 = look again); a cache, never saved.
var _next_regrow: int = 0
var _next_regrow_count: int = -1


func _init(p_seed: int = 0) -> void:
	seed = p_seed


## Rebuilds `map` from `seed`, `gen_version`, `width` and `height` (deterministic: the
## same values always give the same map). Call after creating or restoring a world, and
## after changing one of them.
func regenerate_map() -> void:
	map = WorldGen.generate(seed, width, height, gen_version)


## True when `p_map` is the map this world has (or would generate).
func is_map_of(p_map: WorldMap) -> bool:
	return p_map.world_seed == seed and p_map.gen_version == gen_version and p_map.width == width \
			and p_map.height == height


## A copy that no later change of this world touches, without the map, made as fast as
## possible: to_dict() of the copy can then run on another thread while the game goes on.
func frozen_copy() -> WorldState:
	var out: WorldState = WorldState.new(seed)
	out.gen_version = gen_version
	out.width = width
	out.height = height
	out.tile_overrides = tile_overrides.duplicate()
	out.structures = structures.duplicate(true)
	for tile: Vector2i in out.structures:
		var contents: Variant = out.structures[tile].get(KEY_INVENTORY)
		if contents is Inventory:
			var container: Inventory = contents
			out.structures[tile][KEY_INVENTORY] = container.copy()
	out.floors = floors.duplicate()
	out.roofs = roofs.duplicate()
	out.structure_day = structure_day
	out.removed_nodes = removed_nodes.duplicate()
	out.crops = crops.duplicate(true)
	out.tilled_idle_days = tilled_idle_days.duplicate()
	out.farm_day = farm_day
	out.enemy_spawning = enemy_spawning
	out.defeated_bosses = defeated_bosses.duplicate()
	out.boss_returns = boss_returns.duplicate()
	out.burning_ground = burning_ground.duplicate()
	out.node_state = node_state.duplicate(true)
	out.planted = planted.duplicate(true)
	out.eggs = eggs.duplicate(true)
	out.animal_day = animal_day
	out.events = events.copy()
	return out


## True when the lair boss `def_id` (EnemyDef id) was ever killed.
func is_boss_defeated(def_id: StringName) -> bool:
	return defeated_bosses.has(def_id)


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


## Id of the generated or planted resource node on `tile`, depleted or not; &"" when none
## (or removed for good, see removed_nodes).
func node_id_at(tile: Vector2i) -> StringName:
	if planted.has(tile):
		return SerialUtil.to_string_name(planted[tile].get("node_id"))
	if map == null or removed_nodes.has(tile):
		return &""
	return map.nodes.get(tile, &"")


## Removes the resource node on `tile` for good (its node_state entry too): it never
## regrows. Changes the world; only for commands.
func remove_node(tile: Vector2i) -> void:
	planted.erase(tile)
	if map != null and not map.node_at(tile).is_empty():
		removed_nodes[tile] = true
	node_state.erase(tile)


## Writes `entry` (make_node_entry()) for the node on `tile`. Everything that changes a
## regrow_tick goes through here, or next_regrow_tick() misses it.
func set_node_entry(tile: Vector2i, entry: Dictionary) -> void:
	node_state[tile] = entry
	_next_regrow_count = -1


## The first moment (total ticks) at which a depleted node may grow back, so RegrowSystem does
## not go over all of them every tick; MAX_TICK when there is none.
func next_regrow_tick() -> int:
	if _next_regrow_count != node_state.size():
		_next_regrow_count = node_state.size()
		_next_regrow = MAX_TICK
		for tile: Vector2i in node_state:
			if is_node_depleted(tile):
				_next_regrow = mini(_next_regrow, SerialUtil.to_int(node_state[tile].get("regrow_tick"), 0))
	return _next_regrow


## Plants tree `node_id` on `tile` as a sapling that is grown at `grow_tick` (total ticks);
## a generated node there is gone for good. Changes the world; only for commands.
func plant_node(tile: Vector2i, node_id: StringName, now: int, grow_tick: int) -> void:
	remove_node(tile)
	planted[tile] = make_planted_entry(node_id, now, false)
	set_node_entry(tile, make_node_entry(0, true, grow_tick))


## True while the tree planted on `tile` has not grown yet.
func is_sapling(tile: Vector2i) -> bool:
	return planted.has(tile) and not SerialUtil.to_bool(planted[tile].get("grown"), false)


## A new structures entry for structure `id`: closed for a door, an empty Inventory of
## container_slots slots for a container. An unknown id gives {"id": id} only.
static func make_structure_entry(id: StringName) -> Dictionary:
	var entry: Dictionary = {KEY_ID: id}
	var def: StructureDef = ContentDB.structure(id)
	if def == null:
		return entry
	if def.interact == StructureDef.INTERACT_DOOR:
		entry[KEY_OPEN] = false
	if def.container_slots > 0:
		entry[KEY_INVENTORY] = Inventory.new(def.container_slots)
	return entry


## Id of the object-layer structure on `tile`; &"" when none.
func structure_id_at(tile: Vector2i) -> StringName:
	if not structures.has(tile):
		return &""
	var id: Variant = structures[tile].get(KEY_ID)
	return id if id is StringName else SerialUtil.to_string_name(id)


## Definition of the object-layer structure on `tile`, or null (none, or unknown id).
func structure_def_at(tile: Vector2i) -> StructureDef:
	return ContentDB.structure(structure_id_at(tile)) if structures.has(tile) else null


## Id of the floor on `tile`; &"" when none.
func floor_at(tile: Vector2i) -> StringName:
	return floors.get(tile, &"")


## True when `tile` holds an object-layer structure or a floor.
func has_structure_or_floor(tile: Vector2i) -> bool:
	return structures.has(tile) or floors.has(tile)


## Id of the roof over `tile`; &"" when none.
func roof_at(tile: Vector2i) -> StringName:
	return roofs.get(tile, &"")


## True when `tile` holds a roof, an object-layer structure or a floor.
func has_anything_built(tile: Vector2i) -> bool:
	return roofs.has(tile) or has_structure_or_floor(tile)


## Puts structure `entry` (make_structure_entry()) on `tile`. Changes the world; only for
## commands and systems.
func put_structure(tile: Vector2i, entry: Dictionary) -> void:
	_working.removed(tile, structures)
	structures[tile] = entry
	_working.added(tile, structures)


## Removes the object-layer structure on `tile`, if any. Changes the world; only for
## commands and systems.
func erase_structure(tile: Vector2i) -> void:
	_working.removed(tile, structures)
	structures.erase(tile)


## Tiles of the structures that do job `work` (a StructureDef.WORKS id), row by row. Costs
## nothing on a map full of walls. Read-only: duplicate it before removing structures.
func working_structures(work: StringName) -> Array[Vector2i]:
	return _working.tiles(work, structures)


## The whole number `key` (one of INT_KEYS) of the structure on `tile`, or `fallback`.
func structure_int(tile: Vector2i, key: String, fallback: int = 0) -> int:
	if not structures.has(tile):
		return fallback
	return SerialUtil.to_int(structures[tile].get(key), fallback)


## True when the door on `tile` is open (false for anything else).
func is_door_open(tile: Vector2i) -> bool:
	if not structures.has(tile):
		return false
	return SerialUtil.to_bool(structures[tile].get(KEY_OPEN), false)


## True when the object-layer structure on `tile` blocks movement: its StructureDef
## blocks, and it is not an open door. Floors and unknown ids never block.
func structure_blocks(tile: Vector2i) -> bool:
	if not structures.has(tile):
		return false
	var def: StructureDef = ContentDB.structure(structure_id_at(tile))
	if def == null or not def.blocks:
		return false
	return not (def.interact == StructureDef.INTERACT_DOOR and is_door_open(tile))


## The inventory of the container (chest) on `tile`, or null when there is none. The
## returned Inventory is the stored one: do not change it outside commands.
func container_at(tile: Vector2i) -> Inventory:
	if not structures.has(tile):
		return null
	var value: Variant = structures[tile].get(KEY_INVENTORY)
	if value is Inventory:
		return value
	return null


## Light sources for the night view, row by row: [{tile: Vector2i, radius_tiles: int}]
## for every structure whose StructureDef.light_radius_tiles > 0.
func light_sources() -> Array:
	var out: Array = []
	for tile: Vector2i in _sorted_tiles(structures.keys()):
		var def: StructureDef = structure_def_at(tile)
		if def != null and def.light_radius_tiles > 0 and not Campfires.is_out(self, tile):
			out.append({"tile": tile, "radius_tiles": def.light_radius_tiles})
	return out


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


## True for a picked bush that a giant has trodden flat (TrampleSystem), until it grows back:
## KEY_STUMP_HITS of a node that has no stump.
func is_trodden(tile: Vector2i) -> bool:
	return node_state.has(tile) and SerialUtil.to_int(node_state[tile].get(KEY_STUMP_HITS), 0) > 0


## True when the node on `tile` blocks movement in its current state: a live node
## blocks when its definition does; a depleted one when its depleted_blocks is set, unless trodden flat.
func node_blocks(tile: Vector2i) -> bool:
	var id: StringName = node_id_at(tile)
	if id.is_empty():
		return false
	var def: NodeDef = ContentDB.node(id)
	if def == null:
		return false
	if node_state.has(tile) and is_node_depleted(tile):
		return def.depleted_blocks and not is_trodden(tile)
	return def.blocks_movement


func to_dict() -> Dictionary:
	var tiles_out: Dictionary = {}
	for tile: Vector2i in tile_overrides:
		tiles_out[SerialUtil.vec2i_key(tile)] = tile_overrides[tile]
	return {
		"seed": SerialUtil.int64_to_hex(seed),
		"gen_version": gen_version,
		"width": width,
		"height": height,
		"tile_overrides": tiles_out,
		"structures": _structures_to_dict(structures),
		"floors": _floors_to_dict(floors),
		"roofs": _floors_to_dict(roofs),
		"structure_day": structure_day,
		"removed_nodes": _tile_set_to_array(removed_nodes),
		"crops": _crops_to_dict(crops),
		"tilled_idle_days": _int_map_to_dict(tilled_idle_days),
		"farm_day": farm_day,
		"enemy_spawning": enemy_spawning,
		"defeated_bosses": _id_set_to_array(defeated_bosses),
		"boss_returns": _boss_returns_to_dict(boss_returns),
		"burning_ground": _fires_to_dict(burning_ground),
		"node_state": _node_state_to_dict(node_state),
		"planted": _planted_to_dict(planted),
		"eggs": _eggs_to_dict(eggs),
		"animal_day": animal_day,
		"events": events.to_dict(),
	}


## A saved world without a gen_version is from before there were versions.
static func from_dict(d: Dictionary) -> WorldState:
	var w: WorldState = WorldState.new(SerialUtil.int64_from_hex(d.get("seed"), 0))
	w.gen_version = SerialUtil.to_int(d.get("gen_version"), WorldGen.VERSION_ORIGINAL)
	w.width = SerialUtil.to_int(d.get("width"), DEFAULT_WIDTH)
	w.height = SerialUtil.to_int(d.get("height"), DEFAULT_HEIGHT)
	_int_map_from_dict(SerialUtil.to_dict(d.get("tile_overrides")), w.tile_overrides)
	_structures_from_dict(SerialUtil.to_dict(d.get("structures")), w.structures)
	_floors_from_dict(SerialUtil.to_dict(d.get("floors")), w.floors)
	_floors_from_dict(SerialUtil.to_dict(d.get("roofs")), w.roofs)
	w.structure_day = SerialUtil.to_int(d.get("structure_day"), -1)
	_tile_set_from_array(SerialUtil.to_array(d.get("removed_nodes")), w.removed_nodes)
	_crops_from_dict(SerialUtil.to_dict(d.get("crops")), w.crops)
	_int_map_from_dict(SerialUtil.to_dict(d.get("tilled_idle_days")), w.tilled_idle_days)
	w.farm_day = SerialUtil.to_int(d.get("farm_day"), -1)
	w.enemy_spawning = SerialUtil.to_bool(d.get("enemy_spawning"), true)
	_id_set_from_array(SerialUtil.to_array(d.get("defeated_bosses")), w.defeated_bosses)
	_boss_returns_from_dict(SerialUtil.to_dict(d.get("boss_returns")), w.boss_returns)
	_fires_from_dict(SerialUtil.to_dict(d.get("burning_ground")), w.burning_ground)
	_node_state_from_dict(SerialUtil.to_dict(d.get("node_state")), w.node_state)
	_planted_from_dict(SerialUtil.to_dict(d.get("planted")), w.planted)
	_eggs_from_dict(SerialUtil.to_dict(d.get("eggs")), w.eggs)
	w.animal_day = maxi(SerialUtil.to_int(d.get("animal_day"), -1), -1)
	w.events = WorldEvents.from_dict(SerialUtil.to_dict(d.get("events")))
	return w


## A node_state entry with typed values.
static func make_node_entry(hits_taken: int, depleted: bool, regrow_tick: int, stump_hits: int = 0) -> Dictionary:
	var entry: Dictionary = {"hits_taken": hits_taken, "depleted": depleted, "regrow_tick": regrow_tick}
	if stump_hits > 0:
		entry[KEY_STUMP_HITS] = stump_hits
	return entry


## A planted entry with typed values.
static func make_planted_entry(node_id: StringName, planted_tick: int, grown: bool) -> Dictionary:
	return {"node_id": node_id, "planted_tick": planted_tick, "grown": grown}


static func _planted_to_dict(entries: Dictionary[Vector2i, Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in entries:
		var e: Dictionary = entries[tile]
		out[SerialUtil.vec2i_key(tile)] = {
			"node_id": String(SerialUtil.to_string_name(e.get("node_id"))),
			"planted_tick": SerialUtil.to_int(e.get("planted_tick"), 0),
			"grown": SerialUtil.to_bool(e.get("grown"), false),
		}
	return out


## Fills `out` from a saved planted map, skipping malformed keys and entries without a node.
static func _planted_from_dict(saved: Dictionary, out: Dictionary[Vector2i, Dictionary]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		var e: Dictionary = SerialUtil.to_dict(saved[key])
		var node_id: StringName = SerialUtil.to_string_name(e.get("node_id"))
		if SerialUtil.vec2i_key(tile) == str(key) and not node_id.is_empty():
			out[tile] = make_planted_entry(node_id, SerialUtil.to_int(e.get("planted_tick"), 0),
					SerialUtil.to_bool(e.get("grown"), false))


static func _eggs_to_dict(entries: Dictionary[Vector2i, Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in entries:
		out[SerialUtil.vec2i_key(tile)] = entries[tile].duplicate()
	return out


static func _eggs_from_dict(saved: Dictionary, out: Dictionary[Vector2i, Dictionary]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		var e: Dictionary = SerialUtil.to_dict(saved[key])
		if SerialUtil.vec2i_key(tile) == str(key):
			out[tile] = Pets.make_egg(maxi(SerialUtil.to_int(e.get(Pets.KEY_EGG_OWNER), 0), 0),
					maxi(SerialUtil.to_int(e.get(Pets.KEY_EGG_WARM_SINCE), -1), -1))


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


static func _fires_to_dict(fires: Dictionary[Vector2i, Vector2i]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in fires:
		out[SerialUtil.vec2i_key(tile)] = SerialUtil.vec2i_to(fires[tile])
	return out


static func _fires_from_dict(saved: Dictionary, out: Dictionary[Vector2i, Vector2i]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		if SerialUtil.vec2i_key(tile) == str(key):
			out[tile] = SerialUtil.vec2i_from(saved[key])


static func _node_state_to_dict(entries: Dictionary[Vector2i, Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in entries:
		var e: Dictionary = entries[tile]
		out[SerialUtil.vec2i_key(tile)] = make_node_entry(SerialUtil.to_int(e.get("hits_taken"), 0),
				SerialUtil.to_bool(e.get("depleted"), false), SerialUtil.to_int(e.get("regrow_tick"), 0),
				SerialUtil.to_int(e.get(KEY_STUMP_HITS), 0))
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
				SerialUtil.to_bool(e.get("depleted"), false), SerialUtil.to_int(e.get("regrow_tick"), 0),
				SerialUtil.to_int(e.get(KEY_STUMP_HITS), 0))


static func _structures_to_dict(entries: Dictionary[Vector2i, Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in entries:
		var e: Dictionary = entries[tile]
		var saved: Dictionary = {KEY_ID: String(SerialUtil.to_string_name(e.get(KEY_ID)))}
		if e.has(KEY_OPEN):
			saved[KEY_OPEN] = SerialUtil.to_bool(e.get(KEY_OPEN), false)
		var inventory: Variant = e.get(KEY_INVENTORY)
		if inventory is Inventory:
			var container: Inventory = inventory
			saved[KEY_INVENTORY] = container.to_dict()
		for int_key: String in INT_KEYS:
			if e.has(int_key):
				saved[int_key] = SerialUtil.to_int(e[int_key], 0)
		out[SerialUtil.vec2i_key(tile)] = saved
	return out


## Fills `out` from a saved structures map, skipping malformed keys and entries without
## an id. Entries are rebuilt with make_structure_entry() (so only the fields the
## structure's definition has are kept), then get their saved door state, container
## contents and whole numbers (INT_KEYS).
static func _structures_from_dict(saved: Dictionary, out: Dictionary[Vector2i, Dictionary]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		var value: Variant = saved[key]
		if SerialUtil.vec2i_key(tile) != str(key) or not value is Dictionary:
			continue
		var e: Dictionary = value
		var id: StringName = SerialUtil.to_string_name(e.get(KEY_ID))
		if id.is_empty():
			continue
		var entry: Dictionary = make_structure_entry(id)
		if entry.has(KEY_OPEN):
			entry[KEY_OPEN] = SerialUtil.to_bool(e.get(KEY_OPEN), false)
		if entry.has(KEY_INVENTORY):
			var slots: int = ContentDB.structure(id).container_slots
			entry[KEY_INVENTORY] = Inventory.from_dict(SerialUtil.to_dict(e.get(KEY_INVENTORY)), slots)
		for int_key: String in INT_KEYS:
			if e.has(int_key):
				entry[int_key] = SerialUtil.to_int(e[int_key], 0)
		var def: StructureDef = ContentDB.structure(id)
		if entry.has(KEY_HP) and (entry[KEY_HP] < 1 or def == null or entry[KEY_HP] >= def.max_hp):
			entry.erase(KEY_HP)
		out[tile] = entry


static func _floors_to_dict(entries: Dictionary[Vector2i, StringName]) -> Dictionary:
	var out: Dictionary = {}
	for tile: Vector2i in entries:
		out[SerialUtil.vec2i_key(tile)] = String(entries[tile])
	return out


## Fills `out` from a saved "x,y" -> floor id map, skipping malformed keys and empty ids.
static func _floors_from_dict(saved: Dictionary, out: Dictionary[Vector2i, StringName]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		var id: StringName = SerialUtil.to_string_name(saved[key])
		if SerialUtil.vec2i_key(tile) == str(key) and not id.is_empty():
			out[tile] = id


## Sorted "x,y" keys of the tiles in `tiles` (row by row).
static func _tile_set_to_array(tiles: Dictionary[Vector2i, bool]) -> Array:
	var out: Array = []
	for tile: Vector2i in _sorted_tiles(tiles.keys()):
		out.append(SerialUtil.vec2i_key(tile))
	return out


## Fills `out` from a saved array of "x,y" keys, skipping malformed ones.
static func _tile_set_from_array(saved: Array, out: Dictionary[Vector2i, bool]) -> void:
	for key: Variant in saved:
		var tile: Vector2i = SerialUtil.vec2i_from_key(key)
		if SerialUtil.vec2i_key(tile) == str(key):
			out[tile] = true


## Sorted ids of the set `ids`.
static func _id_set_to_array(ids: Dictionary[StringName, bool]) -> Array:
	var out: Array = []
	for id: StringName in ids:
		out.append(String(id))
	out.sort()
	return out


## Fills `out` from a saved array of ids, skipping empty and malformed ones.
static func _id_set_from_array(saved: Array, out: Dictionary[StringName, bool]) -> void:
	for value: Variant in saved:
		var id: StringName = SerialUtil.to_string_name(value)
		if not id.is_empty():
			out[id] = true


static func _boss_returns_to_dict(returns: Dictionary[StringName, int]) -> Dictionary:
	var out: Dictionary = {}
	for id: StringName in returns:
		out[String(id)] = returns[id]
	return out


## Fills `out` from a saved id -> tick map, skipping empty ids.
static func _boss_returns_from_dict(saved: Dictionary, out: Dictionary[StringName, int]) -> void:
	for key: Variant in saved:
		var id: StringName = SerialUtil.to_string_name(key)
		if not id.is_empty():
			out[id] = maxi(SerialUtil.to_int(saved[key], 0), 0)


static func _sorted_tiles(keys: Array) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	tiles.assign(keys)
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return tiles
