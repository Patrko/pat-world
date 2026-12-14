class_name HarvestCommand
extends Command
## Harvests the mature crop on `tile` with any held item (SPEC 4.8; rules in Farming).
##
## Rejected when: the player is unknown, fainted or at 0 HP; the tile is out of reach;
## the action cooldown is running; stamina < Farming.STAMINA_COST; there is no crop on
## the tile (or its definition is unknown); the crop is not at its final stage.
##
## Applied: spends the stamina and starts the cooldown; rolls the harvest (RNG stream
## Farming.RNG_STREAM, Farming.roll_harvest()) into the inventory, what does not fit
## lands on the tile as ground items. A crop with reharvest_to_stage -1 is removed (the
## tile stays tilled); otherwise it goes back to that stage with no progress. Emits
## `crop_harvested` {tile, crop_id, removed}, then `items_gained` {items: {item_id:
## count}, source: "harvest"} and `inventory_changed` when anything went into the
## inventory.

const TYPE: StringName = &"harvest"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	var reason: String = Farming.check_action(state, player_id, tile)
	if not reason.is_empty():
		return reason
	if not state.world.crops.has(tile) or Farming.crop_def_at(state, tile) == null:
		return "no crop"
	if not Farming.is_mature(state, tile):
		return "not ready"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	Farming.spend_action(player)
	var crop: CropDef = Farming.crop_def_at(state, tile)
	var gained: Dictionary = {}
	var drop_position: Vector2 = WorldMap.tile_to_world(tile)
	for drop: Array in Farming.roll_harvest(crop, state.rng.stream(Farming.RNG_STREAM)):
		var item_id: StringName = drop[0]
		var count: int = drop[1]
		var leftover: int = player.inventory.add(item_id, count)
		if leftover < count:
			var key: String = String(item_id)
			gained[key] = SerialUtil.to_int(gained.get(key), 0) + count - leftover
		if leftover > 0:
			GroundItems.spawn(state, item_id, leftover, drop_position)
	var removed: bool = crop.reharvest_to_stage < 0
	if removed:
		state.world.crops.erase(tile)
	else:
		var watered: bool = SerialUtil.to_bool(state.world.crops[tile].get("watered"), false)
		state.world.crops[tile] = WorldState.make_crop_entry(crop.id, crop.reharvest_to_stage, 0, watered)
	events.append(GameEvent.new(&"crop_harvested", {"tile": tile, "crop_id": crop.id, "removed": removed}, player_id))
	if not gained.is_empty():
		events.append(GameEvent.new(&"items_gained", {"items": gained, "source": "harvest"}, player_id))
		events.append(GameEvent.new(&"inventory_changed", {}, player_id))
	return events


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
