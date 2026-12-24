class_name Building
extends RefCounted
## Rules for base building (SPEC 4.7), shared by PlaceStructureCommand,
## RemoveStructureCommand, InteractCommand, ContainerMoveCommand and views (the ghost
## preview asks place_check()). Static and pure unless a function says it changes
## something.
##
## Placing, removing and interacting target a tile within Gathering.REACH_PX of the feet
## centre (Gathering.in_reach). Container moves need the chest's tile centre within
## CONTAINER_RANGE_PX of the feet centre.
##
## A structure can be placed on `tile` (place_check) when the held item is placeable
## (ItemDef.placeable names a known StructureDef), the tile is in reach, inside the map,
## land (not water) and not a dwelling or lair footprint, holds no crop and no tilled
## soil, holds no resource node except a fully depleted one whose depleted_to is "none"
## (placing removes it for good: WorldState.remove_node()), and has no other structure
## on the same layer (object or floor). A structure that blocks also must not overlap
## any body (Collision.is_tile_under_body()).
##
## A hanging structure (StructureDef.needs_wall) needs a wall on the tile above it. A roof
## needs a wall within ROOF_SPAN_TILES tiles; crops and tilled soil do not stop it.
##
## Build mode (build_check, BuildCommand) follows the same rules for a chosen structure, but
## reaches BUILD_REACH_PX and pays with a finished piece from the inventory if there is one,
## else with the materials of the piece's recipe (its station within
## STATION_RANGE_TILES tiles).

## Chest moves need the chest within this distance (feet centre to tile centre).
const CONTAINER_RANGE_PX: float = 48.0
## Tool kind that removes structures.
const REMOVE_TOOL_KIND: StringName = &"hammer"
## Reach of build mode: 4 tiles past the own one, so a line can be drawn standing still.
const BUILD_REACH_PX: float = 72.0
## A piece made at a workbench needs one this close in build mode (feet centre to its tile
## centre).
const STATION_RANGE_TILES: float = 8.0
## Every roof tile has a wall within this many tiles (rows and columns).
const ROOF_SPAN_TILES: int = 4


## "" when `player_id` exists and can act, else the reason.
static func check_actor(state: GameState, player_id: int) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	return ""


## Definition of the item in the player's selected hotbar slot, or null.
static func held_item(player: PlayerState) -> ItemDef:
	return Gathering.held_item(player)


## StructureDef the held item places, or null when it is not placeable (or the
## structure is unknown).
static func held_structure(player: PlayerState) -> StructureDef:
	var item: ItemDef = held_item(player)
	if item == null or item.placeable.is_empty():
		return null
	return ContentDB.structure(item.placeable)


## True when the held item is a hammer.
static func holds_hammer(player: PlayerState) -> bool:
	var item: ItemDef = held_item(player)
	return item != null and item.tool_kind == REMOVE_TOOL_KIND


## "" when `player_id` can place its held structure on `tile` now, else the reason
## (see the class comment).
static func place_check(state: GameState, player_id: int, tile: Vector2i) -> String:
	var reason: String = check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	var player: PlayerState = state.players[player_id]
	var def: StructureDef = held_structure(player)
	if def == null:
		return "not placeable"
	if not Gathering.in_reach(player.position, tile):
		return "out of reach"
	return tile_check(state, def, tile)


## "" when structure `def` can stand on `tile` now, whoever builds it, else the reason (see
## the class comment).
static func tile_check(state: GameState, def: StructureDef, tile: Vector2i) -> String:
	var world: WorldState = state.world
	if world.map == null or not world.map.in_bounds(tile) or not Terrain.is_land(world.terrain_at(tile)):
		return "cannot build on water"
	if world.map.is_footprint(tile):
		return "blocked"
	if not def.is_roof():
		if world.crops.has(tile):
			return "crop in the way"
		if world.is_tilled(tile):
			return "tilled soil in the way"
	if not world.node_id_at(tile).is_empty() and not is_node_cleared(state, tile):
		return "resource node in the way"
	if def.is_floor():
		if world.floors.has(tile):
			return "floor already there"
	elif def.is_roof():
		if world.roofs.has(tile):
			return "roof already there"
		if not is_roof_supported(world, tile):
			return "needs a wall within %d tiles" % ROOF_SPAN_TILES
	elif world.structures.has(tile):
		return "structure in the way"
	if def.blocks and Collision.is_tile_under_body(state, tile):
		return "something is in the way"
	if def.needs_wall and not is_wall_at(world, tile + Vector2i.UP):
		return "needs a wall behind it"
	return ""


## True when a wall, a window or a door in a wall stands on `tile`.
static func is_wall_at(world: WorldState, tile: Vector2i) -> bool:
	if not world.structures.has(tile):
		return false
	var def: StructureDef = world.structure_def_at(tile)
	return def != null and def.is_wall()


