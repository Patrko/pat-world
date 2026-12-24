class_name InteractCommand
extends Command
## Uses the structure on `tile` (the E key; SPEC 4.3, 4.7), by its StructureDef.interact:
## - door: toggles it open/closed. Emits `door_toggled` {tile, open} (global);
## - chest: emits `chest_opened` {tile} for the player (the UI opens it; moving items
##   is ContainerMoveCommand, allowed while the chest is within
##   Building.CONTAINER_RANGE_PX; there is no lock);
## - bed: goes to bed (rules in Sleep): spawn point; once every living player is in bed,
##   clock to the next morning and stamina, with the clock events and `slept` {day}; until
##   then `sleeping_changed`;
## - collect (a beehive): takes all that waits in it (KEY_STOCK): `structure_collected`
##   {tile, item_id, count}, then `items_gained` (source "structure") and
##   `inventory_changed`; what does not fit lands on the tile;
## - teleporter: jumps to its partner (Teleporters: `player_teleported`); with a hammer in
##   hand it gets the next free colour instead: `teleporter_linked` {tile, link} (global);
## - a campfire the rain put out: lights it again (Campfires.relight).
##
## Rejected when: the player is unknown, fainted or at 0 HP; the tile is out of reach;
## there is no structure on it or it has no interaction; closing a door while a body
## overlaps its tile ("something is in the way"); sleeping outside dusk/night, with an
## enemy within Sleep.ENEMY_RADIUS_TILES tiles, or when already in bed; collecting when
## nothing is ready; a teleporter without a partner, still recharging, or with no room on the
## other side.

const TYPE: StringName = &"interact"

var tile: Vector2i = Vector2i.ZERO


func _init(p_tile: Vector2i = Vector2i.ZERO) -> void:
	tile = p_tile


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	var reason: String = Building.check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	var player: PlayerState = state.players[player_id]
	if not Gathering.in_reach(player.position, tile):
		return "out of reach"
	var def: StructureDef = state.world.structure_def_at(tile)
	if Campfires.is_out(state.world, tile):
		return Campfires.check_relight(state, player, tile)
	if def == null or def.interact == StructureDef.INTERACT_NONE:
		return "nothing to interact with"
	match def.interact:
		StructureDef.INTERACT_DOOR:
			if state.world.is_door_open(tile) and Collision.is_tile_under_body(state, tile):
				return "something is in the way"
		StructureDef.INTERACT_BED:
			return Sleep.check(state, player_id)
		StructureDef.INTERACT_COLLECT:
			if state.world.structure_int(tile, WorldState.KEY_STOCK) < 1:
				return "nothing ready yet"
		StructureDef.INTERACT_TELEPORTER:
			if not Building.holds_hammer(player):
				return Teleporters.check(state, player, tile)
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var def: StructureDef = state.world.structure_def_at(tile)
	if Campfires.is_out(state.world, tile):
		return Campfires.relight(state, state.players[player_id], tile)
	match def.interact:
		StructureDef.INTERACT_DOOR:
			var open: bool = not state.world.is_door_open(tile)
			state.world.structures[tile][WorldState.KEY_OPEN] = open
			return [GameEvent.new(&"door_toggled", {"tile": tile, "open": open})]
		StructureDef.INTERACT_CHEST:
			return [GameEvent.new(&"chest_opened", {"tile": tile}, player_id)]
		StructureDef.INTERACT_BED:
			return Sleep.apply(state, player_id, tile)
		StructureDef.INTERACT_COLLECT:
			return _collect(state, def)
		StructureDef.INTERACT_TELEPORTER:
			var player: PlayerState = state.players[player_id]
			if not Building.holds_hammer(player):
				return [Teleporters.use(state, player, tile)]
			var link: int = Teleporters.next_link(state.world, tile)
			state.world.structures[tile][WorldState.KEY_LINK] = link
			return [GameEvent.new(&"teleporter_linked", {"tile": tile, "link": link})]
	return []


func _collect(state: GameState, def: StructureDef) -> Array[GameEvent]:
	var count: int = state.world.structure_int(tile, WorldState.KEY_STOCK)
	state.world.structures[tile].erase(WorldState.KEY_STOCK)
	var events: Array[GameEvent] = [GameEvent.new(&"structure_collected",
			{"tile": tile, "item_id": def.work_item, "count": count}, player_id)]
	var gained: int = Building.give_or_drop(state, state.players[player_id], def.work_item, count,
			WorldMap.tile_to_world(tile))
	if gained > 0:
		events.append(GameEvent.new(&"items_gained",
				{"items": {String(def.work_item): gained}, "source": "structure"}, player_id))
		events.append(GameEvent.new(&"inventory_changed", {}, player_id))
	return events


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
