class_name SlotActions
extends RefCounted
## Which command a panel slot action sends (task 10). Static and pure: builds commands
## (player_id set), never changes state or validates them beyond skipping no-ops; the
## server validates and a rejection shows as a toast. null = nothing to send.
##
## Drag and drop (whole stacks):
## - inventory slot -> inventory slot: MoveItemCommand (move, merge or swap);
## - between the inventory and a chest, or inside a chest: ContainerMoveCommand with
##   count -1 (the same move/merge/swap rules);
## - anything to or from an equipment slot: nothing (no equip command yet: the
##   equipment slots are read-only);
## - an empty source or the same slot: nothing.
## Dropped outside the panel: DropItemCommand of the whole stack for an inventory slot;
## nothing for chest and equipment slots.
## Right-click splits off half (rounded down) of a stack of 2+: SplitStackCommand for
## an inventory slot (into the first empty slot), ContainerMoveCommand with that count
## into the chest's first empty slot for a chest slot (nothing when the chest is full).
## Number key N over a slot puts its stack into hotbar slot N - 1: MoveItemCommand from
## the inventory, ContainerMoveCommand from a chest; nothing from hotbar slot N - 1
## itself or from equipment.


## True when a drag may start from `ref`: it holds a stack and is not an equipment slot.
static func can_drag(state: GameState, player_id: int, ref: SlotRef) -> bool:
	return ref != null and not ref.is_equipment() and ref.stack_in(state, player_id) != null


## The command for dragging the stack in `from` onto slot `to`, or null.
static func drag_command(state: GameState, player_id: int, from: SlotRef, to: SlotRef) -> Command:
	if to == null or not can_drag(state, player_id, from) or to.is_equipment() or from.equals(to):
		return null
	var cmd: Command = null
	if from.is_player() and to.is_player():
		cmd = MoveItemCommand.new(from.index, to.index)
	else:
		cmd = ContainerMoveCommand.new(from.container, from.index, to.container, to.index, -1)
	cmd.player_id = player_id
	return cmd


## The command for dragging the stack in `from` out of the panel, or null.
static func drop_command(state: GameState, player_id: int, from: SlotRef) -> Command:
	if from == null or not from.is_player():
		return null
	var stack: ItemStack = from.stack_in(state, player_id)
	if stack == null:
		return null
	var cmd: DropItemCommand = DropItemCommand.new(from.index, stack.count)
	cmd.player_id = player_id
	return cmd


## Items a split moves off a stack of `count`: half, rounded down (0 below 2).
static func split_amount(count: int) -> int:
	return count >> 1


## The command for right-clicking `ref` (split the stack), or null.
static func split_command(state: GameState, player_id: int, ref: SlotRef) -> Command:
	if ref == null or ref.is_equipment():
		return null
	var stack: ItemStack = ref.stack_in(state, player_id)
	if stack == null or split_amount(stack.count) < 1:
		return null
	var amount: int = split_amount(stack.count)
	var cmd: Command = null
	if ref.is_player():
		cmd = SplitStackCommand.new(ref.index, amount)
	else:
		var target: int = state.world.container_at(ref.chest_tile()).first_empty_slot()
		if target < 0:
			return null
		cmd = ContainerMoveCommand.new(ref.container, ref.index, ref.container, target, amount)
	cmd.player_id = player_id
	return cmd


## The command for pressing hotbar key `hotbar_index` + 1 while hovering `ref`, or null.
static func hotbar_command(state: GameState, player_id: int, ref: SlotRef, hotbar_index: int) -> Command:
	if hotbar_index < 0 or hotbar_index >= Inventory.HOTBAR_SIZE:
		return null
	var target: SlotRef = SlotRef.player_slot(hotbar_index)
	return drag_command(state, player_id, ref, target)
