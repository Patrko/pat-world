extends TestCase
## Enemy AI (task 15b): state machine transitions, line of sight, melee and projectile
## attacks, per-kind behaviour (slime hops, wolf packs, skeletons at dawn, bat flight)
## and the save round trip of the `ai` memory.


func _dist(e: EntityState, f: CombatFixture) -> float:
	return Enemies.body_center(e).distance_to(f.center())


func test_full_cycle_notice_chase_windup_attack_cooldown_chase() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var wolf: EntityState = f.enemy(&"wolf", f.center() + Vector2(60, 0))
	var events: Array[GameEvent] = f.steps_until_state(wolf, EnemyAI.STATE_NOTICE, EnemyAI.SIGHT_CHECK_TICKS)
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_NOTICE, "in sight: notices on its next sight check")
	assert_eq(wolf.ai["state"], "notice", "ai.state for views")
	assert_eq(EnemyAI.target_of(wolf), 1)
	assert_eq(wolf.ai_state, EnemyAI.STATE_NOTICE, "ai_state mirrors ai.state")
	var windup_tick: int = -1
	for i: int in 120:
		var tick_events: Array[GameEvent] = f.step()
		events.append_array(tick_events)
		if windup_tick < 0 and not CombatFixture.of_type(tick_events, &"enemy_windup").is_empty():
			windup_tick = f.state.tick
			assert_eq(EnemyAI.attack_id_of(wolf), &"bite", "attack_id for views")
			assert_eq(EnemyAI.windup_left_of(wolf), 8, "windup_left for views")
			assert_almost_eq(EnemyAI.aim_of(wolf), Vector2.LEFT, 0.001, "aim toward the player")
			assert_eq(wolf.velocity, Vector2.ZERO, "stands during the wind-up")
	var states: Array[StringName] = CombatFixture.states_of(events, wolf.id)
	assert_eq(states.slice(0, 6), [EnemyAI.STATE_NOTICE, EnemyAI.STATE_CHASE, EnemyAI.STATE_WINDUP,
			EnemyAI.STATE_ATTACK, EnemyAI.STATE_COOLDOWN, EnemyAI.STATE_CHASE] as Array[StringName])
	var windups: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_windup")
	if not assert_true(windups.size() >= 2, "attacks again after the cooldown"):
		return
	assert_eq(windups[0].data, {"entity_id": wolf.id, "attack_id": &"bite", "ticks": 8})
	var attacked: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_attacked")
	assert_eq(attacked[0].data, {"entity_id": wolf.id, "attack_id": &"bite"})
	var hits: Array[GameEvent] = CombatFixture.of_type(events, &"player_hit")
	assert_true(hits.size() >= 1, "the bite hit the standing player")
	assert_true(f.player.hp < 100)
	assert_true(windup_tick > 0)


func test_strike_lands_windup_ticks_after_the_windup() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var wolf: EntityState = f.enemy(&"wolf", f.center() + Vector2(16, 0))
	f.engage(wolf)
	var events: Array[GameEvent] = f.step()
	assert_eq(CombatFixture.of_type(events, &"enemy_windup").size(), 1, "in range: winds up")
	var start: int = f.state.tick
	events = f.steps_until(&"enemy_attacked", 20)
	assert_eq(f.state.tick - start, 8, "the hit lands windup_ticks later")
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_ATTACK)
	assert_eq(EnemyAI.get_int(wolf, EnemyAI.KEY_READY_TICK) - (f.state.tick - 1), 24, "cooldown starts at the strike")
	events = f.steps(EnemyAI.ATTACK_RECOVERY_TICKS)
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_COOLDOWN)
	assert_true(CombatFixture.of_type(events, &"enemy_windup").is_empty(), "no attack during the recovery")


