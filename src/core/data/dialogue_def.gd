class_name DialogueDef
extends Resource
## One NPC's branching dialogue (SPEC 4.11). Instances are data:
## data/dialogue/<id>.tres, loaded and validated by ContentDB. Rules live in Dialogue.
##
## `nodes` is a list of node dictionaries:
##   {"id": StringName, "speaker": StringName (NPC id, shown as its name),
##    "text": String (may hold {<npc>_dir} tokens, see Dialogue.format()),
##    "variants": [{"text": String, "conditions": [condition, ...]}, ...] (optional: the
##    first one whose conditions all hold replaces the text),
##    "choices": [choice, ...]}
## and a choice is:
##   {"text": String, "next": StringName (node id; &"" = the dialogue ends),
##    "conditions": [condition, ...] (all must hold to offer the choice; optional),
##    "actions": [action, ...] (applied in order when chosen; optional)}
##
## Conditions ({"type": ..., fields}):
##   quest        {quest, state}: Quests status of the quest is `state` (QUEST_STATES:
##                not_started / available (not started, prerequisites done) / active
##                (not ready yet) / ready_to_turn_in / done)
##   has_item     {item, count (default 1)}: the player holds at least count
##   npc_found    {npc}: the player has found that NPC
##   boss_defeated {boss, value (default true)}: whether lair boss `boss` (an EnemyDef id)
##                was ever defeated equals value
##   boss_back    {boss, value (default true)}: whether that boss was defeated and is at its
##                lair again (EnemyDef.returns_after_days) equals value
##   level        {min}: player level >= min
##   flag         {flag, set (default true)}: the player's dialogue flag is (not) set
##   place        {place}: this world's map has that place (a dwelling or lair id,
##                QuestDef.REACH_PLACES)
## and for what NPCs remark on (also used by BarkDef):
##   friendship   {npc, min}: at least min hearts with that NPC
##   present      {npc, hearts}: that NPC just gave its present for that many hearts
##   job          {npc, state}: the daily job of that NPC is `state` (JOB_STATES)
##   woken        {npc, value (default true)}: a knock got that NPC out of bed
##   time         {from, to}: the hour is from..to - 1 (over midnight when from > to)
##   sky          {is}: the weather (Npcs.sky_of)
##   blood_moon   {within}: the next one comes within that many nights (0 = tonight)
##   wears        {item, value (default true)}: the item is (not) equipped
##   holds        {item, value (default true)}: the item is (not) in the hand
##   pet          {value (default true)}: the player has a pet with it
##   hurt         {below}: HP below that percentage
##   hungry       {below}: hunger below that value
##   day          {min}: it is at least that day
##   day_mod      {every, is}: day % every == is (so texts take turns)
## Actions ({"type": ..., fields}):
##   start_quest   {quest}: start it (must be available)
##   turn_in_quest {quest}: hand it in (must be ready to turn in): rewards
##   open_shop     {shop (default: the NPC's NpcDef.shop)}: the trade window opens
##   give_item     {item, count (default 1)}: into the inventory, overflow to the ground
##   set_flag      {flag}: sets the player's dialogue flag
##   take_job      {}: takes the NPC's job of the day (Jobs)
##   turn_in_job   {}: hands the NPC's job in: rewards
##   drop_job      {}: gives the NPC's job up
##   end           {}: the dialogue ends after this choice, whatever `next` says

