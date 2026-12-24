class_name QuestLogModel
extends RefCounted
## Pure helpers behind the quest log (J), the HUD quest tracker and the quest toasts
## (task 19a, SPEC 4.11, 4.13). Static and node-free: built from QuestDef data and the
## Quests rules (status, progress), never changes state. Results are plain
## Arrays/Dictionaries, so views can compare two with == and redraw only on changes.
##
## Quest log: active quests first (ready-to-turn-in ones before the others, then by
## title, then id), then the completed ones (by title, then id; shown muted). An entry
## has the title, the giver's name, the description, one row per objective (text,
## count/need, done) and, when every objective is done, "Return to <giver>".
## Objective text: gather "Gather Wheat"; kill "Defeat Wolves" (one: "Defeat the Forest
## Troll"); build "Build a Bed" (more: "Build Walls"); deliver "Bring Wood"; reach "Find
## the troll's lair" / "Visit the Smith" / "Reach the marked place". Plurals: plural().
##
## Tracker: the tracked quest, else the first active one (Quests.active_ids()), else
## none; its objectives, plus the "Return to <giver>" line when it is ready. The quest
## log has a Track button for the other active quests (no untrack: with the fallback
## the tracker would show the first quest anyway).

const RETURN_FORMAT: String = "Return to %s"
const COMPLETE_TITLE: String = "Quest complete!"
const RECIPE_FORMAT: String = "New recipe: %s"
const XP_FORMAT: String = "+%d XP"
const LAIR_TEXT: String = "Find the troll's lair"
const ICE_CAVE_TEXT: String = "Find the ice cave"
const DRAGON_NEST_TEXT: String = "Find the dragon's nest"
const PLACE_FORMAT: String = "Visit the %s"
const TILE_TEXT: String = "Reach the marked place"


## {active: [entry()], completed: [entry()]} for `player_id` (see the class comment);
## both empty for an unknown player.
static func entries(state: GameState, player_id: int) -> Dictionary:
	var active: Array[Dictionary] = []
	var completed: Array[Dictionary] = []
	var player: PlayerState = state.players.get(player_id, null)
	if player != null:
		for quest_id: StringName in player.quests.active:
			if ContentDB.quest(quest_id) != null:
				active.append(entry(state, player, quest_id))
		for quest_id: StringName in player.quests.completed:
			if ContentDB.quest(quest_id) != null:
				completed.append(entry(state, player, quest_id))
	active.sort_custom(_active_before)
	completed.sort_custom(_title_before)
	return {"active": active, "completed": completed}


## {quest_id, title, giver (name), description, status (Quests.STATUS_*), ready: bool,
## done: bool, tracked: bool, objectives: objective_rows(), return_text ("Return to
## <giver>" when ready, else ""), rewards: rewards()}; {} for an unknown quest.
static func entry(state: GameState, player: PlayerState, quest_id: StringName) -> Dictionary:
	var def: QuestDef = ContentDB.quest(quest_id)
	if def == null:
		return {}
	var quest_status: StringName = Quests.status(player, quest_id)
	var ready: bool = quest_status == Quests.STATUS_READY
	return {
		"quest_id": quest_id,
		"title": def.title,
		"giver": giver_name(def),
		"description": def.description,
		"status": quest_status,
		"ready": ready,
		"done": quest_status == Quests.STATUS_DONE,
		"tracked": player.quests.tracked == quest_id,
		"objectives": objective_rows(state, player, def),
		"return_text": return_text(def) if ready else "",
		"rewards": rewards(def),
	}


## One row per objective of `def` for `player`: [{text, count, need, done}]; a done
## quest shows every objective complete, a quest not started at 0.
static func objective_rows(state: GameState, player: PlayerState, def: QuestDef) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var progress: PackedInt32Array = Quests.progress_of(player, def.id)
	var done: bool = player.quests.completed.has(def.id)
	for i: int in def.objectives.size():
		var objective: Dictionary = def.objectives[i]
		var need: int = QuestDef.objective_count(objective)
		var count: int = need if done else (progress[i] if i < progress.size() else 0)
		out.append({"text": objective_text(objective), "count": count, "need": need,
				"done": HudModel.objective_done(count, need)})
	return out


