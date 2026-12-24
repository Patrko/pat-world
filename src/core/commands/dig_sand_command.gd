class_name DigSandCommand
extends Command
## Digs sand out of the sand `tile` with the held hoe (SPEC 11.5: sand for glass). The ground
## stays as it is.
##
## Rejected when: Farming.check_action() has a reason (player, reach, cooldown, stamina); the
## held item is not a hoe; the tile is not sand; a resource node, something built or a
## dwelling is on it.
##
## Applied: spends the stamina, starts the cooldown and gives MIN..MAX_SAND `sand` (RNG
## stream RNG_STREAM; what does not fit lands on the tile). Emits `sand_dug` {tile}, then
## `items_gained` {items: {item_id: count}, source: "dig"} and `inventory_changed` when
## something went into the inventory.

const TYPE: StringName = &"dig_sand"
const SAND_ITEM: StringName = &"sand"
const MIN_SAND: int = 1
const MAX_SAND: int = 2
const RNG_STREAM: StringName = &"dig"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


## True when `tile` is sand to dig in: nothing grows or stands there. Pure.
static func can_dig(state: GameState, p_tile: Vector2i) -> bool:
	var world: WorldState = state.world
	return world.map != null and world.map.in_bounds(p_tile) and world.terrain_at(p_tile) == Terrain.SAND \
			and world.node_id_at(p_tile).is_empty() and not world.has_structure_or_floor(p_tile) \
			and not world.map.is_footprint(p_tile)


func validate(state: GameState) -> String:
	var reason: String = Farming.check_action(state, player_id, tile)
	if not reason.is_empty():
		return reason
	var held: ItemDef = Gathering.held_item(state.players[player_id])
	if held == null or held.tool_kind != &"hoe":
		return "needs a hoe"
	if not can_dig(state, tile):
		return "no sand to dig here"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	Farming.spend_action(player)
	var events: Array[GameEvent] = [GameEvent.new(&"sand_dug", {"tile": tile}, player_id)]
	var count: int = state.rng.stream(RNG_STREAM).randi_range(MIN_SAND, MAX_SAND)
	var gained: int = Building.give_or_drop(state, player, SAND_ITEM, count, WorldMap.tile_to_world(tile))
	if gained > 0:
		events.append(GameEvent.new(&"items_gained",
				{"items": {String(SAND_ITEM): gained}, "source": "dig"}, player_id))
		events.append(GameEvent.new(&"inventory_changed", {}, player_id))
	return events


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