func test_wanders_near_home_when_nobody_is_in_sight() -> void:
	var f: CombatFixture = CombatFixture.new(7, 40)
	var wolf: EntityState = f.with_ai(f.enemy(&"wolf", f.center() + Vector2(330, 0)))
	var home: Vector2 = wolf.position
	var events: Array[GameEvent] = []
	var farthest: float = 0.0
	var moved: bool = false
	for i: int in 400:
		events.append_array(f.step())
		farthest = maxf(farthest, wolf.position.distance_to(home))
		moved = moved or wolf.velocity != Vector2.ZERO
	var states: Array[StringName] = CombatFixture.states_of(events, wolf.id)
	assert_true(states.has(EnemyAI.STATE_WANDER) and states.has(EnemyAI.STATE_IDLE), "idles and wanders: %s" % [states])
	assert_false(states.has(EnemyAI.STATE_NOTICE), "nobody in sight")
	assert_true(moved, "it walked")
	assert_true(farthest <= EnemyAI.WANDER_RADIUS_PX + 0.01, "stays within the wander radius: %s" % farthest)


func test_line_of_sight_walls_block_water_does_not() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var c: Vector2 = f.center()
	var target: Vector2 = c + Vector2(60, 0)
	assert_true(EnemyAI.has_line_of_sight(f.state, target, c), "open grass")
	for y: int in range(4, 17):
		f.place_wall(Vector2i(12, y))
	assert_false(EnemyAI.has_line_of_sight(f.state, target, c), "a wall blocks")
	var wolf: EntityState = f.enemy(&"wolf", target)
	f.steps(10)
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_IDLE, "behind a wall: not noticed")
	for y: int in range(4, 17):
		f.state.world.structures.erase(Vector2i(12, y))
		MapFixture.set_water(f.state, Vector2i(12, y))
	assert_true(EnemyAI.has_line_of_sight(f.state, target, c), "water does not block sight")
	f.steps_until_state(wolf, EnemyAI.STATE_NOTICE, EnemyAI.SIGHT_CHECK_TICKS)
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_NOTICE, "seen across water")
	MapFixture.set_node(f.state, Vector2i(11, 10), &"oak_tree")
	assert_false(EnemyAI.has_line_of_sight(f.state, target, c), "a tree blocks too")


func test_leash_returns_home_and_ignores_players_on_the_way() -> void:
	var f: CombatFixture = CombatFixture.new(7, 60)
	f.put_player(Vector2(700, 400))
	var wolf: EntityState = f.with_ai(f.enemy(&"wolf", f.center() + Vector2(-80, 0)))
	var home: Vector2 = EnemyAI.home_of(wolf)
	var leash: float = EnemyAI.leash_px(ContentDB.enemy(&"wolf"))
	var events: Array[GameEvent] = []
	for i: int in 120:
		f.player.position += Vector2(3.5, 0)
		events.append_array(f.step())
		if EnemyAI.state_of(wolf) == EnemyAI.STATE_RETURN:
			break
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_RETURN, "gave up the chase")
	assert_true(wolf.position.distance_to(home) > leash, "beyond its leash")
	assert_eq(EnemyAI.target_of(wolf), 0, "no target while returning")
	events = []
	for i: int in 120:
		events.append_array(f.step())
		if EnemyAI.state_of(wolf) != EnemyAI.STATE_RETURN:
			break
	assert_false(CombatFixture.states_of(events, wolf.id).has(EnemyAI.STATE_NOTICE), "ignores players on the way")
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_IDLE, "idles at home")
	assert_true(wolf.position.distance_to(home) <= EnemyAI.HOME_REACHED_PX, "back home")


func test_flees_below_its_hp_fraction() -> void:
	var f: CombatFixture = CombatFixture.new(7, 40)
	var wolf: EntityState = f.enemy(&"wolf", f.center() + Vector2(60, 0), 5) # 5 < 35 x 0.25
	f.steps_until_state(wolf, EnemyAI.STATE_FLEE, EnemyAI.SIGHT_CHECK_TICKS + 1)
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_FLEE, "low HP: flees right after noticing")
	var before: float = _dist(wolf, f)
	f.steps(10)
	assert_true(_dist(wolf, f) > before + 30.0, "runs away: %s -> %s" % [before, _dist(wolf, f)])
	var events: Array[GameEvent] = f.steps(60)
	assert_true(CombatFixture.states_of(events, wolf.id).has(EnemyAI.STATE_RETURN), "safe: goes home")
	assert_true(CombatFixture.of_type(events, &"enemy_windup").is_empty(), "a fleeing enemy never attacks")
	var healthy: EntityState = f.enemy(&"slime", f.center() + Vector2(0, 40), 1)
	f.steps(10)
	assert_ne(EnemyAI.state_of(healthy), EnemyAI.STATE_FLEE, "kinds without a flee fraction never flee")


