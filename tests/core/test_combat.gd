extends TestCase
## Combat rules (task 15a): hit geometry, AttackCommand, damage, crits, knockback,
## enemy invulnerability, death, loot and XP.

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()


func test_sector_geometry() -> void:
	var o: Vector2 = Vector2.ZERO
	var right: Vector2 = Vector2.RIGHT
	assert_true(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(10, 0), 1.0), "inside")
	assert_true(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(25, 0), 5.0), "touching the arc edge")
	assert_false(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(25.1, 0), 5.0), "just beyond the reach")
	assert_false(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(30, 0), 5.0), "too far")
	assert_true(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(10, 10), 0.0), "exactly on the 45 degree edge")
	assert_false(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(10, 10.5), 0.0), "a point outside the angle")
	assert_true(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(10, 12), 2.0), "a body overlapping the side edge")
	assert_true(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(10, 10) + Vector2(-1, 1).normalized() * 2.0,
			2.0), "a body exactly touching the side edge")
	assert_false(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(10, 14), 2.0), "a body beside the edge")
	assert_false(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(-10, 0), 3.0), "behind")
	assert_false(Combat.sector_hits_circle(o, right, 20.0, 179.0, Vector2(-10, 0), 3.0), "behind a wide arc")
	assert_true(Combat.sector_hits_circle(o, right, 20.0, 90.0, Vector2(-2, 0), 3.0), "overlapping the attacker")
	assert_true(Combat.sector_hits_circle(o, right, 20.0, 360.0, Vector2(-10, 0), 1.0), "a full circle")
	assert_false(Combat.sector_hits_circle(o, right, 20.0, 360.0, Vector2(-30, 0), 1.0), "a full circle, too far")
	var up: Vector2 = Vector2.UP
	assert_true(Combat.sector_hits_circle(o, up, 20.0, 30.0, Vector2(0, -19), 1.0), "aimed up")
	assert_false(Combat.sector_hits_circle(o, up, 20.0, 30.0, Vector2(19, 0), 1.0), "aimed up, target to the side")


func test_cardinal_and_direction() -> void:
	assert_eq(Combat.cardinal(Vector2(-1.0, 0.2)), Vector2i.LEFT)
	assert_eq(Combat.cardinal(Vector2(0.3, 0.9)), Vector2i.DOWN)
	assert_eq(Combat.cardinal(Vector2(0.3, -0.9)), Vector2i.UP)
	assert_eq(Combat.cardinal(Vector2(1.0, 1.0)), Vector2i.RIGHT, "diagonal: horizontal")
	assert_eq(Combat.direction_or_facing(Vector2(3, 4), Vector2i.UP), Vector2(0.6, 0.8))
	assert_eq(Combat.direction_or_facing(Vector2.ZERO, Vector2i.UP), Vector2(0, -1))


func test_one_swing_hits_several_enemies_once() -> void:
	f.hold(&"iron_sword")
	var c: Vector2 = f.center()
	var a: EntityState = f.enemy(&"slime", c + Vector2(14, 0), 100)
	var b: EntityState = f.enemy(&"slime", c + Vector2(12, -10), 100)
	var d: EntityState = f.enemy(&"slime", c + Vector2(12, 10), 100)
	var behind: EntityState = f.enemy(&"slime", c + Vector2(-14, 0), 100)
	var far: EntityState = f.enemy(&"slime", c + Vector2(40, 0), 100)
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	assert_eq(CombatFixture.rejection(events), "")
	var swung: Array[GameEvent] = CombatFixture.of_type(events, &"attack_swung")
	assert_eq(swung.size(), 1)
	assert_eq(swung[0].data["item"], &"iron_sword")
	var hit_ids: Array = []
	for e: GameEvent in CombatFixture.of_type(events, &"enemy_hit"):
		hit_ids.append(e.data["entity_id"])
		assert_eq(e.player_id, 1)
	assert_eq(hit_ids, [a.id, b.id, d.id], "each enemy in the arc once, in id order")
	for e: EntityState in [a, b, d]:
		assert_true(e.hp < 100, "hit enemy lost HP")
		assert_eq(e.invulnerable_ticks, Combat.ENEMY_HIT_INVULNERABLE_TICKS - 1, "invulnerable (one tick counted)")
	assert_eq(behind.hp, 100, "behind the player: missed")
	assert_eq(far.hp, 100, "out of reach: missed")


func test_attack_validation_cooldown_and_stamina() -> void:
	f.hold(&"iron_sword")
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2(0, 5)))
	assert_eq(CombatFixture.rejection(events), "")
	assert_almost_eq(f.player.stamina, 100.0 - 4.0, 0.001, "sword stamina cost")
	assert_eq(f.player.facing, Vector2i.DOWN, "aim turns the player")
	for i: int in 9:
		events = f.step(AttackCommand.new(Vector2.RIGHT))
		assert_eq(CombatFixture.rejection(events), "action on cooldown", "tick %d" % (i + 1))
	events = f.step(AttackCommand.new(Vector2.RIGHT))
	assert_eq(CombatFixture.rejection(events), "", "allowed swing_cooldown_ticks (10) later")
	f.player.action_cooldown_ticks = 0
	f.player.stamina = 3.0
	assert_eq(AttackCommand.new(Vector2.RIGHT).validate(f.state), "not enough stamina")
	f.player.stamina = 50.0
	assert_eq(AttackCommand.new(Vector2(NAN, 0)).validate(f.state), "aim is not finite")
	var unknown: AttackCommand = AttackCommand.new()
	unknown.player_id = 9
	assert_eq(unknown.validate(f.state), "unknown player")
	f.player.fainted = true
	assert_eq(AttackCommand.new().validate(f.state), "player fainted")


