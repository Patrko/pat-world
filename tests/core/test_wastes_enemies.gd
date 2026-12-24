extends TestCase
## The special enemies of the Ember Wastes (SPEC 11.6, EnemyPowers): splitting slimes,
## teleporting imps, the heavy golem, the wraith that walks through walls, the scorpion's
## poison, and where they spawn.


func test_fire_slime_splits_in_two_once() -> void:
	var f: CombatFixture = CombatFixture.new()
	var slime: EntityState = f.enemy(&"fire_slime", Vector2(300, 300))
	var full: int = ContentDB.enemy(&"fire_slime").xp
	var events: Array[GameEvent] = Combat.kill_enemy(f.state, slime, 1)
	var into: Array = CombatFixture.of_type(events, &"enemy_split")[0].data["into"]
	assert_eq(into.size(), 2)
	assert_eq(f.player.xp, full)
	var xp: int = full
	for id: int in into:
		var small: EntityState = f.state.entities[id]
		assert_true(small.hp < slime.radius * 10 and small.hp == Enemies.max_hp(small), "less HP, full bar")
		assert_true(small.radius < slime.radius)
		var died: Array[GameEvent] = Combat.kill_enemy(f.state, small, 1)
		assert_true(CombatFixture.of_type(died, &"enemy_split").is_empty(), "no third generation")
		assert_eq(CombatFixture.of_type(died, &"enemy_killed")[0].data["loot"], [], "and no loot")
		xp += roundi(full * Enemies.MINOR_XP_FACTOR)
	assert_eq(f.player.xp, xp)


## Hit or crowded, the imp jumps to a free tile it can see, then has to wait.
func test_ember_imp_teleports() -> void:
	var f: CombatFixture = CombatFixture.new()
	var imp: EntityState = f.enemy(&"ember_imp", Vector2(200, 165))
	f.engage(imp)
	var blinks: Array[GameEvent] = CombatFixture.of_type(f.step(), &"enemy_blinked")
	assert_eq(blinks.size(), 1)
	assert_eq(blinks[0].data["position"], imp.position)
	assert_false(Collision.is_box_blocked(f.state, imp.position, Enemies.box_of(imp)))
	var from: Vector2 = blinks[0].data["from"]
	var reach: float = (ContentDB.enemy(&"ember_imp").blink_tiles + 1) * 16.0 * sqrt(2.0)
	assert_true(from.distance_to(imp.position) <= reach, "a little")
	assert_eq(CombatFixture.of_type(f.steps(40), &"enemy_blinked").size(), 0, "not again at once")


func test_ember_imp_throws_fire() -> void:
	var f: CombatFixture = CombatFixture.new()
	var imp: EntityState = f.enemy(&"ember_imp", Vector2(238, 165))
	f.engage(imp)
	var events: Array[GameEvent] = f.steps_until(&"player_hit", 60)
	assert_eq(CombatFixture.of_type(events, &"projectile_spawned")[0].data["def_id"], &"imp_fire")
	assert_true(StatusEffects.has(f.player, StatusEffects.BURNING))


func test_lava_golem_is_slow_and_heavy() -> void:
	var f: CombatFixture = CombatFixture.new()
	var golem: EntityState = f.enemy(&"lava_golem", Vector2(190, 165))
	Combat.hit_enemy(f.state, 1, golem, 60, 0.0, Vector2.RIGHT)
	assert_true(golem.hp < Enemies.max_hp(golem))
	assert_eq(golem.forced_ticks_left, 0, "hits do not push it")
	for other: StringName in [&"fire_slime", &"ember_imp", &"scorpion", &"ash_wraith"]:
		assert_true(ContentDB.enemy(&"lava_golem").speed < ContentDB.enemy(other).speed, "slower than %s" % other)
	f.engage(golem)
	assert_true(CombatFixture.of_type(f.steps_until(&"player_hit", 60), &"player_hit")[0].data["damage"] >= 20)


## A closed wall between them: the wraith comes through it, slower inside.
func test_ash_wraith_walks_through_walls() -> void:
	var f: CombatFixture = CombatFixture.new()
	f.state.clock.tick_in_day = ClockState.ticks_at(23)
	f.state.world.enemy_spawning = false
	for y: int in f.state.world.height:
		f.place_wall(Vector2i(13, y))
	var wraith: EntityState = f.enemy(&"ash_wraith", Vector2(240, 165))
	f.engage(wraith)
	var step: float = EnemyAI.step_px(ContentDB.enemy(&"ash_wraith"))
	var slow: int = 0
	var hit: bool = false
	for i: int in 120:
		var x: float = wraith.position.x
		var inside: bool = Collision.is_box_blocked(f.state, wraith.position, Enemies.box_of(wraith), true)
		hit = hit or not CombatFixture.of_type(f.step(), &"player_hit").is_empty()
		if inside and x != wraith.position.x:
			assert_true(absf(x - wraith.position.x) <= step * EnemyPowers.GHOST_WALL_FACTOR + 0.01, "slow in the wall")
			slow += 1
		if hit:
			break
	assert_true(slow > 5, "it went through the wall")
	assert_true(wraith.position.x < 13 * 16, "and came out")
	assert_true(hit, "and got the player")
	assert_true(ContentDB.enemy(&"ash_wraith").night_only)


func test_scorpion_poisons() -> void:
	var f: CombatFixture = CombatFixture.new()
	var scorpion: EntityState = f.enemy(&"scorpion", Vector2(186, 165))
	f.engage(scorpion)
	f.steps_until(&"player_hit", 40)
	assert_true(StatusEffects.has(f.player, StatusEffects.POISONED))


## Only the wastes' own kinds live there, golems only far out, and lava is nobody's home.
func test_spawns_in_the_wastes() -> void:
	var state: GameState = GameState.new()
	state.world.map = WorldMap.new(300, 8)
	state.world.map.terrain.fill(Terrain.ASH)
	var own: Array[StringName] = [&"fire_slime", &"ember_imp", &"scorpion", &"lava_golem", &"ash_wraith"]
	state.clock.tick_in_day = ClockState.ticks_at(23)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for ring: int in 4:
		state.world.map.ring.fill(ring)
		var seen: Dictionary[StringName, bool] = {}
		for i: int in 300:
			var def: EnemyDef = SpawnSystem.pick_def(state, Vector2i(5, 5), rng)
			assert_true(own.has(def.id), "%s in the wastes" % def.id)
			seen[def.id] = true
		assert_eq(seen.has(&"lava_golem"), ring >= 2, "golems in ring %d" % ring)
	state.world.map.terrain.fill(Terrain.LAVA)
	assert_eq(SpawnSystem.pick_def(state, Vector2i(5, 5), rng), null)
