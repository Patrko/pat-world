class_name InteractCommand
extends Command
## Uses the structure on `tile` (the E key; SPEC 4.3, 4.7), by its StructureDef.interact:
## - door: toggles it open/closed. Emits `door_toggled` {tile, open} (global);
## - chest: emits `chest_opened` {tile} for the player (the UI opens it; moving items
##   is ContainerMoveCommand, allowed while the chest is within
##   Building.CONTAINER_RANGE_PX; there is no lock);
## - bed: goes to bed (rules in Sleep): spawn point; once every living player is in bed,
##   clock to the next morning and stamina, with the clock events and `slept` {day}; until
##   then `sleeping_changed`.
##
## Rejected when: the player is unknown, fainted or at 0 HP; the tile is out of reach;
## there is no structure on it or it has no interaction; closing a door while a body
## overlaps its tile ("something is in the way"); sleeping outside dusk/night, with an
## enemy within Sleep.ENEMY_RADIUS_TILES tiles, or when already in bed.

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
	if def == null or def.interact == StructureDef.INTERACT_NONE:
		return "nothing to interact with"
	match def.interact:
		StructureDef.INTERACT_DOOR:
			if state.world.is_door_open(tile) and Collision.is_tile_under_body(state, tile):
				return "something is in the way"
		StructureDef.INTERACT_BED:
			return Sleep.check(state, player_id)
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var def: StructureDef = state.world.structure_def_at(tile)
	match def.interact:
		StructureDef.INTERACT_DOOR:
			var open: bool = not state.world.is_door_open(tile)
			state.world.structures[tile][WorldState.KEY_OPEN] = open
			return [GameEvent.new(&"door_toggled", {"tile": tile, "open": open})]
		StructureDef.INTERACT_CHEST:
			return [GameEvent.new(&"chest_opened", {"tile": tile}, player_id)]
		StructureDef.INTERACT_BED:
			return Sleep.apply(state, player_id, tile)
	return []


func _args_to_dict() -> Dictionary:
	return {"tile": SerialUtil.vec2i_to(tile)}


func _args_from_dict(args: Dictionary) -> void:
	# A malformed tile becomes one far off the map, which validate() rejects.
	tile = SerialUtil.vec2i_from(args.get("tile"), Vector2i(-1000000, -1000000))
