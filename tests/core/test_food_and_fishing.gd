extends TestCase
## Food effects (Buffs), poison, better arrows, fishing (Fishing) and treasure maps
## (Treasure), SPEC 11.3.

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()


func _eat(item_id: StringName) -> Array[GameEvent]:
	f.hold(item_id)
	return f.step(UseItemCommand.new(0))


# --- food -------------------------------------------------------------------------------

func test_every_raw_meat_can_be_cooked_and_is_worth_it() -> void:
	var cooked: Dictionary[StringName, StringName] = {&"raw_chicken": &"roast_chicken", &"raw_pork": &"pork_chop",
			&"raw_beef": &"steak", &"raw_mutton": &"mutton_chop", &"raw_venison": &"venison_steak",
			&"raw_fish": &"cooked_fish", &"egg": &"fried_egg"}
	for raw: StringName in cooked:
		var recipe: RecipeDef = ContentDB.recipe(cooked[raw])
		assert_eq([recipe.station, recipe.inputs, recipe.unlocked], [&"campfire", {raw: 1}, true], raw)
		assert_true(ContentDB.item(cooked[raw]).food_value >= 3.0 * ContentDB.item(raw).food_value, raw)
	for animal_id: StringName in ContentDB.animal_ids():
		var def: AnimalDef = ContentDB.animal(animal_id)
		if def.spawn_weight <= 0.0:
			continue
		var edible: bool = false
		for drop: Dictionary in def.loot:
			edible = edible or ContentDB.item(NodeDef.drop_item_id(drop)).food_value > 0.0
		assert_true(edible, "%s gives something to eat" % animal_id)


func test_a_steak_makes_strong_for_a_while() -> void:
	f.hold(&"iron_sword")
	var weapon: Combat.Weapon = Combat.weapon_of(f.player)
	var before: int = Combat.attack_power(f.player, weapon)
	var events: Array[GameEvent] = _eat(&"steak")
	assert_eq(CombatFixture.of_type(events, &"buff_started")[0].data, {"buff": &"strength", "ticks": 3600})
	assert_eq(Combat.attack_power(f.player, weapon), roundi(before * 1.25))
	assert_eq(Buffs.active(f.player), [{"id": &"strength", "name": "Strength", "icon": &"buff_strength", "ticks": 3599}])
	f.player.buffs[&"strength"] = 2
	assert_eq(CombatFixture.of_type(f.steps(3), &"buff_ended")[0].data, {"buff": &"strength"})
	assert_eq(Combat.attack_power(f.player, weapon), before)


func test_eating_again_starts_the_time_again() -> void:
	_eat(&"steak")
	f.steps(100)
	_eat(&"steak")
	assert_eq(Buffs.ticks_left(f.player, &"strength"), 3599)
	Buffs.give(f.player, &"strength", 10)
	assert_eq(Buffs.ticks_left(f.player, &"strength"), 3599, "never shorter")
	assert_true(Buffs.give(f.player, &"nonsense", 10).is_empty())


func test_speed_changes_what_a_step_may_be() -> void:
	var step: Vector2 = Vector2(MoveCommand.WALK_SPEED * 1.2 / 20.0, 0)
	assert_almost_eq(MoveCommand.speed_of(f.player, false), 64.0)
	Buffs.give(f.player, &"speed", 1000)
	assert_almost_eq(MoveCommand.speed_of(f.player, false), 76.8)
	assert_almost_eq(MoveCommand.speed_of(f.player, true), 64.0 * 1.6 * 1.2, 0.001)
	assert_almost_eq(MoveCommand.max_step_of(f.player, false), step.x * 1.25 + 0.5, 0.001)
	assert_eq(PeerInput.walk(f.state, f.player, f.player.position, step, false), f.player.position + step, "a friend's too")
	assert_true(CombatFixture.rejection(f.step(MoveCommand.new(f.player.position + step, Vector2i.RIGHT))).is_empty())


func test_regeneration_heals_even_hungry_players() -> void:
	f.player.hunger = 10.0
	f.player.hp = 20
	Buffs.give(f.player, &"regen", 400)
	f.steps(400)
	assert_eq(f.player.hp, 30)


func test_luck_gives_more() -> void:
	Buffs.give(f.player, &"luck", 1000)
	assert_true(Buffs.is_lucky(f.player))
	assert_almost_eq(Combat.player_crit_chance(f.player), Combat.crit_chance(5) + 0.05)
	var plain: int = 0
	var lucky: int = 0
	var rng: RandomNumberGenerator = f.state.rng.stream(Gathering.RNG_STREAM)
	for i: int in 300:
		for drop: Array in Buffs.roll_drops(null, ContentDB.node(&"oak_tree").drops, rng):
			plain += drop[1]
		for drop: Array in Buffs.roll_drops(f.player, ContentDB.node(&"oak_tree").drops, rng):
			lucky += drop[1]
	assert_true(lucky > plain * 1.2, "%d against %d" % [lucky, plain])


