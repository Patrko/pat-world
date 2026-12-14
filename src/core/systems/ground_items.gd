class_name GroundItems
extends RefCounted
## Items lying on the map: EntityState with kind KIND_GROUND_ITEM, def_id = item id and
## `data`:
##   "count": int                  items in the pile;
##   "despawn_tick": int           state.tick at which PickupSystem removes it;
##   "pickup_blocked_player": int  player that may not pick it up before...
##   "pickup_blocked_until": int   ...this state.tick (used for the dropper's delay);
##   "item_data": Dictionary       the items' ItemStack.data, only when not empty.
## The numbers are stored as floats (whole values), because that is what they come back
## as from a JSON save: a save -> load -> save round trip stays identical. Read them
## with the helpers below / SerialUtil.to_int().

const KEY_COUNT: String = "count"
const KEY_DESPAWN_TICK: String = "despawn_tick"
const KEY_BLOCKED_PLAYER: String = "pickup_blocked_player"
const KEY_BLOCKED_UNTIL: String = "pickup_blocked_until"
const KEY_ITEM_DATA: String = "item_data"

## A living player picks up items within this distance of its feet centre.
const PICKUP_RADIUS_PX: float = 12.0
## 5 minutes.
const DESPAWN_TICKS: int = 6000
## 1 s before the player who dropped an item can pick it up again.
const DROPPER_PICKUP_DELAY_TICKS: int = 20


## Creates a ground item of `count` x `item_id` at `position` (pixels) and returns it.
## `dropper_id` > 0 blocks that player from picking it up for
## DROPPER_PICKUP_DELAY_TICKS. `item_data` is the items' ItemStack.data (copied).
static func spawn(state: GameState, item_id: StringName, count: int, position: Vector2,
		dropper_id: int = 0, item_data: Dictionary = {}) -> EntityState:
	var entity: EntityState = EntityState.new(state.next_entity_id, EntityState.KIND_GROUND_ITEM, item_id)
	state.next_entity_id += 1
	entity.position = position
	entity.data = {
		KEY_COUNT: float(count),
		KEY_DESPAWN_TICK: float(state.tick + DESPAWN_TICKS),
	}
	if dropper_id > 0:
		entity.data[KEY_BLOCKED_PLAYER] = float(dropper_id)
		entity.data[KEY_BLOCKED_UNTIL] = float(state.tick + DROPPER_PICKUP_DELAY_TICKS)
	if not item_data.is_empty():
		entity.data[KEY_ITEM_DATA] = item_data.duplicate(true)
	state.entities[entity.id] = entity
	return entity


static func count_of(entity: EntityState) -> int:
	return SerialUtil.to_int(entity.data.get(KEY_COUNT), 0)


## The items' ItemStack.data ({} when they have none).
static func item_data_of(entity: EntityState) -> Dictionary:
	return SerialUtil.to_dict(entity.data.get(KEY_ITEM_DATA))


## True when `player_id` may pick up `entity` at state.tick `tick`.
static func can_pick_up(entity: EntityState, player_id: int, tick: int) -> bool:
	if SerialUtil.to_int(entity.data.get(KEY_BLOCKED_PLAYER), 0) != player_id:
		return true
	return tick >= SerialUtil.to_int(entity.data.get(KEY_BLOCKED_UNTIL), 0)