## True when a roof over `tile` has a wall within ROOF_SPAN_TILES tiles.
static func is_roof_supported(world: WorldState, tile: Vector2i) -> bool:
	for y: int in range(-ROOF_SPAN_TILES, ROOF_SPAN_TILES + 1):
		for x: int in range(-ROOF_SPAN_TILES, ROOF_SPAN_TILES + 1):
			if is_wall_at(world, tile + Vector2i(x, y)):
				return true
	return false


## "" when `player_id` can build structure `structure_id` on `tile` in build mode now, else
## the reason: first about the player and the tile, then about the price (cost_check).
static func build_check(state: GameState, player_id: int, structure_id: StringName, tile: Vector2i) -> String:
	var reason: String = check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	var def: StructureDef = ContentDB.structure(structure_id)
	if def == null or def.category.is_empty():
		return "unknown structure"
	var player: PlayerState = state.players[player_id]
	if not is_in_build_reach(player.position, tile):
		return "out of reach"
	reason = tile_check(state, def, tile)
	return reason if not reason.is_empty() else cost_check(state, player, def)


## "" when `player` can pay for one `def` in build mode, else the reason.
static func cost_check(state: GameState, player: PlayerState, def: StructureDef) -> String:
	if player.inventory.has(def.item_id):
		return ""
	var recipe: RecipeDef = ContentDB.recipe(def.item_id)
	if recipe == null:
		return "no recipe"
	if not Crafting.is_unlocked(player, recipe):
		return "recipe locked"
	if not station_near(state, player.position, recipe.station):
		return "needs a %s nearby" % recipe.station
	if not Crafting.missing_inputs(player.inventory, recipe).is_empty():
		return "missing materials"
	return ""


## Takes the price of one `def` from `player` (call only when cost_check() is ""). A recipe
## that makes several pieces leaves the others in the inventory, or at the player's feet.
## Changes state.
static func pay(state: GameState, player: PlayerState, def: StructureDef) -> void:
	if player.inventory.remove(def.item_id, 1):
		return
	var recipe: RecipeDef = ContentDB.recipe(def.item_id)
	Crafting.remove_inputs(player.inventory, recipe)
	give_or_drop(state, player, def.item_id, recipe.output_count - 1, player.position)


## True when `tile` is close enough for build mode (some point of it within BUILD_REACH_PX
## of the feet centre).
static func is_in_build_reach(player_position: Vector2, tile: Vector2i) -> bool:
	var feet: Vector2 = Interaction.feet_center(player_position)
	var size: float = float(WorldMap.TILE_SIZE)
	var rect: Rect2 = Rect2(Vector2(tile) * size, Vector2(size, size))
	return feet.distance_to(feet.clamp(rect.position, rect.end)) <= BUILD_REACH_PX


## True when station `station` is within STATION_RANGE_TILES tiles of a player at
## `player_position` (build mode; crafting has its own, shorter range).
static func station_near(state: GameState, player_position: Vector2, station: StringName) -> bool:
	if station == RecipeDef.STATION_HAND:
		return true
	var feet: Vector2 = Interaction.feet_center(player_position)
	var center: Vector2i = WorldMap.world_to_tile(feet)
	var radius: int = ceili(STATION_RANGE_TILES)
	for y: int in range(center.y - radius, center.y + radius + 1):
		for x: int in range(center.x - radius, center.x + radius + 1):
			var tile: Vector2i = Vector2i(x, y)
			if not state.world.structures.has(tile):
				continue
			var def: StructureDef = state.world.structure_def_at(tile)
			if def != null and def.station == station and not Campfires.is_out(state.world, tile) \
					and WorldState.tile_center(tile).distance_to(feet) <= STATION_RANGE_TILES * WorldMap.TILE_SIZE:
				return true
	return false


## True when the resource node on `tile` is depleted and leaves nothing behind
## (depleted_to "none"): a structure may be placed there.
static func is_node_cleared(state: GameState, tile: Vector2i) -> bool:
	if not state.world.is_node_depleted(tile):
		return false
	var node: NodeDef = ContentDB.node(state.world.node_id_at(tile))
	return node != null and node.depleted_to == NodeDef.DEPLETED_NONE


## True when the container (chest) on `tile` is close enough to the player at
## `player_position` to move items in or out.
static func container_in_range(player_position: Vector2, tile: Vector2i) -> bool:
	var feet: Vector2 = Interaction.feet_center(player_position)
	return WorldState.tile_center(tile).distance_to(feet) <= CONTAINER_RANGE_PX


## Adds `count` x `item_id` (with ItemStack data `item_data`) to the player's inventory;
## what does not fit lands at `drop_position` as a ground item. Returns how many went
## into the inventory. Changes state.
static func give_or_drop(state: GameState, player: PlayerState, item_id: StringName, count: int,
		drop_position: Vector2, item_data: Dictionary = {}) -> int:
	if count <= 0:
		return 0
	var leftover: int = player.inventory.add_stack(ItemStack.new(item_id, count, item_data))
	if leftover > 0:
		GroundItems.spawn(state, item_id, leftover, drop_position, 0, item_data)
	return count - leftover
