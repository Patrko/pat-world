class_name JobsModel
extends RefCounted
## The jobs a player has taken (SPEC 11.8), for the quest log's part "Jobs today" and the
## HUD. Static and pure; the rules are in Jobs.
##
## entries() are shaped like QuestLogModel.entry(), so the quest log shows them with the
## same rows; their id is job_key(), which no quest has. The HUD shows all jobs together
## (tracker()): one row each, "Smith: Bring Coal 3/6", or "Return to Smith".

const KEY_PREFIX: String = "job:"
const HEADING: String = "Jobs today"
const NONE_TEXT: String = "Ask people for one"
const TRACKER_TITLE: String = "Jobs"
const TRACKER_ROWS: int = 3
const MORE_FORMAT: String = "and %d more"


## The quest log's id for the job of NPC `npc_id`.
static func job_key(npc_id: StringName) -> StringName:
	return StringName(KEY_PREFIX + String(npc_id))


## The NPC of quest log id `key`, or &"" when it is no job.
static func npc_of(key: StringName) -> StringName:
	return StringName(String(key).trim_prefix(KEY_PREFIX)) if String(key).begins_with(KEY_PREFIX) else &""


static func npc_name(npc_id: StringName) -> String:
	var def: NpcDef = ContentDB.npc(npc_id)
	return def.display_name if def != null else String(npc_id).capitalize()


## The jobs of `player_id`, ready ones first, then by title.
static func entries(state: GameState, player_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for job: Dictionary in Jobs.taken(state, player_id):
		var npc_id: StringName = job["npc_id"]
		var ready: bool = job["ready"]
		out.append({
			"quest_id": job_key(npc_id),
			"npc_id": npc_id,
			"title": job["title"],
			"giver": npc_name(npc_id),
			"description": ContentDB.job(job["job_id"]).text,
			"ready": ready,
			"done": false,
			"tracked": false,
			"objectives": [{"text": QuestLogModel.objective_text(job["objective"]), "count": job["value"],
					"need": job["count"], "done": ready}],
			"return_text": QuestLogModel.RETURN_FORMAT % npc_name(npc_id) if ready else "",
			"rewards": _rewards(job),
		})
	out.sort_custom(_before)
	return out


## What the HUD shows (QuestTracker.set_quest()); {} without a job.
static func tracker(state: GameState, player_id: int) -> Dictionary:
	var jobs: Array[Dictionary] = entries(state, player_id)
	if jobs.is_empty():
		return {}
	var rows: Array = []
	for i: int in mini(jobs.size(), TRACKER_ROWS):
		if jobs[i]["ready"]:
			rows.append({"text": jobs[i]["return_text"], "count": 0, "need": 1})
			continue
		var objective: Dictionary = jobs[i]["objectives"][0]
		rows.append({"text": "%s: %s" % [jobs[i]["giver"], objective["text"]], "count": objective["count"],
				"need": objective["need"]})
	if jobs.size() > TRACKER_ROWS:
		rows.append({"text": MORE_FORMAT % (jobs.size() - TRACKER_ROWS), "count": 1, "need": 1})
	return {"title": TRACKER_TITLE, "objectives": rows}


## As QuestLogModel.rewards(), the coins first.
static func _rewards(job: Dictionary) -> Dictionary:
	var items: Array = []
	var counts: Dictionary = {}
	var coins: int = job["coins"]
	if coins > 0:
		counts[ShopDef.MONEY] = coins
	for item_id: StringName in SerialUtil.to_dict(job["items"]):
		counts[item_id] = job["items"][item_id]
	for item_id: StringName in counts:
		items.append({"item_id": item_id, "name": ItemInfo.name_of(item_id), "icon": ItemInfo.icon_of(item_id),
				"count": counts[item_id]})
	return {"xp": job["xp"], "items": items, "recipes": []}


static func _before(a: Dictionary, b: Dictionary) -> bool:
	if a["ready"] != b["ready"]:
		return a["ready"]
	return String(a["title"]).naturalnocasecmp_to(b["title"]) < 0