func test_ignores_a_fainted_player() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var wolf: EntityState = f.enemy(&"wolf", f.center() + Vector2(60, 0))
	f.steps_until_state(wolf, EnemyAI.STATE_CHASE, 20)
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_CHASE)
	SurvivalSystem.faint(f.player)
	f.step()
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_RETURN, "target fainted: goes home")
	var events: Array[GameEvent] = f.steps(40)
	assert_false(CombatFixture.states_of(events, wolf.id).has(EnemyAI.STATE_NOTICE), "a fainted player is not noticed")
	assert_true(CombatFixture.of_type(events, &"player_hit").is_empty())
	var other: EntityState = f.enemy(&"slime", f.center() + Vector2(0, 30))
	f.steps(5)
	assert_eq(EnemyAI.state_of(other), EnemyAI.STATE_IDLE, "fresh enemy next to a fainted player stays idle")


## A wolf right of the player, wound up; returns it.
func _wolf_windup(f: CombatFixture) -> EntityState:
	var wolf: EntityState = f.enemy(&"wolf", f.center() + Vector2(16, 0))
	f.engage(wolf)
	f.step()
	assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_WINDUP)
	return wolf


func test_melee_hits_in_the_arc() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	_wolf_windup(f)
	var events: Array[GameEvent] = f.steps_until(&"enemy_attacked", 20)
	var hits: Array[GameEvent] = CombatFixture.of_type(events, &"player_hit")
	if assert_eq(hits.size(), 1, "the standing player is hit"):
		# wolf str 8 - player def 5 = 3 +-10%.
		assert_eq(hits[0].data["damage"], 3)


func test_melee_misses_a_player_who_left_the_arc() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var wolf: EntityState = _wolf_windup(f)
	f.put_player(Enemies.body_center(wolf) + Vector2(16, 0)) # behind it, same distance
	var events: Array[GameEvent] = f.steps_until(&"enemy_attacked", 20)
	assert_eq(CombatFixture.of_type(events, &"enemy_attacked").size(), 1, "it still strikes")
	assert_true(CombatFixture.of_type(events, &"player_hit").is_empty(), "outside the 60 degree arc: missed")
	assert_eq(f.player.hp, 100)


func test_melee_misses_an_invulnerable_player() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	_wolf_windup(f)
	f.player.invulnerable_ticks = 20 # e.g. dodging
	var events: Array[GameEvent] = f.steps_until(&"enemy_attacked", 20)
	assert_eq(CombatFixture.of_type(events, &"enemy_attacked").size(), 1)
	assert_true(CombatFixture.of_type(events, &"player_hit").is_empty(), "invulnerable: no hit")


func test_melee_does_not_hit_through_a_wall() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var troll: EntityState = f.enemy(&"forest_troll", f.center() + Vector2(0, -30))
	f.engage(troll, 1) # slam, 360 degrees, 40 px
	f.step()
	f.put_player(Enemies.body_center(troll) + Vector2(36, 0))
	f.place_wall(WorldMap.world_to_tile(Enemies.body_center(troll) + Vector2(20, 0)))
	var events: Array[GameEvent] = f.steps_until(&"enemy_attacked", 40)
	assert_eq(CombatFixture.of_type(events, &"enemy_attacked").size(), 1)
	assert_true(CombatFixture.of_type(events, &"player_hit").is_empty(), "a wall shields the player")


