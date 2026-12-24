extends TestCase
## Elite enemies and kill streaks (SPEC 11.7).

var _f: CombatFixture
var _state: GameState


func before_each() -> void:
	_f = CombatFixture.new(5, 40)
	_state = _f.state
	_state.clock.day = 3
	_state.clock.tick_in_day = ClockState.ticks_at(22)


func _elite(def_id: StringName, power: StringName, offset: Vector2, hp: int = 0) -> EntityState:
	var e: EntityState = _f.with_ai(_f.enemy(def_id, _f.center() + offset))
	Elites.make(_state, e, power)
	if hp > 0:
		e.hp = hp
	return e


## Kills `e` for player 1 and returns the events.
func _kill(e: EntityState) -> Array[GameEvent]:
	return Combat.hit_enemy(_state, 1, e, 100000, 0.0, Vector2.RIGHT)


func _xp_of(events: Array[GameEvent]) -> int:
	return CombatFixture.of_type(events, &"enemy_killed")[0].data["xp"]


# --- Who is one -------------------------------------------------------------------------


func test_chances() -> void:
	var tile: Vector2i = Vector2i(10, 10)
	_state.clock.tick_in_day = ClockState.ticks_at(12)
	assert_eq(Elites.chance(_state, tile), 0.06)
	_state.clock.tick_in_day = ClockState.ticks_at(23)
	assert_eq(Elites.chance(_state, tile), 0.12)
	_state.world.events.moon_active = true
	assert_eq(Elites.chance(_state, tile), 0.2)
	_state.world.events.difficulty = Difficulty.CRAZY
	assert_eq(Elites.chance(_state, tile), 0.4)
	_state.world.events.difficulty = Difficulty.PEACEFUL
	assert_eq(Elites.chance(_state, tile), 0.0)
	_state.world.events = WorldEvents.new()
	_state.clock.day = 1
	assert_eq(Elites.chance(_state, tile), 0.0, "none on day 1")


func test_rolled_with_every_power() -> void:
	_state.clock.tick_in_day = ClockState.ticks_at(23)
	var seen: Dictionary[StringName, int] = {}
	var count: int = 0
	for i: int in 2000:
		var e: EntityState = _f.enemy(&"goblin", _f.center())
		Elites.roll(_state, e)
		if Elites.is_elite(e):
			count += 1
			seen[Elites.power_of(e)] = seen.get(Elites.power_of(e), 0) + 1
		_state.entities.clear()
	assert_true(count >= 180 and count <= 300, "%d of 2000" % count)
	for id: StringName in Elites.IDS:
		assert_true(seen.get(id, 0) >= 12, "%s: %d" % [id, seen.get(id, 0)])


func test_never_bosses_or_helpers() -> void:
	_state.world.events.moon_active = true
	_state.world.events.difficulty = Difficulty.CRAZY
	for i: int in 100:
		var boss: EntityState = _f.enemy(&"forest_troll", _f.center())
		Elites.roll(_state, boss)
		assert_false(Elites.is_elite(boss))
		_state.entities.clear()


func test_a_spawned_one_says_so() -> void:
	var e: EntityState = _elite(&"wolf", Elites.VAMPIRE, Vector2(80, 0))
	assert_eq(SpawnSystem.spawned_event(e).data["elite"], Elites.VAMPIRE)
	assert_eq(Elites.title(e), "Vampire Wolf")
	assert_eq(Elites.title(_f.enemy(&"wolf", _f.center())), "Wolf")
	assert_eq(Elites.power_of(_f.reloaded().entities[e.id]), Elites.VAMPIRE, "saved")


func test_a_tamed_one_is_a_normal_wolf() -> void:
	var wolf: EntityState = _elite(&"wolf", Elites.GIANT, Vector2(12, 0), 3)
	Pets.tame_enemy(_state, _f.player, wolf)
	assert_false(_state.entities.has(wolf.id))
	var pet: EntityState = Pets.following(_state, 1)
	assert_false(Elites.is_elite(pet))
	assert_eq(pet.radius, ContentDB.animal(&"wolf").body_radius_px)


