extends TestCase
## Skills (slots, unlocks, cooldowns, each shape) and the bow / ProjectileSystem.

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()


func _assign(slot: int, skill_id: StringName) -> String:
	return CombatFixture.rejection(f.step(AssignSkillCommand.new(slot, skill_id)))


func test_assign_skills() -> void:
	assert_eq(f.player.skill_slots, [&"", &""] as Array[StringName], "empty by default")
	assert_eq(_assign(0, &"power_strike"), "skill locked", "level 1")
	f.player.level = 8
	assert_eq(_assign(0, &"power_strike"), "")
	assert_eq(_assign(1, &"spin_slash"), "")
	assert_eq(f.player.skill_slots, [&"power_strike", &"spin_slash"] as Array[StringName])
	var events: Array[GameEvent] = f.step(AssignSkillCommand.new(1, &"power_strike"))
	assert_eq(f.player.skill_slots, [&"", &"power_strike"] as Array[StringName], "moved to the other slot")
	assert_eq(CombatFixture.of_type(events, &"skill_assigned")[0].data["slots"], ["", "power_strike"])
	assert_eq(_assign(2, &"lunge"), "slot out of range")
	assert_eq(_assign(0, &"no_such_skill"), "unknown skill")
	assert_eq(_assign(1, &""), "", "clearing")
	assert_eq(f.player.skill_slots[1], &"")


func test_use_skill_rules_and_cooldown() -> void:
	f.player.level = 2
	f.player.skill_slots[0] = &"power_strike"
	assert_eq(CombatFixture.rejection(f.step(UseSkillCommand.new(1))), "no skill in slot")
	assert_eq(CombatFixture.rejection(f.step(UseSkillCommand.new(5))), "slot out of range")
	var events: Array[GameEvent] = f.step(UseSkillCommand.new(0, Vector2.UP))
	assert_eq(CombatFixture.rejection(events), "")
	var used: GameEvent = CombatFixture.of_type(events, &"skill_used")[0]
	assert_eq([used.data["skill_id"], used.data["slot"], used.data["shape"]], [&"power_strike", 0, &"arc"])
	assert_eq(f.player.facing, Vector2i.UP)
	assert_almost_eq(f.player.stamina, 100.0 - 12.0, 0.0001, "skill stamina")
	var cooldown: int = ContentDB.skill(&"power_strike").cooldown_ticks
	assert_eq(f.player.skill_cooldowns.get(&"power_strike"), cooldown - 1, "counted down by CooldownSystem")
	f.steps(cooldown - 2)
	assert_eq(UseSkillCommand.new(0).validate(f.state), "skill on cooldown")
	f.sim.step()
	assert_false(f.player.skill_cooldowns.has(&"power_strike"), "entry removed at 0")
	assert_eq(UseSkillCommand.new(0).validate(f.state), "", "usable cooldown_ticks later")
	assert_eq(UseSkillCommand.new(0, Vector2(NAN, 1)).validate(f.state), "aim is not finite")
	f.player.stamina = 5.0
	assert_eq(UseSkillCommand.new(0).validate(f.state), "not enough stamina")
	f.player.stamina = 100.0
	f.player.level = 1
	assert_eq(UseSkillCommand.new(0).validate(f.state), "skill locked", "level dropped below the unlock")
	f.player.level = 2
	f.player.skill_slots[0] = &"no_such_skill"
	assert_eq(UseSkillCommand.new(0).validate(f.state), "unknown skill")
	f.player.fainted = true
	assert_eq(UseSkillCommand.new(0).validate(f.state), "player fainted")


