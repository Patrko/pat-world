class_name DialogueChoiceCommand
extends Command
## Takes choice `choice_index` of node `node_id` in the dialogue with NPC entity
## `npc_entity_id` (SPEC 4.11; rules in Dialogue). Applies the choice's actions in
## order (their events), then: the dialogue ends when an action is `end` or the choice
## has no next node (`dialogue_closed` {npc}); else it moves to the next node
## (`dialogue_node` {npc, npc_id, node}). Events are for the player.
##
## Rejected when: the player is unknown, fainted or at 0 HP; it is not in a dialogue
## with that NPC, or not at that node ("stale dialogue"); the NPC is gone or farther
## than Npcs.DIALOGUE_RANGE_PX; the choice index does not exist; a condition of the
## choice does not hold ("choice not available"); an action cannot be applied (its
## reason, e.g. "quest not finished").

const TYPE: StringName = &"dialogue_choice"

var npc_entity_id: int = 0
var node_id: StringName = &""
var choice_index: int = 0


func _init(p_npc_entity_id: int = 0, p_node_id: StringName = &"", p_choice_index: int = 0) -> void:
	npc_entity_id = p_npc_entity_id
	node_id = p_node_id
	choice_index = p_choice_index


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	var reason: String = Building.check_actor(state, player_id)
	if not reason.is_empty():
		return reason
	var player: PlayerState = state.players[player_id]
	if player.dialogue_npc != npc_entity_id or npc_entity_id == 0:
		return "not talking to that npc"
	if player.dialogue_node != node_id:
		return "stale dialogue"
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	if entity == null:
		return "no such npc"
	if not Npcs.in_dialogue_range(player, entity):
		return "out of reach"
	var choice: Dictionary = _choice(entity)
	if choice.is_empty():
		return "no such choice"
	if not Dialogue.choice_offered(state, player, choice):
		return "choice not available"
	return Dialogue.actions_check(state, player_id, entity, DialogueDef.actions_of(choice))


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	var choice: Dictionary = _choice(entity)
	var actions: Array[Dictionary] = DialogueDef.actions_of(choice)
	Friendship.bond_of(player, entity.def_id).present_now = 0
	var events: Array[GameEvent] = Dialogue.apply_actions(state, player_id, entity, actions)
	var next: StringName = DialogueDef.choice_next(choice)
	if Dialogue.ends(actions) or next.is_empty():
		events.append(Npcs.close_dialogue(player))
	else:
		player.dialogue_node = next
		events.append(GameEvent.new(&"dialogue_node", {"npc": entity.id, "npc_id": entity.def_id, "node": next},
				player_id))
	return events


## The chosen choice, or an empty Dictionary.
func _choice(entity: EntityState) -> Dictionary:
	var dialogue: DialogueDef = Dialogue.dialogue_of(entity)
	if dialogue == null:
		return {}
	var choices: Array[Dictionary] = DialogueDef.choices_of(dialogue.node(node_id))
	if choice_index < 0 or choice_index >= choices.size():
		return {}
	return choices[choice_index]


func _args_to_dict() -> Dictionary:
	return {"npc": npc_entity_id, "node": String(node_id), "choice": choice_index}


func _args_from_dict(args: Dictionary) -> void:
	npc_entity_id = SerialUtil.to_int(args.get("npc"), 0)
	node_id = SerialUtil.to_string_name(args.get("node"))
	choice_index = SerialUtil.to_int(args.get("choice"), -1)
