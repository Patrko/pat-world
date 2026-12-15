extends TestCase
## Player side of combat (task 15a): taking damage, invulnerability, knockback,
## fainting, blocking and dodging, and the pure motion functions for prediction.

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()


func _hit(raw: int, source: Vector2) -> Array[GameEvent]:
	return Combat.damage_player(f.state, 1, raw, source)


func test_damage_applies_defense_and_minimum() -> void:
	f.player.equipment[&"armor"] = &"leather_armor"
	assert_eq(Combat.defense_of(f.player), 8, "def 5 + leather armor 3")
	f.player.equipment[&"shield"] = &"wooden_shield"
	assert_eq(Combat.defense_of(f.player), 10, "+ equipped shield 2")
	f.player.equipment.erase(&"shield")
	var events: Array[GameEvent] = _hit(20, f.center() + Vector2(10, 0))
	var hit: Array[GameEvent] = CombatFixture.of_type(events, &"player_hit")
	if not assert_eq(hit.size(), 1):
		return
	var damage: int = hit[0].data["damage"]
	assert_true(damage >= 11 and damage <= 13, "20 - 8 = 12 +-10%%: %d" % damage)
	assert_eq(hit[0].data["hp_left"], 100 - damage)
	assert_eq(hit[0].data["source"], f.center() + Vector2(10, 0))
	assert_false(hit[0].data["blocked"])
	assert_eq(f.player.hp, 100 - damage)
	f.player.invulnerable_ticks = 0
	_hit(1, Vector2.ZERO)
	assert_eq(f.player.hp, 100 - damage - 1, "minimum 1")


func test_player_invulnerability_window() -> void:
	f.player.hp = 1000
	f.player.max_hp = 1000
	assert_eq(_hit(10, Vector2.ZERO).size(), 1)
	var hp: int = f.player.hp
	for i: int in Combat.PLAYER_HIT_INVULNERABLE_TICKS:
		f.sim.step()
		var events: Array[GameEvent] = _hit(10, Vector2.ZERO)
		if i < Combat.PLAYER_HIT_INVULNERABLE_TICKS - 1:
			assert_eq(events.size(), 0, "ignored %d tick(s) later" % (i + 1))
			assert_eq(f.player.hp, hp)
		else:
			assert_eq(CombatFixture.of_type(events, &"player_hit").size(), 1, "hit again 10 ticks later")
	assert_true(f.player.hp < hp)


func test_knockback_and_prediction() -> void:
	var start: Vector2 = f.player.position
	_hit(10, f.center() + Vector2(-8, 0))
	assert_eq(f.player.forced_ticks_left, Motion.KNOCKBACK_TICKS)
	for i: int in Motion.KNOCKBACK_TICKS:
		var predicted: Vector2 = Motion.step_forced(f.state, f.player)
		f.step(MoveCommand.new(f.player.position + Vector2(0, 3), Vector2i.DOWN))
		assert_eq(f.player.position, predicted, "step %d predicted exactly" % i)
	assert_almost_eq(f.player.position.x, start.x + Motion.KNOCKBACK_DISTANCE_PX, 0.0001, "pushed away from the source")
	assert_eq(f.player.position.y, start.y, "the move during the knockback did nothing")
	assert_eq(f.player.facing, Vector2i.RIGHT, "nor turned the player")
	assert_eq(Motion.step_forced(f.state, f.player), f.player.position, "no forced motion: no step")
	# Against a wall: feet box right edge at 173 + 6 > 176.
	var g: CombatFixture = CombatFixture.new()
	g.place_wall(Vector2i(11, 10))
	g.step(null)
	Combat.damage_player(g.state, 1, 10, g.center() + Vector2(-8, 0))
	g.steps(4)
	assert_eq(g.player.position.x, 176.0 - 5.0, "stopped flush against the wall")


func test_zero_hp_faints_through_the_survival_path() -> void:
	f.player.inventory.set_slot(3, ItemStack.new(&"wood", 10))
	f.player.blocking = true
	f.player.hp = 5
	var events: Array[GameEvent] = _hit(50, f.center() + Vector2(8, 0))
	assert_eq(CombatFixture.of_type(events, &"player_hit")[0].data["hp_left"], 0)
	assert_eq(CombatFixture.of_type(events, &"player_fainted").size(), 1, "fainted now")
	assert_true(f.player.fainted)
	assert_eq(f.player.forced_ticks_left, 0, "no knockback on a faint")
	assert_false(f.player.blocking, "the block drops")
	assert_eq(_hit(50, Vector2.ZERO).size(), 0, "a fainted player is not hit")
	var all: Array[GameEvent] = f.steps(SurvivalSystem.FAINT_TICKS)
	assert_eq(CombatFixture.of_type(all, &"player_fainted").size(), 0, "fainted once")
	assert_eq(CombatFixture.of_type(all, &"player_respawned").size(), 1, "the usual respawn")
	assert_false(f.player.fainted)


