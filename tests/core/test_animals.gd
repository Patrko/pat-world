extends TestCase
## Animals (SPEC 11.3): living in the wild, hunting, taming, feeding, products, babies.
## Rules: Animals, AnimalSystem; the interact key: Interaction, AnimalCommand.

const DAY: int = ClockState.TICKS_PER_DAY

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()


## A `def_id` whose body is `offset` px from the player's feet centre.
func _animal(def_id: StringName, offset: Vector2, owner: int = 0) -> EntityState:
	var box: Vector2 = Enemies.box_for_radius(ContentDB.animal(def_id).body_radius_px)
	return Animals.spawn(f.state, def_id, f.center() + offset + Vector2(0.0, box.y * 0.5), owner)


func _press_e() -> Array[GameEvent]:
	return f.step(HeldItemActions.interact_for(f.state, 1, CombatInput.tile_in_front(f.player.position, f.player.facing)))


func _verb() -> String:
	return HudModel.interaction_verb(Interaction.target(f.state, 1))


# --- hunting ----------------------------------------------------------------------------

func test_a_sword_hunts_an_animal_and_its_meat_lands_on_the_ground() -> void:
	f.hold(&"stone_sword")
	var cow: EntityState = _animal(&"cow", Vector2(18, 0))
	var all: Array[GameEvent] = []
	for i: int in 200:
		cow.position = f.center() + Vector2(18, 3)
		all.append_array(f.step(AttackCommand.new(Vector2.RIGHT) if f.player.action_cooldown_ticks == 0 else null))
		f.player.stamina = 100.0
		if not f.state.entities.has(cow.id):
			break
	assert_false(f.state.entities.has(cow.id), "the cow is gone")
	assert_true(CombatFixture.of_type(all, &"animal_hit").size() >= 2)
	assert_true(CombatFixture.of_type(all, &"enemy_hit").is_empty(), "an animal is no enemy")
	assert_true(CombatFixture.of_type(all, &"enemy_killed").is_empty())
	var killed: Array[GameEvent] = CombatFixture.of_type(all, &"animal_killed")
	if not assert_eq(killed.size(), 1):
		return
	assert_eq(killed[0].data["def_id"], &"cow")
	var beef: int = f.player.inventory.count_of(&"raw_beef")
	for id: int in f.state.entities:
		if f.state.entities[id].def_id == &"raw_beef":
			beef += GroundItems.count_of(f.state.entities[id])
	assert_eq(beef, 3, "three pieces of beef")


func test_arrows_and_skills_hit_animals() -> void:
	f.hold(&"bow")
	f.player.inventory.set_slot(1, ItemStack.new(&"arrow", 5))
	var deer: EntityState = _animal(&"deer", Vector2(60, 0))
	f.step(AttackCommand.new(Vector2.RIGHT))
	var events: Array[GameEvent] = f.steps_until(&"animal_hit", 30)
	assert_eq(CombatFixture.of_type(events, &"animal_hit").size(), 1)
	assert_true(deer.hp < 24)
	var pig: EntityState = _animal(&"pig", Vector2(-10, 0))
	Combat.skill_strike(f.state, f.player, ContentDB.skill(&"spin_slash"), Vector2.RIGHT)
	assert_true(pig.hp < 20 or not f.state.entities.has(pig.id), "a skill hits it too")


func test_nobody_hurts_a_tamed_animal() -> void:
	f.hold(&"iron_sword")
	var cow: EntityState = _animal(&"cow", Vector2(14, 0), 1)
	assert_true(CombatFixture.of_type(f.step(AttackCommand.new(Vector2.RIGHT)), &"animal_hit").is_empty())
	assert_eq(cow.hp, 28)
	assert_null(Animals.huntable_at(Animals.all(f.state), Enemies.body_center(cow), 2.0), "arrows fly past it")


func test_a_hit_scares_the_whole_herd_but_not_the_others() -> void:
	f.hold(&"wood")
	var sheep: EntityState = _animal(&"sheep", Vector2(14, 0))
	var friend: EntityState = _animal(&"sheep", Vector2(60, 20))
	var pig: EntityState = _animal(&"pig", Vector2(60, -20))
	f.step(AttackCommand.new(Vector2.RIGHT))
	f.steps(6)
	assert_eq(sheep.ai_state, AnimalSystem.STATE_FLEE)
	assert_eq(friend.ai_state, AnimalSystem.STATE_FLEE)
	assert_ne(pig.ai_state, AnimalSystem.STATE_FLEE)
	var before: float = sheep.position.distance_to(f.player.position)
	f.steps(30)
	assert_true(sheep.position.distance_to(f.player.position) > before + 30.0, "it runs away")
	f.steps(AnimalSystem.HIT_FLEE_TICKS)
	assert_ne(sheep.ai_state, AnimalSystem.STATE_FLEE, "and calms down")


