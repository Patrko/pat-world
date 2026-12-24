extends TestCase
## The potions (SPEC 11.7) and what their buffs do: Buffs, Stealth, TrampleSystem, StatusEffects.

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()
	f.sim.remove_system(AnimalSystem)
	f.sim.remove_system(SpawnSystem)


func _drink(item_id: StringName) -> Array[GameEvent]:
	f.hold(item_id)
	return f.step(UseItemCommand.new(0))


func test_every_potion_gives_its_buff() -> void:
	var expected: Dictionary = {&"speed_potion": &"speed", &"strength_potion": &"strength", &"fire_potion": &"fire_proof",
			&"invisibility_potion": &"invisible", &"giant_potion": &"giant"}
	for item_id: StringName in expected:
		var events: Array[GameEvent] = _drink(item_id)
		assert_eq(CombatFixture.of_type(events, &"buff_started")[0].data["buff"], expected[item_id])
		assert_eq(f.player.inventory.count_of(item_id), 0, "drunk")
		assert_eq(ContentDB.recipe(item_id).station, &"cauldron")
	assert_eq(ContentDB.item(&"giant_potion").buff_ticks, 600, "30 s")


func test_one_effect_of_a_kind_the_longer_stays() -> void:
	_drink(&"speed_potion")
	var long: int = Buffs.ticks_left(f.player, &"speed")
	_drink(&"venison_steak")
	assert_eq(Buffs.ticks_left(f.player, &"speed"), long - 1, "food does not shorten it")
	assert_almost_eq(Buffs.speed_factor(f.player), ContentDB.buff(&"speed").speed_factor, 0.0001, "not twice")
	_drink(&"strength_potion")
	assert_eq(f.player.buffs.size(), 2, "different effects run together")


func test_fire_potion() -> void:
	StatusEffects.apply(f.player, StatusEffects.BURNING, 50)
	assert_true(StatusEffects.has(f.player, StatusEffects.BURNING))
	_drink(&"fire_potion")
	StatusEffects.clear(f.player)
	StatusEffects.apply(f.player, StatusEffects.BURNING, 50)
	assert_false(StatusEffects.has(f.player, StatusEffects.BURNING), "does not burn")
	f.state.world.map.terrain.fill(Terrain.ASH)
	assert_false(Heat.is_hot(f.state, 1))
	f.player.buffs.clear()
	assert_true(Heat.is_hot(f.state, 1), "hot without it")


func test_drinking_puts_a_fire_out() -> void:
	StatusEffects.apply(f.player, StatusEffects.BURNING, 500)
	_drink(&"fire_potion")
	assert_false(StatusEffects.has(f.player, StatusEffects.BURNING))


func test_dragon_fire_does_half() -> void:
	var damage: Array[int] = []
	for with_potion: bool in [false, true]:
		before_each()
		f.player.max_hp = 1000
		f.player.hp = 1000
		if with_potion:
			Buffs.give(f.player, &"fire_proof", 1000)
		var def: EnemyDef = ContentDB.enemy(&"dragon")
		var total: Array[GameEvent] = []
		var dragons: DragonSystem = DragonSystem.new()
		for attack: Dictionary in def.attacks:
			if EnemyDef.attack_effect(attack) == StatusEffects.BURNING:
				dragons._hit_player(f.state, f.player, attack, 100, f.center() + Vector2(20, 0), total)
				break
		damage.append(1000 - f.player.hp)
	assert_true(damage[0] > 80 and damage[1] < damage[0] * 0.6 and damage[1] > 0, str(damage))


