extends TestCase
## Status effects (SPEC 11.7): StatusEffects, BurningGround, and where combat, movement and
## saving use them.

const NEAR: Vector2 = Vector2(186, 165)


func _still(f: CombatFixture) -> void:
	f.sim.remove_system(EnemyAISystem)


func test_apply_has_clear_and_time() -> void:
	var f: CombatFixture = CombatFixture.new()
	_still(f)
	var started: Array[GameEvent] = StatusEffects.apply(f.player, StatusEffects.WET, 5)
	assert_eq(started.size(), 1)
	assert_eq(started[0].type, &"effect_started")
	assert_eq(started[0].player_id, 1)
	assert_true(StatusEffects.has(f.player, StatusEffects.WET))
	assert_eq(StatusEffects.apply(f.player, StatusEffects.WET, 3).size(), 0, "no second start")
	assert_eq(StatusEffects.ticks_left(f.player, StatusEffects.WET), 5, "the longer time stays")
	f.steps(4)
	assert_eq(StatusEffects.ticks_left(f.player, StatusEffects.WET), 1)
	assert_eq(CombatFixture.of_type(f.step(), &"effect_ended").size(), 1)
	assert_false(StatusEffects.has(f.player, StatusEffects.WET))
	StatusEffects.apply(f.player, StatusEffects.POISONED, 50)
	assert_eq(StatusEffects.clear(f.player).size(), 1)
	assert_true(f.player.effects.is_empty())
	assert_eq(StatusEffects.apply(f.player, &"sleepy", 50).size(), 0, "unknown effect")


func test_burning_and_poison_hurt() -> void:
	var f: CombatFixture = CombatFixture.new()
	_still(f)
	var wolf: EntityState = f.enemy(&"wolf", Vector2(300, 300))
	var hp: int = wolf.hp
	StatusEffects.apply(wolf, StatusEffects.BURNING, 60, 1)
	StatusEffects.apply(f.player, StatusEffects.BURNING, 60)
	var events: Array[GameEvent] = f.steps(60)
	assert_eq(hp - wolf.hp, 6 * StatusEffects.BURN_DAMAGE_ENTITY)
	assert_eq(100 - f.player.hp, 6 * StatusEffects.BURN_DAMAGE_PLAYER)
	assert_eq(CombatFixture.of_type(events, &"enemy_hit").size(), 6, "numbers for the views")
	assert_eq(CombatFixture.of_type(events, &"player_hit")[0].data["effect"], StatusEffects.BURNING)
	f.player.hp = 100
	StatusEffects.apply(f.player, StatusEffects.POISONED, 60)
	f.steps(60)
	assert_eq(100 - f.player.hp, 4 * StatusEffects.POISON_DAMAGE_PLAYER)


func test_death_by_effect_credits_the_player_who_caused_it() -> void:
	var f: CombatFixture = CombatFixture.new()
	_still(f)
	var wolf: EntityState = f.enemy(&"wolf", Vector2(300, 300), 3)
	StatusEffects.apply(wolf, StatusEffects.POISONED, 60, 1)
	var events: Array[GameEvent] = f.steps(20)
	assert_eq(CombatFixture.of_type(events, &"enemy_killed")[0].data["killer"], 1)
	assert_eq(f.player.xp, ContentDB.enemy(&"wolf").xp)
	f.player.hp = 1
	StatusEffects.apply(f.player, StatusEffects.BURNING, 60)
	assert_eq(CombatFixture.of_type(f.steps(20), &"player_fainted").size(), 1)
	assert_true(f.player.effects.is_empty(), "fainting ends every effect")


func test_wet_fire_and_frost() -> void:
	var f: CombatFixture = CombatFixture.new()
	StatusEffects.apply(f.player, StatusEffects.BURNING, 60)
	StatusEffects.apply(f.player, StatusEffects.WET, 60)
	assert_eq(f.player.effects.keys(), [StatusEffects.WET], "water puts the fire out")
	assert_eq(StatusEffects.apply(f.player, StatusEffects.BURNING, 60).size(), 0, "wet things do not burn")
	assert_eq(StatusEffects.damage_factor(f.player, StatusEffects.DAMAGE_LIGHTNING), 2.0)
	StatusEffects.clear(f.player)
	StatusEffects.apply(f.player, StatusEffects.FROZEN, 60)
	StatusEffects.apply(f.player, StatusEffects.BURNING, 60)
	assert_eq(f.player.effects.keys(), [StatusEffects.BURNING], "fire thaws")


func test_hammers_hit_the_frozen_harder() -> void:
	var damage: Array[int] = []
	for frozen: bool in [false, true]:
		var f: CombatFixture = CombatFixture.new()
		_still(f)
		var target: EntityState = f.enemy(&"yeti", NEAR)
		f.hold(&"hammer")
		f.player.stats[&"str"] = 60
		if frozen:
			StatusEffects.apply(target, StatusEffects.FROZEN, 60)
		damage.append(CombatFixture.of_type(f.step(AttackCommand.new(Vector2.RIGHT)), &"enemy_hit")[0].data["damage"])
	assert_almost_eq(float(damage[1]) / float(damage[0]), 1.5, 0.02)


