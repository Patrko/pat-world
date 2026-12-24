class_name CharacterModel
extends RefCounted
## What the character panel shows (task 17b, SPEC 4.10) and which commands it sends.
## Static and pure: reads PlayerState and definitions, never changes them. Every
## number comes from the core's own static functions (Progression, Combat), so the
## panel shows exactly what the rules use.
##
## - Level and XP bar: xp_fraction() / xp_text() over Progression.xp_to_next(level);
##   at Progression.MAX_LEVEL the bar is full and reads MAX_TEXT.
## - Stats (PlayerState.STAT_KEYS order): name, value, a muted one-line hint of what the
##   stat does, and whether a point can be spent (Progression.spend_check()).
## - Derived values: max HP (Progression.max_hp_for), max stamina
##   (Progression.max_stamina_for), attack power with the weapon an attack would use
##   now (Combat.attack_power of Combat.weapon_of: the held weapon or tool first, else
##   the equipped weapon, else the fists), defense with armor and shield
##   (Combat.defense_of) and crit chance (Combat.player_crit_chance).
## - Skills: every SkillDef, by unlock level then id, with whether it is unlocked at the
##   player's level and which skill slot (Q / R) holds it.

const STAT_NAMES: Dictionary[StringName, String] = {
	&"str": "Strength", &"def": "Defense", &"vit": "Vitality", &"agi": "Agility",
}
const STAT_HINTS: Dictionary[StringName, String] = {
	&"str": "Melee and arrow damage",
	&"def": "Less damage taken",
	&"vit": "Max health",
	&"agi": "Max stamina, crit chance",
}
const MAX_TEXT: String = "MAX"
const FISTS_NAME: String = "Fists"
## The action whose key uses a skill slot (PlayerState.skill_slots index).
const SLOT_ACTIONS: Array[StringName] = [&"skill_1", &"skill_2"]


## "Level N".
static func level_text(level: int) -> String:
	return "Level %d" % level


## Filled share of the XP bar: xp / Progression.xp_to_next(level), 0..1; 1 at the
## level cap.
static func xp_fraction(level: int, xp: int) -> float:
	var need: int = Progression.xp_to_next(level)
	if level >= Progression.MAX_LEVEL or need <= 0:
		return 1.0
	return clampf(float(xp) / float(need), 0.0, 1.0)


## "xp/need XP" beside the bar; MAX_TEXT at the level cap.
static func xp_text(level: int, xp: int) -> String:
	var need: int = Progression.xp_to_next(level)
	if level >= Progression.MAX_LEVEL or need <= 0:
		return MAX_TEXT
	return "%d/%d XP" % [clampi(xp, 0, need), need]


## Unspent stat points line: "N points to spend" ("1 point to spend"), or "" for none.
static func points_text(points: int) -> String:
	if points <= 0:
		return ""
	return "%d point%s to spend" % [points, "" if points == 1 else "s"]


