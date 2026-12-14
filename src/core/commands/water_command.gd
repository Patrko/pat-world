class_name WaterCommand
extends Command
## Uses the held watering can on `tile` (SPEC 4.8; rules in Farming): waters a crop or
## tilled soil, or refills the can at water.
##
## What it does, first that applies:
## - water: the tile has a crop or is tilled soil, the can has uses left, and the tile
##   is not watered yet today -> the crop (if any) is watered, the tile becomes
##   Terrain.TILLED_WET, the can loses one use (an empty can at 0);
## - refill: the tile is water or next to water and the can is not full -> the can is
##   full (Farming.CAN_USES uses).
## Rejected when: the player is unknown, fainted or at 0 HP; the tile is out of reach;
## the action cooldown is running; stamina < Farming.STAMINA_COST; no watering can is
## held; neither applies ("already watered", "watering can is empty", "watering can is
## full", "nothing to water").
##
## Applied: spends the stamina and starts the cooldown. Emits `crop_watered`
## {tile, crop_id (&"" for bare soil), uses_left} or `can_refilled` {tile, uses}, then
## `inventory_changed`.

const TYPE: StringName = &"water"

const _MODE_NONE: int = 0
const _MODE_WATER: int = 1
const _MODE_REFILL: int = 2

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
	if not Farming.is_can(stack):
		return "needs a watering can"
	if _mode(state, stack) == _MODE_NONE:
		return _reason(state, stack)
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var stack: ItemStack = Farming.held_stack(player)
	var mode: int = _mode(state, stack)
	Farming.spend_action(player)
	var events: Array[GameEvent] = []
	if mode == _MODE_WATER:
		var uses_left: int = Farming.can_uses(stack) - 1
		player.inventory.set_slot(player.hotbar_index, Farming.make_can(uses_left))
		state.world.tile_overrides[tile] = Terrain.TILLED_WET
		var crop_id: StringName = &""
		if state.world.crops.has(tile):
			var crop: Dictionary = state.world.crops[tile]
			crop_id = SerialUtil.to_string_name(crop.get("crop_id"))
			state.world.crops[tile] = WorldState.make_crop_entry(crop_id, SerialUtil.to_int(crop.get("stage"), 0),
					SerialUtil.to_int(crop.get("progress_days"), 0), true)
		events.append(GameEvent.new(&"crop_watered", {"tile": tile, "crop_id": crop_id, "uses_left": uses_left}, player_id))
	else:
		player.inventory.set_slot(player.hotbar_index, Farming.make_can(Farming.CAN_USES))
		events.append(GameEvent.new(&"can_refilled", {"tile": tile, "uses": Farming.CAN_USES}, player_id))
	events.append(GameEvent.new(&"inventory_changed", {}, player_id))
	return events


## What the held can `stack` does on the tile: _MODE_WATER, _MODE_REFILL or _MODE_NONE.
func _mode(state: GameState, stack: ItemStack) -> int:
	var uses: int = Farming.can_uses(stack)
	if _is_waterable(state.world) and uses > 0 and not _is_watered(state.world):
		return _MODE_WATER
	if Farming.is_at_water(state, tile) and uses < Farming.CAN_USES:
		return _MODE_REFILL
	return _MODE_NONE


## Why the can does nothing on the tile (call when _mode() is _MODE_NONE).
func _reason(state: GameState, stack: ItemStack) -> String:
	if _is_waterable(state.world):
		return "already watered" if Farming.can_uses(stack) > 0 else "watering can is empty"
	if Farming.is_at_water(state, tile):
		return "watering can is full"
	return "nothing to water"


## The tile has a crop or is tilled soil.
func _is_waterable(world: WorldState) -> bool:
	return world.crops.has(tile) or world.is_tilled(tile)


## The tile's soil is already wet and its crop (if any) watered today.
func _is_watered(world: WorldState) -> bool:
	if world.terrain_at(tile) != Terrain.TILLED_WET:
		return false
	return not world.crops.has(tile) or SerialUtil.to_bool(world.crops[tile].get("watered"), false)


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