func test_fists_and_tools() -> void:
	f.hold(&"")
	var fists: Combat.Weapon = Combat.weapon_of(f.player)
	assert_eq([fists.item_id, fists.damage, fists.cooldown_ticks], [&"", Combat.FIST_DAMAGE, Combat.FIST_COOLDOWN_TICKS])
	for item: StringName in [&"wood", &"iron_shield", &"berries", &"leather_armor"]:
		f.hold(item)
		assert_eq(Combat.weapon_of(f.player).item_id, &"", "%s swings the fists" % item)
	f.hold(&"stone_axe")
	var axe: Combat.Weapon = Combat.weapon_of(f.player)
	assert_eq([axe.item_id, axe.damage, axe.reach_px], [&"stone_axe", 4, 18.0], "tools are weak weapons")
	f.hold(&"bow")
	assert_true(Combat.weapon_of(f.player).is_ranged())
	assert_eq(Combat.melee_weapon(f.player).item_id, &"", "skills swing fists with a bow")
	f.hold(&"")
	var target: EntityState = f.enemy(&"slime", f.center() + Vector2(10, 0))
	var events: Array[GameEvent] = f.step(AttackCommand.new())
	assert_eq(CombatFixture.of_type(events, &"attack_swung")[0].data["item"], &"", "fists")
	assert_eq(CombatFixture.of_type(events, &"enemy_hit").size(), 1, "fists hit along the facing")
	assert_true(target.hp < 20)
	assert_almost_eq(f.player.stamina, 100.0 - Combat.FIST_STAMINA_COST, 0.001)


func test_damage_minimum_and_variance() -> void:
	var rng: RandomNumberGenerator = f.state.rng.stream(&"test")
	for i: int in 200:
		assert_eq(Combat.roll_damage(5, 50, 0.0, rng)["damage"], 1, "minimum 1")
		assert_eq(Combat.roll_damage(0, 0, 0.0, rng)["damage"], 1, "zero power: minimum 1")
	var low: int = 1000
	var high: int = 0
	for i: int in 2000:
		var roll: Dictionary = Combat.roll_damage(100, 0, 0.0, rng)
		var d: int = roll["damage"]
		assert_false(roll["crit"], "no crit roll at chance 0")
		low = mini(low, d)
		high = maxi(high, d)
	assert_true(low >= 90 and high <= 110, "within +-10%%: %d..%d" % [low, high])
	assert_true(low <= 92 and high >= 108, "the variance is used: %d..%d" % [low, high])


func test_crit_rate_from_agility() -> void:
	assert_almost_eq(Combat.crit_chance(5), 0.05)
	assert_almost_eq(Combat.crit_chance(1), 0.05, 0.00001, "no less below 5")
	assert_almost_eq(Combat.crit_chance(15), 0.15)
	assert_almost_eq(Combat.crit_chance(200), Combat.CRIT_MAX_CHANCE)
	var rng: RandomNumberGenerator = f.state.rng.stream(Combat.RNG_STREAM)
	var expected: Dictionary = {5: 0.05, 15: 0.15, 25: 0.25}
	for agility: int in expected:
		var crits: int = 0
		var n: int = 10000
		for i: int in n:
			var roll: Dictionary = Combat.roll_damage(20, 0, Combat.crit_chance(agility), rng)
			if roll["crit"]:
				crits += 1
				var d: int = roll["damage"]
				assert_true(d >= 27 and d <= 33, "crit x1.5: %d" % d)
		var p: float = expected[agility]
		var sigma: float = sqrt(n * p * (1.0 - p))
		assert_true(absf(crits - n * p) < 4.0 * sigma, "agi %d: %d crits in %d" % [agility, crits, n])


func test_damage_formula() -> void:
	f.hold(&"iron_sword")
	f.player.stats[&"str"] = 7
	assert_eq(Combat.attack_power(f.player, Combat.weapon_of(f.player)), 25, "str + weapon damage")
	var skeleton: EntityState = f.enemy(&"skeleton", f.center() + Vector2(12, 0), 1000)
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	var hit: GameEvent = CombatFixture.of_type(events, &"enemy_hit")[0]
	var damage: int = hit.data["damage"]
	# 25 - 4 defense = 21, +-10%, x1.5 on a crit.
	if hit.data["crit"]:
		assert_true(damage >= 28 and damage <= 35, "crit damage %d" % damage)
	else:
		assert_true(damage >= 19 and damage <= 23, "damage %d" % damage)
	assert_eq(hit.data["hp_left"], 1000 - damage)
	assert_eq(skeleton.hp, 1000 - damage)


