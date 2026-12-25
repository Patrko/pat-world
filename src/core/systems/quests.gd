class_name Quests
extends RefCounted
## Quest rules (SPEC 4.11): status, starting, progress, turning in and rewards. Static;
## functions that change state say so, the others are pure (views may use them, e.g.
## for the quest log). Objective rules: QuestDef; progress from events: QuestSystem.
##
## Status of a quest for a player: done (turned in) / ready_to_turn_in (active, every
## objective at its count) / active / not_started. A quest is available when it is not
## started and every prerequisite is done.
##
## Starting (start): progress all 0, `quest_started` {quest}; when the player tracks no
## quest it tracks this one (`quest_tracked` {quest}); then refresh() runs at once, so
## items already held count for deliver objectives.
##
## Turning in (turn_in; needs ready_to_turn_in and the deliver items in the inventory):
## the deliver items are taken, the quest moves to completed, `quest_completed` {quest,
## xp, items: {item_id: count}, recipes: [ids]}; the rewards follow: XP via
## Progression.add_xp (source XP_SOURCE), items into the inventory (what does not fit
## lands at the player's feet; `items_gained` {items, source: "quest"}), recipes into
## PlayerState.unlocked_recipes (Crafting.is_unlocked); `inventory_changed`. A tracked
## quest that is done passes the tracker to the first other active quest (by id) or
## none (`quest_tracked`).
##
## Progress changes emit `quest_progress` {quest, objective (index), value, count} and,
## when the quest becomes ready, `quest_ready` {quest}; all for the player.

const STATUS_NOT_STARTED: StringName = &"not_started"
const STATUS_AVAILABLE: StringName = &"available"
const STATUS_ACTIVE: StringName = &"active"
const STATUS_READY: StringName = &"ready_to_turn_in"
const STATUS_DONE: StringName = &"done"
const XP_SOURCE: String = "quest"


## STATUS_DONE / STATUS_READY / STATUS_ACTIVE / STATUS_NOT_STARTED.
static func status(player: PlayerState, quest_id: StringName) -> StringName:
	if player.quests.completed.has(quest_id):
		return STATUS_DONE
	if player.quests.active.has(quest_id):
		return STATUS_READY if is_ready(player, quest_id) else STATUS_ACTIVE
	return STATUS_NOT_STARTED


## True when the quest exists, is not started and every prerequisite is done.
static func is_available(player: PlayerState, quest_id: StringName) -> bool:
	var def: QuestDef = ContentDB.quest(quest_id)
	if def == null or status(player, quest_id) != STATUS_NOT_STARTED:
		return false
	for prerequisite: StringName in def.prerequisites:
		if not player.quests.completed.has(prerequisite):
			return false
	return true


## True when the quest's status is `wanted` (a DialogueDef.QUEST_STATES value).
static func has_status(player: PlayerState, quest_id: StringName, wanted: StringName) -> bool:
	if wanted == STATUS_AVAILABLE:
		return is_available(player, quest_id)
	return status(player, quest_id) == wanted


## True when the quest is active and every objective is at its count.
static func is_ready(player: PlayerState, quest_id: StringName) -> bool:
	var def: QuestDef = ContentDB.quest(quest_id)
	if def == null or not player.quests.active.has(quest_id):
		return false
	var progress: PackedInt32Array = player.quests.active[quest_id]
	for i: int in def.objectives.size():
		if i >= progress.size() or progress[i] < QuestDef.objective_count(def.objectives[i]):
			return false
	return true


## Progress per objective of an active quest (a copy); empty when not active.
static func progress_of(player: PlayerState, quest_id: StringName) -> PackedInt32Array:
	if not player.quests.active.has(quest_id):
		return PackedInt32Array()
	return player.quests.active[quest_id].duplicate()


## Active quest ids of `player`, sorted.
static func active_ids(player: PlayerState) -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(player.quests.active.keys())
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## "" when `player_id` can start `quest_id`, else the reason.
static func start_check(state: GameState, player_id: int, quest_id: StringName) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if ContentDB.quest(quest_id) == null:
		return "unknown quest"
	if status(player, quest_id) != STATUS_NOT_STARTED:
		return "quest already started"
	if not is_available(player, quest_id):
		return "quest not available"
	return ""