func test_fire_spreads_to_wooden_enemies_only() -> void:
	var f: CombatFixture = CombatFixture.new()
	_still(f)
	var burning: EntityState = f.enemy(&"wolf", Vector2(300, 300))
	var troll: EntityState = f.enemy(&"forest_troll", Vector2(316, 300))
	var wolf: EntityState = f.enemy(&"wolf", Vector2(288, 300))
	StatusEffects.apply(burning, StatusEffects.BURNING, 30, 1)
	f.steps(12)
	assert_true(StatusEffects.has(troll, StatusEffects.BURNING), "the wooden one burns")
	assert_false(StatusEffects.has(wolf, StatusEffects.BURNING))


func test_frozen_player_walks_slower() -> void:
	var f: CombatFixture = CombatFixture.new()
	var step: float = MoveCommand.speed(false) / 20.0
	StatusEffects.apply(f.player, StatusEffects.FROZEN, 60)
	assert_eq(CombatFixture.rejection(f.step(MoveCommand.new(f.player.position + Vector2(step, 0), Vector2i.RIGHT))),
			"step too long")
	var walked: Vector2 = PeerInput.walk(f.state, f.player, f.player.position, Vector2(step, 0), false)
	assert_almost_eq(walked.x - f.player.position.x, step * 0.5, 0.02)
	assert_eq(CombatFixture.rejection(f.step(MoveCommand.new(walked, Vector2i.RIGHT))), "", "host and client agree")


func test_stunned_player_can_do_nothing() -> void:
	var f: CombatFixture = CombatFixture.new()
	f.hold(&"wooden_sword")
	StatusEffects.apply(f.player, StatusEffects.STUNNED, 5)
	assert_eq(CombatFixture.rejection(f.step(AttackCommand.new(Vector2.RIGHT))), "stunned")
	assert_eq(CombatFixture.rejection(f.step(DodgeCommand.new(Vector2.RIGHT))), "stunned")
	assert_eq(CombatFixture.rejection(f.step(MoveCommand.new(f.player.position + Vector2(0.2, 0)))), "stunned")
	assert_eq(PeerInput.walk(f.state, f.player, f.player.position, Vector2(3, 0), false), f.player.position)
	assert_eq(CombatFixture.rejection(f.step(SelectHotbarCommand.new(2))), "", "looking at the bags is fine")
	f.steps(2)
	f.player.hotbar_index = 0
	assert_eq(CombatFixture.rejection(f.step(AttackCommand.new(Vector2.RIGHT))), "", "over")


func test_stunned_and_frozen_enemies() -> void:
	var f: CombatFixture = CombatFixture.new()
	var wolf: EntityState = f.enemy(&"wolf", Vector2(250, 165))
	f.engage(wolf)
	StatusEffects.apply(wolf, StatusEffects.STUNNED, 10)
	var start: Vector2 = wolf.position
	f.steps(10)
	assert_eq(wolf.position, start, "stands")
	f.step()
	var step: float = start.distance_to(wolf.position)
	assert_true(step > 0.0, "and goes on")
	StatusEffects.apply(wolf, StatusEffects.FROZEN, 10)
	start = wolf.position
	f.step()
	assert_almost_eq(start.distance_to(wolf.position), step * 0.5, 0.01)


## A weapon's effect lands with the hit; dragon armor keeps the fire off its wearer.
func test_weapons_carry_effects_and_armor_resists() -> void:
	var f: CombatFixture = CombatFixture.new()
	_still(f)
	var yeti: EntityState = f.enemy(&"yeti", NEAR)
	f.hold(&"dragon_sword")
	f.step(AttackCommand.new(Vector2.RIGHT))
	assert_eq(yeti.effects[StatusEffects.BURNING].y, 1, "burns, credited to player 1")
	f.player.equipment[&"armor"] = &"dragon_armor"
	assert_eq(StatusEffects.apply(f.player, StatusEffects.BURNING, 60).size(), 0)
	assert_eq(StatusEffects.apply(f.player, StatusEffects.POISONED, 60).size(), 1)
	var slime: EntityState = f.enemy(&"fire_slime", Vector2(300, 300))
	assert_eq(StatusEffects.apply(slime, StatusEffects.BURNING, 60).size(), 0, "fire slimes are used to it")


func test_projectiles_carry_effects_unless_blocked() -> void:
	for blocking: bool in [false, true]:
		var f: CombatFixture = CombatFixture.new()
		if blocking:
			f.player.equipment[&"shield"] = &"iron_shield"
			f.step(SetBlockCommand.new(true))
		var shot: EntityState = ProjectileSystem.spawn(f.state, ProjectileSystem.TEAM_ENEMY, 0, &"imp_fire",
				f.center() + Vector2(20, 0), Vector2.LEFT, 160.0, 100.0, 10, 0.0)
		ProjectileSystem.set_effect(shot, StatusEffects.BURNING, 1.0, 40)
		assert_eq(CombatFixture.of_type(f.steps(5), &"player_hit").size(), 1)
		assert_eq(StatusEffects.has(f.player, StatusEffects.BURNING), not blocking)


