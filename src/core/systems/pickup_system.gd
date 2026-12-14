class_name PickupSystem
extends System
## Ground items (GroundItems): despawning and pickup, each tick.
##
## Items are processed in ascending entity id. An item whose despawn_tick has come is
## removed. Otherwise every living player (not fainted, HP > 0), in ascending id, whose
## feet centre is within GroundItems.PICKUP_RADIUS_PX of the item and who is not held
## back by the dropper delay takes as much as fits in its inventory; the rest stays on
## the ground (the item's count shrinks), and an emptied item is removed. Items with
## ItemStack data keep it (Inventory.add_stack()). An item
## without a despawn_tick (an old save) gets one now.
## Per player that took something: `items_gained` {items: {item_id: count},
## source: "pickup"} and `inventory_changed`, players in ascending id.


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if state.entities.is_empty():
		return events
	var living: Array[PlayerState] = []
	var player_ids: Array[int] = []
	player_ids.assign(state.players.keys())
	player_ids.sort()
	for player_id: int in player_ids:
		var player: PlayerState = state.players[player_id]
		if not player.fainted and player.hp > 0:
			living.append(player)
	var entity_ids: Array[int] = []
	entity_ids.assign(state.entities.keys())
	entity_ids.sort()
	var gained: Dictionary[int, Dictionary] = {}
	for entity_id: int in entity_ids:
		var e: EntityState = state.entities[entity_id]
		if e.kind != EntityState.KIND_GROUND_ITEM:
			continue
		if not e.data.has(GroundItems.KEY_DESPAWN_TICK):
			e.data[GroundItems.KEY_DESPAWN_TICK] = float(state.tick + GroundItems.DESPAWN_TICKS)
		var count: int = GroundItems.count_of(e)
		if count <= 0 or state.tick >= SerialUtil.to_int(e.data[GroundItems.KEY_DESPAWN_TICK], 0):
			state.entities.erase(entity_id)
			continue
		for player: PlayerState in living:
			if Interaction.feet_center(player.position).distance_to(e.position) > GroundItems.PICKUP_RADIUS_PX:
				continue
			if not GroundItems.can_pick_up(e, player.id, state.tick):
				continue
			var leftover: int = player.inventory.add_stack(ItemStack.new(e.def_id, count, GroundItems.item_data_of(e)))
			if leftover == count:
				continue
			if not gained.has(player.id):
				gained[player.id] = {}
			var items: Dictionary = gained[player.id]
			var key: String = String(e.def_id)
			items[key] = SerialUtil.to_int(items.get(key), 0) + count - leftover
			count = leftover
			e.data[GroundItems.KEY_COUNT] = float(count)
			if count == 0:
				state.entities.erase(entity_id)
				break
	for player: PlayerState in living:
		if gained.has(player.id):
			events.append(GameEvent.new(&"items_gained", {"items": gained[player.id], "source": "pickup"}, player.id))
			events.append(GameEvent.new(&"inventory_changed", {}, player.id))
	return events
