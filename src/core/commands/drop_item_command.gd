class_name DropItemCommand
extends Command
## Drops `count` items from inventory slot `slot` on the ground in front of the player:
## a ground item DROP_DISTANCE_PX from the feet centre in the facing direction, or at
## the feet centre when that spot is on a blocked tile. The dropper cannot pick it up
## again for GroundItems.DROPPER_PICKUP_DELAY_TICKS; other players can at once.
##
## Rejected when: the player is unknown, fainted or at 0 HP; the slot is out of range
## or empty; `count` is not 1..stack count. Emits `inventory_changed`.

const TYPE: StringName = &"drop_item"

## One tile in front of the feet centre.
const DROP_DISTANCE_PX: float = 16.0

var slot: int = 0
var count: int = 0


func _init(p_slot: int = 0, p_count: int = 0) -> void:
	slot = p_slot
	count = p_count


func type_name() -> StringName:
	return TYPE


## Where a player at `position` facing `facing` drops items.
static func drop_position(state: GameState, position: Vector2, facing: Vector2i) -> Vector2:
	var feet: Vector2 = Interaction.feet_center(position)
	var spot: Vector2 = feet + Vector2(facing) * DROP_DISTANCE_PX
	if Collision.is_tile_blocked(state, WorldMap.world_to_tile(spot)):
		return feet
	return spot


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if slot < 0 or slot >= Inventory.SIZE:
		return "slot out of range"
	var stack: ItemStack = player.inventory.get_slot(slot)
	if stack == null:
		return "slot empty"
	if count < 1 or count > stack.count:
		return "bad count"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var dropped: ItemStack = player.inventory.take(slot, count)
	GroundItems.spawn(state, dropped.item_id, dropped.count,
			drop_position(state, player.position, player.facing), player_id, dropped.data)
	return [GameEvent.new(&"inventory_changed", {}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"slot": slot, "count": count}


func _args_from_dict(args: Dictionary) -> void:
	slot = SerialUtil.to_int(args.get("slot"), -1)
	count = SerialUtil.to_int(args.get("count"), 0)
