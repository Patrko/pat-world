extends TestCase
## CharacterModel (task 17b): the character panel's numbers against the core's own
## functions (Progression, Combat) and hand-computed values for several stat sets, the
## XP bar fraction and text up to the level cap, stat and skill rows, and which
## command the [+] buttons and skill assignment produce.

const START: Vector2 = Vector2(168, 168)

var _state: GameState
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 3)
	_player = MapFixture.add_player(_state, START)


func _set_stats(str_value: int, def_value: int, vit_value: int, agi_value: int) -> void:
	_player.stats[&"str"] = str_value
	_player.stats[&"def"] = def_value
	_player.stats[&"vit"] = vit_value
	_player.stats[&"agi"] = agi_value


## Asserts the derived values equal the core's functions and the expected numbers.
func _assert_derived(expected: Dictionary, msg: String) -> void:
	var d: Dictionary = CharacterModel.derived(_player)
	var weapon: Combat.Weapon = Combat.weapon_of(_player)
	assert_eq(d["max_hp"], Progression.max_hp_for(Combat.stat(_player, &"vit")), msg + ": max hp = core")
	assert_eq(d["max_stamina"], roundi(Progression.max_stamina_for(Combat.stat(_player, &"agi"))),
			msg + ": max stamina = core")
	assert_eq(d["attack"], Combat.attack_power(_player, weapon), msg + ": attack = core")
	assert_eq(d["defense"], Combat.defense_of(_player), msg + ": defense = core")
	assert_almost_eq(d["crit_chance"], Combat.player_crit_chance(_player), 0.00001, msg + ": crit = core")
	for key: String in expected:
		assert_eq(d[key], expected[key], "%s: %s" % [msg, key])


func test_derived_values_at_the_defaults() -> void:
	_assert_derived({"max_hp": 100, "max_stamina": 100, "attack": 6, "weapon_id": &"",
			"weapon_name": "Fists", "defense": 5, "crit_percent": 5}, "new character, bare hands")
	assert_eq(CharacterModel.derived(_player)["max_hp"], _player.max_hp, "matches the state's max HP")


func test_derived_values_with_raised_stats_and_full_equipment() -> void:
	_set_stats(9, 7, 8, 6)
	_player.equipment[&"weapon"] = &"iron_sword"
	_player.equipment[&"shield"] = &"wooden_shield"
	_player.equipment[&"armor"] = &"leather_armor"
	_player.inventory.set_slot(0, ItemStack.new(&"cooked_meat", 2))
	_player.hotbar_index = 0
	_assert_derived({"max_hp": 130, "max_stamina": 105, "attack": 9 + 18, "weapon_id": &"iron_sword",
			"weapon_name": "Iron Sword", "defense": 7 + 2 + 3, "crit_percent": 6},
			"food held: the equipped sword counts")


func test_derived_attack_uses_a_held_tool_before_the_equipped_weapon() -> void:
	_set_stats(12, 3, 15, 20)
	_player.equipment[&"weapon"] = &"iron_sword"
	_player.equipment[&"armor"] = &"iron_armor"
	_player.inventory.set_slot(2, ItemStack.new(&"stone_axe", 1))
	_player.hotbar_index = 2
	var axe: ItemDef = ContentDB.item(&"stone_axe")
	_assert_derived({"max_hp": 200, "max_stamina": 175, "attack": 12 + axe.damage, "weapon_id": &"stone_axe",
			"weapon_name": "Stone Axe", "defense": 3 + 7, "crit_percent": 20}, "axe held")


func test_crit_chance_is_capped() -> void:
	_set_stats(5, 5, 5, 60)
	_assert_derived({"max_stamina": 375, "crit_percent": 50}, "agility 60")


func test_derived_follows_spent_points() -> void:
	_player.stat_points = 2
	Progression.spend_stat_point(_player, &"vit")
	Progression.spend_stat_point(_player, &"agi")
	var d: Dictionary = CharacterModel.derived(_player)
	assert_eq(d["max_hp"], _player.max_hp, "max HP after Vitality")
	assert_eq(d["max_hp"], 110)
	assert_eq(d["max_stamina"], roundi(_player.max_stamina), "max stamina after Agility")
	assert_eq(d["crit_percent"], 6)


func test_xp_bar_fraction_and_text() -> void:
	assert_almost_eq(CharacterModel.xp_fraction(1, 0), 0.0)
	assert_eq(CharacterModel.xp_text(1, 0), "0/40 XP")
	assert_almost_eq(CharacterModel.xp_fraction(1, 20), 0.5)
	assert_almost_eq(CharacterModel.xp_fraction(6, 220), 0.5, 0.00001, "440 to level 7")
	assert_eq(CharacterModel.xp_text(6, 140), "140/440 XP")
	assert_eq(CharacterModel.xp_text(19, 1910), "1910/%d XP" % Progression.xp_to_next(19))
	assert_almost_eq(CharacterModel.xp_fraction(19, 1910), 0.5)
	assert_almost_eq(CharacterModel.xp_fraction(3, 9999), 1.0, 0.00001, "clamped")
	assert_almost_eq(CharacterModel.xp_fraction(Progression.MAX_LEVEL, 0), 1.0, 0.00001, "cap: full")
	assert_eq(CharacterModel.xp_text(Progression.MAX_LEVEL, 0), CharacterModel.MAX_TEXT)
	assert_eq(CharacterModel.level_text(7), "Level 7")