func test_burning_ground() -> void:
	var f: CombatFixture = CombatFixture.new()
	_still(f)
	var here: Vector2i = WorldMap.world_to_tile(f.center())
	f.place_wall(here + Vector2i(1, 0))
	f.state.world.floors[here + Vector2i(0, 1)] = &"floor"
	var tiles: Array[Vector2i] = [here, here + Vector2i(1, 0), here + Vector2i(0, 1), here + Vector2i(-1, 0)]
	var lit: Array[GameEvent] = BurningGround.ignite(f.state, tiles, 30)
	assert_eq(lit[0].data["tiles"], [here, here + Vector2i(-1, 0)], "never buildings")
	f.steps(30)
	assert_true(BurningGround.is_burning(f.state, here))
	assert_eq(f.player.hp, 100 - 3 * StatusEffects.BURN_DAMAGE_PLAYER, "standing in it hurts")
	f.step()
	assert_false(BurningGround.is_burning(f.state, here), "burnt out")


func test_effects_and_fires_survive_a_save_and_count_in_the_hash() -> void:
	var f: CombatFixture = CombatFixture.new()
	var wolf: EntityState = f.enemy(&"wolf", Vector2(300, 300))
	var before: String = StateHash.of_state(f.state)
	StatusEffects.apply(f.player, StatusEffects.POISONED, 77, 2)
	var with_poison: String = StateHash.of_state(f.state)
	StatusEffects.apply(wolf, StatusEffects.BURNING, 33, 1)
	BurningGround.ignite(f.state, [Vector2i(3, 4)] as Array[Vector2i], 50, 1)
	assert_ne(before, with_poison)
	assert_ne(with_poison, StateHash.of_state(f.state))
	var loaded: GameState = f.reloaded()
	assert_eq(loaded.players[1].effects, f.player.effects)
	assert_eq(loaded.entities[wolf.id].effects, wolf.effects)
	assert_eq(loaded.world.burning_ground, f.state.world.burning_ground)
	assert_eq(f.state.world.frozen_copy().burning_ground, f.state.world.burning_ground)
	assert_eq(StatusEffects.from_dict({"burning": [-4, 1], "sleepy": [5, 1], "wet": "x"}).size(), 0, "broken data")


## Heat (SPEC 11.6): by day on ash and basalt, without cooling.
func test_heat() -> void:
	var f: CombatFixture = CombatFixture.new()
	assert_false(Heat.is_hot(f.state, 1), "on grass")
	for terrain: int in [Terrain.ASH, Terrain.BASALT]:
		f.state.world.map.terrain.fill(terrain)
		assert_true(Heat.is_hot(f.state, 1))
	var full: float = f.player.hunger
	f.step()
	assert_almost_eq(full - f.player.hunger, SurvivalSystem.HUNGER_PER_TICK * 2.0, 0.0000001)
	f.player.inventory.set_slot(5, ItemStack.new(&"cooling_charm", 1))
	assert_false(Heat.is_hot(f.state, 1), "the charm works in the bag")
	f.player.inventory.set_slot(5, ItemStack.new(&"dragon_armor", 1))
	assert_true(Heat.is_hot(f.state, 1), "armor only when worn")
	f.player.equipment[&"armor"] = &"dragon_armor"
	assert_false(Heat.is_hot(f.state, 1))
	f.player.equipment.clear()
	f.state.clock.tick_in_day = ClockState.ticks_at(22)
	assert_false(Heat.is_hot(f.state, 1), "nights are cool")
	assert_false(Heat.is_hot(f.state, 9), "no such player")


## Burning kills a wild animal like a hit does; one that belongs to somebody keeps its last HP.
func test_a_wild_animal_can_burn_to_death_and_a_tamed_one_not() -> void:
	var state: GameState = MapFixture.grass_state(20, 20)
	MapFixture.add_player(state, Vector2(50, 50))
	var wild: EntityState = Animals.spawn(state, &"cow", Vector2(200, 200))
	var tamed: EntityState = Animals.spawn(state, &"cow", Vector2(100, 200), 1)
	var types: Array[StringName] = []
	for event: GameEvent in StatusEffects.hurt(state, wild, 9999, 1, StatusEffects.BURNING):
		types.append(event.type)
	assert_eq(types.slice(0, 2), [&"animal_hit", &"animal_killed"])
	assert_false(state.entities.has(wild.id), "gone, its meat is on the ground")
	StatusEffects.hurt(state, tamed, 9999, 1, StatusEffects.BURNING)
	assert_eq(tamed.hp, 1)
