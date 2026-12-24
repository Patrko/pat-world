class_name Progression
extends RefCounted
## Levels, XP, stat points and derived stats (SPEC 4.10). Static; functions that
## change state say so, the others are pure (views may use them, e.g. for an XP bar).
##
## XP curve: PlayerState.xp is the XP gathered towards the next level; it restarts at 0
## on each level-up. Going from level L to L + 1 needs
##   xp_to_next(L) = XP_CURVE_FACTOR * (L * L + L + 2)
## = 40, 80, 140, 220, 320, 440, 580, 740, 920, 1120, ... 3820 (19 -> 20) ... 8720 (29 -> 30).
## Totals from
## level 1: level 5 = 480 XP (the first Hermit quests and about 30 kills: slime 5, cave
## bat 8, wolf 12, skeleton 18, plus some gathering and crafting; day 2-3 in the task 22
## playthrough), level 10 = 3480, level 20 = 26980, MAX_LEVEL 30 = 90480 (long-term). At MAX_LEVEL no
## more XP is gathered (xp stays 0; add_xp gives nothing).
##
## Every level-up grants STAT_POINTS_PER_LEVEL stat points (PlayerState.stat_points),
## spent one at a time on str / def / vit / agi with SpendStatPointCommand
## (spend_stat_point). A level-up to a SkillDef.unlock_level unlocks that skill; it is
## put into the first empty skill slot when it is not in a slot already.
##
## Derived stats (equal to the PlayerState defaults at the default stat 5):
##   max_hp      = MAX_HP_BASE + MAX_HP_PER_VIT * vit           = 50 + 10 * vit
##   max_stamina = MAX_STAMINA_BASE + MAX_STAMINA_PER_AGI * agi = 75 + 5 * agi
## Raising Vitality raises the current HP by the max HP gained; raising Agility raises
## only max stamina (stamina regenerates up to it).
##
## XP sources, all through add_xp: enemy kills (EnemyDef.xp, Combat.kill_enemy,
## source SOURCE_KILL), a gathered node's depletion (GATHER_XP, GatherCommand,
## SOURCE_GATHER), crafting (CRAFT_XP_PER_CRAFT per craft, at most
## CRAFT_XP_MAX_PER_COMMAND per CraftCommand, SOURCE_CRAFT).

const MAX_LEVEL: int = 30
const XP_CURVE_FACTOR: int = 10
const STAT_POINTS_PER_LEVEL: int = 3

const MAX_HP_BASE: int = 50
const MAX_HP_PER_VIT: int = 10
const MAX_STAMINA_BASE: float = 75.0
const MAX_STAMINA_PER_AGI: float = 5.0

const GATHER_XP: int = 1
const CRAFT_XP_PER_CRAFT: int = 1
const CRAFT_XP_MAX_PER_COMMAND: int = 5

const SOURCE_KILL: String = "kill"
const SOURCE_GATHER: String = "gather"
const SOURCE_CRAFT: String = "craft"


## XP needed to go from `level` to `level` + 1 (0 at MAX_LEVEL and above).
static func xp_to_next(level: int) -> int:
	if level >= MAX_LEVEL:
		return 0
	var l: int = maxi(level, 1)
	return XP_CURVE_FACTOR * (l * l + l + 2)


## Total XP from level 1 to reach `level` (0 for level 1).
static func total_xp_for(level: int) -> int:
	var total: int = 0
	for l: int in range(1, clampi(level, 1, MAX_LEVEL)):
		total += xp_to_next(l)
	return total


## Max HP for Vitality `vit`.
static func max_hp_for(vit: int) -> int:
	return MAX_HP_BASE + MAX_HP_PER_VIT * vit


## Max stamina for Agility `agi`.
static func max_stamina_for(agi: int) -> float:
	return MAX_STAMINA_BASE + MAX_STAMINA_PER_AGI * float(agi)


## Gives player `player_id` `amount` XP (more in a hard world, Difficulty.xp) from `source` (SOURCE_*). Nothing (no events)
## for an unknown player, amount <= 0, or a player at MAX_LEVEL. Events: `xp_gained`
## {amount, source}; then per level gained, in order: `level_up` {level, points (unspent
## stat points after this level-up)}, and per skill whose unlock_level is that level (in
## id order) `skill_unlocked` {skill_id}, followed by `skill_assigned` {slot, skill_id,
## slots} when it went into an empty slot. XP left over at MAX_LEVEL is dropped.
## Changes state.
static func add_xp(state: GameState, player_id: int, amount: int, source: String) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if amount <= 0 or not state.players.has(player_id):
		return events
	var player: PlayerState = state.players[player_id]
	if player.level >= MAX_LEVEL:
		return events
	amount = Difficulty.xp(state, amount)
	player.xp += amount
	events.append(GameEvent.new(&"xp_gained", {"amount": amount, "source": source}, player_id))
	while player.level < MAX_LEVEL and player.xp >= xp_to_next(player.level):
		player.xp -= xp_to_next(player.level)
		player.level += 1
		player.stat_points += STAT_POINTS_PER_LEVEL
		events.append(GameEvent.new(&"level_up", {"level": player.level, "points": player.stat_points}, player_id))
		events.append_array(_unlock_skills(player, player.level))
	if player.level >= MAX_LEVEL:
		player.xp = 0
	return events


## Skills unlocked at `level`: `skill_unlocked`, and auto-assignment to an empty slot.
static func _unlock_skills(player: PlayerState, level: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for skill_id: StringName in ContentDB.skill_ids():
		var skill: SkillDef = ContentDB.skill(skill_id)
		if skill.unlock_level != level:
			continue
		events.append(GameEvent.new(&"skill_unlocked", {"skill_id": skill_id}, player.id))
		if player.skill_slots.has(skill_id):
			continue
		var slot: int = player.skill_slots.find(&"")
		if slot < 0:
			continue
		player.skill_slots[slot] = skill_id
		var slots: Array = []
		for id: StringName in player.skill_slots:
			slots.append(String(id))
		events.append(GameEvent.new(&"skill_assigned", {"slot": slot, "skill_id": skill_id, "slots": slots},
				player.id))
	return events


## Why `player` cannot spend a point on `stat` ("" when it can).
static func spend_check(player: PlayerState, stat: StringName) -> String:
	if not PlayerState.STAT_KEYS.has(stat):
		return "unknown stat"
	if player.stat_points < 1:
		return "no stat points"
	return ""


## Spends one stat point of `player` on `stat` (call only when spend_check() is ""):
## the stat +1; Vitality recomputes max_hp and adds the gain to hp, Agility recomputes
## max_stamina. Returns `stat_spent` {stat, value (the new stat value), points (unspent
## points left)}. Changes state.
static func spend_stat_point(player: PlayerState, stat: StringName) -> GameEvent:
	player.stat_points -= 1
	var value: int = player.stats.get(stat, PlayerState.DEFAULT_STAT)
	value += 1
	player.stats[stat] = value
	if stat == &"vit":
		var old_max: int = player.max_hp
		player.max_hp = max_hp_for(value)
		player.hp = clampi(player.hp + player.max_hp - old_max, 1, player.max_hp)
	elif stat == &"agi":
		player.max_stamina = max_stamina_for(value)
		player.stamina = minf(player.stamina, player.max_stamina)
	return GameEvent.new(&"stat_spent", {"stat": stat, "value": value, "points": player.stat_points}, player.id)