# --- What they can ----------------------------------------------------------------------


func test_giant() -> void:
	var normal: EntityState = _f.enemy(&"wolf", _f.center() + Vector2(100, 100))
	var giant: EntityState = _elite(&"wolf", Elites.GIANT, Vector2(100, 0))
	assert_eq(giant.hp, 3 * normal.hp)
	assert_eq(Enemies.max_hp(giant), 3 * normal.hp)
	assert_true(giant.radius > normal.radius * 1.5)
	var attack: Dictionary = ContentDB.enemy(&"wolf").attacks[0]
	assert_true(EnemyDef.attack_range(Elites.attack_of(giant, attack)) > EnemyDef.attack_range(attack))
	assert_eq(Elites.attack_of(normal, attack), attack)
	for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		_f.place_wall(Vector2i(20, 20) + offset)
	var stuck: EntityState = _f.enemy(&"wolf", WorldState.tile_center(Vector2i(20, 20)))
	Elites.make(_state, stuck, Elites.GIANT)
	assert_eq(Elites.power_of(stuck), Elites.SWIFT, "no room")


func test_swift_is_faster() -> void:
	var walked: Dictionary[StringName, float] = {}
	for power: StringName in [&"", Elites.SWIFT]:
		before_each()
		var e: EntityState = _f.with_ai(_f.enemy(&"wolf", _f.center() + Vector2(120, 0)))
		if not power.is_empty():
			Elites.make(_state, e, power)
		_f.engage(e)
		var from: Vector2 = e.position
		_f.steps(15)
		walked[power] = from.distance_to(e.position)
	assert_true(walked[Elites.SWIFT] > walked[&""] * 1.4, str(walked))


func test_burning_frozen_and_vampire() -> void:
	for row: Array in [[Elites.BURNING, StatusEffects.BURNING], [Elites.FROZEN, StatusEffects.FROZEN]]:
		before_each()
		var e: EntityState = _elite(&"skeleton", row[0], Vector2(12, 0))
		_f.engage(e)
		_f.steps_until(&"player_hit", 100)
		assert_true(StatusEffects.has(_f.player, row[1]), str(row))
		assert_true(StatusEffects.is_immune(e, row[1]))
		assert_true(StatusEffects.apply(e, row[1], 100).is_empty())
	before_each()
	var vampire: EntityState = _elite(&"skeleton", Elites.VAMPIRE, Vector2(12, 0), 5)
	_f.engage(vampire)
	var events: Array[GameEvent] = _f.steps_until(&"player_hit", 100)
	var damage: int = CombatFixture.of_type(events, &"player_hit")[0].data["damage"]
	assert_eq(vampire.hp, 5 + damage)
	assert_eq(CombatFixture.of_type(events, &"enemy_healed")[0].data,
			{"entity_id": vampire.id, "amount": damage, "hp_left": 5 + damage})


func test_explosive_blows_up_a_second_later() -> void:
	_f.sim.remove_system(EnemyAISystem)
	_state.world.put_structure(Vector2i(11, 11), WorldState.make_structure_entry(&"wall"))
	var bomb: EntityState = _elite(&"goblin", Elites.EXPLOSIVE, Vector2(16, 0))
	var other: EntityState = _f.enemy(&"slime", _f.center() + Vector2(30, 0))
	var second: EntityState = _elite(&"slime", Elites.EXPLOSIVE, Vector2(34, 0))
	var events: Array[GameEvent] = _kill(bomb)
	var mark: GameEvent = CombatFixture.of_type(events, &"danger_area")[0]
	assert_eq([mark.data["attack_id"], mark.data["ticks"]], [Strikes.BLAST, 20])
	assert_true(CombatFixture.of_type(_f.steps(19), &"strike_landed").is_empty())
	assert_eq(_f.player.hp, 100)
	events = _f.steps(3)
	assert_eq(CombatFixture.of_type(events, &"strike_landed").size(), 1)
	assert_true(_f.player.hp < 100)
	assert_false(_state.entities.has(other.id), "it hurts others too")
	assert_eq(CombatFixture.of_type(events, &"enemy_killed")[0].data["killer"], 1, "for the one who killed it")
	assert_false(_state.entities.has(second.id))
	assert_eq(CombatFixture.of_type(events, &"danger_area").size(), 1, "and it sets off the next")
	assert_false(Structures.is_damaged(_state.world, Vector2i(11, 11)), "nothing built is hurt")