func test_a_raw_pufferfish_poisons_but_never_kills() -> void:
	f.player.hp = 60
	var events: Array[GameEvent] = _eat(&"pufferfish")
	assert_eq(CombatFixture.of_type(events, &"player_poisoned")[0].data, {"ticks": 200, "damage": 10})
	assert_eq(f.player.hp, 50)
	f.player.hp = 4
	_eat(&"pufferfish")
	assert_eq([f.player.hp, f.player.fainted], [1, false])


func test_feather_arrows_are_used_first_and_hit_harder() -> void:
	f.hold(&"bow")
	f.player.inventory.set_slot(1, ItemStack.new(&"arrow", 5))
	var plain: Combat.Weapon = Combat.weapon_of(f.player)
	f.player.inventory.set_slot(2, ItemStack.new(&"feather_arrow", 1))
	var better: Combat.Weapon = Combat.weapon_of(f.player)
	assert_eq([better.damage - plain.damage, better.reach_px - plain.reach_px], [4, 48.0])
	var events: Array[GameEvent] = f.step(AttackCommand.new(Vector2.RIGHT))
	assert_eq(CombatFixture.of_type(events, &"projectile_spawned")[0].data["def_id"], &"feather_arrow")
	assert_eq([f.player.inventory.count_of(&"feather_arrow"), f.player.inventory.count_of(&"arrow")], [0, 5])
	f.player.action_cooldown_ticks = 0
	events = f.step(AttackCommand.new(Vector2.RIGHT))
	assert_eq(CombatFixture.of_type(events, &"projectile_spawned")[0].data["def_id"], &"arrow")
	f.player.inventory.set_slot(1, null)
	f.player.inventory.set_slot(3, ItemStack.new(&"feather_arrow", 2))
	f.player.action_cooldown_ticks = 0
	assert_true(CombatFixture.rejection(f.step(AttackCommand.new(Vector2.RIGHT))).is_empty(), "without plain ones too")


# --- fishing ----------------------------------------------------------------------------

## Water from tile (13, 8) to (16, 12), the player at (10, 10) looks at it.
func _pond() -> void:
	for x: int in range(13, 17):
		for y: int in range(8, 13):
			MapFixture.set_water(f.state, Vector2i(x, y))
	f.hold(&"fishing_rod")


func _click(aim: Vector2 = Vector2.RIGHT) -> Array[GameEvent]:
	return f.step(HeldItemActions.command_for(f.state, 1, Vector2i(11, 10), aim))


func test_catching_a_fish() -> void:
	_pond()
	var events: Array[GameEvent] = _click()
	assert_eq(CombatFixture.of_type(events, &"fishing_started")[0].data["tile"], Vector2i(13, 10))
	assert_true(f.player.fishing)
	events = f.steps_until(&"fish_bite", 210)
	assert_eq(CombatFixture.of_type(events, &"fish_bite").size(), 1)
	assert_true(events.size() >= 1 and f.state.tick >= 60, "not at once: %d" % f.state.tick)
	f.steps(5)
	events = _click()
	assert_eq(CombatFixture.of_type(events, &"fish_caught").size(), 1)
	assert_eq(CombatFixture.of_type(events, &"fishing_ended")[0].data["reason"], "caught")
	assert_eq(CombatFixture.of_type(events, &"items_gained")[0].data["source"], "gather")
	assert_false(f.player.fishing)
	assert_eq(f.player.inventory.count_of(CombatFixture.of_type(events, &"fish_caught")[0].data["item"]),
			CombatFixture.of_type(events, &"fish_caught")[0].data["count"])


func test_a_late_pull_and_an_early_one() -> void:
	_pond()
	_click()
	f.steps_until(&"fish_bite", 210)
	var events: Array[GameEvent] = f.steps_until(&"fish_escaped", 30)
	assert_eq(CombatFixture.of_type(events, &"fish_escaped").size(), 1)
	assert_true(f.player.fishing, "the line stays in")
	events = _click()
	assert_eq(CombatFixture.of_type(events, &"fishing_ended")[0].data["reason"], "pulled_in")
	assert_true(CombatFixture.of_type(events, &"fish_caught").is_empty())


func test_what_ends_fishing() -> void:
	_pond()
	_click()
	var events: Array[GameEvent] = f.step(MoveCommand.new(f.player.position + Vector2(-3, 0), Vector2i.LEFT))
	assert_eq(CombatFixture.of_type(events, &"fishing_ended")[0].data["reason"], "moved")
	_click()
	events = Combat.damage_player(f.state, 1, 8, f.center() + Vector2(9, 0))
	assert_eq(CombatFixture.of_type(events, &"fishing_ended")[0].data["reason"], "hit")
	f.steps(20)
	_click()
	assert_true(f.player.fishing)
	assert_eq(CombatFixture.of_type(f.step(SelectHotbarCommand.new(3)), &"fishing_ended")[0].data["reason"], "stopped")