## A goblin 80 px right of the player, wound up; returns it.
func _goblin_windup(f: CombatFixture) -> EntityState:
	var goblin: EntityState = f.enemy(&"goblin", f.center() + Vector2(80, 0))
	f.steps_until(&"enemy_windup", 20)
	assert_eq(EnemyAI.state_of(goblin), EnemyAI.STATE_WINDUP, "in its keep band and range: winds up")
	assert_almost_eq(EnemyAI.get_vec(goblin, EnemyAI.KEY_AIM_POINT), f.center(), 0.001, "aims at the player")
	return goblin


func test_goblin_spear_flies_toward_the_windup_position_and_can_be_dodged() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var goblin: EntityState = _goblin_windup(f)
	var aimed_at: Vector2 = f.center()
	f.put_player(f.center() + Vector2(0, 40)) # steps aside during the telegraph
	var events: Array[GameEvent] = f.steps_until(&"enemy_attacked", 30)
	var spawned: Array[GameEvent] = CombatFixture.of_type(events, &"projectile_spawned")
	if not assert_eq(spawned.size(), 1, "a spear is thrown"):
		return
	var data: Dictionary = spawned[0].data
	assert_eq(data["def_id"], &"goblin_spear")
	assert_eq(data["team"], ProjectileSystem.TEAM_ENEMY)
	assert_eq(data["owner"], goblin.id)
	var velocity: Vector2 = data["velocity"]
	assert_almost_eq(velocity.normalized(), (aimed_at - Enemies.body_center(goblin)).normalized(), 0.001,
			"toward where the player stood at the wind-up start")
	assert_almost_eq(velocity.length(), 120.0 / 20.0, 0.001)
	events = f.steps_until(&"projectile_removed", 40)
	var removed: Array[GameEvent] = CombatFixture.of_type(events, &"projectile_removed")
	if assert_eq(removed.size(), 1):
		assert_eq(removed[0].data["reason"], "range", "dodged: flies to its range")
	assert_eq(f.player.hp, 100)


func test_goblin_spear_hits_a_player_who_stays() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	_goblin_windup(f)
	var events: Array[GameEvent] = f.steps_until(&"projectile_removed", 60)
	var removed: Array[GameEvent] = CombatFixture.of_type(events, &"projectile_removed")
	if assert_eq(removed.size(), 1):
		assert_eq(removed[0].data["reason"], "hit")
	assert_eq(CombatFixture.of_type(events, &"player_hit").size(), 1)
	assert_true(f.player.hp < 100)


func test_goblin_keeps_its_distance() -> void:
	var f: CombatFixture = CombatFixture.new(7, 40)
	var goblin: EntityState = f.enemy(&"goblin", f.center() + Vector2(20, 0))
	var def: EnemyDef = ContentDB.enemy(&"goblin")
	var backed_off: float = 0.0
	for i: int in 60:
		f.step()
		if EnemyAI.state_of(goblin) == EnemyAI.STATE_COOLDOWN:
			backed_off = maxf(backed_off, _dist(goblin, f))
	assert_true(backed_off >= def.keep_min_px - EnemyAI.step_px(def), "backs off to its band: %s" % backed_off)


func test_slime_hops_in_bursts() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var slime: EntityState = f.enemy(&"slime", f.center() + Vector2(60, 0))
	f.steps_until(&"enemy_state_changed", 3)
	for i: int in 20:
		f.step()
		if EnemyAI.state_of(slime) == EnemyAI.STATE_CHASE:
			break
	assert_eq(EnemyAI.state_of(slime), EnemyAI.STATE_CHASE)
	var pattern: Array[bool] = []
	for i: int in 32:
		var before: Vector2 = slime.position
		f.step()
		pattern.append(slime.position != before)
	var expected: Array[bool] = []
	for burst: int in 2:
		for i: int in 6:
			expected.append(true)
		for i: int in 10:
			expected.append(false)
	assert_eq(pattern, expected, "6 ticks moving, 10 still")


