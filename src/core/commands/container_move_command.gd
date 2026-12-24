class_name ContainerMoveCommand
extends Command
## Moves items between the player's inventory and a chest, or within one of them
## (SPEC 4.7). A container is PLAYER (the sender's inventory) or a chest's tile
## (Vector2i); in dictionaries a chest is its "x,y" key (SerialUtil.vec2i_key).
##
## `count` -1 (or the stack's full count) moves the whole stack like Inventory.move():
## into an empty slot it moves, onto a stack of the same item it merges up to max_stack
## (the rest stays), onto anything else (another item, a full stack, stacks with data)
## the two swap. A partial count moves into an empty slot or merges onto the same item;
## it cannot swap.
##
## Rejected when: the player is unknown, fainted or at 0 HP; a container is malformed,
## not a chest, or the chest's tile centre is farther than Building.CONTAINER_RANGE_PX
## from the feet centre ("too far"); a slot is out of range; source and target are the
## same slot; the source slot is empty; `count` is 0, below -1 or above the stack; a
## partial count onto a full stack ("target full") or onto another item or a stack
## with data ("target occupied"); an item (also one that comes back in a swap) the container
## does not take, like anything but arrows in a ballista ("does not go in there").
##
## Emits `inventory_changed` when the player's inventory is involved and
## `container_changed` {tile} (global) for each chest involved.

const TYPE: StringName = &"container_move"
const PLAYER: StringName = &"player"

## PLAYER or a chest tile (Vector2i); null when malformed.
var from_container: Variant = PLAYER
var from_slot: int = 0
var to_container: Variant = PLAYER
var to_slot: int = 0
var count: int = -1


func _init(p_from_container: Variant = PLAYER, p_from_slot: int = 0, p_to_container: Variant = PLAYER,
		p_to_slot: int = 0, p_count: int = -1) -> void:
	from_container = _normalize(p_from_container)
	from_slot = p_from_slot
	to_container = _normalize(p_to_container)
	to_slot = p_to_slot
	count = p_count


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	var reason: String = Building.check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	for container: Variant in [from_container, to_container]:
		reason = _container_reason(state, container)
		if not reason.is_empty():
			return reason
	var source: Inventory = _inventory(state, from_container)
	var target: Inventory = _inventory(state, to_container)
	if from_slot < 0 or from_slot >= source.slot_count() or to_slot < 0 or to_slot >= target.slot_count():
		return "slot out of range"
	if source == target and from_slot == to_slot:
		return "same slot"
	var a: ItemStack = source.get_slot(from_slot)
	if a == null:
		return "slot empty"
	if count == 0 or count < -1 or count > a.count:
		return "bad count"
	if not _accepts(state, to_container, a):
		return "does not go in there"
	if _moves_whole_stack(a):
		if _swaps(a, target.get_slot(to_slot)) and not _accepts(state, from_container, target.get_slot(to_slot)):
			return "does not go in there"
		return ""
	var b: ItemStack = target.get_slot(to_slot)
	if b == null:
		return ""
	if b.item_id != a.item_id or not a.can_merge() or not b.can_merge():
		return "target occupied"
	if b.count >= Inventory.max_stack_of(b.item_id):
		return "target full"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var source: Inventory = _inventory(state, from_container)
	var target: Inventory = _inventory(state, to_container)
	var a: ItemStack = source.get_slot(from_slot)
	var b: ItemStack = target.get_slot(to_slot)
	if _moves_whole_stack(a):
		if b == null:
			target.set_slot(to_slot, a)
			source.set_slot(from_slot, null)
		elif b.item_id == a.item_id and a.can_merge() and b.can_merge() \
				and b.count < Inventory.max_stack_of(b.item_id):
			_merge(source, a, b, a.count)
		else:
			source.set_slot(from_slot, b)
			target.set_slot(to_slot, a)
	elif b == null:
		target.set_slot(to_slot, source.take(from_slot, count))
	else:
		_merge(source, a, b, count)
	var events: Array[GameEvent] = []
	if from_container is StringName or to_container is StringName:
		events.append(GameEvent.new(&"inventory_changed", {}, player_id))
	var changed: Array[Vector2i] = []
	for container: Variant in [from_container, to_container]:
		if container is Vector2i:
			var tile: Vector2i = container
			if not changed.has(tile):
				changed.append(tile)
	for tile: Vector2i in changed:
		events.append(GameEvent.new(&"container_changed", {"tile": tile}))
	return events


## Moves up to `amount` of `a` (in `source` slot from_slot) onto `b`, within max_stack.
func _merge(source: Inventory, a: ItemStack, b: ItemStack, amount: int) -> void:
	var put: int = mini(Inventory.max_stack_of(b.item_id) - b.count, amount)
	b.count += put
	a.count -= put
	if a.count <= 0:
		source.set_slot(from_slot, null)


## True when moving all of `a` onto `b` swaps the two (see apply()).
static func _swaps(a: ItemStack, b: ItemStack) -> bool:
	return b != null and not (b.item_id == a.item_id and a.can_merge() and b.can_merge()
			and b.count < Inventory.max_stack_of(b.item_id))


## True when `stack` may lie in `container` (StructureDef.accepts; a player takes anything).
static func _accepts(state: GameState, container: Variant, stack: ItemStack) -> bool:
	if not container is Vector2i:
		return true
	var tile: Vector2i = container
	var def: StructureDef = state.world.structure_def_at(tile)
	return def == null or def.accepts(ContentDB.item(stack.item_id))


func _moves_whole_stack(a: ItemStack) -> bool:
	return count == -1 or count == a.count


## "" when `container` is the player or a chest in range, else the reason.
func _container_reason(state: GameState, container: Variant) -> String:
	if container is StringName:
		return ""
	if not container is Vector2i:
		return "unknown container"
	var tile: Vector2i = container
	if state.world.container_at(tile) == null:
		return "not a container"
	if not Building.container_in_range(state.players[player_id].position, tile):
		return "too far"
	return ""


func _inventory(state: GameState, container: Variant) -> Inventory:
	if container is Vector2i:
		var tile: Vector2i = container
		return state.world.container_at(tile)
	return state.players[player_id].inventory


## PLAYER for "player", the tile for a Vector2i, null for anything else.
static func _normalize(container: Variant) -> Variant:
	if container is Vector2i:
		return container
	if (container is String or container is StringName) and str(container) == String(PLAYER):
		return PLAYER
	return null


static func _container_to_value(container: Variant) -> Variant:
	if container is Vector2i:
		var tile: Vector2i = container
		return SerialUtil.vec2i_key(tile)
	if container is StringName:
		return String(PLAYER)
	return ""


static func _container_from_value(value: Variant) -> Variant:
	if value is String or value is StringName:
		var text: String = str(value)
		if text == String(PLAYER):
			return PLAYER
		var tile: Vector2i = SerialUtil.vec2i_from_key(text)
		if SerialUtil.vec2i_key(tile) == text:
			return tile
	return null


func _args_to_dict() -> Dictionary:
	return {
		"from_container": _container_to_value(from_container),
		"from_slot": from_slot,
		"to_container": _container_to_value(to_container),
		"to_slot": to_slot,
		"count": count,
	}


func _args_from_dict(args: Dictionary) -> void:
	from_container = _container_from_value(args.get("from_container"))
	from_slot = SerialUtil.to_int(args.get("from_slot"), -1)
	to_container = _container_from_value(args.get("to_container"))
	to_slot = SerialUtil.to_int(args.get("to_slot"), -1)
	count = SerialUtil.to_int(args.get("count"), 0)
