class_name JobNews
extends RefCounted
## Short messages about the local player's jobs (SPEC 11.8), one after the other: taken,
## progress, ready, handed in, given up. Pure: the HUD passes the GameServer signals and the
## time in, and shows take() when its line is free.
##
## Progress never floods: it waits PROGRESS_WAIT_SECONDS and then tells the newest count of
## that job only; being ready takes its place.

const PROGRESS_WAIT_SECONDS: float = 0.8
const MAX_WAITING: int = 3

const TAKEN_FORMAT: String = "New job: %s"
const DROPPED_FORMAT: String = "Job given up: %s"
const READY_FORMAT: String = "%s: return to %s"
const DONE_FORMAT: String = "Job done: %s"

var local_id: int = 1

var _texts: Array[String] = []
## NPC id -> the progress text that waits, and the seconds it still does.
var _progress: Dictionary[StringName, String] = {}
var _wait: Dictionary[StringName, float] = {}


func taken(player_id: int, _npc_id: StringName, job_id: StringName) -> void:
	_add(player_id, TAKEN_FORMAT % _title(job_id))


func dropped(player_id: int, npc_id: StringName, job_id: StringName) -> void:
	if player_id == local_id:
		_forget_progress(npc_id)
	_add(player_id, DROPPED_FORMAT % _title(job_id))


func progress(player_id: int, npc_id: StringName, job_id: StringName, value: int, count: int) -> void:
	var def: JobDef = ContentDB.job(job_id)
	if player_id != local_id or def == null or value >= count:
		return
	_progress[npc_id] = "%s %s" % [QuestLogModel.objective_text(def.objective), HudModel.objective_count(value, count)]
	if not _wait.has(npc_id):
		_wait[npc_id] = PROGRESS_WAIT_SECONDS


func ready(player_id: int, npc_id: StringName, job_id: StringName) -> void:
	if player_id == local_id:
		_forget_progress(npc_id)
	_add(player_id, READY_FORMAT % [_title(job_id), JobsModel.npc_name(npc_id)])


## `items` has the coins too (event job_completed).
func completed(player_id: int, npc_id: StringName, _job_id: StringName, xp: int, items: Dictionary) -> void:
	if player_id == local_id:
		_forget_progress(npc_id)
	var parts: PackedStringArray = []
	for item_id: StringName in items:
		var count: int = SerialUtil.to_int(items[item_id], 0)
		parts.append("%d coins" % count if item_id == ShopDef.MONEY else "%d %s" % [count, ItemInfo.name_of(item_id)])
	if xp > 0:
		parts.append("%d XP" % xp)
	_add(player_id, DONE_FORMAT % ", ".join(parts))


func advance(delta: float) -> void:
	for npc_id: StringName in _wait.keys():
		_wait[npc_id] -= delta
		if _wait[npc_id] <= 0.0:
			var text: String = _progress[npc_id]
			_forget_progress(npc_id)
			_add(local_id, text)


## The next message, which is then gone; "" = none.
func take() -> String:
	return "" if _texts.is_empty() else _texts.pop_front()


func clear() -> void:
	_texts.clear()
	_progress.clear()
	_wait.clear()


func _forget_progress(npc_id: StringName) -> void:
	_progress.erase(npc_id)
	_wait.erase(npc_id)


func _add(player_id: int, text: String) -> void:
	if player_id != local_id:
		return
	_texts.append(text)
	if _texts.size() > MAX_WAITING:
		_texts.pop_front()


static func _title(job_id: StringName) -> String:
	var def: JobDef = ContentDB.job(job_id)
	return def.title if def != null else String(job_id).capitalize()
