extends TestCase
## The dragon (SPEC 11.6, DragonSystem): its three phases, announced attacks, burning ground,
## helpers, scaling, leash and loot, and two fights: a careful player with frost gear wins,
## one who stands still does not.

const NEST: Rect2i = Rect2i(28, 34, 3, 3)
## 0.8 s.
const MIN_WARNING_TICKS: int = 16

var f: CombatFixture
var dragon: EntityState


func before_each() -> void:
	_set_up(3)


## An arena on a basalt island, player 1 in frost gear at its north side, the dragon awake.
func _set_up(rng_seed: int) -> void:
	f = CombatFixture.new(rng_seed, 60)
	f.state.world.enemy_spawning = false
	f.state.world.map.terrain.fill(Terrain.BASALT)
	f.state.world.map.lairs[WorldGen.LAIR_DRAGON_NEST] = NEST
	var home: Vector2 = LairBoss.home_center(f.state, WorldGen.LAIR_DRAGON_NEST)
	f.put_player(home - Vector2(0, 130))
	_equip(f.player)
	var events: Array[GameEvent] = f.step()
	assert_eq(CombatFixture.of_type(events, &"enemy_spawned").size(), 1, "it appears when somebody comes")
	dragon = LairBoss.living_boss(f.state, &"dragon")


## Level 16 (45 points), a frost sword and shield, iron armor and five potions.
func _equip(player: PlayerState) -> void:
	player.level = 16
	player.stats = {&"str": 20, &"def": 15, &"vit": 20, &"agi": 10}
	player.max_hp = 250
	player.hp = player.max_hp
	player.inventory.set_slot(0, ItemStack.new(&"frost_sword", 1))
	player.inventory.set_slot(1, ItemStack.new(&"health_potion", 5))
	player.equipment = {&"armor": &"iron_armor", &"shield": &"frost_shield"}


func _set_share(share: float) -> void:
	dragon.hp = roundi(float(Enemies.max_hp(dragon)) * share)
	EnemyAI.set_num(dragon, EnemyAI.KEY_LAST_HP, float(dragon.hp))


## The attacks announced over `ticks` ticks with a player who cannot die.
func _announced(ticks: int) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	f.engage(dragon)
	for i: int in ticks:
		f.player.hp = f.player.max_hp
		for e: GameEvent in CombatFixture.of_type(f.step(), &"danger_area"):
			var id: StringName = e.data["attack_id"]
			out[id] = out.get(id, 0) + 1
	return out


func test_it_waits_in_the_middle_of_its_arena() -> void:
	var home: Vector2 = LairBoss.home_center(f.state, WorldGen.LAIR_DRAGON_NEST)
	assert_eq(EnemyAI.home_of(dragon), home)
	assert_true(EmberWastes.arena_floor(NEST).has_point(WorldMap.world_to_tile(home)))
	LairBoss.mark_defeated(f.state, ContentDB.enemy(&"dragon"))
	f.state.entities.clear()
	assert_true(CombatFixture.of_type(f.steps(5), &"enemy_spawned").is_empty(), "gone once defeated")


func _days_pass(days: int) -> void:
	f.state.clock.day += days


func test_it_is_back_after_its_days_and_leaves_its_loot_again() -> void:
	var home: Vector2 = LairBoss.home_center(f.state, WorldGen.LAIR_DRAGON_NEST)
	var near: Vector2 = f.player.position
	var days: int = ContentDB.enemy(&"dragon").returns_after_days
	assert_true(days >= 1)
	Combat.kill_enemy(f.state, dragon, 1)
	f.state.entities.clear()
	f.put_player(Vector2(30, 30))
	_days_pass(days - 1)
	assert_true(CombatFixture.of_type(f.steps(5), &"boss_returned").is_empty(), "not yet")
	f.put_player(near)
	assert_true(CombatFixture.of_type(f.steps(5), &"enemy_spawned").is_empty(), "the nest is empty")
	_days_pass(1)
	var events: Array[GameEvent] = f.steps(40)
	assert_true(CombatFixture.of_type(events, &"boss_returned").is_empty(), "not while somebody stands in its arena")
	assert_true(CombatFixture.of_type(events, &"enemy_spawned").is_empty())
	f.put_player(Vector2(30, 30))
	events = CombatFixture.of_type(f.steps(5), &"boss_returned")
	assert_eq(events.size(), 1, "said once")
	assert_eq([events[0].data, events[0].player_id], [{"def_id": &"dragon"}, 0], "to everybody")
	assert_true(f.state.world.is_boss_defeated(&"dragon"), "the deed stays done")
	assert_null(LairBoss.living_boss(f.state, &"dragon"), "it appears when somebody comes")
	f.put_player(near)
	assert_eq(CombatFixture.of_type(f.steps(5), &"enemy_spawned").size(), 1)
	dragon = LairBoss.living_boss(f.state, &"dragon")
	assert_eq([dragon.hp, EnemyAI.home_of(dragon)], [Enemies.max_hp(dragon), home])
	test_loot_is_worth_it()
	assert_false(LairBoss.is_back(f.state, ContentDB.enemy(&"dragon")), "and gone again")
	assert_eq(f.state.world.boss_returns.size(), 1, "until the next time")