## Text of one QuestDef objective (class comment).
static func objective_text(objective: Dictionary) -> String:
	var target: StringName = QuestDef.objective_target(objective)
	var count: int = QuestDef.objective_count(objective)
	match QuestDef.objective_type(objective):
		QuestDef.OBJ_GATHER:
			return "Gather %s" % ItemInfo.name_of(target)
		QuestDef.OBJ_KILL:
			var enemy: EnemyDef = ContentDB.enemy(target)
			var enemy_name: String = enemy.display_name if enemy != null else String(target).capitalize()
			return "Defeat the %s" % enemy_name if count == 1 else "Defeat %s" % plural(enemy_name)
		QuestDef.OBJ_BUILD:
			var structure_name: String = structure_name(target)
			if count == 1:
				return "Build %s %s" % [article(structure_name), structure_name]
			return "Build %s" % plural(structure_name)
		QuestDef.OBJ_DELIVER:
			return "Bring %s" % ItemInfo.name_of(target)
		QuestDef.OBJ_CATCH:
			return "Catch %s" % ItemInfo.name_of(target)
		QuestDef.OBJ_COOK:
			return "Cook %s" % ItemInfo.name_of(target)
		QuestDef.OBJ_TAME:
			return "Tame %s" % String(target).capitalize()
		QuestDef.OBJ_REACH:
			if target == QuestDef.REACH_LAIR:
				return LAIR_TEXT
			if target == QuestDef.REACH_ICE_CAVE:
				return ICE_CAVE_TEXT
			if target == QuestDef.REACH_DRAGON_NEST:
				return DRAGON_NEST_TEXT
			if target.is_empty():
				return TILE_TEXT
			var npc: NpcDef = ContentDB.npc(target)
			return PLACE_FORMAT % (npc.display_name if npc != null else String(target).capitalize())
	return String(QuestDef.objective_type(objective)).capitalize()


## Display name of the structure `structure_id` (its item's name).
static func structure_name(structure_id: StringName) -> String:
	var def: StructureDef = ContentDB.structure(structure_id)
	if def != null and not def.item_id.is_empty():
		return ItemInfo.name_of(def.item_id)
	return String(structure_id).capitalize()


## English plural of a display name (its last word): Wolf -> Wolves, Cave Bat -> Cave
## Bats, Torch -> Torches, Berry -> Berries.
static func plural(display_name: String) -> String:
	if display_name.is_empty():
		return display_name
	var lower: String = display_name.to_lower()
	if lower.ends_with("fe"):
		return display_name.left(-2) + "ves"
	if lower.ends_with("f"):
		return display_name.left(-1) + "ves"
	for ending: String in ["s", "x", "z", "ch", "sh"]:
		if lower.ends_with(ending):
			return display_name + "es"
	if lower.ends_with("y") and lower.length() >= 2 and not "aeiou".contains(lower[lower.length() - 2]):
		return display_name.left(-1) + "ies"
	return display_name + "s"


## "an" before a vowel, else "a".
static func article(word: String) -> String:
	return "an" if not word.is_empty() and "aeiouAEIOU".contains(word[0]) else "a"


## Display name of the NPC that gives `def`.
static func giver_name(def: QuestDef) -> String:
	var npc: NpcDef = ContentDB.npc(def.giver)
	return npc.display_name if npc != null else String(def.giver).capitalize()


## "Return to <giver>".
static func return_text(def: QuestDef) -> String:
	return RETURN_FORMAT % giver_name(def)


## {xp, items: [{item_id, name, icon, count}] (by item id), recipes: [names]}.
static func rewards(def: QuestDef) -> Dictionary:
	var items: Array = []
	var ids: Array[StringName] = []
	ids.assign(def.reward_items.keys())
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for item_id: StringName in ids:
		items.append({"item_id": item_id, "name": ItemInfo.name_of(item_id), "icon": ItemInfo.icon_of(item_id),
				"count": def.reward_items[item_id]})
	var recipes: Array = []
	for recipe_id: StringName in def.reward_recipes:
		recipes.append(recipe_name(recipe_id))
	return {"xp": def.reward_xp, "items": items, "recipes": recipes}


## Display name of what recipe `recipe_id` makes.
static func recipe_name(recipe_id: StringName) -> String:
	var recipe: RecipeDef = ContentDB.recipe(recipe_id)
	return ItemInfo.name_of(recipe.output if recipe != null else recipe_id)


