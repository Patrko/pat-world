extends TestCase
## A new player gets a meal on the first day: a bot starts new worlds, hunts, builds a
## campfire, cooks and eats before the evening, with commands only (SPEC 11.3).

const TREES: Array[StringName] = [&"oak_tree", &"pine_tree", &"snowy_pine"]
const COOKED: Dictionary[StringName, StringName] = {&"raw_chicken": &"roast_chicken", &"raw_pork": &"pork_chop",
		&"raw_beef": &"steak", &"raw_mutton": &"mutton_chop", &"raw_venison": &"venison_steak",
		&"raw_fish": &"cooked_fish", &"raw_meat": &"cooked_meat"}


func test_hunt_cook_and_eat_on_day_one() -> void:
	for world_seed: int in [3, 20260]:
		_play(world_seed)


func _play(world_seed: int) -> void:
	var sim: Simulation = Simulation.new_game(world_seed)
	var bot: PlaythroughBot = PlaythroughBot.new(sim)
	var hunted: Array[StringName] = []
	bot.tick_limit = ClockState.TICKS_PER_DAY
	# A campfire needs stone, a pickaxe a workbench.
	bot.gather([&"fiber_grass"], &"fiber", 8)
	bot.gather(TREES, &"wood", 8)
	bot.craft(&"workbench")
	var bench: Vector2i = bot.find_site(bot.my_tile() + Vector2i(2, 2), Vector2i(3, 1), 1)
	bot.place(&"workbench", bench)
	bot.gather(TREES, &"wood", 12)
	bot.craft(&"wooden_pickaxe")
	bot.gather([&"rock"], &"stone", 10, &"pickaxe")
	bot.craft(&"campfire")
	while hunted.size() < 2 and not bot.out_of_time():
		var prey: EntityState = _nearest_prey(sim.state)
		if prey == null:
			bot.wait(40)
			continue
		if _hunt(bot, prey):
			hunted.append(prey.def_id)
	bot.hold_position = false
	var raw: Dictionary[StringName, int] = {}
	for raw_id: StringName in COOKED:
		if bot.count(raw_id) > 0:
			raw[raw_id] = bot.count(raw_id)
	assert_true(not raw.is_empty(), "seed %d: raw food %s after hunting %s" % [world_seed, raw, hunted])
	var fire: Vector2i = bot.find_site(bot.my_tile(), Vector2i(1, 1), 1)
	assert_true(bot.place(&"campfire", fire), "seed %d: a campfire" % world_seed)
	for raw_id: StringName in raw:
		assert_true(bot.craft(COOKED[raw_id], 1), "seed %d: cooks %s" % [world_seed, raw_id])
	sim.state.players[1].hunger = minf(sim.state.players[1].hunger, 60.0)
	var hunger: float = sim.state.players[1].hunger
	var meal: StringName = COOKED[raw.keys()[0]]
	if bot.count(meal) > 0:
		bot.act(UseItemCommand.new(bot._slot_of(meal)))
	assert_true(sim.state.players[1].hunger > hunger + 20.0 or bot.meals > 0, "seed %d: a good meal" % world_seed)
	assert_eq(sim.state.clock.day, 1, "seed %d: on the first day" % world_seed)
	assert_false(sim.state.clock.is_night(), "seed %d: before night, %02d:00" % [world_seed, sim.state.clock.hour()])


## The nearest animal that does not outrun a player.
func _nearest_prey(state: GameState) -> EntityState:
	var best: EntityState = null
	for animal: EntityState in Animals.huntable(state):
		if Animals.def_of(animal).shy or not Animals.def_of(animal).biome_ids.has(
				state.world.terrain_at(WorldMap.world_to_tile(animal.position))):
			continue
		if best == null or animal.position.distance_to(state.players[1].position) \
				< best.position.distance_to(state.players[1].position):
			best = animal
	return best


## Runs after `prey` and hits it with whatever is at hand.
func _hunt(bot: PlaythroughBot, prey: EntityState) -> bool:
	bot.hold_tool(&"pickaxe")
	for i: int in 1500:
		if not bot.state.entities.has(prey.id):
			bot.collect_loot()
			return true
		if bot.out_of_time():
			return false
		var to: Vector2 = Enemies.body_center(prey) - bot.feet()
		var weapon: Combat.Weapon = Combat.weapon_of(bot.player)
		if to.length() <= weapon.reach_px + prey.radius:
			if bot.player.action_cooldown_ticks == 0 and bot.player.stamina >= weapon.stamina_cost:
				bot.step([AttackCommand.new(to)])
			else:
				bot.step()
		elif to.length() < 40.0 and EnemyAI.has_line_of_sight(bot.state, bot.feet(), Enemies.body_center(prey)):
			bot.step([bot.move_cmd(prey.position)])
		else:
			var goal: Vector2i = WorldMap.world_to_tile(Enemies.body_center(prey))
			if not bot.is_free(goal):
				goal = bot._free_near(goal)
			# Near enough only without a tree between them. Time always goes on, also when it is there at once.
			var near: Callable = func() -> bool: return bot.feet().distance_to(Enemies.body_center(prey)) < 36.0 \
					and EnemyAI.has_line_of_sight(bot.state, bot.feet(), Enemies.body_center(prey))
			var before: int = bot.ticks_run
			if not bot.travel(goal, near, 200) or bot.ticks_run == before:
				bot.step()
	return false