const CONDITION_QUEST: StringName = &"quest"
const CONDITION_HAS_ITEM: StringName = &"has_item"
const CONDITION_NPC_FOUND: StringName = &"npc_found"
const CONDITION_BOSS_DEFEATED: StringName = &"boss_defeated"
const CONDITION_BOSS_BACK: StringName = &"boss_back"
const CONDITION_LEVEL: StringName = &"level"
const CONDITION_FLAG: StringName = &"flag"
const CONDITION_PLACE: StringName = &"place"
const CONDITION_FRIENDSHIP: StringName = &"friendship"
const CONDITION_PRESENT: StringName = &"present"
const CONDITION_JOB: StringName = &"job"
const CONDITION_WOKEN: StringName = &"woken"
const CONDITION_TIME: StringName = &"time"
const CONDITION_SKY: StringName = &"sky"
const CONDITION_BLOOD_MOON: StringName = &"blood_moon"
const CONDITION_WEARS: StringName = &"wears"
const CONDITION_HOLDS: StringName = &"holds"
const CONDITION_PET: StringName = &"pet"
const CONDITION_HURT: StringName = &"hurt"
const CONDITION_HUNGRY: StringName = &"hungry"
const CONDITION_DAY: StringName = &"day"
const CONDITION_DAY_MOD: StringName = &"day_mod"
const CONDITIONS: Array[StringName] = [CONDITION_QUEST, CONDITION_HAS_ITEM, CONDITION_NPC_FOUND,
		CONDITION_BOSS_DEFEATED, CONDITION_BOSS_BACK, CONDITION_LEVEL, CONDITION_FLAG, CONDITION_PLACE, CONDITION_FRIENDSHIP,
		CONDITION_PRESENT, CONDITION_JOB, CONDITION_WOKEN, CONDITION_TIME, CONDITION_SKY, CONDITION_BLOOD_MOON,
		CONDITION_WEARS, CONDITION_HOLDS, CONDITION_PET, CONDITION_HURT, CONDITION_HUNGRY, CONDITION_DAY,
		CONDITION_DAY_MOD]

const ACTION_START_QUEST: StringName = &"start_quest"
const ACTION_TURN_IN_QUEST: StringName = &"turn_in_quest"
const ACTION_OPEN_SHOP: StringName = &"open_shop"
const ACTION_GIVE_ITEM: StringName = &"give_item"
const ACTION_SET_FLAG: StringName = &"set_flag"
const ACTION_END: StringName = &"end"
const ACTION_TAKE_JOB: StringName = &"take_job"
const ACTION_TURN_IN_JOB: StringName = &"turn_in_job"
const ACTION_DROP_JOB: StringName = &"drop_job"
const ACTIONS: Array[StringName] = [ACTION_START_QUEST, ACTION_TURN_IN_QUEST, ACTION_OPEN_SHOP,
		ACTION_GIVE_ITEM, ACTION_SET_FLAG, ACTION_END, ACTION_TAKE_JOB, ACTION_TURN_IN_JOB, ACTION_DROP_JOB]

## Quest states a `quest` condition can ask for (Quests.STATUS_* plus "available").
const QUEST_STATES: Array[StringName] = [&"not_started", &"available", &"active", &"ready_to_turn_in", &"done"]
## Job states a `job` condition can ask for (Jobs.STATUS_*).
const JOB_STATES: Array[StringName] = [&"available", &"active", &"ready_to_turn_in"]

## Unique id; also the file name (data/dialogue/<id>.tres).
@export var id: StringName = &""
## Node a conversation opens at.
@export var start: StringName = &""
@export var nodes: Array[Dictionary] = []


## The node with id `node_id`, or an empty Dictionary.
func node(node_id: StringName) -> Dictionary:
	for n: Dictionary in nodes:
		if node_id_of(n) == node_id:
			return n
	return {}


func has_node(node_id: StringName) -> bool:
	return not node_id.is_empty() and not node(node_id).is_empty()


static func node_id_of(n: Dictionary) -> StringName:
	return SerialUtil.to_string_name(n.get("id"))


static func speaker_of(n: Dictionary) -> StringName:
	return SerialUtil.to_string_name(n.get("speaker"))


static func text_of(n: Dictionary) -> String:
	var value: Variant = n.get("text", "")
	return value if value is String else ""


## The text variants of node `n`: [{text, conditions}] (only Dictionary entries).
static func variants_of(n: Dictionary) -> Array[Dictionary]:
	return _dicts(n.get("variants"))


## The choices of node `n` (only Dictionary entries).
static func choices_of(n: Dictionary) -> Array[Dictionary]:
	return _dicts(n.get("choices"))


static func choice_text(choice: Dictionary) -> String:
	var value: Variant = choice.get("text", "")
	return value if value is String else ""


static func choice_next(choice: Dictionary) -> StringName:
	return SerialUtil.to_string_name(choice.get("next"))