func test_power_strike_multiplies_power() -> void:
	f.player.level = 2
	f.player.skill_slots[0] = &"power_strike"
	f.hold(&"iron_sword")
	var skeleton: EntityState = f.enemy(&"skeleton", f.center() + Vector2(12, 0), 1000)
	var events: Array[GameEvent] = f.step(UseSkillCommand.new(0, Vector2.RIGHT))
	var hit: GameEvent = CombatFixture.of_type(events, &"enemy_hit")[0]
	var damage: int = hit.data["damage"]
	# (5 + 18) x 2 = 46 - 4 defense = 42 +-10%.
	if hit.data["crit"]:
		assert_true(damage >= 56 and damage <= 70, "crit %d" % damage)
	else:
		assert_true(damage >= 38 and damage <= 46, "damage %d" % damage)
	assert_eq(skeleton.hp, 1000 - damage)
	assert_eq(f.player.action_cooldown_ticks, 0, "skills do not use the attack cooldown")


func test_spin_slash_hits_all_around() -> void:
	f.player.level = 6
	f.player.skill_slots[1] = &"spin_slash"
	var c: Vector2 = f.center()
	var ids: Array = []
	for offset: Vector2 in [Vector2(15, 0), Vector2(-15, 0), Vector2(0, 18), Vector2(0, -18)]:
		ids.append(f.enemy(&"slime", c + offset, 100).id)
	var far: EntityState = f.enemy(&"slime", c + Vector2(-35, 0), 100)
	var events: Array[GameEvent] = f.step(UseSkillCommand.new(1, Vector2.RIGHT))
	var hit_ids: Array = []
	for e: GameEvent in CombatFixture.of_type(events, &"enemy_hit"):
		hit_ids.append(e.data["entity_id"])
	assert_eq(hit_ids, ids, "every enemy within 24 px, behind too")
	assert_eq(far.hp, 100)


func test_lunge_dashes_then_strikes() -> void:
	f.player.level = 4
	f.player.skill_slots[0] = &"lunge"
	f.hold(&"iron_sword")
	var c: Vector2 = f.center()
	var near_start: EntityState = f.enemy(&"slime", c + Vector2(-12, 0), 100)
	var at_end: EntityState = f.enemy(&"slime", c + Vector2(56, 0), 100)
	var start: Vector2 = f.player.position
	var events: Array[GameEvent] = f.step(UseSkillCommand.new(0, Vector2.RIGHT))
	assert_eq(CombatFixture.of_type(events, &"enemy_hit").size(), 0, "no hit when the lunge starts")
	assert_eq(f.player.forced_skill, &"lunge")
	assert_eq(DodgeCommand.new(Vector2.RIGHT).validate(f.state), "already dashing", "no dodge during the lunge")
	events = f.steps(Motion.DASH_TICKS - 1)
	assert_eq(f.player.position, start + Vector2(40, 0), "dashed dash_px")
	var struck: Array[GameEvent] = CombatFixture.of_type(events, &"skill_struck")
	assert_eq(struck.size(), 1, "one strike when the dash ends")
	assert_eq(struck[0].data["aim"], Vector2.RIGHT)
	var hits: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_hit")
	assert_eq(hits.size(), 1)
	assert_eq(hits[0].data["entity_id"], at_end.id, "the enemy where the dash ended")
	assert_eq(near_start.hp, 100)
	assert_eq(f.player.forced_skill, &"")
	assert_eq(f.player.invulnerable_ticks, 0, "a lunge gives no invulnerability")


func test_second_wind_heals() -> void:
	f.player.level = 8
	f.player.skill_slots[0] = &"second_wind"
	f.player.hp = 50
	var events: Array[GameEvent] = f.step(UseSkillCommand.new(0))
	assert_eq(CombatFixture.of_type(events, &"skill_used")[0].data["healed"], 30)
	assert_eq(f.player.hp, 80, "30% of 100")
	f.player.skill_cooldowns.clear()
	f.player.hp = 95
	events = f.step(UseSkillCommand.new(0))
	assert_eq(f.player.hp, 100, "capped at max")
	assert_eq(CombatFixture.of_type(events, &"skill_used")[0].data["healed"], 5)