func test_the_wait_goes_on_after_loading() -> void:
	Combat.kill_enemy(f.state, dragon, 1)
	f.state.entities.clear()
	f.put_player(Vector2(30, 30))
	_days_pass(ContentDB.enemy(&"dragon").returns_after_days - 1)
	var other: Simulation = Simulation.new(f.reloaded())
	assert_eq(other.state.world.boss_returns, f.state.world.boss_returns)
	for state: GameState in [f.state, other.state]:
		assert_false(LairBoss.is_back(state, ContentDB.enemy(&"dragon")))
		state.clock.day += 1
	f.step()
	other.step()
	assert_true(LairBoss.is_back(other.state, ContentDB.enemy(&"dragon")))
	assert_eq(StateHash.of_state(other.state), StateHash.of_state(f.state))


func test_people_know_that_it_is_back() -> void:
	var gone: Dictionary = {"type": &"boss_back", "boss": &"dragon", "value": false}
	var back: Dictionary = {"type": &"boss_back", "boss": &"dragon"}
	assert_false(Dialogue.condition_met(f.state, f.player, back), "never beaten is not back")
	LairBoss.mark_defeated(f.state, ContentDB.enemy(&"dragon"))
	assert_true(Dialogue.condition_met(f.state, f.player, gone))
	f.state.world.boss_returns.clear()
	assert_true(Dialogue.condition_met(f.state, f.player, back))
	assert_false(Dialogue.condition_met(f.state, f.player, gone))
	f.state.world.defeated_bosses[&"forest_troll"] = true
	back["boss"] = &"forest_troll"
	assert_false(Dialogue.condition_met(f.state, f.player, back), "the troll stays dead")


func test_phases_have_their_attacks() -> void:
	var first: Dictionary[StringName, int] = _announced(400)
	assert_true(first.has(&"claw") and first.has(&"tail"), "phase 1: %s" % [first])
	assert_false(first.has(&"breath") or first.has(&"fireball"), "no fire yet: %s" % [first])
	_set_share(0.5)
	var second: Dictionary[StringName, int] = _announced(400)
	assert_true(second.has(&"breath") and second.has(&"claw") and second.has(&"tail"), "phase 2: %s" % [second])
	assert_false(second.has(&"fireball") or second.has(&"shockwave"), "still on the ground: %s" % [second])
	_set_share(0.3)
	var third: Dictionary[StringName, int] = _announced(400)
	assert_true(third.has(&"fireball") and third.has(&"shockwave") and third.has(&"breath"), "phase 3: %s" % [third])


func test_breath_and_fireballs_leave_burning_ground() -> void:
	_set_share(0.5)
	f.engage(dragon)
	f.steps_until(&"ground_ignited", 200)
	assert_true(f.state.world.burning_ground.size() >= 5, "%d tiles burn" % f.state.world.burning_ground.size())
	for tile: Vector2i in f.state.world.burning_ground:
		assert_true(f.state.world.burning_ground[tile].x > f.state.tick, "each has its end")
	assert_false(StatusEffects.has(dragon, StatusEffects.BURNING), "its own fire does it nothing")


func test_flight_cannot_be_hit_and_ends_with_helpers() -> void:
	_set_share(0.3)
	f.engage(dragon)
	f.steps_until_state(dragon, DragonSystem.STATE_FLYING, 60)
	assert_true(DragonSystem.is_airborne(dragon))
	var hp: int = dragon.hp
	assert_true(Combat.hit_enemy(f.state, 1, dragon, 100, 0.0, Vector2.RIGHT).is_empty(), "out of reach")
	assert_eq(dragon.hp, hp)
	f.player.hp = 100000
	var events: Array[GameEvent] = f.steps_until_state(dragon, EnemyAI.STATE_ATTACK, 400)
	assert_true(CombatFixture.of_type(events, &"fireball_landed").size() >= 10)
	var helpers: Array[GameEvent] = CombatFixture.of_type(events, &"enemy_spawned")
	assert_eq(helpers.size(), 2, "one, and one per player")
	assert_eq(helpers[0].data["def_id"], &"ember_imp")
	f.steps(2)
	assert_true(Combat.hit_enemy(f.state, 1, dragon, 100, 0.0, Vector2.RIGHT).size() > 0, "on the ground again")
	assert_true(EnemyAI.state_of(dragon) == EnemyAI.STATE_ATTACK, "and needs a moment")


