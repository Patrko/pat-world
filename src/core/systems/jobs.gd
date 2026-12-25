class_name Jobs
extends RefCounted
## The small daily jobs of the NPCs (SPEC 11.8). Static; functions that change state say
## so. Data: JobDef; per player in NpcBond, the job of the day in NpcState.
##
## - Every day each NPC has one job for everybody (draw_daily; RNG stream RNG_STREAM), not
##   the same as the day before when it has others.
## - A player takes it in the NPC's dialogue (take_job), once a day per NPC and one at a
##   time per NPC. A job taken has no deadline; it can be given up (drop_job).
## - Progress counts like a quest's (QuestSystem, Quests.refresh for deliver): events
##   `job_progress` {npc_id, job, value, count} and `job_ready` {npc_id, job}.
## - Handing it in (turn_in_job) takes the items of a deliver job and gives coins, items
##   (overflow at the feet), XP and friendship: `job_completed` {npc_id, job, coins, xp,
##   items}, `items_gained` {items, source: "job"}, `inventory_changed`, then those of
##   Progression.add_xp and Friendship.add.
## - Also `job_taken` {npc_id, job} and `job_dropped` {npc_id, job}. All for the player.

const RNG_STREAM: StringName = &"npc_jobs"
const STATUS_NONE: StringName = &"none"
const STATUS_AVAILABLE: StringName = &"available"
const STATUS_ACTIVE: StringName = &"active"
const STATUS_READY: StringName = &"ready_to_turn_in"
const SOURCE: String = "job"


## Gives every NPC that has none for today its job of the day, in NPC id order. Changes
## state.
static func draw_daily(state: GameState) -> void:
	if not _has_undrawn(state):
		return
	var npc_ids: Array[StringName] = _sorted(state.npcs.keys())
	for npc_id: StringName in npc_ids:
		var npc: NpcState = state.npcs[npc_id]
		if npc.job_day == state.clock.day:
			continue
		npc.job_day = state.clock.day
		var options: Array[StringName] = []
		for def: JobDef in ContentDB.jobs_of(npc_id):
			if (def.place.is_empty() or Dialogue.place_rect(state, def.place).has_area()) and not _asks_for_nobody(state, def):
				options.append(def.id)
		if options.size() > 1:
			options.erase(npc.job_id)
		npc.job_id = &"" if options.is_empty() \
				else options[state.rng.stream(RNG_STREAM).randi_range(0, options.size() - 1)]


static func _has_undrawn(state: GameState) -> bool:
	for npc_id: StringName in state.npcs:
		if state.npcs[npc_id].job_day != state.clock.day:
			return true
	return false


## STATUS_* of NPC `npc_id`'s job for `player`: the one it took, else today's. Pure.
static func status(state: GameState, player: PlayerState, npc_id: StringName) -> StringName:
	var bond: NpcBond = player.bonds.get(npc_id, null)
	if bond != null and not bond.job_id.is_empty():
		var def: JobDef = ContentDB.job(bond.job_id)
		if def == null:
			return STATUS_NONE
		return STATUS_READY if bond.job_progress >= QuestDef.objective_count(def.objective) else STATUS_ACTIVE
	var npc: NpcState = state.npcs.get(npc_id, null)
	if npc == null or ContentDB.job(npc.job_id) == null or npc.job_day != state.clock.day:
		return STATUS_NONE
	return STATUS_NONE if bond != null and bond.job_day == state.clock.day else STATUS_AVAILABLE


