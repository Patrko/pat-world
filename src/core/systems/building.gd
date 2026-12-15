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

## Chest moves need the chest within this distance (feet centre to tile centre).
const CONTAINER_RANGE_PX: float = 48.0
## Tool kind that removes structures.
const REMOVE_TOOL_KIND: StringName = &"hammer"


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
	var world: WorldState = state.world
	if world.map == null or not world.map.in_bounds(tile) or not Terrain.is_land(world.terrain_at(tile)):
		return "cannot build on water"
	if world.map.is_footprint(tile):
		return "blocked"
	if world.crops.has(tile):
		return "crop in the way"
	if world.is_tilled(tile):
		return "tilled soil in the way"
	if not world.node_id_at(tile).is_empty() and not is_node_cleared(state, tile):
		return "resource node in the way"
	if def.is_floor():
		if world.floors.has(tile):
			return "floor already there"
	elif world.structures.has(tile):
		return "structure in the way"
	if def.blocks and Collision.is_tile_under_body(state, tile):
		return "something is in the way"
	return ""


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