func test_block_requires_a_shield() -> void:
	var events: Array[GameEvent] = f.step(SetBlockCommand.new(true))
	assert_eq(CombatFixture.rejection(events), "no shield")
	assert_eq(CombatFixture.rejection(f.step(SetBlockCommand.new(false))), "", "lowering is always fine")
	f.hold(&"wooden_shield")
	events = f.step(SetBlockCommand.new(true))
	assert_eq(CombatFixture.rejection(events), "")
	assert_eq(CombatFixture.of_type(events, &"block_changed")[0].data["active"], true)
	assert_true(Combat.is_blocking(f.player), "a held shield")
	assert_eq(CombatFixture.of_type(f.step(SetBlockCommand.new(true)), &"block_changed").size(), 0,
			"no event without a change")
	f.hold(&"iron_sword")
	assert_false(Combat.is_blocking(f.player), "switched away from the shield")
	f.player.equipment[&"shield"] = &"iron_shield"
	assert_true(Combat.is_blocking(f.player), "an equipped shield")
	assert_eq(Combat.active_shield(f.player).id, &"iron_shield", "the equipped one first")
	events = f.step(SetBlockCommand.new(false))
	assert_eq(CombatFixture.of_type(events, &"block_changed")[0].data["active"], false)
	f.player.fainted = true
	assert_eq(SetBlockCommand.new(true).validate(f.state), "player fainted")


func test_block_frontal_hits_only() -> void:
	f.player.equipment[&"shield"] = &"iron_shield"
	f.player.blocking = true
	f.player.hp = 1000
	f.player.max_hp = 1000
	f.player.stats[&"def"] = 0
	var c: Vector2 = f.center()
	# Facing right: from the front (and up to 90 degrees off) blocked, from behind not.
	var cases: Array = [[Vector2(10, 0), true], [Vector2(5, -9), true], [Vector2(0, 10), true],
			[Vector2(-10, 0), false], [Vector2(-5, 8), false]]
	for case: Array in cases:
		var offset: Vector2 = case[0]
		var blocked: bool = case[1]
		f.player.invulnerable_ticks = 0
		var stamina: float = f.player.stamina
		var hit: GameEvent = CombatFixture.of_type(_hit(100, c + offset), &"player_hit")[0]
		assert_eq(hit.data["blocked"], blocked, "from %s" % offset)
		var damage: int = hit.data["damage"]
		if blocked:
			assert_true(damage >= 27 and damage <= 33, "x 0.3: %d" % damage)
			assert_almost_eq(f.player.stamina, stamina - Combat.BLOCK_STAMINA_PER_HIT, 0.0001, "block stamina")
		else:
			assert_true(damage >= 90 and damage <= 110, "full: %d" % damage)
			assert_almost_eq(f.player.stamina, stamina, 0.0001, "no stamina from behind")
	f.player.invulnerable_ticks = 0
	f.player.stamina = Combat.BLOCK_STAMINA_PER_HIT - 1.0
	var tired: GameEvent = CombatFixture.of_type(_hit(100, c + Vector2(10, 0)), &"player_hit")[0]
	assert_false(tired.data["blocked"], "not enough stamina: the hit goes through")
	f.player.invulnerable_ticks = 0
	f.player.stamina = 100.0
	f.player.stats[&"def"] = 500
	var tiny: GameEvent = CombatFixture.of_type(_hit(10, c + Vector2(10, 0)), &"player_hit")[0]
	assert_eq([tiny.data["damage"], tiny.data["blocked"]], [1, true], "blocked damage minimum 1")


func test_block_slows_walking() -> void:
	f.player.equipment[&"shield"] = &"wooden_shield"
	f.step(SetBlockCommand.new(true))
	assert_eq(MoveCommand.speed(false, true), MoveCommand.WALK_SPEED * Combat.BLOCK_SPEED_FACTOR)
	assert_eq(MoveCommand.speed(true, true), MoveCommand.WALK_SPEED * Combat.BLOCK_SPEED_FACTOR, "no sprint")
	var walk: float = MoveCommand.WALK_SPEED / 20.0
	var events: Array[GameEvent] = f.step(MoveCommand.new(f.player.position + Vector2(walk, 0), Vector2i.RIGHT))
	assert_eq(CombatFixture.rejection(events), "step too long", "a walking step is too long while blocking")
	var slow: Vector2 = f.player.position + Vector2(walk * Combat.BLOCK_SPEED_FACTOR, 0)
	events = f.step(MoveCommand.new(slow, Vector2i.RIGHT, true))
	assert_eq(CombatFixture.rejection(events), "")
	assert_eq(f.player.position, slow)
	assert_false(f.player.is_sprinting, "no sprinting while blocking")
	f.step(SetBlockCommand.new(false))
	events = f.step(MoveCommand.new(f.player.position + Vector2(walk, 0), Vector2i.RIGHT))
	assert_eq(CombatFixture.rejection(events), "", "full speed again")


