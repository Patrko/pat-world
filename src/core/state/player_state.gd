class_name PlayerState
extends RefCounted
## One player's state. Default values are a new character (placeholders, tuned later).

const STAT_KEYS: Array[StringName] = [&"str", &"def", &"vit", &"agi"]
const DEFAULT_STAT: int = 5
## Skill slots (Q and R).
const SKILL_SLOT_COUNT: int = 2

var id: int = 0
## Name shown to the other players in a co-op world (JoinCommand); "" for the owner of a
## world that was never opened.
var name: String = ""
## World position in pixels.
var position: Vector2 = Vector2.ZERO
## One of Vector2i.UP / DOWN / LEFT / RIGHT.
var facing: Vector2i = Vector2i.DOWN
var hp: int = 100
## Derived from Vitality (Progression.max_hp_for); 100 at the default stats.
var max_hp: int = 100
## 0..100.
var hunger: float = 100.0
var stamina: float = 100.0
## Derived from Agility (Progression.max_stamina_for); 100 at the default stats.
var max_stamina: float = 100.0
## 1..Progression.MAX_LEVEL.
var level: int = 1
## XP gathered towards the next level (restarts at 0 on each level-up; see Progression).
var xp: int = 0
## Unspent stat points (Progression.STAT_POINTS_PER_LEVEL per level-up; SpendStatPointCommand).
var stat_points: int = 0
## Stat key (STAT_KEYS) -> points.
var stats: Dictionary[StringName, int] = {&"str": DEFAULT_STAT, &"def": DEFAULT_STAT, &"vit": DEFAULT_STAT, &"agi": DEFAULT_STAT}
var inventory: Inventory = Inventory.new()
## Selected hotbar slot, 0..Inventory.HOTBAR_SIZE - 1.
var hotbar_index: int = 0
## Equipment slot (ItemDef.EQUIP_SLOTS: weapon / shield / armor) -> item id; set by
## EquipCommand / UnequipCommand. Never dropped on fainting.
var equipment: Dictionary[StringName, StringName] = {}
var spawn_point: Vector2 = Vector2.ZERO

# Movement and survival bookkeeping (MoveCommand, SurvivalSystem).
## Sprint flag of the last accepted MoveCommand. The player only sprints (spends stamina,
## drains hunger faster) on ticks it actually moved; cleared when stamina runs out.
var is_sprinting: bool = false
## state.tick of the last MoveCommand that changed the position; -1 = never.
var last_move_tick: int = -1
## Fainted: ignores moves, survival paused, respawns when faint_ticks_left reaches 0.
var fainted: bool = false
var faint_ticks_left: int = 0
## Ticks until stamina regenerates again; set by SurvivalSystem.spend_stamina().
var stamina_regen_delay_ticks: int = 0
## True while hunger is 0 (starving_started was emitted for this stretch).
var starving: bool = false
## Ticks counted towards the next starvation HP loss.
var starvation_ticks: int = 0
## Ticks counted towards the next HP regeneration point.
var hp_regen_ticks: int = 0
## Ticks until the next action (gathering swing) is allowed; set by commands,
## decremented by CooldownSystem.
var action_cooldown_ticks: int = 0

# Combat (task 15; rules in Combat and Motion).
## Hits are ignored while > 0 (after a hit, during a dodge); decremented by CooldownSystem.
var invulnerable_ticks: int = 0
## Ticks until the next dodge is allowed; decremented by CooldownSystem.
var dodge_cooldown_ticks: int = 0
## Status effects the player has now (StatusEffects): effect -> (ticks left, id of the player
## who caused it).
var effects: Dictionary[StringName, Vector2i] = {}
## Forced motion (dodge dash, lunge, knockback): moved by forced_motion pixels per tick
## for forced_ticks_left more ticks by MotionSystem (see Motion). MoveCommands are
## accepted without moving while forced_ticks_left > 0.
var forced_motion: Vector2 = Vector2.ZERO
var forced_ticks_left: int = 0
## Skill whose hit lands when the forced motion ends (a lunge); &"" = none.
var forced_skill: StringName = &""
## Shield raised (SetBlockCommand); counts only while Combat.is_blocking() (a shield
## equipped or held, not fainted).
var blocking: bool = false
## Skill id per slot (SKILL_SLOT_COUNT entries; &"" = empty).
var skill_slots: Array[StringName] = [&"", &""]
## Skill id -> ticks until it can be used again (only running cooldowns are listed);
## decremented by CooldownSystem.
var skill_cooldowns: Dictionary[StringName, int] = {}