func test_wolf_pack_shares_the_target() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var c: Vector2 = f.center()
	var a: EntityState = f.enemy(&"wolf", c + Vector2(60, 0))
	f.with_ai(a, a.id)
	var b: EntityState = f.with_ai(f.enemy(&"wolf", c + Vector2(200, 0)), a.id)
	var d: EntityState = f.with_ai(f.enemy(&"wolf", c + Vector2(200, 30)), a.id)
	var stranger: EntityState = f.with_ai(f.enemy(&"wolf", c + Vector2(200, -30)), 999)
	f.steps_until_state(a, EnemyAI.STATE_NOTICE, EnemyAI.SIGHT_CHECK_TICKS)
	for wolf: EntityState in [a, b, d]:
		assert_eq(EnemyAI.state_of(wolf), EnemyAI.STATE_NOTICE, "pack member %d alerted" % wolf.id)
		assert_eq(EnemyAI.target_of(wolf), 1, "shares the target")
	assert_ne(EnemyAI.state_of(stranger), EnemyAI.STATE_NOTICE, "another pack is not alerted")
	var slimes: Array[EntityState] = [f.with_ai(f.enemy(&"slime", c + Vector2(0, 50)), 77),
			f.with_ai(f.enemy(&"slime", c + Vector2(0, 160)), 77)]
	f.steps_until_state(slimes[0], EnemyAI.STATE_NOTICE, EnemyAI.SIGHT_CHECK_TICKS)
	assert_eq(EnemyAI.state_of(slimes[0]), EnemyAI.STATE_NOTICE)
	assert_ne(EnemyAI.state_of(slimes[1]), EnemyAI.STATE_NOTICE, "no pack alert for slimes")


func test_skeleton_crumbles_at_dawn() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	f.state.clock.tick_in_day = ClockState.TICKS_PER_DAY - 2
	var skeleton: EntityState = f.enemy(&"skeleton", f.center() + Vector2(200, 0))
	var events: Array[GameEvent] = f.step()
	assert_true(f.state.entities.has(skeleton.id), "still night")
	events = f.step()
	assert_eq(f.state.clock.phase(), ClockState.PHASE_DAWN)
	assert_false(f.state.entities.has(skeleton.id), "crumbled at dawn")
	var gone: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_despawned")
	if assert_eq(gone.size(), 1):
		assert_eq(gone[0].data, {"entity_id": skeleton.id, "def_id": &"skeleton", "reason": "dawn"})
	assert_true(CombatFixture.of_type(events, &"enemy_killed").is_empty(), "no death, no loot")
	var by_day: EntityState = f.enemy(&"skeleton", f.center() + Vector2(200, 0))
	f.step()
	assert_false(f.state.entities.has(by_day.id), "a skeleton in daylight crumbles at once")


func test_bat_jitter_stays_inside_walls() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var pen: Rect2i = Rect2i(3, 3, 10, 10)
	for y: int in range(pen.position.y, pen.end.y):
		for x: int in range(pen.position.x, pen.end.x):
			if x == pen.position.x or y == pen.position.y or x == pen.end.x - 1 or y == pen.end.y - 1:
				f.place_wall(Vector2i(x, y))
	for x: int in range(5, 11):
		MapFixture.set_water(f.state, Vector2i(x, 8))
	f.put_player(WorldMap.tile_to_world(Vector2i(10, 10)))
	f.player.spawn_point = f.player.position
	var bat: EntityState = f.enemy(&"cave_bat", WorldMap.tile_to_world(Vector2i(5, 5)))
	var box: Vector2 = Enemies.box_of(bat)
	var inside: Rect2 = Rect2(Vector2(pen.position + Vector2i.ONE) * 16.0, Vector2(pen.size - Vector2i(2, 2)) * 16.0)
	var blocked_ticks: int = 0
	var outside_ticks: int = 0
	var over_water: int = 0
	var headings: Dictionary[int, bool] = {}
	for i: int in 2000:
		f.step()
		if not f.state.entities.has(bat.id):
			break
		if Collision.is_box_blocked(f.state, bat.position, box, true):
			blocked_ticks += 1
		if not inside.encloses(Collision.body_rect(bat.position, box)):
			outside_ticks += 1
		for tile: Vector2i in Collision.tiles_under(bat.position, box):
			if not Terrain.is_land(f.state.world.terrain_at(tile)):
				over_water += 1
				break
		if bat.velocity.length() > 0.5:
			headings[roundi(rad_to_deg(bat.velocity.angle()) / 10.0)] = true
	assert_true(f.state.entities.has(bat.id), "the bat lives")
	assert_eq(blocked_ticks, 0, "never inside a wall")
	assert_eq(outside_ticks, 0, "never leaves the pen")
	assert_true(over_water > 0, "flies over water")
	assert_true(headings.size() > 12, "erratic: many headings (%d)" % headings.size())