func test_dodge_dash_and_prediction() -> void:
	var start: Vector2 = f.player.position
	var predicted: Vector2 = Motion.predict_dodge(f.state, f.player, Vector2(0, 2))
	var events: Array[GameEvent] = f.step(DodgeCommand.new(Vector2(0, 2)))
	assert_eq(CombatFixture.rejection(events), "")
	var dodged: Array[GameEvent] = CombatFixture.of_type(events, &"dodged")
	assert_eq([dodged[0].data["direction"], dodged[0].data["position"]], [Vector2.DOWN, start])
	assert_eq(f.player.position, predicted, "first step predicted exactly")
	assert_eq(f.player.facing, Vector2i.DOWN)
	assert_almost_eq(f.player.stamina, 100.0 - Combat.DODGE_STAMINA_COST, 0.0001)
	for i: int in Motion.DASH_TICKS - 1:
		predicted = Motion.step_forced(f.state, f.player)
		events = f.step(MoveCommand.new(f.player.position + Vector2(50, 0), Vector2i.LEFT))
		assert_eq(CombatFixture.rejection(events), "", "moves accepted while dashing")
		assert_eq(CombatFixture.of_type(events, &"position_corrected").size(), 0, "no correction")
		assert_eq(f.player.position, predicted, "step %d predicted exactly" % (i + 2))
	assert_eq(f.player.position, start + Vector2(0, Motion.DODGE_DISTANCE_PX), "40 px over 4 ticks")
	assert_eq(f.player.forced_ticks_left, 0)
	var walk: Vector2 = f.player.position + Vector2(3, 0)
	f.step(MoveCommand.new(walk, Vector2i.RIGHT))
	assert_eq(f.player.position, walk, "moving again after the dash")


func test_dodge_rules() -> void:
	var events: Array[GameEvent] = f.step(DodgeCommand.new(Vector2.ZERO))
	assert_eq(CombatFixture.rejection(events), "")
	assert_eq(CombatFixture.of_type(events, &"dodged")[0].data["direction"], Vector2.RIGHT, "zero: the facing")
	assert_eq(DodgeCommand.new(Vector2.RIGHT).validate(f.state), "already dashing")
	f.steps(Motion.DASH_TICKS - 1)
	assert_eq(DodgeCommand.new(Vector2.RIGHT).validate(f.state), "dodge on cooldown")
	# Dodge in tick 0; allowed again in tick 12.
	f.steps(Combat.DODGE_COOLDOWN_TICKS - Motion.DASH_TICKS - 1)
	assert_eq(DodgeCommand.new(Vector2.RIGHT).validate(f.state), "dodge on cooldown")
	f.sim.step()
	assert_eq(DodgeCommand.new(Vector2.RIGHT).validate(f.state), "", "12 ticks later")
	f.player.stamina = Combat.DODGE_STAMINA_COST - 0.5
	assert_eq(DodgeCommand.new(Vector2.RIGHT).validate(f.state), "not enough stamina")
	f.player.stamina = 100.0
	assert_eq(DodgeCommand.new(Vector2(INF, 0)).validate(f.state), "direction is not finite")
	f.player.fainted = true
	assert_eq(DodgeCommand.new(Vector2.RIGHT).validate(f.state), "player fainted")


func test_dodge_invulnerability() -> void:
	f.player.hp = 1000
	f.player.max_hp = 1000
	f.step(DodgeCommand.new(Vector2.UP))
	for i: int in Combat.DODGE_INVULNERABLE_TICKS - 1:
		assert_eq(_hit(10, Vector2.ZERO).size(), 0, "invulnerable %d tick(s) after the dodge" % (i + 1))
		f.sim.step()
	assert_eq(_hit(10, Vector2.ZERO).size(), 1, "hit 6 ticks after the dodge")


func test_dodge_into_a_wall() -> void:
	f.place_wall(Vector2i(12, 10))
	f.step(DodgeCommand.new(Vector2.RIGHT))
	f.steps(Motion.DASH_TICKS)
	assert_eq(f.player.position.x, 192.0 - 5.0, "dash stops flush against the wall")
	assert_eq(f.player.forced_ticks_left, 0)