## "30 XP, 3 Cooked Meat, 5 Coin" (XP, then items as in rewards()).
static func reward_text(reward: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var xp: int = SerialUtil.to_int(reward.get("xp"), 0)
	if xp > 0:
		parts.append("%d XP" % xp)
	for item: Dictionary in reward.get("items", []):
		parts.append("%d %s" % [SerialUtil.to_int(item.get("count"), 1), str(item.get("name", ""))])
	return ", ".join(parts)


## The quest the HUD tracker shows: the tracked one when active, else the first active
## one by id, else &"".
static func tracker_quest_id(player: PlayerState) -> StringName:
	if not player.quests.tracked.is_empty() and player.quests.active.has(player.quests.tracked):
		return player.quests.tracked
	var ids: Array[StringName] = Quests.active_ids(player)
	return ids[0] if not ids.is_empty() else &""


## What the HUD QuestTracker shows (QuestTracker.set_quest()): {title, objectives:
## [{text, count, need}]} with the "Return to <giver>" line (count 0, need 1) when the
## quest is ready; {} when there is no active quest.
static func tracker_quest(state: GameState, player_id: int) -> Dictionary:
	var player: PlayerState = state.players.get(player_id, null)
	if player == null:
		return {}
	var quest_id: StringName = tracker_quest_id(player)
	var def: QuestDef = ContentDB.quest(quest_id)
	if def == null:
		return {}
	var objectives: Array = []
	for row: Dictionary in objective_rows(state, player, def):
		objectives.append({"text": row["text"], "count": row["count"], "need": row["need"]})
	if Quests.is_ready(player, quest_id):
		objectives.append({"text": return_text(def), "count": 0, "need": 1})
	return {"title": def.title, "objectives": objectives}


## Quest id selected in the log when `wanted` is not listed: the tracked quest, else the
## first active, else the first completed, else &"".
static func selection(log_entries: Dictionary, wanted: StringName) -> StringName:
	var all: Array = []
	all.append_array(log_entries.get("active", []))
	all.append_array(log_entries.get("jobs", []))
	all.append_array(log_entries.get("completed", []))
	for e: Dictionary in all:
		if e["quest_id"] == wanted and not wanted.is_empty():
			return wanted
	for e: Dictionary in log_entries.get("active", []):
		if e["tracked"]:
			return e["quest_id"]
	return all[0]["quest_id"] if not all.is_empty() else &""


## Lines of the "Quest complete!" toast for quest_completed (`items` id -> count,
## `recipes` ids): [{text, style: HudModel.STYLE_*}]: the heading (highlight), the
## title, "+N XP" (muted), the items ("3 Cooked Meat, 5 Coin"), one "New recipe: X" per
## recipe.
static func completed_lines(quest_id: StringName, xp: int, items: Dictionary, recipes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"text": COMPLETE_TITLE, "style": HudModel.STYLE_HIGHLIGHT}]
	var def: QuestDef = ContentDB.quest(quest_id)
	out.append({"text": def.title if def != null else String(quest_id), "style": HudModel.STYLE_NORMAL})
	if xp > 0:
		out.append({"text": XP_FORMAT % xp, "style": HudModel.STYLE_MUTED})
	var pairs: Array[Array] = []
	for key: Variant in items:
		pairs.append([SerialUtil.to_string_name(key), SerialUtil.to_int(items[key], 1)])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return String(a[0]) < String(b[0]))
	var parts: PackedStringArray = PackedStringArray()
	for pair: Array in pairs:
		parts.append("%d %s" % [pair[1], ItemInfo.name_of(pair[0])])
	if not parts.is_empty():
		out.append({"text": ", ".join(parts), "style": HudModel.STYLE_NORMAL})
	for recipe_id: Variant in recipes:
		out.append({"text": RECIPE_FORMAT % recipe_name(SerialUtil.to_string_name(recipe_id)), "style": HudModel.STYLE_NORMAL})
	return out


## Text of the quiet ping for quest_progress: "<objective> <count/need>" ("<objective>:
## done" for one-step objectives); "" for an unknown quest or objective.
static func progress_ping(quest_id: StringName, objective_index: int, value: int, count: int) -> String:
	var def: QuestDef = ContentDB.quest(quest_id)
	if def == null or objective_index < 0 or objective_index >= def.objectives.size():
		return ""
	var text: String = objective_text(def.objectives[objective_index])
	var counted: String = HudModel.objective_count(value, count)
	if counted.is_empty():
		return "%s: %s" % [text, "done" if value >= count else "not yet"]
	return "%s %s" % [text, counted]


## Text of the ping for quest_ready: "<title>: return to <giver>".
static func ready_ping(quest_id: StringName) -> String:
	var def: QuestDef = ContentDB.quest(quest_id)
	if def == null:
		return ""
	return "%s: return to %s" % [def.title, giver_name(def)]


static func _active_before(a: Dictionary, b: Dictionary) -> bool:
	var a_ready: bool = a["ready"]
	var b_ready: bool = b["ready"]
	if a_ready != b_ready:
		return a_ready
	return _title_before(a, b)


static func _title_before(a: Dictionary, b: Dictionary) -> bool:
	var a_title: String = a["title"]
	var b_title: String = b["title"]
	if a_title != b_title:
		return a_title.naturalnocasecmp_to(b_title) < 0
	return String(a["quest_id"]) < String(b["quest_id"])