## One row per stat (PlayerState.STAT_KEYS order): {stat, name, value, hint, can_spend}.
static func stat_rows(player: PlayerState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for stat: StringName in PlayerState.STAT_KEYS:
		out.append({
			"stat": stat,
			"name": STAT_NAMES.get(stat, String(stat)),
			"value": Combat.stat(player, stat),
			"hint": STAT_HINTS.get(stat, ""),
			"can_spend": Progression.spend_check(player, stat).is_empty(),
		})
	return out


## Derived values: {max_hp: int, max_stamina: int, attack: int, weapon_id: StringName
## (&"" = fists), weapon_name: String, defense: int, crit_chance: float (0..1),
## crit_percent: int}.
static func derived(player: PlayerState) -> Dictionary:
	var weapon: Combat.Weapon = Combat.weapon_of(player)
	var chance: float = Combat.player_crit_chance(player)
	return {
		"max_hp": Progression.max_hp_for(Combat.stat(player, &"vit")),
		"max_stamina": roundi(Progression.max_stamina_for(Combat.stat(player, &"agi"))),
		"attack": Combat.attack_power(player, weapon),
		"weapon_id": weapon.item_id,
		"weapon_name": FISTS_NAME if weapon.item_id.is_empty() else ItemInfo.name_of(weapon.item_id),
		"defense": Combat.defense_of(player),
		"crit_chance": chance,
		"crit_percent": roundi(chance * 100.0),
	}


## Every skill, by unlock level then id: {skill_id, name, icon, unlock_level, unlocked,
## slot (index into PlayerState.skill_slots, -1 = in no slot), key ("Q" / "R" / ""),
## detail (muted second line)}.
static func skill_rows(player: PlayerState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for skill: SkillDef in skills_in_order():
		var unlocked: bool = player.level >= skill.unlock_level
		var slot: int = player.skill_slots.find(skill.id)
		out.append({
			"skill_id": skill.id,
			"name": skill.display_name,
			"icon": skill.icon,
			"unlock_level": skill.unlock_level,
			"unlocked": unlocked,
			"slot": slot,
			"key": slot_key(slot),
			"detail": skill_detail(skill, unlocked),
		})
	return out


## Every SkillDef, by unlock level then id.
static func skills_in_order() -> Array[SkillDef]:
	var out: Array[SkillDef] = []
	for skill_id: StringName in ContentDB.skill_ids():
		var skill: SkillDef = ContentDB.skill(skill_id)
		if skill != null:
			out.append(skill)
	out.sort_custom(func(a: SkillDef, b: SkillDef) -> bool:
		if a.unlock_level != b.unlock_level:
			return a.unlock_level < b.unlock_level
		return String(a.id) < String(b.id))
	return out


## Second line of a skill row: "Lv 2  12 stamina  3s" when unlocked, else "Unlocks at
## level 8".
static func skill_detail(skill: SkillDef, unlocked: bool) -> String:
	if not unlocked:
		return "Unlocks at level %d" % skill.unlock_level
	return "Lv %d  %d stamina  %ss" % [skill.unlock_level, roundi(skill.stamina_cost),
			seconds_text(skill.cooldown_ticks)]


## Ticks as seconds: whole seconds without decimals ("3"), else one decimal ("2.5").
static func seconds_text(ticks: int) -> String:
	var seconds: float = float(ticks) / float(ClockState.TICKS_PER_SECOND)
	if is_equal_approx(seconds, roundf(seconds)):
		return str(roundi(seconds))
	return "%.1f" % seconds


## The bound key of skill slot `slot`, short ("Q" / "R"); "" for none.
static func slot_key(slot: int) -> String:
	return KeyNames.short(SLOT_ACTIONS[slot]) if slot >= 0 and slot < SLOT_ACTIONS.size() else ""


## The command for the [+] button of `stat`, or null when no point can be spent on it
## (the button is hidden then).
static func spend_command(state: GameState, player_id: int, stat: StringName) -> Command:
	if state == null or not state.players.has(player_id):
		return null
	if not Progression.spend_check(state.players[player_id], stat).is_empty():
		return null
	var cmd: SpendStatPointCommand = SpendStatPointCommand.new(stat)
	cmd.player_id = player_id
	return cmd


## True when `skill_id` is a known skill unlocked at `player_id`'s level (it can be
## picked, dragged and assigned).
static func can_assign(state: GameState, player_id: int, skill_id: StringName) -> bool:
	if state == null or not state.players.has(player_id) or skill_id.is_empty():
		return false
	var skill: SkillDef = ContentDB.skill(skill_id)
	return skill != null and state.players[player_id].level >= skill.unlock_level


## The command for putting `skill_id` into skill slot `slot` (Q = 0, R = 1: a key press,
## a click on the slot with the skill picked, or a drop on the slot), or null: a locked
## or unknown skill, a slot out of range, or the skill already in that slot.
static func assign_command(state: GameState, player_id: int, slot: int, skill_id: StringName) -> Command:
	if slot < 0 or slot >= PlayerState.SKILL_SLOT_COUNT or not can_assign(state, player_id, skill_id):
		return null
	var player: PlayerState = state.players[player_id]
	if slot < player.skill_slots.size() and player.skill_slots[slot] == skill_id:
		return null
	var cmd: AssignSkillCommand = AssignSkillCommand.new(slot, skill_id)
	cmd.player_id = player_id
	return cmd