func test_shy_animals_run_from_sprinting_players_only() -> void:
	var rabbit: EntityState = _animal(&"rabbit", Vector2(50, 0))
	var step: Vector2 = Vector2(0, 1.0)
	for i: int in 12:
		f.step(MoveCommand.new(f.player.position + step, Vector2i.DOWN, false))
	assert_ne(rabbit.ai_state, AnimalSystem.STATE_FLEE, "walking is fine")
	for i: int in 12:
		f.step(MoveCommand.new(f.player.position - step, Vector2i.UP, true))
	assert_eq(rabbit.ai_state, AnimalSystem.STATE_FLEE)


func test_quests_and_sleep_do_not_count_animals_as_enemies() -> void:
	_animal(&"cow", Vector2(14, 0))
	assert_false(Sleep.enemy_nearby(f.state, f.player.position))
	assert_true(Enemies.living(f.state).is_empty())


# --- the wild ---------------------------------------------------------------------------

func test_every_new_world_has_food_near_the_start() -> void:
	for world_seed: int in [1, 7, 1234, 99]:
		var state: GameState = Simulation.new_game(world_seed).state
		var start: Vector2 = WorldMap.tile_to_world(state.world.map.spawn_tile)
		var reachable: PackedByteArray = Treasure.reachable_tiles(state.world.map)
		var kinds: Dictionary[StringName, bool] = {}
		var slow: int = 0
		for animal: EntityState in Animals.all(state):
			var tiles: float = animal.position.distance_to(start) / 16.0
			assert_true(tiles > 10.0 and tiles < 33.0, "%s at %.1f tiles" % [animal.def_id, tiles])
			assert_eq(reachable[state.world.map.index_of(WorldMap.world_to_tile(animal.position))], 1)
			assert_false(Collision.is_box_blocked(state, animal.position, Enemies.box_of(animal)))
			kinds[animal.def_id] = true
			slow += 0 if Animals.def_of(animal).shy else 1
		assert_true(kinds.size() >= 3, "seed %d: %s" % [world_seed, kinds.keys()])
		assert_true(slow >= 4, "seed %d: %d slow animals" % [world_seed, slow])


func test_animals_come_to_an_old_world_by_day_and_never_more_than_the_cap() -> void:
	var state: GameState = MapFixture.grass_state(120, 120, 5)
	MapFixture.add_player(state, Vector2(960, 960))
	state.world.enemy_spawning = true
	state.clock.tick_in_day = ClockState.ticks_at(9)
	var sim: Simulation = Simulation.new(state)
	sim.remove_system(SpawnSystem)
	var seen: int = 0
	for i: int in 1800:
		for e: GameEvent in sim.step():
			if e.type == &"animal_spawned":
				var at: Vector2 = e.data["position"]
				assert_true(at.distance_to(Vector2(960, 960)) > 15.0 * 16.0, "not in view")
				seen += 1
	assert_true(seen >= 6, "%d came in the first 90 s" % seen)
	assert_true(AnimalSystem.count_near(state, Vector2(960, 960)) <= AnimalSystem.CAP)


func test_no_animals_come_at_night_and_far_ones_leave() -> void:
	var state: GameState = MapFixture.grass_state(120, 120, 5)
	var player: PlayerState = MapFixture.add_player(state, Vector2(960, 960))
	state.world.enemy_spawning = true
	state.clock.tick_in_day = ClockState.ticks_at(23)
	assert_true(state.clock.is_night())
	var sim: Simulation = Simulation.new(state)
	sim.remove_system(SpawnSystem)
	var wild: EntityState = Animals.spawn(state, &"cow", Vector2(980, 900))
	var tamed: EntityState = Animals.spawn(state, &"cow", Vector2(980, 1000), 1)
	for i: int in 300:
		sim.step()
	assert_eq(Animals.all(state).size(), 2, "none came")
	player.position = Vector2(200, 200)
	for i: int in 100:
		sim.step()
	assert_false(state.entities.has(wild.id), "wild ones leave")
	assert_true(state.entities.has(tamed.id), "tamed ones stay")