## The conditions of a choice or a text variant.
static func conditions_of(entry: Dictionary) -> Array[Dictionary]:
	return _dicts(entry.get("conditions"))


static func actions_of(choice: Dictionary) -> Array[Dictionary]:
	return _dicts(choice.get("actions"))


## The "type" of a condition or action.
static func type_of(entry: Dictionary) -> StringName:
	return SerialUtil.to_string_name(entry.get("type"))


## Ids this dialogue refers to, for ContentDB's checks: {"quests": [...], "items": [...],
## "npcs": [...], "shops": [...], "bosses": [...]} (in order of appearance, may repeat).
func references() -> Dictionary:
	var entries: Array[Dictionary] = []
	for n: Dictionary in nodes:
		if not speaker_of(n).is_empty():
			entries.append({"npc": speaker_of(n)})
		for variant: Dictionary in variants_of(n):
			entries.append_array(conditions_of(variant))
		for choice: Dictionary in choices_of(n):
			entries.append_array(conditions_of(choice))
			entries.append_array(actions_of(choice))
	return collect_references(entries)


## references() of a list of conditions and actions.
static func collect_references(entries: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {"quests": [], "items": [], "npcs": [], "shops": [], "bosses": []}
	for entry: Dictionary in entries:
		for key: String in ["quest", "item", "npc", "shop"]:
			if entry.has(key):
				out[key + "s"].append(SerialUtil.to_string_name(entry.get(key)))
		if type_of(entry) in [CONDITION_BOSS_DEFEATED, CONDITION_BOSS_BACK]:
			out["bosses"].append(SerialUtil.to_string_name(entry.get("boss")))
	return out


## Problems with this definition's values (empty when valid). Quest, item, NPC, boss and
## shop ids are checked by ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if nodes.is_empty():
		out.append("no nodes")
	var seen: Dictionary[StringName, bool] = {}
	for i: int in nodes.size():
		var n: Dictionary = nodes[i]
		var node_id: StringName = node_id_of(n)
		if node_id.is_empty():
			out.append("node %d: id is empty" % i)
		elif seen.has(node_id):
			out.append("node %d: duplicate id \"%s\"" % [i, node_id])
		seen[node_id] = true
		if text_of(n).is_empty():
			out.append("node \"%s\": text is empty" % node_id)
		if choices_of(n).is_empty():
			out.append("node \"%s\": no choices (add one that ends the dialogue)" % node_id)
	if not seen.has(start):
		out.append("start node \"%s\" not found" % start)
	for n: Dictionary in nodes:
		var node_id: StringName = node_id_of(n)
		var variants: Array[Dictionary] = variants_of(n)
		for v: int in variants.size():
			var where: String = "node \"%s\" variant %d" % [node_id, v]
			if text_of(variants[v]).is_empty():
				out.append("%s: text is empty" % where)
			if conditions_of(variants[v]).is_empty():
				out.append("%s: no conditions (it would always replace the text)" % where)
			for cond: Dictionary in conditions_of(variants[v]):
				out.append_array(check_condition(cond, where))
		var choices: Array[Dictionary] = choices_of(n)
		for c: int in choices.size():
			var where: String = "node \"%s\" choice %d" % [node_id, c]
			var choice: Dictionary = choices[c]
			if choice_text(choice).is_empty():
				out.append("%s: text is empty" % where)
			var next: StringName = choice_next(choice)
			if not next.is_empty() and not seen.has(next):
				out.append("%s: next node \"%s\" not found" % [where, next])
			for cond: Dictionary in conditions_of(choice):
				out.append_array(check_condition(cond, where))
			for action: Dictionary in actions_of(choice):
				out.append_array(_check_action(action, where))
	return out


## Problems with the values of condition `cond` (at `where`).
static func check_condition(cond: Dictionary, where: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var type: StringName = type_of(cond)
	match type:
		CONDITION_QUEST:
			_require(cond, "quest", where, out)
			if not QUEST_STATES.has(SerialUtil.to_string_name(cond.get("state"))):
				out.append("%s: quest condition state \"%s\" unknown" % [where, str(cond.get("state"))])
		CONDITION_HAS_ITEM:
			_require(cond, "item", where, out)
			if SerialUtil.to_int(cond.get("count"), 1) < 1:
				out.append("%s: has_item count < 1" % where)
		CONDITION_NPC_FOUND:
			_require(cond, "npc", where, out)
		CONDITION_BOSS_DEFEATED, CONDITION_BOSS_BACK:
			_require(cond, "boss", where, out)
		CONDITION_LEVEL:
			if SerialUtil.to_int(cond.get("min"), 0) < 1:
				out.append("%s: level condition needs min >= 1" % where)
		CONDITION_FLAG:
			_require(cond, "flag", where, out)
		CONDITION_PLACE:
			_require(cond, "place", where, out)
			var place: StringName = SerialUtil.to_string_name(cond.get("place"))
			if not place.is_empty() and not QuestDef.REACH_PLACES.has(place):
				out.append("%s: place condition: unknown place \"%s\"" % [where, place])
		CONDITION_FRIENDSHIP:
			_require(cond, "npc", where, out)
			_check_range(cond, "min", 1, Friendship.MAX_HEARTS, where, out)
		CONDITION_PRESENT:
			_require(cond, "npc", where, out)
			_check_range(cond, "hearts", 1, Friendship.MAX_HEARTS, where, out)
		CONDITION_JOB:
			_require(cond, "npc", where, out)
			if not JOB_STATES.has(SerialUtil.to_string_name(cond.get("state"))):
				out.append("%s: job condition state \"%s\" unknown" % [where, str(cond.get("state"))])
		CONDITION_WOKEN:
			_require(cond, "npc", where, out)
		CONDITION_TIME:
			_check_range(cond, "from", 0, 23, where, out)
			_check_range(cond, "to", 0, 24, where, out)
		CONDITION_SKY:
			_require(cond, "is", where, out)
		CONDITION_BLOOD_MOON:
			_check_range(cond, "within", 0, 9, where, out)
		CONDITION_WEARS, CONDITION_HOLDS:
			_require(cond, "item", where, out)
		CONDITION_PET:
			pass
		CONDITION_HURT, CONDITION_HUNGRY:
			_check_range(cond, "below", 1, 100, where, out)
		CONDITION_DAY:
			_check_range(cond, "min", 1, 1000000, where, out)
		CONDITION_DAY_MOD:
			_check_range(cond, "every", 2, 100, where, out)
			_check_range(cond, "is", 0, SerialUtil.to_int(cond.get("every"), 2) - 1, where, out)
		_:
			out.append("%s: unknown condition type \"%s\"" % [where, type])
	return out


static func _check_action(action: Dictionary, where: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var type: StringName = type_of(action)
	match type:
		ACTION_START_QUEST, ACTION_TURN_IN_QUEST:
			_require(action, "quest", where, out)
		ACTION_OPEN_SHOP, ACTION_END, ACTION_TAKE_JOB, ACTION_TURN_IN_JOB, ACTION_DROP_JOB:
			pass
		ACTION_GIVE_ITEM:
			_require(action, "item", where, out)
			if SerialUtil.to_int(action.get("count"), 1) < 1:
				out.append("%s: give_item count < 1" % where)
		ACTION_SET_FLAG:
			_require(action, "flag", where, out)
		_:
			out.append("%s: unknown action type \"%s\"" % [where, type])
	return out


static func _require(entry: Dictionary, key: String, where: String, out: PackedStringArray) -> void:
	if SerialUtil.to_string_name(entry.get(key)).is_empty():
		out.append("%s: %s needs \"%s\"" % [where, type_of(entry), key])


static func _check_range(entry: Dictionary, key: String, low: int, high: int, where: String,
		out: PackedStringArray) -> void:
	var value: int = SerialUtil.to_int(entry.get(key), -1)
	if value < low or value > high:
		out.append("%s: %s needs \"%s\" in %d..%d" % [where, type_of(entry), key, low, high])


static func _dicts(value: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if value is Array:
		for entry: Variant in value:
			if entry is Dictionary:
				out.append(entry)
	return out
