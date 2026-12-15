class_name TillCommand
extends Command
## Tills the grass or dirt `tile` with the held hoe into tilled soil (SPEC 4.8; rules
## in Farming).
##
## Rejected when: the player is unknown, fainted or at 0 HP; the tile is out of reach;
## the action cooldown is running; stamina < Farming.STAMINA_COST; the held item is not
## a hoe; the tile is already tilled, or not grass or dirt; a resource node (depleted
## or not), structure, floor or crop is on it; it is in a dwelling or lair footprint
## (the roof row too) or not walkable.
##
## Applied: spends the stamina, starts the cooldown, sets the tile override to
## Terrain.TILLED_DRY (its idle-day count starts at 0). Emits `tile_tilled` {tile}.

const TYPE: StringName = &"till"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	var reason: String = Farming.check_action(state, player_id, tile)
	if not reason.is_empty():
		return reason
	var stack: ItemStack = Farming.held_stack(state.players[player_id])
	var def: ItemDef = null if stack == null else ContentDB.item(stack.item_id)
	if def == null or def.tool_kind != &"hoe":
		return "needs a hoe"
	var world: WorldState = state.world
	if world.is_tilled(tile):
		return "already tilled"
	if not Farming.is_tillable_terrain(world.terrain_at(tile)):
		return "cannot till here"
	if not world.node_id_at(tile).is_empty():
		return "resource node in the way"
	if world.has_structure_or_floor(tile):
		return "structure in the way"
	if world.crops.has(tile):
		return "crop in the way"
	if world.map.is_footprint(tile) or Collision.is_tile_blocked(state, tile):
		return "blocked"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	Farming.spend_action(state.players[player_id])
	state.world.tile_overrides[tile] = Terrain.TILLED_DRY
	state.world.tilled_idle_days.erase(tile)
	return [GameEvent.new(&"tile_tilled", {"tile": tile}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