func test_fences_keep_animals_in() -> void:
	for x: int in range(12, 17):
		for y: int in range(8, 13):
			if x == 12 or x == 16 or y == 8 or y == 12:
				f.state.world.structures[Vector2i(x, y)] = WorldState.make_structure_entry(&"fence")
	f.state.world.structures[Vector2i(12, 10)] = WorldState.make_structure_entry(&"door")
	var sheep: EntityState = Animals.spawn(f.state, &"sheep", WorldMap.tile_to_world(Vector2i(14, 10)), 1)
	var wild: EntityState = Animals.spawn(f.state, &"cow", WorldMap.tile_to_world(Vector2i(14, 11)))
	f.hold(&"wheat")
	Animals.hurt(f.state, 1, wild, 6, 0.0, Vector2.LEFT)
	for i: int in 600:
		f.step()
		for animal: EntityState in [sheep, wild]:
			if not Rect2(13 * 16, 9 * 16, 3 * 16, 3 * 16).has_point(animal.position - Vector2(0, 0.01)):
				fail("%s got out at tick %d: %s" % [animal.def_id, i, animal.position])
				return
	assert_eq(sheep.ai_state, AnimalSystem.STATE_FOLLOW, "it wants to come though")


# --- taming -----------------------------------------------------------------------------

func test_the_third_feeding_always_tames() -> void:
	f.hold(&"wheat", 10)
	for i: int in 12:
		var cow: EntityState = _animal(&"cow", Vector2(16, 0))
		var feedings: int = 0
		while not Animals.is_tamed(cow):
			assert_eq(_verb(), "Feed")
			assert_true(CombatFixture.rejection(_press_e()).is_empty())
			feedings += 1
			if feedings > 3:
				fail("not tame after %d feedings" % feedings)
				return
		assert_eq(Animals.owner_of(cow), 1)
		f.player.inventory.set_slot(0, ItemStack.new(&"wheat", 10))
		f.state.entities.erase(cow.id)


func test_a_horse_needs_three_carrots() -> void:
	f.hold(&"carrot", 5)
	var horse: EntityState = _animal(&"horse", Vector2(18, 0))
	_press_e()
	_press_e()
	assert_false(Animals.is_tamed(horse))
	var events: Array[GameEvent] = _press_e()
	assert_true(Animals.is_tamed(horse))
	assert_eq(CombatFixture.of_type(events, &"animal_tamed")[0].data["def_id"], &"horse")
	assert_eq(f.player.inventory.count_of(&"carrot"), 2)


func test_only_the_right_food_works() -> void:
	f.hold(&"carrot", 5)
	var cow: EntityState = _animal(&"cow", Vector2(16, 0))
	assert_eq(_verb(), "Look", "it tells what it likes")
	var events: Array[GameEvent] = _press_e()
	assert_eq(CombatFixture.of_type(events, &"animal_looked")[0].data["food"], &"wheat")
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(cow.id, Animals.ACTION_FEED))), "it does not like that")
	assert_eq(f.player.inventory.count_of(&"carrot"), 5)
	var deer: EntityState = _animal(&"deer", Vector2(-16, 0))
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(deer.id, Animals.ACTION_FEED))), "it does not like that")


func test_a_command_checks_everything() -> void:
	f.hold(&"wheat", 5)
	var cow: EntityState = _animal(&"cow", Vector2(100, 0))
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(cow.id, Animals.ACTION_FEED))), "out of reach")
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(9999, Animals.ACTION_FEED))), "no such animal")
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(cow.id, &"eat"))), "unknown action")
	cow.position = f.player.position + Vector2(10, 0)
	for action: StringName in [Animals.ACTION_COLLECT, Animals.ACTION_RIDE, Animals.ACTION_SADDLE, Animals.ACTION_STAY]:
		assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(cow.id, action))), "it is wild")
	cow.data[Animals.KEY_OWNER] = 2.0
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(cow.id, Animals.ACTION_RIDE))), "it is not yours")
	f.player.fainted = true
	f.player.faint_ticks_left = 5
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(cow.id, Animals.ACTION_PET))), "player fainted")


