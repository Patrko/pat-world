class_name Buffs
extends RefCounted
## Good effects a player has for a while (SPEC 11.3): PlayerState.buffs, BuffDef id ->
## ticks left. Food gives them (ItemDef.buff, UseItemCommand); potions can use give() too.
## Static; the functions that change state say so. BuffSystem counts them down.
##
## What they do is in BuffDef: walking speed (MoveCommand.speed_of), attack power and
## critical hits (Combat), healing (BuffSystem), luck (is_lucky: gathering, hunting,
## fishing, treasure).

## A lucky player's chance to roll a node's or animal's drops a second time.
const LUCK_EXTRA_ROLL: float = 0.35


## Gives `player` buff `id` for `ticks` ticks (a running one is refreshed, never made
## shorter). A fire_proof one puts the player out. Returns `buff_started` {buff, ticks}. Changes state.
static func give(player: PlayerState, id: StringName, ticks: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if ContentDB.buff(id) == null or ticks <= 0:
		return events
	player.buffs[id] = maxi(ticks_left(player, id), ticks)
	events.append(GameEvent.new(&"buff_started", {"buff": id, "ticks": player.buffs[id]}, player.id))
	if ContentDB.buff(id).fire_proof:
		events.append_array(StatusEffects.clear(player, StatusEffects.BURNING))
	return events


## Ticks `player` still has buff `id`; 0 = none.
static func ticks_left(player: PlayerState, id: StringName) -> int:
	return player.buffs.get(id, 0)


static func has(player: PlayerState, id: StringName) -> bool:
	return ticks_left(player, id) > 0


## The running buffs for the HUD, in the order they started: [{id, name, icon, ticks}].
static func active(player: PlayerState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: StringName in player.buffs:
		var def: BuffDef = ContentDB.buff(id)
		if def != null:
			out.append({"id": id, "name": def.display_name, "icon": def.icon, "ticks": player.buffs[id]})
	return out


## Factor on the walking and sprinting speed.
static func speed_factor(player: PlayerState) -> float:
	var factor: float = 1.0
	for id: StringName in player.buffs:
		var def: BuffDef = ContentDB.buff(id)
		if def != null:
			factor *= def.speed_factor
	return factor


## Factor on the attack power.
static func damage_factor(player: PlayerState) -> float:
	var factor: float = 1.0
	for id: StringName in player.buffs:
		var def: BuffDef = ContentDB.buff(id)
		if def != null:
			factor *= def.damage_factor
	return factor


## Added to the chance of a critical hit.
static func crit_bonus(player: PlayerState) -> float:
	var bonus: float = 0.0
	for id: StringName in player.buffs:
		var def: BuffDef = ContentDB.buff(id)
		if def != null:
			bonus += def.crit_chance
	return bonus


## Factor on the reach of melee weapons.
static func reach_factor(player: PlayerState) -> float:
	var factor: float = 1.0
	for id: StringName in player.buffs:
		var def: BuffDef = ContentDB.buff(id)
		if def != null:
			factor *= def.reach_factor
	return factor


## Cannot burn or get hot (BuffDef.fire_proof).
static func is_fire_proof(player: PlayerState) -> bool:
	for id: StringName in player.buffs:
		var def: BuffDef = ContentDB.buff(id)
		if def != null and def.fire_proof:
			return true
	return false


static func tramples(player: PlayerState) -> bool:
	for id: StringName in player.buffs:
		var def: BuffDef = ContentDB.buff(id)
		if def != null and def.tramples:
			return true
	return false


static func is_lucky(player: PlayerState) -> bool:
	if player == null:
		return false
	for id: StringName in player.buffs:
		var def: BuffDef = ContentDB.buff(id)
		if def != null and def.luck:
			return true
	return false


## Rolls the drop list `drops` for `player` (null = nobody), sometimes twice for a lucky
## one: [[item_id, count], ...]. Draws an extra number from `rng` only when lucky.
static func roll_drops(player: PlayerState, drops: Array[Dictionary], rng: RandomNumberGenerator) -> Array:
	var out: Array = Gathering.roll_drop_list(drops, rng)
	if is_lucky(player) and rng.randf() < LUCK_EXTRA_ROLL:
		out.append_array(Gathering.roll_drop_list(drops, rng))
	return out