func test_health_grows_with_the_players_near_it() -> void:
	var full: int = Enemies.max_hp(dragon)
	_set_share(0.5)
	var friend: PlayerState = MapFixture.add_player(f.state, f.player.position + Vector2(20, 0), 2)
	friend.hp = 100000
	f.player.hp = 100000
	var far: PlayerState = MapFixture.add_player(f.state, Vector2(20, 20), 3)
	far.hp = 100
	f.engage(dragon)
	f.steps(2)
	assert_eq(Enemies.max_hp(dragon), roundi(full * (1.0 + DragonSystem.HP_PER_PLAYER)))
	assert_almost_eq(float(dragon.hp) / Enemies.max_hp(dragon), 0.5, 0.001)
	f.state.players.erase(2)
	f.steps(2)
	assert_true(Enemies.max_hp(dragon) > full, "it does not shrink in a fight")


func test_leash_and_rest() -> void:
	_set_share(0.5)
	f.engage(dragon)
	f.put_player(Vector2(30, 30))
	f.steps(300)
	assert_eq(EnemyAI.target_of(dragon), 0, "gave up")
	assert_true(dragon.position.distance_to(EnemyAI.home_of(dragon)) <= EnemyAI.WANDER_RADIUS_PX + 4.0, "went home")
	assert_true(dragon.hp > Enemies.max_hp(dragon) * 0.5, "and rests")


func test_a_save_in_the_middle_of_the_flight_goes_on_the_same() -> void:
	_set_share(0.3)
	f.player.hp = 100000
	f.engage(dragon)
	f.steps_until_state(dragon, DragonSystem.STATE_FLYING, 60)
	f.steps(40)
	assert_true(dragon.ai.has(DragonSystem.KEY_MARKS), "fireballs are on their way")
	var other: Simulation = Simulation.new(f.reloaded())
	for i: int in 200:
		f.step()
		other.step()
	assert_eq(StateHash.of_state(other.state), StateHash.of_state(f.state))


func test_loot_is_worth_it() -> void:
	Combat.kill_enemy(f.state, dragon, 1)
	var found: Dictionary[StringName, int] = {}
	for id: int in f.state.entities:
		var e: EntityState = f.state.entities[id]
		if e.kind == EntityState.KIND_GROUND_ITEM:
			found[e.def_id] = found.get(e.def_id, 0) + GroundItems.count_of(e)
	assert_eq(found.get(&"dragon_egg", 0), 1)
	assert_eq(found.get(&"dragon_heart", 0), 1)
	assert_true(found.get(&"dragon_scale", 0) >= 12, "enough for the sword and the armor")
	assert_true(f.state.world.is_boss_defeated(&"dragon"))


## Standing still loses. Every hit of the dragon itself was announced on that spot at least
## MIN_WARNING_TICKS earlier.
func test_standing_still_loses_but_every_hit_was_announced() -> void:
	for share: float in [1.0, 0.6, 0.3]:
		_set_up(5)
		_set_share(share)
		var warned: Array[Dictionary] = []
		var hits: int = 0
		var fainted: bool = false
		for i: int in 2400:
			var now: int = f.state.tick
			var events: Array[GameEvent] = f.step()
			for e: GameEvent in events:
				if e.type == &"danger_area":
					assert_true(int(e.data["ticks"]) >= MIN_WARNING_TICKS, "%s warns long enough" % e.data["attack_id"])
					warned.append({"event": e, "at": now + int(e.data["ticks"])})
				elif e.type == &"player_hit" and not e.data.has("effect") and _is_dragons(events):
					hits += 1
					var known: bool = false
					for w: Dictionary in warned:
						known = known or (int(w["at"]) == now and DragonFighter.covers(w["event"], f.center(), 4.0))
					assert_true(known, "phase share %.1f: a hit at tick %d without a warning" % [share, now])
				fainted = fainted or e.type == &"player_fainted"
			if fainted:
				break
		assert_true(fainted, "share %.1f: standing still loses" % share)
		assert_true(hits > 0)
		assert_true(dragon.hp > 0)


func _is_dragons(events: Array[GameEvent]) -> bool:
	if not CombatFixture.of_type(events, &"fireball_landed").is_empty():
		return true
	for e: GameEvent in CombatFixture.of_type(events, &"enemy_attacked"):
		if e.data["entity_id"] == dragon.id:
			return true
	return false


func test_a_careful_player_with_frost_gear_wins() -> void:
	for rng_seed: int in [1, 2, 3]:
		_set_up(rng_seed)
		var fighter: DragonFighter = DragonFighter.new(f, dragon)
		var ticks: int = 0
		var won: bool = false
		while ticks < 9600 and not won and not f.player.fainted:
			ticks += 1
			won = not CombatFixture.of_type(fighter.step(), &"boss_defeated").is_empty()
		print("    seed %d: %s after %d s, %d of %d HP, %d potions left, dragon %d HP" % [rng_seed,
				"won" if won else "lost", roundi(ticks / 20.0), f.player.hp, f.player.max_hp,
				f.player.inventory.count_of(&"health_potion"), dragon.hp])
		assert_true(won, "seed %d" % rng_seed)
		assert_true(ticks > 20 * 45, "but it takes a while")
