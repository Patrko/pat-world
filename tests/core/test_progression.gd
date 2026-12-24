extends TestCase
## Task 17a (SPEC 4.10): XP curve and level cap, level-ups with stat points and skill
## unlocks (auto-assigned to empty slots), SpendStatPointCommand and derived stats,
## Equip/UnequipCommand, the equipped weapon in combat, fainting keeps equipment, XP
## from kills, gathering and crafting, determinism.

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new(11)


func _types(events: Array[GameEvent]) -> Array:
	return events.map(func(e: GameEvent) -> StringName: return e.type)


## Skill ids whose unlock_level is `level`, sorted.
func _skills_at(level: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in ContentDB.skill_ids():
		if ContentDB.skill(id).unlock_level == level:
			out.append(id)
	return out


# --- XP curve and levels ---------------------------------------------------------

func test_curve_is_increasing_and_matches_the_formula() -> void:
	assert_eq([Progression.xp_to_next(1), Progression.xp_to_next(2), Progression.xp_to_next(3),
			Progression.xp_to_next(4)], [40, 80, 140, 220])
	for level: int in range(1, Progression.MAX_LEVEL):
		assert_eq(Progression.xp_to_next(level), 10 * (level * level + level + 2), "formula at %d" % level)
		if level > 1:
			assert_true(Progression.xp_to_next(level) > Progression.xp_to_next(level - 1), "increasing at %d" % level)
			assert_true(Progression.total_xp_for(level + 1) > Progression.total_xp_for(level), "total increasing")
	assert_eq(Progression.xp_to_next(Progression.MAX_LEVEL), 0, "nothing beyond the cap")
	assert_eq(Progression.total_xp_for(1), 0)
	assert_eq(Progression.total_xp_for(5), 480, "level 5: the first Hermit quests and about 30 kills")
	assert_eq(Progression.total_xp_for(20), 26980, "level 20 is long-term")
	assert_eq(Progression.total_xp_for(Progression.MAX_LEVEL), 90480, "level 30 needs the dragon and more")
	assert_eq(Progression.MAX_LEVEL, 30)


func test_single_level_up_at_the_threshold() -> void:
	var below: int = Progression.xp_to_next(1) - 1
	var events: Array[GameEvent] = Progression.add_xp(f.state, 1, below, Progression.SOURCE_GATHER)
	assert_eq(_types(events), [&"xp_gained"])
	assert_eq(events[0].data, {"amount": below, "source": "gather"})
	assert_eq([f.player.level, f.player.xp, f.player.stat_points], [1, below, 0])
	events = Progression.add_xp(f.state, 1, 1, Progression.SOURCE_CRAFT)
	var ups: Array[GameEvent] = CombatFixture.of_type(events, &"level_up")
	if assert_eq(ups.size(), 1):
		assert_eq(ups[0].data, {"level": 2, "points": 3})
		assert_eq(ups[0].player_id, 1)
	assert_eq([f.player.level, f.player.xp, f.player.stat_points], [2, 0, 3])


func test_multi_level_jump_grants_points_per_level() -> void:
	var events: Array[GameEvent] = Progression.add_xp(f.state, 1, 490, Progression.SOURCE_KILL)
	assert_eq([f.player.level, f.player.xp, f.player.stat_points], [5, 10, 12], "40+80+140+220 = 480, 10 left")
	var ups: Array = CombatFixture.of_type(events, &"level_up").map(
			func(e: GameEvent) -> Array: return [e.data["level"], e.data["points"]])
	assert_eq(ups, [[2, 3], [3, 6], [4, 9], [5, 12]], "one level_up per level, in order")
	assert_eq(events[0].type, &"xp_gained", "XP first")


func test_cap_at_max_level() -> void:
	f.player.level = Progression.MAX_LEVEL - 1
	var events: Array[GameEvent] = Progression.add_xp(f.state, 1, 100000, Progression.SOURCE_KILL)
	assert_eq(CombatFixture.of_type(events, &"level_up").size(), 1, "only to the cap")
	assert_eq([f.player.level, f.player.xp], [Progression.MAX_LEVEL, 0], "XP beyond the cap is dropped")
	assert_true(Progression.add_xp(f.state, 1, 50, Progression.SOURCE_KILL).is_empty(), "no XP at the cap")
	assert_eq([f.player.level, f.player.xp], [Progression.MAX_LEVEL, 0])


func test_add_xp_ignores_unknown_players_and_non_positive_amounts() -> void:
	assert_true(Progression.add_xp(f.state, 9, 50, Progression.SOURCE_KILL).is_empty())
	assert_true(Progression.add_xp(f.state, 1, 0, Progression.SOURCE_KILL).is_empty())
	assert_true(Progression.add_xp(f.state, 1, -5, Progression.SOURCE_KILL).is_empty())
	assert_eq(f.player.xp, 0)


func test_skills_unlock_and_fill_empty_slots() -> void:
	assert_false(_skills_at(2).is_empty(), "a skill unlocks at level 2 (Q filled early)")
	var events: Array[GameEvent] = Progression.add_xp(f.state, 1, Progression.xp_to_next(1), Progression.SOURCE_KILL)
	var unlocked: Array = CombatFixture.of_type(events, &"skill_unlocked").map(
			func(e: GameEvent) -> StringName: return e.data["skill_id"])
	assert_eq(unlocked, _skills_at(2))
	assert_eq(f.player.skill_slots[0], _skills_at(2)[0], "Q filled at level 2 without UI")
	var assigned: Array[GameEvent] = CombatFixture.of_type(events, &"skill_assigned")
	if assert_eq(assigned.size(), 1):
		assert_eq(assigned[0].data, {"slot": 0, "skill_id": _skills_at(2)[0], "slots": [String(_skills_at(2)[0]), ""]})
	assert_eq(_types(events), [&"xp_gained", &"level_up", &"skill_unlocked", &"skill_assigned"])
	# Up to level 8: every unlock in level order, the second fills R, later ones find no slot.
	events = Progression.add_xp(f.state, 1, Progression.total_xp_for(8) - Progression.total_xp_for(2),
			Progression.SOURCE_KILL)
	assert_eq(f.player.level, 8)
	var expected: Array[StringName] = []
	for level: int in range(3, 9):
		expected.append_array(_skills_at(level))
	unlocked = CombatFixture.of_type(events, &"skill_unlocked").map(
			func(e: GameEvent) -> StringName: return e.data["skill_id"])
	assert_eq(unlocked, expected, "lunge, spin slash, second wind")
	assert_eq(CombatFixture.of_type(events, &"skill_assigned").size(), 1, "only R was empty")
	assert_eq(f.player.skill_slots, [_skills_at(2)[0], expected[0]] as Array[StringName])


func test_unlocked_skill_already_in_a_slot_is_not_assigned_again() -> void:
	f.player.skill_slots[1] = _skills_at(2)[0]
	var events: Array[GameEvent] = Progression.add_xp(f.state, 1, Progression.xp_to_next(1), Progression.SOURCE_KILL)
	assert_eq(CombatFixture.of_type(events, &"skill_unlocked").size(), 1)
	assert_true(CombatFixture.of_type(events, &"skill_assigned").is_empty())
	assert_eq(f.player.skill_slots, [&"", _skills_at(2)[0]] as Array[StringName])


# --- stat points and derived stats -------------------------------------------------

func test_defaults_unchanged() -> void:
	var p: PlayerState = PlayerState.new(1)
	assert_eq(Progression.max_hp_for(PlayerState.DEFAULT_STAT), p.max_hp)
	assert_eq(Progression.max_stamina_for(PlayerState.DEFAULT_STAT), p.max_stamina)
	assert_eq([p.max_hp, p.max_stamina, p.hp, p.stamina, p.stat_points], [100, 100.0, 100, 100.0, 0])
	assert_eq(Progression.max_hp_for(6), 110)
	assert_eq(Progression.max_stamina_for(6), 105.0)


func test_spend_point_rules() -> void:
	assert_eq(CombatFixture.rejection(f.step(SpendStatPointCommand.new(&"str"))), "no stat points")
	f.player.stat_points = 2
	assert_eq(CombatFixture.rejection(f.step(SpendStatPointCommand.new(&"luck"))), "unknown stat")
	assert_eq(CombatFixture.rejection(f.step(SpendStatPointCommand.new(&""))), "unknown stat")
	var events: Array[GameEvent] = f.step(SpendStatPointCommand.new(&"str"))
	assert_eq(CombatFixture.rejection(events), "")
	var spent: Array[GameEvent] = CombatFixture.of_type(events, &"stat_spent")
	if assert_eq(spent.size(), 1):
		assert_eq(spent[0].data, {"stat": &"str", "value": 6, "points": 1})
	assert_eq([f.player.stats[&"str"], f.player.stat_points], [6, 1])
	f.step(SpendStatPointCommand.new(&"def"))
	assert_eq([f.player.stats[&"def"], f.player.stat_points], [6, 0])
	assert_eq(CombatFixture.rejection(f.step(SpendStatPointCommand.new(&"def"))), "no stat points")
	assert_eq(f.player.stats[&"def"], 6, "unchanged when rejected")
	f.player.stat_points = 1
	f.player.hp = 0
	assert_eq(CombatFixture.rejection(f.step(SpendStatPointCommand.new(&"vit"))), "player fainted")


func test_vitality_raises_max_hp_and_hp_by_the_same_delta() -> void:
	f.player.stat_points = 2
	f.player.hp = 80
	f.step(SpendStatPointCommand.new(&"vit"))
	assert_eq([f.player.stats[&"vit"], f.player.max_hp, f.player.hp], [6, 110, 90])
	f.player.hp = 110
	f.step(SpendStatPointCommand.new(&"vit"))
	assert_eq([f.player.max_hp, f.player.hp], [120, 120], "full HP stays full")


func test_agility_raises_max_stamina() -> void:
	f.player.stat_points = 1
	f.player.stamina = 40.0
	f.step(SpendStatPointCommand.new(&"agi"))
	assert_eq(f.player.stats[&"agi"], 6)
	assert_eq(f.player.max_stamina, 105.0)
	assert_true(f.player.stamina < 41.0, "current stamina not raised")
	assert_almost_eq(Combat.player_crit_chance(f.player), Combat.crit_chance(6))


func test_strength_and_defense_feed_combat() -> void:
	f.player.stat_points = 2
	var power: int = Combat.attack_power(f.player, Combat.fists())
	var defense: int = Combat.defense_of(f.player)
	f.step(SpendStatPointCommand.new(&"str"))
	f.step(SpendStatPointCommand.new(&"def"))
	assert_eq(Combat.attack_power(f.player, Combat.fists()), power + 1)
	assert_eq(Combat.defense_of(f.player), defense + 1)


# --- equipment ------------------------------------------------------------------

func test_equip_moves_the_item_into_its_slot() -> void:
	f.player.inventory.set_slot(3, ItemStack.new(&"stone_sword", 1))
	var events: Array[GameEvent] = f.step(EquipCommand.new(3))
	assert_eq(CombatFixture.rejection(events), "")
	assert_eq(f.player.equipment.get(&"weapon"), &"stone_sword")
	assert_null(f.player.inventory.get_slot(3), "slot emptied")
	var changed: Array[GameEvent] = CombatFixture.of_type(events, &"equipment_changed")
	if assert_eq(changed.size(), 1):
		assert_eq(changed[0].data, {"slot": &"weapon", "item_id": &"stone_sword"})
	assert_eq(CombatFixture.of_type(events, &"inventory_changed").size(), 1)


func test_equip_swaps_with_the_equipped_item() -> void:
	f.player.equipment[&"weapon"] = &"stone_sword"
	f.player.inventory.set_slot(5, ItemStack.new(&"iron_sword", 1))
	f.step(EquipCommand.new(5))
	assert_eq(f.player.equipment.get(&"weapon"), &"iron_sword")
	var back: ItemStack = f.player.inventory.get_slot(5)
	assert_eq([back.item_id, back.count], [&"stone_sword", 1], "old weapon back in the same slot")


func test_shield_and_armor_go_to_their_slots_and_count_for_defense() -> void:
	var base: int = Combat.defense_of(f.player)
	f.player.inventory.set_slot(0, ItemStack.new(&"wooden_shield", 1))
	f.player.inventory.set_slot(1, ItemStack.new(&"leather_armor", 1))
	f.step(EquipCommand.new(0))
	f.step(EquipCommand.new(1))
	assert_eq(f.player.equipment, {&"shield": &"wooden_shield", &"armor": &"leather_armor"} as Dictionary[StringName, StringName])
	assert_eq(Combat.defense_of(f.player), base + ContentDB.item(&"wooden_shield").defense
			+ ContentDB.item(&"leather_armor").defense)
	assert_eq(Combat.active_shield(f.player), ContentDB.item(&"wooden_shield"), "equipped shield blocks")


func test_equip_rejections() -> void:
	f.player.inventory.set_slot(0, ItemStack.new(&"wood", 5))
	f.player.inventory.set_slot(1, ItemStack.new(&"cooked_meat", 1))
	assert_eq(CombatFixture.rejection(f.step(EquipCommand.new(0))), "not equippable", "resource")
	assert_eq(CombatFixture.rejection(f.step(EquipCommand.new(1))), "not equippable", "food")
	assert_eq(CombatFixture.rejection(f.step(EquipCommand.new(2))), "slot empty")
	assert_eq(CombatFixture.rejection(f.step(EquipCommand.new(-1))), "slot out of range")
	assert_eq(CombatFixture.rejection(f.step(EquipCommand.new(Inventory.SIZE))), "slot out of range")
	f.player.inventory.set_slot(2, ItemStack.new(&"stone_sword", 1, {"note": 1}))
	assert_eq(CombatFixture.rejection(f.step(EquipCommand.new(2))), "cannot equip this stack")
	f.player.inventory.set_slot(3, ItemStack.new(&"iron_sword", 1))
	f.player.hp = 0
	assert_eq(CombatFixture.rejection(f.step(EquipCommand.new(3))), "player fainted")
	assert_true(f.player.equipment.is_empty())


func test_unequip_to_the_first_free_slot() -> void:
	f.player.equipment[&"armor"] = &"iron_armor"
	f.player.inventory.set_slot(0, ItemStack.new(&"wood", 5))
	var events: Array[GameEvent] = f.step(UnequipCommand.new(&"armor"))
	assert_eq(CombatFixture.rejection(events), "")
	assert_false(f.player.equipment.has(&"armor"))
	assert_eq(f.player.inventory.get_slot(1).item_id, &"iron_armor")
	var changed: Array[GameEvent] = CombatFixture.of_type(events, &"equipment_changed")
	if assert_eq(changed.size(), 1):
		assert_eq(changed[0].data, {"slot": &"armor", "item_id": &""})
	assert_eq(CombatFixture.rejection(f.step(UnequipCommand.new(&"armor"))), "nothing equipped")
	assert_eq(CombatFixture.rejection(f.step(UnequipCommand.new(&"hat"))), "unknown slot")
	assert_eq(CombatFixture.rejection(f.step(UnequipCommand.new(&""))), "unknown slot")


func test_unequip_rejected_when_the_inventory_is_full() -> void:
	f.player.equipment[&"weapon"] = &"iron_sword"
	for i: int in Inventory.SIZE:
		f.player.inventory.set_slot(i, ItemStack.new(&"stone", 99))
	assert_eq(CombatFixture.rejection(f.step(UnequipCommand.new(&"weapon"))), "inventory full")
	assert_eq(f.player.equipment.get(&"weapon"), &"iron_sword", "still equipped")


func test_equipped_weapon_swings_when_holding_a_non_weapon() -> void:
	f.player.equipment[&"weapon"] = &"iron_sword"
	for held: StringName in [&"", &"wood", &"cooked_meat", &"wooden_shield"]:
		f.hold(held)
		assert_eq(Combat.weapon_of(f.player).item_id, &"iron_sword", "holding '%s'" % held)
		assert_eq(Combat.melee_weapon(f.player).item_id, &"iron_sword", "skills too, holding '%s'" % held)
	f.hold(&"wood", 3)
	var slime: EntityState = f.enemy(&"slime", f.center() + Vector2(14, 0), 1000)
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	var swung: Array[GameEvent] = CombatFixture.of_type(events, &"attack_swung")
	if assert_eq(swung.size(), 1):
		assert_eq(swung[0].data["item"], &"iron_sword")
	assert_eq(f.player.action_cooldown_ticks, ContentDB.item(&"iron_sword").swing_cooldown_ticks - 1, "sword cooldown")
	assert_eq(CombatFixture.of_type(events, &"enemy_hit").size(), 1)
	assert_true(slime.hp < 1000)


func test_held_weapon_or_tool_keeps_priority() -> void:
	f.player.equipment[&"weapon"] = &"iron_sword"
	f.hold(&"spear")
	assert_eq(Combat.weapon_of(f.player).item_id, &"spear", "held weapon")
	f.hold(&"stone_axe")
	assert_eq(Combat.weapon_of(f.player).item_id, &"stone_axe", "held tool with weapon stats")
	f.hold(&"watering_can")
	assert_eq(Combat.weapon_of(f.player).item_id, &"", "held tool without weapon stats: fists")
	f.hold(&"bow")
	assert_eq(Combat.melee_weapon(f.player).item_id, &"", "a held bow is fists for skills")
	f.player.equipment.erase(&"weapon")
	f.hold(&"")
	assert_eq(Combat.weapon_of(f.player).item_id, &"", "nothing equipped: fists")


func test_equipped_bow_needs_ammo() -> void:
	f.player.equipment[&"weapon"] = &"bow"
	f.hold(&"wood")
	assert_eq(Combat.weapon_of(f.player).item_id, &"", "no arrows: fists")
	assert_eq(Combat.melee_weapon(f.player).item_id, &"", "a bow never swings for skills")
	f.player.inventory.set_slot(9, ItemStack.new(&"arrow", 3))
	assert_eq(Combat.weapon_of(f.player).item_id, &"bow", "with arrows it fires")


func test_fainting_keeps_equipment() -> void:
	f.player.inventory.set_slot(4, ItemStack.new(&"iron_sword", 1))
	f.player.inventory.set_slot(5, ItemStack.new(&"iron_armor", 1))
	f.player.inventory.set_slot(6, ItemStack.new(&"iron_shield", 1))
	for slot: int in [4, 5, 6]:
		f.step(EquipCommand.new(slot))
	for i: int in 6:
		f.player.inventory.set_slot(10 + i, ItemStack.new(&"stone", 10))
	f.player.hp = 0
	var events: Array[GameEvent] = f.steps(SurvivalSystem.FAINT_TICKS + 2)
	assert_eq(CombatFixture.of_type(events, &"player_respawned").size(), 1)
	assert_true(f.player.inventory.count_of(&"stone") < 60, "some stacks dropped")
	assert_eq(f.player.equipment, {&"weapon": &"iron_sword", &"armor": &"iron_armor", &"shield": &"iron_shield"}
			as Dictionary[StringName, StringName], "equipment kept")
	for id: int in f.state.entities:
		var e: EntityState = f.state.entities[id]
		assert_eq(e.def_id, &"stone", "only inventory stacks on the ground")


# --- XP sources -----------------------------------------------------------------

func test_kill_xp_goes_through_progression() -> void:
	f.hold(&"iron_sword")
	f.player.xp = Progression.xp_to_next(1) - 1
	f.enemy(&"slime", f.center() + Vector2(12, 0), 1)
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	var types: Array = _types(events)
	assert_true(types.find(&"enemy_killed") < types.find(&"xp_gained"), "kill, then XP")
	assert_true(types.find(&"xp_gained") < types.find(&"level_up"), "XP, then level-up")
	assert_eq([f.player.level, f.player.xp], [2, ContentDB.enemy(&"slime").xp - 1])


func test_gathering_xp_on_depletion_only() -> void:
	var tile: Vector2i = Vector2i(11, 10)
	MapFixture.set_node(f.state, tile, &"oak_tree")
	f.hold(&"iron_axe")
	var first: Array[GameEvent] = f.step(GatherCommand.new(tile))
	assert_true(CombatFixture.of_type(first, &"xp_gained").is_empty(), "a hit that does not deplete gives nothing")
	f.steps(Gathering.COOLDOWN_TICKS)
	var second: Array[GameEvent] = f.step(GatherCommand.new(tile))
	assert_eq(CombatFixture.of_type(second, &"node_depleted").size(), 1)
	var xp: Array[GameEvent] = CombatFixture.of_type(second, &"xp_gained")
	if assert_eq(xp.size(), 1):
		assert_eq(xp[0].data, {"amount": Progression.GATHER_XP, "source": "gather"})
	assert_eq(f.player.xp, Progression.GATHER_XP)


func test_crafting_xp_is_capped_per_command() -> void:
	f.player.inventory.add(&"wood", 20)
	f.player.inventory.add(&"fiber", 20)
	var one: Array[GameEvent] = f.step(CraftCommand.new(&"torch", 1))
	var xp: Array[GameEvent] = CombatFixture.of_type(one, &"xp_gained")
	if assert_eq(xp.size(), 1):
		assert_eq(xp[0].data, {"amount": Progression.CRAFT_XP_PER_CRAFT, "source": "craft"})
	var many: Array[GameEvent] = f.step(CraftCommand.new(&"torch", 10))
	assert_eq(CombatFixture.rejection(many), "")
	xp = CombatFixture.of_type(many, &"xp_gained")
	if assert_eq(xp.size(), 1):
		assert_eq(xp[0].data["amount"], Progression.CRAFT_XP_MAX_PER_COMMAND, "capped")
	assert_eq(f.player.xp, Progression.CRAFT_XP_PER_CRAFT + Progression.CRAFT_XP_MAX_PER_COMMAND)
	assert_true(CombatFixture.of_type(f.step(CraftCommand.new(&"torch", 50)), &"xp_gained").is_empty(),
			"a rejected craft gives nothing")


# --- commands, serialization, determinism -----------------------------------------

func test_commands_round_trip() -> void:
	for cmd: Command in [SpendStatPointCommand.new(&"vit"), EquipCommand.new(7), UnequipCommand.new(&"shield")]:
		var copy: Command = Command.from_dict(JSON.parse_string(JSON.stringify(cmd.to_dict())))
		if assert_not_null(copy, "%s rebuilt" % cmd.type_name()):
			assert_eq(copy.to_dict(), cmd.to_dict())
	var junk: Command = Command.from_dict({"type": "equip", "player_id": 1, "args": {"inventory_slot": "x"}})
	assert_eq(junk.validate(f.state), "slot out of range")
	junk = Command.from_dict({"type": "spend_stat_point", "player_id": 1, "args": {"stat": 4}})
	f.player.stat_points = 1
	assert_eq(junk.validate(f.state), "unknown stat")


func test_progression_fields_survive_a_save() -> void:
	Progression.add_xp(f.state, 1, 300, Progression.SOURCE_KILL)
	f.player.inventory.set_slot(2, ItemStack.new(&"iron_sword", 1))
	f.step(EquipCommand.new(2))
	f.step(SpendStatPointCommand.new(&"vit"))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(f.player.to_dict(), "", true, true))
	var p: PlayerState = PlayerState.from_dict(saved)
	assert_eq([p.level, p.xp, p.stat_points, p.max_hp, p.stats[&"vit"]],
			[f.player.level, f.player.xp, f.player.stat_points, f.player.max_hp, 6])
	assert_eq(p.equipment, f.player.equipment)
	assert_eq(p.skill_slots, f.player.skill_slots)