func test_enemies_do_not_notice_an_invisible_player() -> void:
	var goblin: EntityState = f.with_ai(f.enemy(&"goblin", f.center() + Vector2(50, 0)))
	_drink(&"invisibility_potion")
	var events: Array[GameEvent] = f.steps(100)
	assert_false(CombatFixture.states_of(events, goblin.id).has(EnemyAI.STATE_NOTICE))
	f.hold(&"")
	events = f.step(AttackCommand.new(Vector2.LEFT))
	assert_eq(CombatFixture.of_type(events, &"buff_ended")[0].data["buff"], &"invisible", "attacking ends it")
	goblin.position = f.player.position + Vector2(50, 0)
	events = f.steps(40)
	assert_true(CombatFixture.states_of(events, goblin.id).has(EnemyAI.STATE_NOTICE), "seen again")


func test_a_chase_ends_and_a_visible_friend_is_seen() -> void:
	var goblin: EntityState = f.enemy(&"goblin", f.center() + Vector2(60, 0), 500)
	f.engage(goblin)
	Buffs.give(f.player, &"invisible", 1000)
	f.steps(3)
	assert_eq(EnemyAI.target_of(goblin), 0, "it lost the player")
	var friend: PlayerState = MapFixture.add_player(f.state, f.player.position + Vector2(100, 0), 2)
	f.with_ai(goblin)
	f.steps(20)
	assert_eq(EnemyAI.target_of(goblin), friend.id)


func test_bosses_still_see() -> void:
	var troll: EntityState = f.with_ai(f.enemy(&"forest_troll", f.center() + Vector2(60, 0)))
	Buffs.give(f.player, &"invisible", 1000)
	f.steps(30)
	assert_eq(EnemyAI.target_of(troll), 1)


func test_giant_hits_harder_and_further() -> void:
	f.hold(&"iron_sword")
	var small: Combat.Weapon = Combat.weapon_of(f.player)
	var power: int = Combat.attack_power(f.player, small)
	Buffs.give(f.player, &"giant", 600)
	var big: Combat.Weapon = Combat.weapon_of(f.player)
	assert_almost_eq(big.reach_px, small.reach_px * 1.4, 0.001)
	assert_eq(Combat.attack_power(f.player, big), power * 2)
	f.hold(&"bow")
	assert_eq(Combat.weapon_of(f.player).reach_px, 160.0, "arrows fly as far as ever")


func test_giant_tramples_what_is_small() -> void:
	MapFixture.set_node(f.state, Vector2i(11, 10), &"berry_bush")
	MapFixture.set_node(f.state, Vector2i(13, 10), &"oak_tree")
	f.state.world.node_state[Vector2i(13, 10)] = WorldState.make_node_entry(8, true, 1000000)
	MapFixture.set_node(f.state, Vector2i(15, 10), &"rock")
	var walked: Array[GameEvent] = _walk_right(20)
	assert_eq(f.player.position.x, 176.0 - 5.0, "small people stop at the bush")
	assert_eq(CombatFixture.of_type(walked, &"node_depleted").size(), 0)
	Buffs.give(f.player, &"giant", 600)
	walked = _walk_right(40)
	assert_eq(CombatFixture.of_type(walked, &"stump_removed").size(), 1)
	assert_eq(CombatFixture.of_type(walked, &"node_depleted")[0].data["node_id"], &"berry_bush")
	assert_eq(f.state.world.live_node_at(Vector2i(15, 10)), &"rock", "rocks stay")
	f.player.buffs.clear()
	f.put_player(Vector2(168, 165))
	_walk_right(8)
	assert_true(f.player.position.x > 180.0, "the bush is trodden flat for everybody")
	assert_true(f.reloaded().world.is_trodden(Vector2i(11, 10)), "in the save")


func _walk_right(ticks: int) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for i: int in ticks:
		var step: Vector2 = Vector2(MoveCommand.WALK_SPEED / 20.0, 0)
		var to: Vector2 = Collision.move_and_slide(f.state, f.player.position, step, Collision.PLAYER_BOX)
		if to == f.player.position:
			to -= Vector2(1, 0) if i % 2 == 0 and Buffs.tramples(f.player) else Vector2.ZERO
		out.append_array(f.step(MoveCommand.new(to, Vector2i.RIGHT)))
	return out