func test_bow_needs_and_consumes_arrows() -> void:
	f.hold(&"bow")
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	assert_eq(CombatFixture.rejection(events), "no ammo")
	f.player.inventory.set_slot(10, ItemStack.new(&"arrow", 3))
	events = f.step(AttackCommand.new(Vector2.RIGHT))
	assert_eq(CombatFixture.rejection(events), "")
	assert_eq(f.player.inventory.count_of(&"arrow"), 2, "one arrow used")
	assert_eq(CombatFixture.of_type(events, &"inventory_changed").size(), 1)
	assert_eq(CombatFixture.of_type(events, &"attack_swung")[0].data["ranged"], true)
	var spawned: Array[GameEvent] = CombatFixture.of_type(events, &"projectile_spawned")
	if not assert_eq(spawned.size(), 1):
		return
	assert_eq([spawned[0].data["def_id"], spawned[0].data["team"], spawned[0].data["owner"]],
			[&"arrow", &"player", 1])
	var arrow: EntityState = f.state.entities[spawned[0].data["entity_id"]]
	assert_eq(arrow.kind, EntityState.KIND_PROJECTILE)
	assert_eq(arrow.velocity, Vector2(8, 0), "160 px/s")
	assert_eq(arrow.position, f.center() + Vector2(8, 0), "first step in the firing tick")
	f.sim.step()
	assert_eq(arrow.position, f.center() + Vector2(16, 0))
	assert_eq(f.player.action_cooldown_ticks, 16 - 2, "bow cooldown")


func test_arrow_range_limit() -> void:
	f.hold(&"bow")
	f.player.inventory.set_slot(10, ItemStack.new(&"arrow", 1))
	var c: Vector2 = f.center()
	var beyond: EntityState = f.enemy(&"slime", c + Vector2(167, 0), 100) # edge at 162
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	var id: int = CombatFixture.of_type(events, &"projectile_spawned")[0].data["entity_id"]
	events = f.steps(18)
	assert_true(f.state.entities.has(id), "still flying after 19 ticks")
	events = f.steps(1)
	assert_false(f.state.entities.has(id), "gone after 160 px")
	var removed: Array[GameEvent] = CombatFixture.of_type(events, &"projectile_removed")
	assert_eq([removed[0].data["reason"], removed[0].data["position"]], ["range", c + Vector2(160, 0)])
	assert_eq(beyond.hp, 100, "out of range")


func test_arrow_hits_the_first_enemy() -> void:
	# Projectile geometry only: the AI would move the targets.
	f.sim.remove_system(EnemyAISystem)
	f.hold(&"bow")
	f.player.inventory.set_slot(10, ItemStack.new(&"arrow", 1))
	var c: Vector2 = f.center()
	var first: EntityState = f.enemy(&"wolf", c + Vector2(60, 0), 100)
	var first_start: Vector2 = first.position
	var second: EntityState = f.enemy(&"wolf", c + Vector2(80, 0), 100)
	var at_range: EntityState = f.enemy(&"slime", c + Vector2(-165, 0), 100)
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	events.append_array(f.steps(10))
	var hits: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_hit")
	assert_eq(hits.size(), 1, "one hit")
	assert_eq(hits[0].data["entity_id"], first.id)
	var damage: int = hits[0].data["damage"]
	# bow 8 + str 5 = 13 - wolf defense 2 = 11 +-10%.
	assert_true(damage >= 10 and damage <= 18, "damage %d" % damage)
	assert_eq(second.hp, 100, "the arrow stopped at the first enemy")
	var removed: Array[GameEvent] = CombatFixture.of_type(events, &"projectile_removed")
	assert_eq(removed[0].data["reason"], "hit")
	var pos: Vector2 = removed[0].data["position"]
	var dist: float = pos.distance_to(c + Vector2(60, 0))
	assert_true(dist <= 6.0 + ProjectileSystem.PROJECTILE_RADIUS_PX + 0.001 and dist > 6.0 - ProjectileSystem.SUBSTEP_PX,
			"stopped at the body edge: %s" % dist)
	assert_eq(first.position, first_start + Vector2(Motion.KNOCKBACK_DISTANCE_PX, 0), "pushed along the flight")
	# The far edge of the range still hits: body edge at 160 px.
	f.player.action_cooldown_ticks = 0
	f.player.inventory.set_slot(10, ItemStack.new(&"arrow", 1))
	f.step(AttackCommand.new(Vector2.LEFT))
	events = f.steps(20)
	assert_eq(CombatFixture.of_type(events, &"enemy_hit").size(), 1, "hit at the very end of the range")
	assert_true(at_range.hp < 100)