func test_where_one_can_fish() -> void:
	_pond()
	assert_eq(CombatFixture.rejection(f.step(FishCommand.new(Vector2i(11, 10)))), "no water there")
	assert_eq(CombatFixture.rejection(f.step(FishCommand.new(Vector2i(16, 10)))), "too far away")
	assert_eq(CombatFixture.rejection(f.step(FishCommand.new(Vector2i(-1000000, 4)))), "no water there")
	assert_true(HeldItemActions.command_for(f.state, 1, Vector2i(11, 10), Vector2.LEFT) is AttackCommand, "no water there")
	f.place_wall(Vector2i(12, 10))
	assert_eq(CombatFixture.rejection(f.step(FishCommand.new(Vector2i(13, 10)))), "something is in the way")
	f.hold(&"wood")
	assert_eq(CombatFixture.rejection(f.step(FishCommand.new(Vector2i(13, 9)))), "needs a fishing rod")


func test_what_bites() -> void:
	var table: LootTableDef = ContentDB.loot_table(&"fishing")
	var rng: RandomNumberGenerator = f.state.rng.stream(Fishing.RNG_STREAM)
	var counts: Dictionary[StringName, int] = {}
	var rare: Array[int] = [0, 0]
	for i: int in 4000:
		var item_id: StringName = table.roll(rng, i % 2 == 1)[0][0]
		counts[item_id] = counts.get(item_id, 0) + 1
		if item_id == &"golden_fish" or item_id == &"treasure_map":
			rare[i % 2] += 1
	for item_id: StringName in [&"raw_fish", &"raw_salmon", &"pufferfish", &"golden_fish", &"treasure_map"]:
		assert_true(counts.get(item_id, 0) > 0, item_id)
	assert_true(counts[&"raw_fish"] > 1400, "mostly fish")
	assert_true(rare[1] > rare[0], "luck helps: %s" % str(rare))


# --- treasure ---------------------------------------------------------------------------

func test_a_map_leads_to_a_place_one_can_reach() -> void:
	var state: GameState = Simulation.new_game(11).state
	var player: PlayerState = state.players[1]
	for i: int in 25:
		var tile: Vector2i = Treasure.tile_of(Treasure.make_map(state, player.position))
		var tiles: float = WorldMap.tile_to_world(tile).distance_to(player.position) / 16.0
		assert_true(tiles >= 40.0 and tiles <= 91.0, "%.1f tiles" % tiles)
		assert_true(Treasure.is_good_tile(state, tile))
		assert_true(Terrain.is_land(state.world.terrain_at(tile)) and not state.world.map.is_footprint(tile))


func test_digging_up_a_treasure() -> void:
	f.player.inventory.set_slot(5, ItemStack.new(Treasure.MAP_ITEM, 1, {"tile": [12.0, 10.0]}))
	assert_eq(Treasure.marks(f.player), [Vector2i(12, 10)])
	var tile: Vector2i = Vector2i(11, 10)
	assert_eq(CombatFixture.rejection(f.step(DigCommand.new(tile))), "needs a hoe")
	f.hold(&"hoe")
	assert_eq(CombatFixture.rejection(f.step(DigCommand.new(Vector2i(9, 10)))), "nothing to dig up here")
	var cmd: Command = HeldItemActions.command_for(f.state, 1, tile)
	assert_true(cmd is DigCommand, "the hoe digs here before it tills")
	var events: Array[GameEvent] = f.step(cmd)
	var found: Array[GameEvent] = CombatFixture.of_type(events, &"treasure_found")
	if not assert_eq(found.size(), 1):
		return
	assert_eq(found[0].data["tile"], Vector2i(12, 10))
	assert_true(f.player.inventory.count_of(&"coin") >= 35)
	assert_eq(f.player.inventory.count_of(Treasure.MAP_ITEM), 0, "used up")
	assert_true(HeldItemActions.command_for(f.state, 1, tile) is TillCommand)


func test_a_dropped_map_keeps_its_place() -> void:
	f.player.inventory.set_slot(5, ItemStack.new(Treasure.MAP_ITEM, 1, {"tile": [12.0, 10.0]}))
	f.step(DropItemCommand.new(5, 1))
	assert_true(Treasure.marks(f.player).is_empty())
	for id: int in f.state.entities:
		f.state.entities[id].position = f.center()
	f.steps(60)
	assert_eq(Treasure.marks(f.player), [Vector2i(12, 10)], "picked up again")


func test_player_fields_are_saved() -> void:
	f.player.buffs = {&"luck": 30, &"speed": 12}
	f.player.mount = 4
	f.player.fishing = true
	f.player.fishing_tile = Vector2i(3, 4)
	f.player.fishing_wait_ticks = 7
	f.player.fishing_bite_ticks = 2
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(f.player.to_dict()))
	assert_eq(JSON.stringify(PlayerState.from_dict(parsed).to_dict()), JSON.stringify(f.player.to_dict()))
	var plain: PlayerState = PlayerState.from_dict({"id": 1})
	assert_eq([plain.buffs.size(), plain.mount, plain.fishing], [0, 0, false], "an old save")