func test_golden_runs_and_is_gone() -> void:
	var golden: EntityState = _elite(&"goblin", Elites.GOLDEN, Vector2(50, 0))
	var from: float = golden.position.distance_to(_f.player.position)
	var events: Array[GameEvent] = _f.steps(100)
	assert_true(golden.position.distance_to(_f.player.position) > from + 30.0, "it runs")
	assert_eq(_f.player.hp, 100, "it does not fight")
	golden.data[Elites.KEY_GONE_TICK] = float(_state.tick)
	golden.position = _f.player.position + Vector2(50, 0)
	events = _f.steps(30)
	assert_eq(CombatFixture.of_type(events, &"enemy_despawned")[0].data["reason"], Elites.DESPAWN_ESCAPED)
	before_each()
	golden = _elite(&"goblin", Elites.GOLDEN, Vector2(50, 0))
	_kill(golden)
	var coins: int = 0
	for id: int in _state.entities:
		if _state.entities[id].def_id == &"coin":
			coins += GroundItems.count_of(_state.entities[id])
	assert_true(coins >= Elites.GOLDEN_COINS_MIN, "%d coins" % coins)


func test_three_times_the_xp() -> void:
	assert_eq(_xp_of(_kill(_elite(&"wolf", Elites.SWIFT, Vector2(50, 0)))), 3 * ContentDB.enemy(&"wolf").xp)


# --- Kill streak ------------------------------------------------------------------------


func test_a_streak_gives_more_and_more() -> void:
	var one: int = ContentDB.enemy(&"slime").xp
	var expected: Array[int] = [1, 1, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 4, 5, 5]
	for i: int in expected.size():
		var events: Array[GameEvent] = _kill(_f.enemy(&"slime", _f.center() + Vector2(100, 0)))
		assert_eq(_xp_of(events), one * expected[i], "kill %d" % (i + 1))
		var streak: Array[GameEvent] = CombatFixture.of_type(events, &"kill_streak")
		if i == 0:
			assert_true(streak.is_empty())
		else:
			assert_eq(streak[0].data, {"kills": i + 1, "multiplier": expected[i], "ticks": 120})
			assert_eq(streak[0].player_id, 1)
		_f.steps(100)
	assert_eq(_f.reloaded().players[1].kill_streak, 16, "saved")
	assert_eq(_f.reloaded().players[1].kill_streak_until, _f.player.kill_streak_until)
	var ended: Array[GameEvent] = CombatFixture.of_type(_f.steps(21), &"kill_streak_ended")
	assert_eq(ended[0].data, {"kills": 16})
	assert_eq(_xp_of(_kill(_f.enemy(&"slime", _f.center() + Vector2(100, 0)))), one, "from the start again")


func test_a_streak_is_ones_own_and_fainting_ends_it() -> void:
	MapFixture.add_player(_state, Vector2(400, 400), 2)
	for i: int in 3:
		_kill(_f.enemy(&"slime", _f.center() + Vector2(100, 0)))
	assert_eq([_f.player.kill_streak, _state.players[2].kill_streak], [3, 0])
	assert_ne(StateHash.of_state(_f.reloaded()), "")
	_f.player.fainted = true
	_f.player.faint_ticks_left = 100
	_f.step()
	assert_eq(_f.player.kill_streak, 0)
