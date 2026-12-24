class_name Treasure
extends RefCounted
## Treasure maps (SPEC 11.3). Static; the functions that change state say so.
##
## A `treasure_map` stack holds its place in ItemStack.data: {"tile": [x, y]}. make_map()
## picks it: land a player can walk to from the world's start, MIN..MAX_DISTANCE_TILES away
## from the finder, without a resource node, dwelling, lair or building on it. Digging with
## a hoe within DIG_RADIUS_TILES of the place (DigCommand) uses the map up and gives the
## loot table TABLE.
## Whoever hands out a map must use make_map() / give_map(): one without a place is only
## paper.

const MAP_ITEM: StringName = &"treasure_map"
const TABLE: StringName = &"treasure"
const RNG_STREAM: StringName = &"treasure"
const KEY_TILE: String = "tile"
const MIN_DISTANCE_TILES: float = 40.0
const MAX_DISTANCE_TILES: float = 90.0
const DIG_RADIUS_TILES: int = 1
const DIG_XP: int = 15
const NOWHERE: Vector2i = Vector2i(-1, -1)

const _TRIES: int = 400

## Last result of reachable_tiles() and the map it is for.
static var _reachable: PackedByteArray = PackedByteArray()
static var _reachable_map: WorldMap = null


## A new map for a finder at `around` (pixels). Draws from the RNG stream RNG_STREAM.
static func make_map(state: GameState, around: Vector2) -> ItemStack:
	var tile: Vector2i = pick_tile(state, around)
	return ItemStack.new(MAP_ITEM, 1, {KEY_TILE: [float(tile.x), float(tile.y)]})


## Gives `player` a new map (on the ground when the inventory is full). Returns how many
## went into the inventory. Changes state.
static func give_map(state: GameState, player: PlayerState) -> int:
	return Building.give_or_drop(state, player, MAP_ITEM, 1, player.position, make_map(state, player.position).data)


## The place on the map in `stack`; NOWHERE when it is no map or has none.
static func tile_of(stack: ItemStack) -> Vector2i:
	if stack == null or stack.item_id != MAP_ITEM:
		return NOWHERE
	return SerialUtil.vec2i_from(stack.data.get(KEY_TILE), NOWHERE)


## The places of every map `player` carries (the X marks of its map screen).
static func marks(player: PlayerState) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in player.inventory.slot_count():
		var tile: Vector2i = tile_of(player.inventory.get_slot(i))
		if tile != NOWHERE and not out.has(tile):
			out.append(tile)
	return out


## Inventory slot of a map whose place is within DIG_RADIUS_TILES of `tile`; -1 when none.
static func map_slot(player: PlayerState, tile: Vector2i) -> int:
	for i: int in player.inventory.slot_count():
		var target: Vector2i = tile_of(player.inventory.get_slot(i))
		if target != NOWHERE and maxi(absi(target.x - tile.x), absi(target.y - tile.y)) <= DIG_RADIUS_TILES:
			return i
	return -1


static func pick_tile(state: GameState, around: Vector2) -> Vector2i:
	var map: WorldMap = state.world.map
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	for i: int in _TRIES:
		var distance: float = rng.randf_range(MIN_DISTANCE_TILES, MAX_DISTANCE_TILES) * WorldMap.TILE_SIZE
		var tile: Vector2i = WorldMap.world_to_tile(around + Vector2.from_angle(rng.randf() * TAU) * distance)
		if is_good_tile(state, tile) and WorldMap.tile_to_world(tile).distance_to(around) \
				>= MIN_DISTANCE_TILES * WorldMap.TILE_SIZE:
			return tile
	# A small map: any good tile will do.
	var good: Array[Vector2i] = []
	for y: int in map.height:
		for x: int in map.width:
			if is_good_tile(state, Vector2i(x, y)):
				good.append(Vector2i(x, y))
	return good[rng.randi_range(0, good.size() - 1)] if not good.is_empty() else map.spawn_tile


## True when a treasure can lie on `tile` (class comment). Pure.
static func is_good_tile(state: GameState, tile: Vector2i) -> bool:
	var world: WorldState = state.world
	return world.map.in_bounds(tile) and reachable_tiles(world.map)[world.map.index_of(tile)] == 1 \
			and world.node_id_at(tile).is_empty() and not world.map.is_footprint(tile) \
			and not world.has_structure_or_floor(tile) and not world.crops.has(tile)


## 1 for every tile of `map` one can walk to from its spawn tile (row by row). Pure; the
## last answer is kept, it takes a moment on a big map.
static func reachable_tiles(map: WorldMap) -> PackedByteArray:
	if _reachable_map != map:
		_reachable = WorldGen._flood(map.walkable_mask(), map.width, map.height, map.index_of(map.spawn_tile))
		_reachable_map = map
	return _reachable


## Digs up the treasure of `player`'s map in `slot`: `treasure_found` {tile, items: {item
## id: count}}, `items_gained` (source "treasure"), `inventory_changed`, XP. What does not
## fit lies on the ground. Changes state.
static func dig(state: GameState, player: PlayerState, slot: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var tile: Vector2i = tile_of(player.inventory.get_slot(slot))
	player.inventory.take(slot, 1)
	var table: LootTableDef = ContentDB.loot_table(TABLE)
	var drops: Array = table.roll(state.rng.stream(RNG_STREAM), Buffs.is_lucky(player)) if table != null else []
	var items: Dictionary = {}
	for drop: Array in drops:
		var item_id: StringName = drop[0]
		var count: int = drop[1]
		items[String(item_id)] = SerialUtil.to_int(items.get(String(item_id)), 0) + count
	events.append(GameEvent.new(&"treasure_found", {"tile": tile, "items": items}, player.id))
	events.append_array(Stumps.give_all(state, player, drops, player.position, "treasure"))
	events.append(GameEvent.new(&"inventory_changed", {}, player.id))
	events.append_array(Progression.add_xp(state, player.id, DIG_XP, Progression.SOURCE_GATHER))
	return events