## Skill id -> ticks a running skill still needs (a whirl spins, a meteor falls), and where it
## was aimed (feet-centre pixels); run by SkillSystem.
var skill_ticks: Dictionary[StringName, int] = {}
var skill_targets: Dictionary[StringName, Vector2] = {}
## While > 0 the next hit is a critical one (ShadowStep); counted down by CooldownSystem.
var sure_crit_ticks: int = 0
## Hits landed towards the next star of a star sword (SpecialWeapons).
var combo_hits: int = 0

# NPCs, dialogue and quests (task 18; rules in Npcs, Dialogue, Quests, Trading).
## Quests, objective progress, tracked quest and dialogue flags.
var quests: QuestState = QuestState.new()
## NPC ids (NpcDef) this player has found (came near or talked to); the map marks them.
var found_npcs: Dictionary[StringName, bool] = {}
## Recipes unlocked for this player by quest rewards (on top of RecipeDef.unlocked).
var unlocked_recipes: Dictionary[StringName, bool] = {}
## Entity id of the NPC this player is talking to; 0 = not in a dialogue.
var dialogue_npc: int = 0
## Dialogue node shown (in that NPC's DialogueDef) while dialogue_npc != 0.
var dialogue_node: StringName = &""
## Entity id of the NPC whose shop this player has open; 0 = none (Trading).
var trading_npc: int = 0
## NPC id -> friendship, gift of the day, job and remarks (Friendship, Jobs, Barks).
var bonds: Dictionary[StringName, NpcBond] = {}
## GameState.tick of the last remark an NPC made to this player; -1 = never (Barks).
var last_bark_tick: int = -1
## Tick of the last mark on the map (PingCommand); -1 = none yet.
var last_ping_tick: int = -1

# Sleeping with several players (rules in Sleep).
## In a bed, waiting for the other players to go to bed too. Never true between steps in
## single-player: there the night is skipped at once.
var sleeping: bool = false
## The bed's tile while `sleeping`.
var bed_tile: Vector2i = Vector2i.ZERO

## Ticks until a teleporter can be used again (Teleporters); decremented by CooldownSystem.
var teleport_cooldown_ticks: int = 0
# Food effects, riding and fishing (rules in Buffs, Riding, Fishing).
## BuffDef id -> ticks left; counted down by BuffSystem.
var buffs: Dictionary[StringName, int] = {}
## Entity id of the animal this player rides; 0 = on foot.
var mount: int = 0
## The line is in the water at fishing_tile.
var fishing: bool = false
var fishing_tile: Vector2i = Vector2i.ZERO
## Ticks until the next bite.
var fishing_wait_ticks: int = 0
## While a fish bites: ticks left to press again; 0 = no bite.
var fishing_bite_ticks: int = 0
## Kills of the running streak and GameState.tick at which it ends (KillStreak).
var kill_streak: int = 0
var kill_streak_until: int = 0


func _init(p_id: int = 0) -> void:
	id = p_id