func test_bat_crosses_water_that_stops_a_wolf() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	for y: int in 30:
		MapFixture.set_water(f.state, Vector2i(12, y))
		MapFixture.set_water(f.state, Vector2i(13, y))
	f.put_player(WorldMap.tile_to_world(Vector2i(15, 10)))
	var bat: EntityState = f.enemy(&"cave_bat", WorldMap.tile_to_world(Vector2i(11, 10)))
	var wolf: EntityState = f.enemy(&"wolf", WorldMap.tile_to_world(Vector2i(11, 12)))
	var bat_x: float = 0.0
	var wolf_x: float = 0.0
	for i: int in 80:
		f.step()
		bat_x = maxf(bat_x, bat.position.x)
		wolf_x = maxf(wolf_x, wolf.position.x)
	assert_true(bat_x > 14 * 16, "the bat crossed: %s" % bat_x)
	assert_true(wolf_x + Enemies.box_of(wolf).x * 0.5 <= 12 * 16 + 0.001, "the wolf stays on its shore: %s" % wolf_x)


func test_hit_while_unaware_notices_the_attacker() -> void:
	var f: CombatFixture = CombatFixture.new(7, 30)
	var slime: EntityState = f.enemy(&"slime", f.center() + Vector2(100, 0)) # beyond its 64 px sight
	f.step()
	assert_eq(EnemyAI.state_of(slime), EnemyAI.STATE_IDLE)
	Combat.hit_enemy(f.state, 1, slime, 8, 0.0, Vector2.RIGHT)
	f.step()
	assert_eq(EnemyAI.state_of(slime), EnemyAI.STATE_NOTICE, "hit: notices the nearest player at once")
	assert_eq(EnemyAI.hit_tick_of(slime), f.state.tick - 1)


func test_ai_survives_a_save_and_continues_identically() -> void:
	# Full map size: GameState.from_dict regenerates a map from the seed (replaced below).
	var f: CombatFixture = CombatFixture.new(11, WorldState.DEFAULT_WIDTH)
	var c: Vector2 = f.center()
	var a: EntityState = f.enemy(&"wolf", c + Vector2(60, 0))
	f.with_ai(a, a.id)
	f.with_ai(f.enemy(&"wolf", c + Vector2(90, 20)), a.id)
	f.enemy(&"goblin", c + Vector2(-80, 0))
	f.enemy(&"cave_bat", c + Vector2(0, 50))
	f.steps(20)
	f.player.hunger = 50.0 # exact in JSON (a float's last digit may not survive a save)
	var saved: Variant = JSON.parse_string(JSON.stringify(f.state.to_dict()))
	var restored: GameState = GameState.from_dict(saved)
	restored.world.map = f.state.world.map # hand-made map: not regenerated from the seed
	for id: int in f.state.entities:
		assert_eq(restored.entities[id].ai, JSON.parse_string(JSON.stringify(f.state.entities[id].ai)),
				"ai %d round trip" % id)
		assert_eq(restored.entities[id].ai_state, f.state.entities[id].ai_state)
	var other: Simulation = Simulation.new(restored)
	var log_a: Array = []
	var log_b: Array = []
	for i: int in 80:
		for e: GameEvent in f.sim.step():
			log_a.append([String(e.type), str(e.data)])
		for e: GameEvent in other.step():
			log_b.append([String(e.type), str(e.data)])
	assert_eq(log_b, log_a, "same events after loading")
	assert_eq(JSON.stringify(restored.to_dict(), "", true), JSON.stringify(f.state.to_dict(), "", true), "same state")
	assert_true(log_a.size() > 0)
