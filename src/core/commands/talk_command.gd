class_name TalkCommand
extends Command
## Starts talking to NPC entity `npc_entity_id` (the E key on an NPC; SPEC 4.11; rules
## in Npcs and Dialogue). The player's dialogue moves to the start node of the NPC's
## DialogueDef (an open dialogue is replaced), the NPC counts as found (`npc_found` the
## first time) and turns to the player. Emits `dialogue_opened` {npc (entity id), npc_id,
## node} for the player.
##
## Rejected when: the player is unknown, fainted or at 0 HP; the entity is not an NPC
## on the map; it is farther than Npcs.TALK_REACH_PX; it has no dialogue.

const TYPE: StringName = &"talk"

var npc_entity_id: int = 0


func _init(p_npc_entity_id: int = 0) -> void:
	npc_entity_id = p_npc_entity_id


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	var reason: String = Building.check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	if entity == null:
		return "no such npc"
	if not Npcs.in_talk_reach(state.players[player_id], entity):
		return "out of reach"
	if Dialogue.dialogue_of(entity) == null:
		return "nothing to say"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	var dialogue: DialogueDef = Dialogue.dialogue_of(entity)
	player.dialogue_npc = entity.id
	player.dialogue_node = dialogue.start
	entity.facing = NpcSystem.facing_toward(player.position - entity.position, entity.facing)
	var events: Array[GameEvent] = Npcs.mark_found(state, player, entity)
	events.append(GameEvent.new(&"dialogue_opened", {"npc": entity.id, "npc_id": entity.def_id,
			"node": dialogue.start}, player_id))
	return events


func _args_to_dict() -> Dictionary:
	return {"npc": npc_entity_id}


func _args_from_dict(args: Dictionary) -> void:
	npc_entity_id = SerialUtil.to_int(args.get("npc"), 0)