func to_dict() -> Dictionary:
	var stats_out: Dictionary = {}
	for key: StringName in stats:
		stats_out[String(key)] = stats[key]
	var equipment_out: Dictionary = {}
	for slot: StringName in equipment:
		equipment_out[String(slot)] = String(equipment[slot])
	var skill_slots_out: Array = []
	for skill_id: StringName in skill_slots:
		skill_slots_out.append(String(skill_id))
	var skill_cooldowns_out: Dictionary = {}
	for skill_id: StringName in skill_cooldowns:
		skill_cooldowns_out[String(skill_id)] = skill_cooldowns[skill_id]
	var skill_ticks_out: Dictionary = {}
	for skill_id: StringName in skill_ticks:
		skill_ticks_out[String(skill_id)] = skill_ticks[skill_id]
	var skill_targets_out: Dictionary = {}
	for skill_id: StringName in skill_targets:
		skill_targets_out[String(skill_id)] = SerialUtil.vec2_to(skill_targets[skill_id])
	var bonds_out: Dictionary = {}
	for npc_id: StringName in bonds:
		bonds_out[String(npc_id)] = bonds[npc_id].to_dict()
	var buffs_out: Dictionary = {}
	for buff_id: StringName in buffs:
		buffs_out[String(buff_id)] = buffs[buff_id]
	return {
		"id": id,
		"name": name,
		"position": SerialUtil.vec2_to(position),
		"facing": SerialUtil.vec2i_to(facing),
		"hp": hp,
		"max_hp": max_hp,
		"hunger": hunger,
		"stamina": stamina,
		"max_stamina": max_stamina,
		"level": level,
		"xp": xp,
		"stat_points": stat_points,
		"stats": stats_out,
		"inventory": inventory.to_dict(),
		"hotbar_index": hotbar_index,
		"equipment": equipment_out,
		"spawn_point": SerialUtil.vec2_to(spawn_point),
		"is_sprinting": is_sprinting,
		"last_move_tick": last_move_tick,
		"fainted": fainted,
		"faint_ticks_left": faint_ticks_left,
		"stamina_regen_delay_ticks": stamina_regen_delay_ticks,
		"starving": starving,
		"starvation_ticks": starvation_ticks,
		"hp_regen_ticks": hp_regen_ticks,
		"action_cooldown_ticks": action_cooldown_ticks,
		"invulnerable_ticks": invulnerable_ticks,
		"dodge_cooldown_ticks": dodge_cooldown_ticks,
		"effects": StatusEffects.to_dict(effects),
		"forced_motion": SerialUtil.vec2_to(forced_motion),
		"forced_ticks_left": forced_ticks_left,
		"forced_skill": String(forced_skill),
		"blocking": blocking,
		"skill_slots": skill_slots_out,
		"skill_cooldowns": skill_cooldowns_out,
		"skill_ticks": skill_ticks_out,
		"skill_targets": skill_targets_out,
		"sure_crit_ticks": sure_crit_ticks,
		"combo_hits": combo_hits,
		"quests": quests.to_dict(),
		"found_npcs": _sorted_strings(found_npcs.keys()),
		"unlocked_recipes": _sorted_strings(unlocked_recipes.keys()),
		"dialogue_npc": dialogue_npc,
		"dialogue_node": String(dialogue_node),
		"trading_npc": trading_npc,
		"bonds": bonds_out,
		"last_bark_tick": last_bark_tick,
		"last_ping_tick": last_ping_tick,
		"sleeping": sleeping,
		"bed_tile": SerialUtil.vec2i_to(bed_tile),
		"teleport_cooldown_ticks": teleport_cooldown_ticks,
		"buffs": buffs_out,
		"mount": mount,
		"fishing": fishing,
		"fishing_tile": SerialUtil.vec2i_to(fishing_tile),
		"fishing_wait_ticks": fishing_wait_ticks,
		"fishing_bite_ticks": fishing_bite_ticks,
		"kill_streak": kill_streak,
		"kill_streak_until": kill_streak_until,
	}


