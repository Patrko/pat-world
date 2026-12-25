class_name QuestSystem
extends RefCounted
## Quest progress from what happened in a step (SPEC 4.11; rules in Quests). Simulation
## calls process() once per step, after the commands and systems, with every event the
## step produced so far; the progress events it returns are added after them.
##
## Counted from events, for the player the event names (only objectives of active
## quests count; progress is capped at the objective's count):
## - kill:   `enemy_killed` with that def_id, for its killer; a lair boss counts for every
##           player within BOSS_SHARE_TILES of it (SPEC 10.3);
## - gather: `items_gained` with source "gather" (resource nodes) or "harvest" (crops):
##           the items of the objective's kind (not crafting, trading, pickups or
##           quest rewards);
## - build:  `structure_placed` with that structure id;
## - catch:  `fish_caught` {item_id};
## - cook:   `item_crafted` {recipe_id, times}: the items the recipe makes;
## - tame:   `animal_tamed` {animal_id}.
## The daily jobs count the same way (Jobs).
## Then Quests.refresh() for every player with an active quest (ascending id): deliver,
## reach and already-dead lair bosses; and Jobs.refresh() for every player with a job.

const GATHER_SOURCES: Array[String] = ["gather", "harvest"]
## A killed lair boss counts for the quests of the players this near.
const BOSS_SHARE_TILES: float = 20.0


static func process(state: GameState, events: Array[GameEvent]) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		match e.type:
			&"enemy_killed":
				var def_id: StringName = SerialUtil.to_string_name(e.data.get("def_id"))
				for killer_id: int in _killers(state, e, def_id):
					var killer: PlayerState = _active_player(state, killer_id)
					if killer != null:
						out.append_array(_count(killer, QuestDef.OBJ_KILL, def_id, 1))
			&"items_gained":
				var gatherer: PlayerState = _active_player(state, e.player_id)
				if gatherer != null and GATHER_SOURCES.has(str(e.data.get("source", ""))):
					var items: Dictionary = SerialUtil.to_dict(e.data.get("items"))
					for key: Variant in items:
						out.append_array(_count(gatherer, QuestDef.OBJ_GATHER,
								SerialUtil.to_string_name(key), SerialUtil.to_int(items[key], 0)))
			&"structure_placed":
				var builder: PlayerState = _active_player(state, e.player_id)
				if builder != null:
					out.append_array(_count(builder, QuestDef.OBJ_BUILD,
							SerialUtil.to_string_name(e.data.get("id")), 1))
			&"fish_caught":
				var fisher: PlayerState = _active_player(state, e.player_id)
				if fisher != null:
					out.append_array(_count(fisher, QuestDef.OBJ_CATCH,
							SerialUtil.to_string_name(e.data.get("item_id")), 1))
			&"item_crafted", &"items_crafted":
				var cook: PlayerState = _active_player(state, e.player_id)
				var recipe: RecipeDef = ContentDB.recipe(SerialUtil.to_string_name(e.data.get("recipe_id")))
				if cook != null and recipe != null:
					out.append_array(_count(cook, QuestDef.OBJ_COOK, recipe.output,
							recipe.output_count * SerialUtil.to_int(e.data.get("times"), 1)))
			&"animal_tamed":
				var tamer: PlayerState = _active_player(state, e.player_id)
				if tamer != null:
					out.append_array(_count(tamer, QuestDef.OBJ_TAME,
							SerialUtil.to_string_name(e.data.get("animal_id")), 1))
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		var player: PlayerState = state.players[player_id]
		if not player.quests.active.is_empty():
			out.append_array(Quests.refresh(state, player))
		if Jobs.has_any(player):
			out.append_array(Jobs.refresh(state, player))
	return out


## Adds to the quests and jobs of `player`.
static func _count(player: PlayerState, type: StringName, target: StringName, amount: int) -> Array[GameEvent]:
	var out: Array[GameEvent] = Quests.add_progress(player, type, target, amount)
	out.append_array(Jobs.add_progress(player, type, target, amount))
	return out


## Ids of the players a kill counts for (ascending, the killer first): its killer, and for
## a lair boss everyone near it.
static func _killers(state: GameState, e: GameEvent, def_id: StringName) -> Array[int]:
	var killer: int = SerialUtil.to_int(e.data.get("killer"), 0)
	var out: Array[int] = [killer]
	var def: EnemyDef = ContentDB.enemy(def_id)
	var at: Variant = e.data.get("position")
	if def == null or not def.lair_boss or not at is Vector2:
		return out
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		var distance: float = state.players[player_id].position.distance_to(at)
		if player_id != killer and distance <= BOSS_SHARE_TILES * float(WorldMap.TILE_SIZE):
			out.append(player_id)
	return out


## Player `player_id` when it exists and has an active quest or a job, else null.
static func _active_player(state: GameState, player_id: int) -> PlayerState:
	var player: PlayerState = state.players.get(player_id, null)
	if player == null or (player.quests.active.is_empty() and not Jobs.has_any(player)):
		return null
	return player