func test_points_text() -> void:
	assert_eq(CharacterModel.points_text(0), "")
	assert_eq(CharacterModel.points_text(1), "1 point to spend")
	assert_eq(CharacterModel.points_text(5), "5 points to spend")


func test_stat_rows_name_value_hint_and_spend() -> void:
	_set_stats(9, 7, 8, 6)
	var rows: Array[Dictionary] = CharacterModel.stat_rows(_player)
	assert_eq(rows.size(), 4)
	var names: Array[String] = []
	for row: Dictionary in rows:
		names.append(str(row["name"]))
		assert_false(row["can_spend"], "no points: no [+]")
		assert_false(str(row["hint"]).is_empty(), "every stat has a hint")
	assert_eq(names, ["Strength", "Defense", "Vitality", "Agility"] as Array[String])
	assert_eq(rows[0]["value"], 9)
	assert_eq(rows[3]["value"], 6)
	assert_eq(rows[0]["hint"], "Melee and arrow damage")
	_player.stat_points = 1
	for row: Dictionary in CharacterModel.stat_rows(_player):
		assert_true(row["can_spend"], "a point: every [+] shows")


func test_skill_rows_order_lock_and_slots() -> void:
	_player.level = 6
	_player.skill_slots[0] = &"power_strike"
	_player.skill_slots[1] = &"spin_slash"
	var rows: Array[Dictionary] = CharacterModel.skill_rows(_player)
	var ids: Array[StringName] = []
	for row: Dictionary in rows:
		ids.append(SerialUtil.to_string_name(row["skill_id"]))
	assert_eq(ids, [&"power_strike", &"lunge", &"spin_slash", &"second_wind", &"whirlwind", &"meteor_strike",
			&"shadow_step"] as Array[StringName],
			"by unlock level")
	assert_eq(rows[0]["key"], "Q")
	assert_eq(rows[0]["slot"], 0)
	assert_eq(rows[1]["key"], "", "lunge in no slot")
	assert_eq(rows[2]["key"], "R")
	assert_true(rows[2]["unlocked"], "level 6 unlocks spin slash")
	assert_false(rows[3]["unlocked"], "second wind at 8")
	assert_eq(rows[0]["detail"], "Lv 2  12 stamina  3s")
	assert_eq(rows[3]["detail"], "Unlocks at level 8")
	assert_eq(rows[0]["icon"], &"skill_power_strike")
	for row: Dictionary in rows:
		assert_true(UiAssets.has_skill_icon(SerialUtil.to_string_name(row["icon"])), "icon %s drawn" % row["icon"])
	assert_eq(CharacterModel.seconds_text(50), "2.5")


func test_plus_button_sends_spend_stat_point() -> void:
	assert_null(CharacterModel.spend_command(_state, 1, &"str"), "no points")
	_player.stat_points = 3
	var cmd: Command = CharacterModel.spend_command(_state, 1, &"vit")
	if assert_true(cmd is SpendStatPointCommand, "SpendStatPointCommand"):
		var spend: SpendStatPointCommand = cmd
		assert_eq(spend.stat, &"vit")
		assert_eq(spend.player_id, 1)
		assert_eq(cmd.validate(_state), "")
	assert_null(CharacterModel.spend_command(_state, 1, &"luck"), "unknown stat")
	assert_null(CharacterModel.spend_command(_state, 2, &"str"), "unknown player")


func test_assign_skill_commands() -> void:
	_player.level = 4
	_player.skill_slots[0] = &"power_strike"
	var cmd: Command = CharacterModel.assign_command(_state, 1, 1, &"lunge")
	if assert_true(cmd is AssignSkillCommand, "AssignSkillCommand"):
		var assign: AssignSkillCommand = cmd
		assert_eq(assign.slot, 1)
		assert_eq(assign.skill_id, &"lunge")
		assert_eq(assign.player_id, 1)
		assert_eq(cmd.validate(_state), "")
	assert_null(CharacterModel.assign_command(_state, 1, 0, &"power_strike"), "already in Q")
	var move: Command = CharacterModel.assign_command(_state, 1, 1, &"power_strike")
	assert_true(move is AssignSkillCommand, "Q -> R moves it")
	assert_null(CharacterModel.assign_command(_state, 1, 0, &"spin_slash"), "locked at level 4")
	assert_false(CharacterModel.can_assign(_state, 1, &"spin_slash"))
	assert_null(CharacterModel.assign_command(_state, 1, 2, &"lunge"), "slot out of range")
	assert_null(CharacterModel.assign_command(_state, 1, 0, &"nope"), "unknown skill")
