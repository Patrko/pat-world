extends Node
## Dev scene for the task 17b screenshots (levels, character panel, skill icons) in the
## real game. Capture it windowed with the capture tool, e.g.
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/progression_character.tscn --out=docs/screenshots/task17b_character.png --delay=0.6
## progression_character.tscn, progression_levelup.tscn and progression_hud_skills.tscn
## only differ in `shot`. Run normally it is a playable test bed (K, Tab, Q/R...).
##
## Before it instances main.tscn it stages a character by writing GameServer.state
## directly. Dev only: views never do this. At noon on an open patch near the spawn:
## level LEVEL with XP towards the next level, stats raised by hand with STAT_POINTS
## unspent, weapon / shield / armor equipped, the Q/R slots holding SKILL_SLOTS, a few
## items in the inventory with food selected (so attacks use the equipped weapon).
## Then, by `shot`:
## - character: the character panel opens (K) with Spin Slash picked (the Q/R keys or
##   a click on a slot would assign it); Second Wind (level 8) stays locked;
## - levelup: one XP short of level 6, a real CraftCommand (torches by hand, +1 XP)
##   levels the player up: the HUD toast "Level 6!", "+3 stat points (K)", "New skill:
##   Spin Slash" and the points hint;
## - hud_skills: the HUD alone, Power Strike on Q cooling down (half of its cooldown
##   left), Spin Slash ready on R.

const MAIN_SCENE: String = "res://main.tscn"
const LEVEL: int = 6
## Stat values after spending (all start at PlayerState.DEFAULT_STAT); with LEVEL 6 the
## player earned 15 points, 10 of them spent here.
const STATS: Dictionary[StringName, int] = {&"str": 9, &"def": 7, &"vit": 8, &"agi": 6}
const STAT_POINTS: int = 5
const XP: int = 140
const SKILL_SLOTS: Array[StringName] = [&"power_strike", &"lunge"]
const EQUIPMENT: Dictionary[StringName, StringName] = {
	&"weapon": &"iron_sword", &"shield": &"wooden_shield", &"armor": &"leather_armor",
}
## [item_id, count] per inventory slot from 0.
const INVENTORY: Array[Array] = [
	[&"stone_axe", 1], [&"cooked_meat", 4], [&"wood", 12], [&"fiber", 9],
	[&"torch", 3], [&"bandage", 2], [&"stone", 14], [&"berries", 6],
	[&"copper_sword", 1], [&"iron_armor", 1],
]
## Hotbar slot selected: the cooked meat (not a weapon, so the equipped sword counts).
const HOTBAR_INDEX: int = 1
const PICKED_SKILL: StringName = &"spin_slash"
## levelup: the level before, and the hand recipe crafted for the last XP point.
const LEVELUP_FROM: int = 5
const LEVELUP_RECIPE: StringName = &"torch"
## hud_skills: Spin Slash on R, Power Strike's cooldown left (ticks).
const HUD_SKILL_SLOTS: Array[StringName] = [&"power_strike", &"spin_slash"]
const COOLDOWN_LEFT: int = 34
## Free area around the stand tile (top-left offset, size).
const AREA_OFFSET: Vector2i = Vector2i(-2, -2)
const AREA_SIZE: Vector2i = Vector2i(5, 5)

@export_enum("character", "levelup", "hud_skills") var shot: String = "character"

var _main: Node = null
var _staged: bool = false


func _ready() -> void:
	var state: GameState = GameServer.state
	if state == null or not state.players.has(1):
		push_error("progression_preview: no game running")
		return
	_stage(state, state.players[1])
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	if shot == "levelup":
		var craft: CraftCommand = CraftCommand.new(LEVELUP_RECIPE, 1)
		craft.player_id = 1
		GameServer.submit(craft)


## character: opens the panel, then a frame later (once laid out) picks the skill.
func _process(_delta: float) -> void:
	if _staged or _main == null or shot != "character":
		return
	var panels: PanelManager = _main.get("panels") as PanelManager
	if panels == null:
		return
	if panels.open_panel() != PanelRules.CHARACTER:
		panels.open(PanelRules.CHARACTER)
		return
	panels.character_panel.pick(PICKED_SKILL)
	_staged = true


func _stage(state: GameState, player: PlayerState) -> void:
	state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	state.world.enemy_spawning = false
	var start: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(player.position))
	var path: Array[Vector2i] = DevPaths.plan(state, start, _is_open.bind(state))
	if not path.is_empty():
		player.position = DevPaths.stand_position(path[path.size() - 1])
	player.facing = Vector2i.DOWN
	player.level = LEVEL
	player.xp = XP
	player.stat_points = STAT_POINTS
	for stat: StringName in STATS:
		player.stats[stat] = STATS[stat]
	player.max_hp = Progression.max_hp_for(STATS[&"vit"])
	player.hp = player.max_hp - 12
	player.max_stamina = Progression.max_stamina_for(STATS[&"agi"])
	player.stamina = player.max_stamina - 20.0
	for i: int in PlayerState.SKILL_SLOT_COUNT:
		player.skill_slots[i] = SKILL_SLOTS[i]
	for slot: StringName in EQUIPMENT:
		player.equipment[slot] = EQUIPMENT[slot]
	for i: int in INVENTORY.size():
		var item_id: StringName = INVENTORY[i][0]
		var count: int = INVENTORY[i][1]
		player.inventory.set_slot(i, ItemStack.new(item_id, count))
	player.hotbar_index = HOTBAR_INDEX
	match shot:
		"levelup":
			player.level = LEVELUP_FROM
			player.xp = Progression.xp_to_next(LEVELUP_FROM) - 1
			player.stat_points = 0
		"hud_skills":
			for i: int in PlayerState.SKILL_SLOT_COUNT:
				player.skill_slots[i] = HUD_SKILL_SLOTS[i]
			player.stat_points = 0
			player.skill_cooldowns[HUD_SKILL_SLOTS[0]] = COOLDOWN_LEFT


func _is_open(tile: Vector2i, state: GameState) -> bool:
	return DevPaths.is_open_area(state, tile + AREA_OFFSET, AREA_SIZE)