## Missing fields keep the new-character defaults.
static func from_dict(d: Dictionary) -> PlayerState:
	var p: PlayerState = PlayerState.new(SerialUtil.to_int(d.get("id"), 0))
	var saved_name: Variant = d.get("name")
	if saved_name is String:
		p.name = saved_name
	p.position = SerialUtil.vec2_from(d.get("position"), p.position)
	var saved_facing: Vector2i = SerialUtil.vec2i_from(d.get("facing"), p.facing)
	if absi(saved_facing.x) + absi(saved_facing.y) == 1:
		p.facing = saved_facing
	p.hp = SerialUtil.to_int(d.get("hp"), p.hp)
	p.max_hp = SerialUtil.to_int(d.get("max_hp"), p.max_hp)
	p.hunger = SerialUtil.to_float(d.get("hunger"), p.hunger)
	p.stamina = SerialUtil.to_float(d.get("stamina"), p.stamina)
	p.max_stamina = SerialUtil.to_float(d.get("max_stamina"), p.max_stamina)
	p.level = clampi(SerialUtil.to_int(d.get("level"), p.level), 1, Progression.MAX_LEVEL)
	p.xp = maxi(SerialUtil.to_int(d.get("xp"), p.xp), 0)
	p.stat_points = maxi(SerialUtil.to_int(d.get("stat_points"), 0), 0)
	var saved_stats: Dictionary = SerialUtil.to_dict(d.get("stats"))
	for key: Variant in saved_stats:
		var stat: StringName = SerialUtil.to_string_name(key)
		if not stat.is_empty():
			p.stats[stat] = SerialUtil.to_int(saved_stats[key], DEFAULT_STAT)
	p.inventory = Inventory.from_dict(SerialUtil.to_dict(d.get("inventory")))
	p.hotbar_index = clampi(SerialUtil.to_int(d.get("hotbar_index"), 0), 0, Inventory.HOTBAR_SIZE - 1)
	var saved_equipment: Dictionary = SerialUtil.to_dict(d.get("equipment"))
	for key: Variant in saved_equipment:
		var slot: StringName = SerialUtil.to_string_name(key)
		var item_id: StringName = SerialUtil.to_string_name(saved_equipment[key])
		if not slot.is_empty() and not item_id.is_empty():
			p.equipment[slot] = item_id
	p.spawn_point = SerialUtil.vec2_from(d.get("spawn_point"), p.spawn_point)
	p.is_sprinting = SerialUtil.to_bool(d.get("is_sprinting"), p.is_sprinting)
	p.last_move_tick = SerialUtil.to_int(d.get("last_move_tick"), p.last_move_tick)
	p.fainted = SerialUtil.to_bool(d.get("fainted"), p.fainted)
	p.faint_ticks_left = maxi(SerialUtil.to_int(d.get("faint_ticks_left"), p.faint_ticks_left), 0)
	p.stamina_regen_delay_ticks = maxi(SerialUtil.to_int(d.get("stamina_regen_delay_ticks"), 0), 0)
	p.starving = SerialUtil.to_bool(d.get("starving"), p.starving)
	p.starvation_ticks = maxi(SerialUtil.to_int(d.get("starvation_ticks"), 0), 0)
	p.hp_regen_ticks = maxi(SerialUtil.to_int(d.get("hp_regen_ticks"), 0), 0)
	p.action_cooldown_ticks = maxi(SerialUtil.to_int(d.get("action_cooldown_ticks"), 0), 0)
	p.invulnerable_ticks = maxi(SerialUtil.to_int(d.get("invulnerable_ticks"), 0), 0)
	p.dodge_cooldown_ticks = maxi(SerialUtil.to_int(d.get("dodge_cooldown_ticks"), 0), 0)
	p.effects = StatusEffects.from_dict(SerialUtil.to_dict(d.get("effects")))
	p.forced_motion = SerialUtil.vec2_from(d.get("forced_motion"), Vector2.ZERO)
	if not p.forced_motion.is_finite():
		p.forced_motion = Vector2.ZERO
	p.forced_ticks_left = maxi(SerialUtil.to_int(d.get("forced_ticks_left"), 0), 0)
	p.forced_skill = SerialUtil.to_string_name(d.get("forced_skill"))
	p.blocking = SerialUtil.to_bool(d.get("blocking"), false)
	var saved_slots: Array = SerialUtil.to_array(d.get("skill_slots"))
	for i: int in mini(saved_slots.size(), SKILL_SLOT_COUNT):
		p.skill_slots[i] = SerialUtil.to_string_name(saved_slots[i])
	var saved_cooldowns: Dictionary = SerialUtil.to_dict(d.get("skill_cooldowns"))
	for key: Variant in saved_cooldowns:
		var skill_id: StringName = SerialUtil.to_string_name(key)
		var ticks: int = SerialUtil.to_int(saved_cooldowns[key], 0)
		if not skill_id.is_empty() and ticks > 0:
			p.skill_cooldowns[skill_id] = ticks
	var saved_ticks: Dictionary = SerialUtil.to_dict(d.get("skill_ticks"))
	var saved_targets: Dictionary = SerialUtil.to_dict(d.get("skill_targets"))
	for key: Variant in saved_ticks:
		var running: StringName = SerialUtil.to_string_name(key)
		var running_ticks: int = SerialUtil.to_int(saved_ticks[key], 0)
		if not running.is_empty() and running_ticks > 0:
			p.skill_ticks[running] = running_ticks
	for key: Variant in saved_targets:
		var target: Vector2 = SerialUtil.vec2_from(saved_targets[key], Vector2(NAN, NAN))
		if p.skill_ticks.has(SerialUtil.to_string_name(key)) and target.is_finite():
			p.skill_targets[SerialUtil.to_string_name(key)] = target
	p.sure_crit_ticks = maxi(SerialUtil.to_int(d.get("sure_crit_ticks"), 0), 0)
	p.combo_hits = maxi(SerialUtil.to_int(d.get("combo_hits"), 0), 0)
	p.quests = QuestState.from_dict(SerialUtil.to_dict(d.get("quests")))
	for value: Variant in SerialUtil.to_array(d.get("found_npcs")):
		var npc_id: StringName = SerialUtil.to_string_name(value)
		if not npc_id.is_empty():
			p.found_npcs[npc_id] = true
	for value: Variant in SerialUtil.to_array(d.get("unlocked_recipes")):
		var recipe_id: StringName = SerialUtil.to_string_name(value)
		if not recipe_id.is_empty():
			p.unlocked_recipes[recipe_id] = true
	p.dialogue_npc = maxi(SerialUtil.to_int(d.get("dialogue_npc"), 0), 0)
	p.dialogue_node = SerialUtil.to_string_name(d.get("dialogue_node"))
	if p.dialogue_npc == 0:
		p.dialogue_node = &""
	p.trading_npc = maxi(SerialUtil.to_int(d.get("trading_npc"), 0), 0)
	var saved_bonds: Dictionary = SerialUtil.to_dict(d.get("bonds"))
	for key: Variant in saved_bonds:
		var bond_npc: StringName = SerialUtil.to_string_name(key)
		if not bond_npc.is_empty():
			p.bonds[bond_npc] = NpcBond.from_dict(SerialUtil.to_dict(saved_bonds[key]))
	p.last_bark_tick = maxi(SerialUtil.to_int(d.get("last_bark_tick"), -1), -1)
	p.last_ping_tick = maxi(SerialUtil.to_int(d.get("last_ping_tick"), -1), -1)
	p.sleeping = SerialUtil.to_bool(d.get("sleeping"), false)
	p.bed_tile = SerialUtil.vec2i_from(d.get("bed_tile"), Vector2i.ZERO)
	p.teleport_cooldown_ticks = maxi(SerialUtil.to_int(d.get("teleport_cooldown_ticks"), 0), 0)
	var saved_buffs: Dictionary = SerialUtil.to_dict(d.get("buffs"))
	for key: Variant in saved_buffs:
		var buff_id: StringName = SerialUtil.to_string_name(key)
		var buff_left: int = SerialUtil.to_int(saved_buffs[key], 0)
		if not buff_id.is_empty() and buff_left > 0:
			p.buffs[buff_id] = buff_left
	p.mount = maxi(SerialUtil.to_int(d.get("mount"), 0), 0)
	p.fishing = SerialUtil.to_bool(d.get("fishing"), false)
	p.fishing_tile = SerialUtil.vec2i_from(d.get("fishing_tile"), Vector2i.ZERO)
	p.fishing_wait_ticks = maxi(SerialUtil.to_int(d.get("fishing_wait_ticks"), 0), 0)
	p.fishing_bite_ticks = maxi(SerialUtil.to_int(d.get("fishing_bite_ticks"), 0), 0)
	p.kill_streak = maxi(SerialUtil.to_int(d.get("kill_streak"), 0), 0)
	p.kill_streak_until = maxi(SerialUtil.to_int(d.get("kill_streak_until"), 0), 0)
	return p


static func _sorted_strings(keys: Array) -> Array:
	var out: Array = []
	for key: Variant in keys:
		out.append(str(key))
	out.sort()
	return out