## Starts the quest (class comment). Call only when start_check() returned "".
## Changes state.
static func start(state: GameState, player_id: int, quest_id: StringName) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var def: QuestDef = ContentDB.quest(quest_id)
	var progress: PackedInt32Array = PackedInt32Array()
	progress.resize(def.objectives.size())
	player.quests.active[quest_id] = progress
	var events: Array[GameEvent] = [GameEvent.new(&"quest_started", {"quest": quest_id}, player_id)]
	if player.quests.tracked.is_empty():
		player.quests.tracked = quest_id
		events.append(GameEvent.new(&"quest_tracked", {"quest": quest_id}, player_id))
	events.append_array(refresh(state, player))
	return events


## "" when `player_id` can turn `quest_id` in, else the reason.
static func turn_in_check(state: GameState, player_id: int, quest_id: StringName) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	var def: QuestDef = ContentDB.quest(quest_id)
	if def == null:
		return "unknown quest"
	if not player.quests.active.has(quest_id):
		return "quest not active"
	if not is_ready(player, quest_id):
		return "quest not finished"
	var needed: Dictionary[StringName, int] = deliver_items(def)
	for item_id: StringName in needed:
		if not player.inventory.has(item_id, needed[item_id]):
			return "missing items"
	return ""


## Item id -> count the deliver objectives of `def` take.
static func deliver_items(def: QuestDef) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for o: Dictionary in def.objectives:
		if QuestDef.objective_type(o) == QuestDef.OBJ_DELIVER:
			var item_id: StringName = QuestDef.objective_target(o)
			out[item_id] = out.get(item_id, 0) + QuestDef.objective_count(o)
	return out


## Turns the quest in (class comment). Call only when turn_in_check() returned "".
## Changes state.
static func turn_in(state: GameState, player_id: int, quest_id: StringName) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var def: QuestDef = ContentDB.quest(quest_id)
	var needed: Dictionary[StringName, int] = deliver_items(def)
	for item_id: StringName in needed:
		player.inventory.remove(item_id, needed[item_id])
	player.quests.active.erase(quest_id)
	player.quests.completed[quest_id] = true
	var items: Dictionary = {}
	for item_id: StringName in def.reward_items:
		items[item_id] = def.reward_items[item_id]
	var recipes: Array = []
	for recipe_id: StringName in def.reward_recipes:
		recipes.append(recipe_id)
	var events: Array[GameEvent] = [GameEvent.new(&"quest_completed",
			{"quest": quest_id, "xp": def.reward_xp, "items": items, "recipes": recipes}, player_id)]
	events.append_array(Progression.add_xp(state, player_id, def.reward_xp, XP_SOURCE))
	events.append_array(Friendship.add(player, def.giver, Friendship.QUEST_POINTS, "quest"))
	var gained: Dictionary = {}
	for item_id: StringName in def.reward_items:
		Building.give_or_drop(state, player, item_id, def.reward_items[item_id], player.position)
		gained[item_id] = def.reward_items[item_id]
	if not gained.is_empty():
		events.append(GameEvent.new(&"items_gained", {"items": gained, "source": XP_SOURCE}, player_id))
	for recipe_id: StringName in def.reward_recipes:
		player.unlocked_recipes[recipe_id] = true
	events.append(GameEvent.new(&"inventory_changed", {}, player_id))
	if player.quests.tracked == quest_id:
		var others: Array[StringName] = active_ids(player)
		player.quests.tracked = others[0] if not others.is_empty() else &""
		events.append(GameEvent.new(&"quest_tracked", {"quest": player.quests.tracked}, player_id))
	return events