func test_no_more_than_forty_tamed_animals() -> void:
	for i: int in Animals.TAMED_CAP:
		Animals.spawn(f.state, &"chicken", Vector2(100 + i * 8, 300), 1)
	f.hold(&"wheat", 5)
	var cow: EntityState = _animal(&"cow", Vector2(16, 0))
	assert_eq(CombatFixture.rejection(f.step(AnimalCommand.new(cow.id, Animals.ACTION_FEED))), "you have too many animals")


func test_a_tamed_animal_follows_its_food_and_lives_where_it_stops() -> void:
	var cow: EntityState = Animals.spawn(f.state, &"cow", f.player.position + Vector2(90, 0), 1)
	f.hold(&"wheat")
	f.steps(80)
	assert_true(cow.position.distance_to(f.player.position) < 30.0, "it came: %s" % cow.position)
	var home: Vector2 = Animals.home_of(cow)
	assert_eq(home, cow.position)
	f.hold(&"wood")
	for i: int in 1200:
		f.step()
		assert_true(cow.position.distance_to(home) <= 5.5 * 16.0, "it stays around")


# --- what tamed animals give ------------------------------------------------------------

func test_eggs_milk_and_wool() -> void:
	var hen: EntityState = _animal(&"chicken", Vector2(14, 0), 1)
	var sheep: EntityState = Animals.spawn(f.state, &"sheep", Vector2(400, 400), 1)
	f.step()
	assert_false(Animals.has_product(hen))
	Animals.process_day(f.state)
	assert_true(Animals.has_product(hen), "an egg every day")
	assert_false(Animals.has_product(sheep), "wool takes two")
	hen.position = f.player.position + Vector2(14, 0)
	assert_eq(_verb(), "Collect egg")
	var events: Array[GameEvent] = _press_e()
	assert_eq(f.player.inventory.count_of(&"egg"), 1)
	assert_eq(CombatFixture.of_type(events, &"items_gained")[0].data, {"items": {"egg": 1}, "source": "harvest"})
	assert_eq(_verb(), "Pet", "nothing more to take")
	assert_eq(CombatFixture.of_type(_press_e(), &"animal_petted").size(), 1)
	Animals.process_day(f.state)
	assert_true(Animals.has_product(sheep))
	f.state.entities.erase(hen.id)
	sheep.position = f.player.position + Vector2(14, 0)
	assert_eq(_verb(), "Shear")
	_press_e()
	assert_eq(f.player.inventory.count_of(&"wool"), 2)


func test_milk_needs_a_bucket() -> void:
	var cow: EntityState = _animal(&"cow", Vector2(16, 0), 1)
	Animals.process_day(f.state)
	assert_eq(_verb(), "Milk")
	assert_eq(CombatFixture.rejection(_press_e()), "needs a bucket")
	f.player.inventory.add(&"bucket", 1)
	assert_true(CombatFixture.rejection(_press_e()).is_empty())
	assert_eq([f.player.inventory.count_of(&"milk"), f.player.inventory.count_of(&"bucket")], [1, 1])
	assert_false(Animals.has_product(cow))


func test_days_count_far_away_from_everybody_too() -> void:
	var state: GameState = MapFixture.grass_state(200, 60, 3)
	MapFixture.add_player(state, Vector2(100, 100))
	var hen: EntityState = Animals.spawn(state, &"chicken", Vector2(3000, 500), 7)
	var sim: Simulation = Simulation.new(state)
	sim.step()
	state.clock.tick_in_day = ClockState.TICKS_PER_DAY - 2
	for i: int in 5:
		sim.step()
	assert_true(Animals.has_product(hen), "its owner is not even here")