func test_enemy_invulnerability_window() -> void:
	var slime: EntityState = f.enemy(&"slime", f.center() + Vector2(10, 0), 1000)
	var dir: Vector2 = Vector2.RIGHT
	assert_eq(Combat.melee_strike(f.state, f.player, dir, 20.0, 90.0, 10).size(), 1, "first hit")
	for i: int in Combat.ENEMY_HIT_INVULNERABLE_TICKS:
		f.sim.step()
		var events: Array[GameEvent] = Combat.melee_strike(f.state, f.player, dir, 20.0, 90.0, 10)
		if i < Combat.ENEMY_HIT_INVULNERABLE_TICKS - 1:
			assert_eq(events.size(), 0, "invulnerable %d tick(s) later" % (i + 1))
		else:
			assert_eq(events.size(), 1, "hit again 5 ticks later")
	assert_true(slime.hp < 1000)


func test_knockback_open_and_against_a_wall() -> void:
	f.hold(&"iron_sword")
	var c: Vector2 = f.center()
	var slime: EntityState = f.enemy(&"slime", c + Vector2(14, 0), 1000)
	var start: Vector2 = slime.position
	f.step(AttackCommand.new(Vector2.RIGHT))
	assert_eq(slime.forced_ticks_left, Motion.KNOCKBACK_TICKS - 1, "first knockback step in the hit tick")
	f.steps(5)
	assert_eq(slime.forced_ticks_left, 0)
	assert_almost_eq(slime.position.x, start.x + Motion.KNOCKBACK_DISTANCE_PX, 0.0001, "pushed 6 px away")
	assert_almost_eq(slime.position.y, start.y, 0.0001, "straight away from the player")

	var g: CombatFixture = CombatFixture.new()
	g.hold(&"iron_sword")
	# Slime box 10 x 5: feet x 184 -> right edge 189; a wall at tile x 12 starts at 192.
	var walled: EntityState = g.enemy(&"slime", g.center() + Vector2(16, 0), 1000)
	g.place_wall(Vector2i(12, 10))
	g.step(AttackCommand.new(Vector2.RIGHT))
	g.steps(4)
	assert_almost_eq(walled.position.x, 192.0 - 5.0, 0.0001, "stopped flush against the wall")
	assert_false(Collision.is_box_blocked(g.state, walled.position, Enemies.box_of(walled)), "never inside the wall")


func test_enemy_death_drops_loot_and_gives_xp() -> void:
	f.hold(&"iron_sword")
	var slime: EntityState = f.enemy(&"slime", f.center() + Vector2(12, 0), 1)
	var at: Vector2 = slime.position
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	assert_false(f.state.entities.has(slime.id), "the dead enemy is removed")
	var killed: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_killed")
	if not assert_eq(killed.size(), 1):
		return
	assert_eq([killed[0].data["entity_id"], killed[0].data["def_id"], killed[0].data["killer"], killed[0].data["xp"]],
			[slime.id, &"slime", 1, 5])
	var loot: Array = killed[0].data["loot"]
	assert_eq(loot.size(), 1, "slime gel")
	var pile: EntityState = f.state.entities[loot[0]]
	assert_eq([pile.kind, pile.def_id, pile.position], [EntityState.KIND_GROUND_ITEM, &"slime_gel", at])
	var count: int = GroundItems.count_of(pile)
	assert_true(count >= 1 and count <= 2, "1..2 gel")
	assert_eq(f.player.xp, 5)
	var xp: Array[GameEvent] = CombatFixture.of_type(events, &"xp_gained")
	assert_eq(xp.size(), 1)
	assert_eq([xp[0].data["amount"], xp[0].data["source"], xp[0].player_id], [5, "kill", 1])
	assert_true(f.state.rng.stream_names().has(Combat.LOOT_STREAM), "loot stream used")


func test_spawn_helper_and_body() -> void:
	var wolf: EntityState = Enemies.spawn(f.state, &"wolf", Vector2(100, 100))
	assert_eq([wolf.kind, wolf.def_id, wolf.hp, wolf.radius], [EntityState.KIND_ENEMY, &"wolf", 35, 6.0])
	assert_eq(Enemies.box_of(wolf), Vector2(12, 6))
	assert_eq(Enemies.body_center(wolf), Vector2(100, 97))
	assert_true(wolf.ai.is_empty(), "AI memory left for task 15b")
	assert_null(Enemies.spawn(f.state, &"no_such_enemy", Vector2.ZERO))
	assert_true(Collision.is_tile_under_body(f.state, Vector2i(6, 6)), "the enemy box counts as a body")
	var troll: EntityState = Enemies.spawn(f.state, &"forest_troll", Vector2(200, 300))
	# 24 x 12 box from x 188 to 212: tiles 11..13.
	assert_true(Collision.is_tile_under_body(f.state, Vector2i(13, 18)), "a big body covers several tiles")
	assert_eq(troll.hp, 400)
