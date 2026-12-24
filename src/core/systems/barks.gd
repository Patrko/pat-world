class_name Barks
extends RefCounted
## What NPCs do when a player comes near (SPEC 11.8): a short remark and a wave. Static;
## tick() changes state. Text and conditions are data (BarkDef). Randomness only from the
## RNG stream RNG_STREAM (`barks`).
##
## "Comes near" = within NEAR_TILES after having been farther than FAR_TILES. An NPC that
## is busy with a player, runs from an enemy or was just woken says nothing; neither does
## one hear a player who is fainted, asleep, talking or trading.
## - Remark: `npc_bark` {npc (entity id), npc_id, bark_id} for the player, at most one per
##   COOLDOWN_TICKS and player over all NPCs. A line fits when its conditions hold; one with
##   conditions weighs CONDITION_WEIGHT times as much as one without, and the last
##   REMEMBERED ones of this NPC are left out while others fit. A warning of a blood moon
##   goes before everything else until it was said.
## - Wave: `npc_emote` "wave" for a player the NPC has talked to before, at most once per
##   WAVE_COOLDOWN_TICKS; the NPC stops and looks at the player for LOOK_TICKS.

const RNG_STREAM: StringName = &"barks"
const NEAR_TILES: float = 4.0
const FAR_TILES: float = 7.0
const COOLDOWN_TICKS: int = 30 * ClockState.TICKS_PER_SECOND
const WAVE_COOLDOWN_TICKS: int = 90 * ClockState.TICKS_PER_SECOND
const LOOK_TICKS: int = 40
const REMEMBERED: int = 5
const CONDITION_WEIGHT: int = 3


## The text of remark `bark_id` of NPC `npc_id`; "" when there is none. For views.
static func text_of(npc_id: StringName, bark_id: StringName) -> String:
	var def: BarkDef = ContentDB.bark(npc_id)
	return "" if def == null else DialogueDef.text_of(def.line(bark_id))


static func tick(state: GameState, npcs: Array[EntityState], player_ids: Array[int]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for player_id: int in player_ids:
		var player: PlayerState = state.players[player_id]
		for npc: EntityState in npcs:
			var tiles: float = Npcs.distance(player.position, npc) / float(WorldMap.TILE_SIZE)
			var bond: NpcBond = player.bonds.get(npc.def_id, null)
			if tiles > FAR_TILES:
				if bond != null:
					bond.near = false
			elif tiles <= NEAR_TILES and (bond == null or not bond.near) and _can_meet(state, player, npc):
				bond = Friendship.bond_of(player, npc.def_id)
				bond.near = true
				events.append_array(_meet(state, player, bond, npc))
	return events


static func _can_meet(state: GameState, player: PlayerState, npc: EntityState) -> bool:
	if player.fainted or player.hp <= 0 or player.sleeping or player.dialogue_npc != 0 or player.trading_npc != 0:
		return false
	return not NpcLife.is_fleeing(npc) and not NpcLife.is_at_door(npc) and Npcs.engaged_with(state, npc.id).is_empty()


static func _meet(state: GameState, player: PlayerState, bond: NpcBond, npc: EntityState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if bond.met and (bond.wave_tick < 0 or state.tick - bond.wave_tick >= WAVE_COOLDOWN_TICKS):
		bond.wave_tick = state.tick
		NpcLife.look_at(npc, player.id, LOOK_TICKS)
		events.append(Npcs.emote_event(npc, &"wave", player.id))
	if player.last_bark_tick >= 0 and state.tick - player.last_bark_tick < COOLDOWN_TICKS:
		return events
	var bark_id: StringName = pick(state, player, bond, npc.def_id)
	if not bark_id.is_empty():
		player.last_bark_tick = state.tick
		bond.recent_barks.append(bark_id)
		if bond.recent_barks.size() > REMEMBERED:
			bond.recent_barks.remove_at(0)
		events.append(GameEvent.new(&"npc_bark", {"npc": npc.id, "npc_id": npc.def_id, "bark_id": bark_id}, player.id))
	return events


## The remark NPC `npc_id` makes to `player` now (class comment); &"" = none. One draw from
## the RNG stream.
static func pick(state: GameState, player: PlayerState, bond: NpcBond, npc_id: StringName) -> StringName:
	var def: BarkDef = ContentDB.bark(npc_id)
	if def == null:
		return &""
	var fitting: Array[Dictionary] = []
	for line: Dictionary in def.lines:
		if Dialogue.conditions_met(state, player, line):
			fitting.append(line)
	var fresh: Array[Dictionary] = fitting.filter(func(line: Dictionary) -> bool:
		return not bond.recent_barks.has(BarkDef.line_id(line)))
	if not fresh.is_empty():
		fitting = fresh
		var warnings: Array[Dictionary] = fresh.filter(_is_warning)
		if not warnings.is_empty():
			fitting = warnings
	var total: int = 0
	for line: Dictionary in fitting:
		total += _weight(line)
	if total == 0:
		return &""
	var roll: int = state.rng.stream(RNG_STREAM).randi_range(0, total - 1)
	for line: Dictionary in fitting:
		roll -= _weight(line)
		if roll < 0:
			return BarkDef.line_id(line)
	return &""


## A line about a blood moon that is coming.
static func _is_warning(line: Dictionary) -> bool:
	for condition: Dictionary in DialogueDef.conditions_of(line):
		if DialogueDef.type_of(condition) == DialogueDef.CONDITION_BLOOD_MOON:
			return true
	return false


static func _weight(line: Dictionary) -> int:
	return 1 if DialogueDef.conditions_of(line).is_empty() else CONDITION_WEIGHT