func test_two_fed_animals_have_a_baby_that_grows_up() -> void:
	f.hold(&"wheat", 10)
	var a: EntityState = _animal(&"sheep", Vector2(14, 0), 1)
	assert_eq(_verb(), "Feed")
	_press_e()
	assert_true(Animals.is_fed(a))
	assert_eq(_verb(), "Pet", "it has enough")
	var b: EntityState = _animal(&"sheep", Vector2(-14, 0), 1)
	f.player.facing = Vector2i.LEFT
	_press_e()
	var born: Array[GameEvent] = CombatFixture.of_type(f.steps_until(&"animal_born", 60), &"animal_born")
	if not assert_eq(born.size(), 1):
		return
	assert_eq(born[0].data["parents"], [a.id, b.id])
	var baby: EntityState = f.state.entities[born[0].data["entity_id"]]
	assert_true(Animals.is_baby(baby) and Animals.owner_of(baby) == 1 and baby.radius < a.radius)
	assert_false(Animals.is_fed(a) or Animals.wants_food(a), "the parents rest")
	f.steps(60)
	assert_eq(Animals.all(f.state).size(), 3, "one baby")
	Animals.process_day(f.state)
	assert_true(Animals.is_baby(baby) and not Animals.has_product(baby))
	assert_true(Animals.wants_food(a), "the parents are ready again")
	var events: Array[GameEvent] = Animals.process_day(f.state)
	assert_eq(CombatFixture.of_type(events, &"animal_grew_up").size(), 1)
	assert_eq([Animals.is_baby(baby), baby.radius], [false, a.radius])


func test_a_trough_can_feed_them() -> void:
	var cow: EntityState = _animal(&"cow", Vector2(40, 0), 1)
	var wild: EntityState = _animal(&"cow", Vector2(60, 0))
	assert_eq(Animals.tamed_near(f.state, cow.position, 96.0), [cow])
	assert_true(Animals.wants_food(cow))
	assert_eq(Animals.feed(f.state, cow).size(), 1)
	assert_true(Animals.is_fed(cow))
	assert_true(Animals.feed(f.state, wild).is_empty(), "nobody tames by himself")
	assert_false(Animals.is_tamed(wild))


# --- E order, saving --------------------------------------------------------------------

func test_the_order_of_the_interact_key() -> void:
	var tile: Vector2i = Vector2i(11, 10)
	var cow: EntityState = _animal(&"cow", Vector2(14, 0), 1)
	MapFixture.set_node(f.state, tile, &"oak_tree")
	assert_true(HeldItemActions.interact_for(f.state, 1, tile) is GatherCommand, "a tree before petting")
	f.hold(&"wheat")
	assert_true(HeldItemActions.interact_for(f.state, 1, tile) is AnimalCommand, "feeding before a tree")
	f.state.world.map.nodes.erase(tile)
	f.state.world.structures[tile] = WorldState.make_structure_entry(&"door")
	assert_true(HeldItemActions.interact_for(f.state, 1, tile) is InteractCommand, "a door before everything")
	f.state.world.structures[tile] = WorldState.make_structure_entry(&"fence")
	assert_true(HeldItemActions.interact_for(f.state, 1, tile) is AnimalCommand, "over the fence")
	cow.position = f.player.position + Vector2(-20, 0)
	assert_null(HeldItemActions.interact_for(f.state, 1, tile), "nothing behind the back")


func test_animals_survive_saving_exactly() -> void:
	var cow: EntityState = _animal(&"cow", Vector2(30, 0), 1)
	_animal(&"sheep", Vector2(50, 20))
	f.hold(&"wheat", 9)
	f.steps(50)
	Animals.process_day(f.state)
	var map: WorldMap = f.state.world.map
	map.world_seed = f.state.world.seed
	map.gen_version = f.state.world.gen_version
	var error: Array[String] = []
	var parsed: Dictionary = SaveFormat.parse(SaveFormat.encode(f.state, SaveInfo.new()), error)
	var loaded: GameState = GameState.from_dict(parsed, map)
	assert_eq(StateHash.of_state(loaded), StateHash.of_state(f.state))
	assert_true(Animals.has_product(loaded.entities[cow.id]))
	var other: Simulation = Simulation.new(loaded)
	for i: int in 400:
		other.step()
		f.step()
	assert_eq(StateHash.of_state(loaded), StateHash.of_state(f.state), "and go on the same way")


func test_a_perfect_day_is_not_slow() -> void:
	var state: GameState = MapFixture.grass_state(120, 120, 5)
	MapFixture.add_player(state, Vector2(960, 960))
	for i: int in 48:
		@warning_ignore("integer_division")
		Animals.spawn(state, &"cow", Vector2(700 + (i % 8) * 60, 700 + (i / 8) * 60), 1 if i < 40 else 0)
	var sim: Simulation = Simulation.new(state)
	var start: int = Time.get_ticks_usec()
	for i: int in 200:
		sim.step()
	var ms: float = float(Time.get_ticks_usec() - start) / 200000.0
	assert_true(ms < 12.0, "%.2f ms per tick with 48 animals" % ms)
