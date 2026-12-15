class_name PlantCommand
extends Command
## Plants one held seed on the tilled `tile` (SPEC 4.8; rules in Farming).
##
## Rejected when: the player is unknown, fainted or at 0 HP; the tile is out of reach;
## the action cooldown is running; stamina < Farming.STAMINA_COST; the held item is not
## a seed of a known crop (ContentDB.crop_for_seed()); the tile is not tilled soil; a
## crop, structure or floor is already on it.
##
## Applied: spends the stamina, starts the cooldown, takes one seed from the selected
## hotbar slot and adds the crop at stage 0 (watered when the soil was already watered
## today). Emits `crop_planted` {tile, crop_id} and `inventory_changed`.

const TYPE: StringName = &"plant"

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
	if stack == null or ContentDB.crop_for_seed(stack.item_id) == null:
		return "not a seed"
	if not state.world.is_tilled(tile):
		return "not tilled soil"
	if state.world.crops.has(tile):
		return "already planted"
	if state.world.has_structure_or_floor(tile):
		return "structure in the way"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	Farming.spend_action(player)
	var seed_stack: ItemStack = player.inventory.take(player.hotbar_index, 1)
	var crop: CropDef = ContentDB.crop_for_seed(seed_stack.item_id)
	var wet: bool = state.world.terrain_at(tile) == Terrain.TILLED_WET
	state.world.crops[tile] = WorldState.make_crop_entry(crop.id, 0, 0, wet)
	state.world.tilled_idle_days.erase(tile)
	return [
		GameEvent.new(&"crop_planted", {"tile": tile, "crop_id": crop.id}, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