## The jobs `player_id` has taken, by NPC id, for views: [{npc_id, job_id, title, objective,
## value, count, ready, coins, xp, items}]. Pure.
static func taken(state: GameState, player_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var player: PlayerState = state.players.get(player_id, null)
	if player == null:
		return out
	for npc_id: StringName in _sorted(player.bonds.keys()):
		var bond: NpcBond = player.bonds[npc_id]
		var def: JobDef = ContentDB.job(bond.job_id)
		if def == null:
			continue
		var count: int = QuestDef.objective_count(def.objective)
		out.append({"npc_id": npc_id, "job_id": def.id, "title": def.title, "objective": def.objective,
				"value": bond.job_progress, "count": count, "ready": bond.job_progress >= count,
				"coins": def.reward_coins, "xp": def.reward_xp, "items": def.reward_items})
	return out


## True when `player` has a job that is not handed in. Pure.
static func has_any(player: PlayerState) -> bool:
	for npc_id: StringName in player.bonds:
		if not player.bonds[npc_id].job_id.is_empty():
			return true
	return false


## `text` with the job tokens for NPC `npc_id` filled in: {job_offer}, {job_progress},
## {job_count} ("2/6"), {job_done}. Pure.
static func fill_text(state: GameState, player: PlayerState, npc_id: StringName, text: String) -> String:
	if not text.contains("{job_"):
		return text
	var npc: NpcState = state.npcs.get(npc_id, null)
	var bond: NpcBond = player.bonds.get(npc_id, null)
	var offered: JobDef = null if npc == null else ContentDB.job(npc.job_id)
	var current: JobDef = null if bond == null else ContentDB.job(bond.job_id)
	var last: JobDef = null if bond == null else ContentDB.job(bond.job_done)
	var out: String = text
	if current != null:
		out = out.replace("{job_progress}", current.progress_text)
		out = out.replace("{job_count}", "%d/%d" % [bond.job_progress, QuestDef.objective_count(current.objective)])
	if offered != null:
		out = out.replace("{job_offer}", offered.text)
	if last != null:
		out = out.replace("{job_done}", last.done_text)
	return out


static func take_check(state: GameState, player_id: int, npc_id: StringName) -> String:
	return "" if _status_for(state, player_id, npc_id) == STATUS_AVAILABLE else "no job today"


## Takes the job of the day. Call only when take_check() returned "". Changes state.
static func take(state: GameState, player_id: int, npc_id: StringName) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var bond: NpcBond = Friendship.bond_of(player, npc_id)
	bond.job_id = state.npcs[npc_id].job_id
	bond.job_day = state.clock.day
	bond.job_progress = 0
	var events: Array[GameEvent] = [GameEvent.new(&"job_taken", {"npc_id": npc_id, "job": bond.job_id}, player_id)]
	events.append_array(refresh(state, player))
	return events


static func drop_check(state: GameState, player_id: int, npc_id: StringName) -> String:
	var now: StringName = _status_for(state, player_id, npc_id)
	return "" if now == STATUS_ACTIVE or now == STATUS_READY else "no job taken"


## Gives the job up. Call only when drop_check() returned "". Changes state.
static func drop(state: GameState, player_id: int, npc_id: StringName) -> Array[GameEvent]:
	var bond: NpcBond = Friendship.bond_of(state.players[player_id], npc_id)
	var job_id: StringName = bond.job_id
	bond.job_id = &""
	bond.job_progress = 0
	return [GameEvent.new(&"job_dropped", {"npc_id": npc_id, "job": job_id}, player_id)]


static func turn_in_check(state: GameState, player_id: int, npc_id: StringName) -> String:
	if _status_for(state, player_id, npc_id) != STATUS_READY:
		return "job not finished"
	var player: PlayerState = state.players[player_id]
	var o: Dictionary = ContentDB.job(player.bonds[npc_id].job_id).objective
	if QuestDef.objective_type(o) == QuestDef.OBJ_DELIVER \
			and not player.inventory.has(QuestDef.objective_target(o), QuestDef.objective_count(o)):
		return "missing items"
	return ""


## Hands the job in (class comment). Call only when turn_in_check() returned "". Changes
## state.
static func turn_in(state: GameState, player_id: int, npc_id: StringName) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var bond: NpcBond = player.bonds[npc_id]
	var def: JobDef = ContentDB.job(bond.job_id)
	if QuestDef.objective_type(def.objective) == QuestDef.OBJ_DELIVER:
		player.inventory.remove(QuestDef.objective_target(def.objective), QuestDef.objective_count(def.objective))
	bond.job_done = def.id
	bond.job_id = &""
	bond.job_progress = 0
	var gained: Dictionary = {}
	Building.give_or_drop(state, player, ShopDef.MONEY, def.reward_coins, player.position)
	gained[ShopDef.MONEY] = def.reward_coins
	for item_id: StringName in def.reward_items:
		Building.give_or_drop(state, player, item_id, def.reward_items[item_id], player.position)
		gained[item_id] = def.reward_items[item_id]
	var events: Array[GameEvent] = [
		GameEvent.new(&"job_completed", {"npc_id": npc_id, "job": def.id, "coins": def.reward_coins,
				"xp": def.reward_xp, "items": gained.duplicate()}, player_id),
		GameEvent.new(&"items_gained", {"items": gained, "source": SOURCE}, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]
	events.append_array(Progression.add_xp(state, player_id, def.reward_xp, SOURCE))
	events.append_array(Friendship.add(player, npc_id, def.friendship, "job"))
	return events


## Adds `amount` to every job of `player` with an objective of `type` for `target`.
## Changes state.
static func add_progress(player: PlayerState, type: StringName, target: StringName, amount: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for npc_id: StringName in _sorted(player.bonds.keys()):
		var def: JobDef = ContentDB.job(player.bonds[npc_id].job_id)
		if def == null or amount <= 0 or QuestDef.objective_type(def.objective) != type \
				or QuestDef.objective_target(def.objective) != target:
			continue
		events.append_array(_set_progress(player, npc_id, def, player.bonds[npc_id].job_progress + amount))
	return events


## True when `def` asks for enemies this world does not have.
static func _asks_for_nobody(state: GameState, def: JobDef) -> bool:
	return QuestDef.objective_type(def.objective) == QuestDef.OBJ_KILL \
			and Difficulty.has_no(state, QuestDef.objective_target(def.objective))


## Progress of the deliver jobs of `player`: what it holds; in a world that became peaceful its
## jobs against enemies are done. Changes state.
static func refresh(state: GameState, player: PlayerState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for npc_id: StringName in _sorted(player.bonds.keys()):
		var def: JobDef = ContentDB.job(player.bonds[npc_id].job_id)
		if def != null and QuestDef.objective_type(def.objective) == QuestDef.OBJ_DELIVER:
			var held: int = player.inventory.count_of(QuestDef.objective_target(def.objective))
			events.append_array(_set_progress(player, npc_id, def, held))
		elif def != null and _asks_for_nobody(state, def):
			events.append_array(_set_progress(player, npc_id, def, QuestDef.objective_count(def.objective)))
	return events


static func _set_progress(player: PlayerState, npc_id: StringName, def: JobDef, value: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var bond: NpcBond = player.bonds[npc_id]
	var count: int = QuestDef.objective_count(def.objective)
	var before: int = bond.job_progress
	bond.job_progress = clampi(value, 0, count)
	if bond.job_progress == before:
		return events
	events.append(GameEvent.new(&"job_progress", {"npc_id": npc_id, "job": def.id, "value": bond.job_progress,
			"count": count}, player.id))
	if bond.job_progress == count:
		events.append(GameEvent.new(&"job_ready", {"npc_id": npc_id, "job": def.id}, player.id))
	return events


static func _status_for(state: GameState, player_id: int, npc_id: StringName) -> StringName:
	return status(state, state.players[player_id], npc_id) if state.players.has(player_id) else STATUS_NONE


static func _sorted(keys: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(keys)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out
