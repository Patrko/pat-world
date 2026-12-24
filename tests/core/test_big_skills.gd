extends TestCase
## The skills of level 12, 15 and 18 (SPEC 11.7): SkillSystem, ShadowStep, and level 30.

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()
	f.sim.remove_system(EnemyAISystem)
	f.sim.remove_system(AnimalSystem)
	f.sim.remove_system(SpawnSystem)
	f.player.level = 18
	f.hold(&"iron_sword")


func _use(skill_id: StringName, aim: Vector2 = Vector2.RIGHT, distance: int = 0) -> Array[GameEvent]:
	f.player.skill_slots[0] = skill_id
	f.player.stamina = 100.0
	return f.step(UseSkillCommand.new(0, aim, distance))


func test_unlock_levels_and_cap() -> void:
	assert_eq([ContentDB.skill(&"whirlwind").unlock_level, ContentDB.skill(&"meteor_strike").unlock_level,
			ContentDB.skill(&"shadow_step").unlock_level], [12, 15, 18])
	f.player.level = 11
	f.player.xp = 0
	var events: Array[GameEvent] = Progression.add_xp(f.state, 1, Progression.xp_to_next(11), Progression.SOURCE_KILL)
	assert_eq(CombatFixture.of_type(events, &"skill_unlocked")[0].data["skill_id"], &"whirlwind")
	assert_eq(Progression.MAX_LEVEL, 30)
	f.player.level = 20
	assert_false(Progression.add_xp(f.state, 1, 10, Progression.SOURCE_KILL).is_empty(), "20 is not the end any more")


func test_whirlwind_hits_all_around_while_walking() -> void:
	var enemies: Array[EntityState] = [f.enemy(&"goblin", f.center() + Vector2(22, 0), 5000),
			f.enemy(&"goblin", f.center() + Vector2(-22, 0), 5000)]
	var events: Array[GameEvent] = _use(&"whirlwind")
	assert_true(SkillSystem.is_whirling(f.player))
	var start: Vector2 = f.player.position
	for i: int in 39:
		for enemy: EntityState in enemies:
			enemy.forced_ticks_left = 0
		events.append_array(f.step(MoveCommand.new(f.player.position + Vector2(0, 0.2), Vector2i.DOWN)))
	assert_eq(CombatFixture.of_type(events, &"skill_struck").size(), 8, "every 0.25 s for 2 s")
	assert_true(CombatFixture.of_type(events, &"enemy_hit").size() >= 14, "both, nearly every time")
	assert_true(f.player.position.y > start.y + 5.0, "it walks")
	assert_eq(CombatFixture.of_type(events, &"skill_ended").size(), 1)
	assert_true(f.player.skill_ticks.is_empty())
	assert_eq(CombatFixture.rejection(f.step(AttackCommand.new(Vector2.RIGHT))), "", "swings again afterwards")


func test_meteor_marks_falls_and_burns() -> void:
	var enemy: EntityState = f.enemy(&"goblin", f.center() + Vector2(80, 20), 5000)
	var friend: PlayerState = MapFixture.add_player(f.state, f.player.position + Vector2(80, 0), 2)
	var events: Array[GameEvent] = _use(&"meteor_strike", Vector2.RIGHT, 80)
	var mark: GameEvent = CombatFixture.of_type(events, &"skill_marked")[0]
	assert_eq([mark.data["ticks"], mark.data["radius"]], [16, 40.0])
	assert_almost_eq((mark.data["position"] as Vector2).distance_to(f.center() + Vector2(80, 0)), 0.0, 0.01)
	f.steps(14)
	assert_eq(enemy.hp, 5000, "not yet")
	events = f.steps(1)
	assert_eq(CombatFixture.of_type(events, &"explosion")[0].data["source"], &"meteor")
	assert_true(enemy.hp < 5000 - 60, "a big hit")
	assert_true(StatusEffects.has(enemy, StatusEffects.BURNING))
	assert_eq(friend.hp, friend.max_hp, "friends are safe")
	assert_true(friend.effects.is_empty())
	f.steps(500)
	mark = CombatFixture.of_type(_use(&"meteor_strike", Vector2.RIGHT, 900), &"skill_marked")[0]
	assert_almost_eq((mark.data["position"] as Vector2).x, f.center().x + 96.0, 0.01, "6 tiles at most")


func test_shadow_step_lands_behind_and_crits() -> void:
	assert_eq(CombatFixture.rejection(_use(&"shadow_step")), "no enemy there")
	var enemy: EntityState = f.enemy(&"goblin", f.center() + Vector2(60, 0), 5000)
	var events: Array[GameEvent] = _use(&"shadow_step")
	assert_eq(CombatFixture.of_type(events, &"shadow_stepped")[0].data["entity_id"], enemy.id)
	assert_true(f.center().x > Enemies.body_center(enemy).x, "behind it")
	assert_eq(f.player.facing, Vector2i.LEFT, "facing it")
	events = f.step(AttackCommand.new(Vector2.LEFT))
	assert_true(CombatFixture.of_type(events, &"enemy_hit")[0].data["crit"], "the next hit is critical")
	assert_eq(f.player.sure_crit_ticks, 0, "only the next")


func test_shadow_step_needs_sight_and_room() -> void:
	f.enemy(&"goblin", f.center() + Vector2(60, 0), 5000)
	f.place_wall(Vector2i(12, 10))
	assert_eq(CombatFixture.rejection(_use(&"shadow_step")), "no enemy there", "not through walls")
	f.state.world.structures.clear()
	f.place_wall(Vector2i(15, 10))
	assert_eq(CombatFixture.rejection(_use(&"shadow_step")), "", "beside it when behind is a wall")
	assert_false(Collision.is_box_blocked(f.state, f.player.position, Collision.PLAYER_BOX))


func test_running_skills_are_in_the_save() -> void:
	_use(&"meteor_strike", Vector2.RIGHT, 50)
	_use(&"whirlwind")
	f.player.sure_crit_ticks = 12
	f.player.combo_hits = 2
	var copy: PlayerState = f.reloaded().players[1]
	assert_eq(copy.skill_ticks, f.player.skill_ticks)
	assert_eq(copy.skill_targets, f.player.skill_targets)
	assert_eq([copy.sure_crit_ticks, copy.combo_hits], [12, 2])
	f.player.skill_ticks[&"no_such_skill"] = 5
	SaveSanitizer.drop_unknown_content(f.state)
	assert_false(f.player.skill_ticks.has(&"no_such_skill"))
	SurvivalSystem.faint(f.player)
	f.steps(1)
	assert_true(f.player.skill_ticks.is_empty(), "fainting ends them")


func test_leaving_ends_them() -> void:
	f.enemy(&"lava_golem", f.center() + Vector2(50, 0))
	_use(&"meteor_strike", Vector2.RIGHT, 50)
	_use(&"whirlwind")
	var events: Array[GameEvent] = Presence.leave(f.state, 1)
	assert_eq(CombatFixture.of_type(events, &"skill_ended").size(), 2, "whoever draws them hears it")
	Presence.enter(f.state, 1, "Ann")
	assert_eq([f.player.skill_ticks.size(), f.player.skill_targets.size()], [0, 0])
	assert_eq(CombatFixture.of_type(f.steps(60), &"skill_struck").size(), 0, "no meteor falls when it comes back")