func test_arrow_stops_at_a_wall_and_flies_over_water() -> void:
	f.hold(&"bow")
	f.player.inventory.set_slot(10, ItemStack.new(&"arrow", 2))
	MapFixture.set_water(f.state, Vector2i(12, 10))
	f.place_wall(Vector2i(15, 10))
	var behind_wall: EntityState = f.enemy(&"slime", Vector2(260, 165), 100)
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	events.append_array(f.steps(10))
	var removed: Array[GameEvent] = CombatFixture.of_type(events, &"projectile_removed")
	if not assert_eq(removed.size(), 1):
		return
	assert_eq(removed[0].data["reason"], "blocked")
	assert_eq(removed[0].data["position"], Vector2(240, 165), "at the wall's edge, over the water")
	assert_eq(behind_wall.hp, 100)
	# Up and out of the map.
	f.player.action_cooldown_ticks = 0
	f.player.position = Vector2(168, 40)
	f.step(AttackCommand.new(Vector2.UP))
	events = f.steps(30)
	removed = CombatFixture.of_type(events, &"projectile_removed")
	assert_eq(removed[0].data["reason"], "blocked", "the map edge stops it")


func test_enemy_projectile_hits_players() -> void:
	f.player.hp = 1000
	f.player.max_hp = 1000
	var c: Vector2 = f.center()
	var spear: EntityState = ProjectileSystem.spawn(f.state, ProjectileSystem.TEAM_ENEMY, 99, &"goblin_spear",
			c + Vector2(40, 0), Vector2.LEFT, 120.0, 96.0, 20, 0.0)
	var slime: EntityState = f.enemy(&"slime", c + Vector2(20, 0), 100)
	var start: Vector2 = f.player.position
	var events: Array[GameEvent] = f.steps(10)
	assert_eq(slime.hp, 100, "enemy projectiles pass enemies")
	var hit: Array[GameEvent] = CombatFixture.of_type(events, &"player_hit")
	assert_eq(hit.size(), 1)
	assert_false(f.state.entities.has(spear.id))
	assert_eq(f.player.position, start + Vector2(-Motion.KNOCKBACK_DISTANCE_PX, 0), "knocked back along the flight")
	var damage: int = hit[0].data["damage"]
	assert_true(damage >= 13 and damage <= 17, "20 - 5 defense +-10%%: %d" % damage)


func test_projectile_round_trip() -> void:
	var arrow: EntityState = ProjectileSystem.spawn(f.state, ProjectileSystem.TEAM_PLAYER, 1, &"arrow",
			Vector2(10, 20), Vector2(3, 4), 160.0, 150.0, 13, 0.07)
	var restored: EntityState = EntityState.from_dict(JSON.parse_string(JSON.stringify(arrow.to_dict(), "", true, true)))
	assert_eq(restored.to_dict(), arrow.to_dict())
	assert_eq([ProjectileSystem.team_of(restored), ProjectileSystem.owner_of(restored),
			ProjectileSystem.power_of(restored), ProjectileSystem.range_left_of(restored)],
			[&"player", 1, 13, 150.0])
	assert_almost_eq(ProjectileSystem.crit_chance_of(restored), 0.07)