## Re-evaluates the objectives that follow the world rather than events, for every
## active quest of `player` (by id): deliver (items held, capped at the count), reach
## (stays done once reached) and kills of a lair boss that is already dead or of enemies a
## peaceful world does not have. Returns the progress events. Changes state.
static func refresh(state: GameState, player: PlayerState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for quest_id: StringName in active_ids(player):
		var def: QuestDef = ContentDB.quest(quest_id)
		if def == null:
			continue
		for i: int in def.objectives.size():
			var o: Dictionary = def.objectives[i]
			var count: int = QuestDef.objective_count(o)
			var target: StringName = QuestDef.objective_target(o)
			match QuestDef.objective_type(o):
				QuestDef.OBJ_DELIVER:
					events.append_array(set_progress(player, quest_id, i, mini(player.inventory.count_of(target), count)))
				QuestDef.OBJ_REACH:
					if reached(state, player, o):
						events.append_array(set_progress(player, quest_id, i, 1))
				QuestDef.OBJ_KILL:
					var enemy: EnemyDef = ContentDB.enemy(target)
					if enemy != null and enemy.lair_boss and state.world.is_boss_defeated(target) or Difficulty.has_no(state, target):
						events.append_array(set_progress(player, quest_id, i, count))
	return events


## Adds `amount` to every active objective of `player` of type `type` with target
## `target` (capped at the count). Returns the progress events. Changes state.
static func add_progress(player: PlayerState, type: StringName, target: StringName, amount: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if amount <= 0:
		return events
	for quest_id: StringName in active_ids(player):
		var def: QuestDef = ContentDB.quest(quest_id)
		if def == null:
			continue
		for i: int in def.objectives.size():
			var o: Dictionary = def.objectives[i]
			if QuestDef.objective_type(o) != type or QuestDef.objective_target(o) != target:
				continue
			var progress: PackedInt32Array = player.quests.active[quest_id]
			var current: int = progress[i] if i < progress.size() else 0
			events.append_array(set_progress(player, quest_id, i, mini(current + amount, QuestDef.objective_count(o))))
	return events


## Sets objective `index` of active quest `quest_id` to `value`: `quest_progress` when it
## changed, then `quest_ready` when the quest just became ready. Changes state.
static func set_progress(player: PlayerState, quest_id: StringName, index: int, value: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var def: QuestDef = ContentDB.quest(quest_id)
	if def == null or not player.quests.active.has(quest_id) or index < 0 or index >= def.objectives.size():
		return events
	var progress: PackedInt32Array = player.quests.active[quest_id]
	if progress.size() < def.objectives.size():
		progress.resize(def.objectives.size())
	if progress[index] == value:
		return events
	var was_ready: bool = is_ready(player, quest_id)
	progress[index] = value
	player.quests.active[quest_id] = progress
	events.append(GameEvent.new(&"quest_progress", {"quest": quest_id, "objective": index, "value": value,
			"count": QuestDef.objective_count(def.objectives[index])}, player.id))
	if not was_ready and is_ready(player, quest_id):
		events.append(GameEvent.new(&"quest_ready", {"quest": quest_id}, player.id))
	return events


## True when `player`'s feet centre is within the reach objective's radius of its place
## (a dwelling or lair footprint, or the tile).
static func reached(state: GameState, player: PlayerState, objective: Dictionary) -> bool:
	var rect: Rect2i = reach_rect(state, objective)
	if not rect.has_area():
		return false
	var feet: Vector2 = Interaction.feet_center(player.position) / float(WorldMap.TILE_SIZE)
	var closest: Vector2 = feet.clamp(Vector2(rect.position), Vector2(rect.end))
	return feet.distance_to(closest) <= float(QuestDef.objective_radius(objective))


## Tiles a reach objective points at; an empty Rect2i when its place is not on the map.
static func reach_rect(state: GameState, objective: Dictionary) -> Rect2i:
	var target: StringName = QuestDef.objective_target(objective)
	var map: WorldMap = state.world.map
	if target.is_empty():
		return Rect2i(QuestDef.objective_tile(objective), Vector2i.ONE)
	if map == null:
		return Rect2i()
	if WorldGen.LAIR_IDS.has(target):
		return map.lair_rect(target)
	return map.dwellings.get(target, Rect2i())
