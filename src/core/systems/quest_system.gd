class_name QuestSystem
extends RefCounted
## Quest progress from what happened in a step (SPEC 4.11; rules in Quests). Simulation
## calls process() once per step, after the commands and systems, with every event the
## step produced so far; the progress events it returns are added after them.
##
## Counted from events, for the player the event names (only objectives of active
## quests count; progress is capped at the objective's count):
## - kill:   `enemy_killed` with that def_id, for its killer;
## - gather: `items_gained` with source "gather" (resource nodes) or "harvest" (crops):
##           the items of the objective's kind (not crafting, trading, pickups or
##           quest rewards);
## - build:  `structure_placed` with that structure id.
## Then Quests.refresh() for every player with an active quest (ascending id): deliver,
## reach and already-dead lair bosses.

const GATHER_SOURCES: Array[String] = ["gather", "harvest"]


static func process(state: GameState, events: Array[GameEvent]) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		match e.type:
			&"enemy_killed":
				var killer: PlayerState = _active_player(state, SerialUtil.to_int(e.data.get("killer"), 0))
				if killer != null:
					out.append_array(Quests.add_progress(killer, QuestDef.OBJ_KILL,
							SerialUtil.to_string_name(e.data.get("def_id")), 1))
			&"items_gained":
				var gatherer: PlayerState = _active_player(state, e.player_id)
				if gatherer != null and GATHER_SOURCES.has(str(e.data.get("source", ""))):
					var items: Dictionary = SerialUtil.to_dict(e.data.get("items"))
					for key: Variant in items:
						out.append_array(Quests.add_progress(gatherer, QuestDef.OBJ_GATHER,
								SerialUtil.to_string_name(key), SerialUtil.to_int(items[key], 0)))
			&"structure_placed":
				var builder: PlayerState = _active_player(state, e.player_id)
				if builder != null:
					out.append_array(Quests.add_progress(builder, QuestDef.OBJ_BUILD,
							SerialUtil.to_string_name(e.data.get("id")), 1))
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		var player: PlayerState = state.players[player_id]
		if not player.quests.active.is_empty():
			out.append_array(Quests.refresh(state, player))
	return out


## Player `player_id` when it exists and has an active quest, else null.
static func _active_player(state: GameState, player_id: int) -> PlayerState:
	var player: PlayerState = state.players.get(player_id, null)
	if player == null or player.quests.active.is_empty():
		return null
	return player