func _scripted_run() -> Array:
	var g: CombatFixture = CombatFixture.new(5)
	g.player.inventory.set_slot(3, ItemStack.new(&"stone_sword", 1))
	g.player.inventory.add(&"wood", 10)
	g.player.inventory.add(&"fiber", 10)
	g.player.xp = Progression.xp_to_next(1) - 5
	var log: Array = []
	g.enemy(&"slime", g.center() + Vector2(14, 0), 1)
	g.enemy(&"wolf", g.center() + Vector2(14, 6), 1)
	var script: Array = [EquipCommand.new(3), CraftCommand.new(&"torch", 3), AttackCommand.new(Vector2.RIGHT)]
	for t: int in 40:
		var cmd: Command = script[t] if t < script.size() else null
		if t == 20:
			cmd = AttackCommand.new(Vector2.RIGHT)
		if t == 30:
			cmd = SpendStatPointCommand.new(&"vit")
		for e: GameEvent in g.step(cmd):
			log.append([String(e.type), str(e.data)])
	return [g.state.to_dict(), log]


func test_progression_is_deterministic() -> void:
	var a: Array = _scripted_run()
	var b: Array = _scripted_run()
	assert_eq(a[0], b[0], "same end state")
	assert_eq(a[1], b[1], "same events")
	var types: Array = a[1].map(func(entry: Array) -> String: return entry[0])
	assert_true(types.has("level_up"), "the script levels up")
	assert_true(types.has("stat_spent"), "and spends a point")
