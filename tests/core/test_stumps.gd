extends TestCase
## Tree stumps and saplings (SPEC 11.4; rules in Stumps, PlantSaplingCommand).

const T: Vector2i = Vector2i(11, 10)

var f: CombatFixture


func before_each() -> void:
	f = CombatFixture.new()
	MapFixture.set_node(f.state, T, &"oak_tree")


func _fell() -> void:
	f.state.world.node_state[T] = WorldState.make_node_entry(8, true, f.state.clock.total_ticks() + 1000)


func _verb() -> String:
	return HudModel.interaction_verb(Interaction.target(f.state, 1))


## Swings at T until `type` comes; the swings needed.
func _swings_until(type: StringName, events: Array[GameEvent], most: int = 20) -> int:
	for i: int in most:
		f.player.action_cooldown_ticks = 0
		f.player.stamina = 100.0
		var now: Array[GameEvent] = f.step(GatherCommand.new(T))
		events.append_array(now)
		if not CombatFixture.of_type(now, type).is_empty():
			return i + 1
	return -1


func test_an_axe_digs_out_the_stump_and_the_tile_is_free() -> void:
	f.hold(&"wooden_axe")
	var events: Array[GameEvent] = []
	assert_eq(_swings_until(&"node_depleted", events), 5)
	assert_eq(_verb(), "Dig out stump")
	var wood: int = f.player.inventory.count_of(&"wood")
	events.clear()
	assert_eq(_swings_until(&"stump_removed", events), 3, "ceil(4 / 1.75) hits")
	assert_eq(CombatFixture.of_type(events, &"stump_hit").size(), 3)
	assert_eq(CombatFixture.of_type(events, &"stump_hit")[0].data,
			{"tile": T, "node_id": &"oak_tree", "hits_taken": 1, "hits_needed": 3})
	var gained: int = f.player.inventory.count_of(&"wood") - wood
	assert_true(gained >= 1 and gained <= 2, "%d wood" % gained)
	var world: WorldState = f.state.world
	assert_eq([world.node_id_at(T), world.node_state.has(T)], [&"", false])
	f.hold(&"hoe")
	f.player.action_cooldown_ticks = 0
	assert_true(CombatFixture.rejection(f.step(TillCommand.new(T))).is_empty(), "it can be tilled")


func test_a_better_axe_is_faster() -> void:
	var oak: NodeDef = ContentDB.node(&"oak_tree")
	assert_eq([Stumps.hits_needed(oak, 0), Stumps.hits_needed(oak, 1), Stumps.hits_needed(oak, 2),
			Stumps.hits_needed(oak, 4)], [4, 3, 2, 1])


func test_half_of_the_stumps_give_a_sapling() -> void:
	var saplings: int = 0
	var rng: RandomNumberGenerator = f.state.rng.stream(Gathering.RNG_STREAM)
	for i: int in 400:
		for drop: Array in Buffs.roll_drops(f.player, ContentDB.node(&"pine_tree").stump_drops, rng):
			saplings += 1 if drop[0] == &"sapling" else 0
	assert_true(saplings > 160 and saplings < 240, "%d of 400" % saplings)


func test_bare_hands_and_other_tools_cannot() -> void:
	_fell()
	for item: StringName in [&"", &"wooden_pickaxe", &"wood"]:
		f.hold(item)
		assert_eq(_verb(), "Needs an axe")
		f.player.action_cooldown_ticks = 0
		var events: Array[GameEvent] = f.step(HeldItemActions.interact_for(f.state, 1, T))
		assert_eq(CombatFixture.of_type(events, &"gather_failed")[0].data["reason"], "needs an axe")
	f.hold(&"")
	assert_true(HeldItemActions.command_for(f.state, 1, T) is AttackCommand, "a click just swings")
	f.hold(&"wooden_axe")
	assert_true(HeldItemActions.command_for(f.state, 1, T) is GatherCommand)
	assert_eq(ceili(4.0), Stumps.hits_needed(ContentDB.node(&"oak_tree"), 0))


func test_a_stump_left_alone_grows_back_even_after_a_hit() -> void:
	_fell()
	f.hold(&"wooden_axe")
	f.step(GatherCommand.new(T))
	assert_eq(f.state.world.node_state[T][WorldState.KEY_STUMP_HITS], 1)
	f.state.world.set_node_entry(T, WorldState.make_node_entry(4, true, f.state.clock.total_ticks() + 2, 1))
	var events: Array[GameEvent] = f.steps(5)
	assert_eq(CombatFixture.of_type(events, &"node_regrown").size(), 1)
	assert_eq(f.state.world.live_node_at(T), &"oak_tree")
	events.clear()
	assert_eq(_swings_until(&"node_depleted", events), 5, "a whole tree again")


func test_other_depleted_nodes_stay_as_they_were() -> void:
	MapFixture.set_node(f.state, T, &"rock")
	_fell()
	f.hold(&"wooden_axe")
	assert_eq(CombatFixture.rejection(f.step(GatherCommand.new(T))), "node depleted")


# --- saplings ---------------------------------------------------------------------------

func _plant_at(tile: Vector2i) -> String:
	f.hold(&"sapling", 5)
	f.player.action_cooldown_ticks = 0
	return CombatFixture.rejection(f.step(PlantSaplingCommand.new(tile)))


func test_a_sapling_becomes_a_tree_like_any_other() -> void:
	f.state.world.map.nodes.erase(T)
	f.hold(&"sapling", 5)
	assert_true(HeldItemActions.command_for(f.state, 1, T) is PlantSaplingCommand)
	assert_eq(_plant_at(T), "")
	var world: WorldState = f.state.world
	assert_eq(f.player.inventory.count_of(&"sapling"), 4)
	assert_eq([world.node_id_at(T), world.is_sapling(T), Collision.is_tile_blocked(f.state, T)],
			[&"pine_tree" if ContentDB.node(&"pine_tree").biome_ids.has(Terrain.GRASS) else &"oak_tree", true, false])
	assert_eq(_plant_at(T), "resource node in the way")
	assert_eq(world.node_state[T]["regrow_tick"] - world.planted[T]["planted_tick"], 3 * ClockState.TICKS_PER_DAY)
	world.set_node_entry(T, WorldState.make_node_entry(0, true, f.state.clock.total_ticks() + 1))
	var events: Array[GameEvent] = f.steps(3)
	assert_eq(CombatFixture.of_type(events, &"node_regrown").size(), 1)
	assert_eq([world.is_sapling(T), Collision.is_tile_blocked(f.state, T)], [false, true])
	f.hold(&"wooden_axe")
	events.clear()
	assert_eq(_swings_until(&"node_depleted", events), 5, "it can be chopped")
	assert_false(world.is_sapling(T), "its stump is a stump")
	assert_eq(_verb(), "Dig out stump")
	assert_eq(_swings_until(&"stump_removed", events), 3)
	assert_eq([world.node_id_at(T), world.planted.has(T)], [&"", false])


func test_an_axe_digs_a_sapling_out_again() -> void:
	f.state.world.map.nodes.erase(T)
	_plant_at(T)
	assert_eq(_verb(), "", "no prompt without an axe")
	f.player.inventory.set_slot(0, ItemStack.new(&"wooden_axe", 1))
	assert_eq(_verb(), "Dig out sapling")
	f.player.action_cooldown_ticks = 0
	var events: Array[GameEvent] = f.step(HeldItemActions.interact_for(f.state, 1, T))
	assert_eq(CombatFixture.of_type(events, &"sapling_removed").size(), 1)
	assert_eq([f.player.inventory.count_of(&"sapling"), f.state.world.node_id_at(T)], [1, &""])


func test_where_saplings_grow() -> void:
	assert_eq(_plant_at(T), "resource node in the way", "a tree is there")
	_fell()
	assert_eq(_plant_at(T), "resource node in the way", "a stump is there")
	var world: WorldState = f.state.world
	var next: Vector2i = Vector2i(11, 11)
	world.tile_overrides[next] = Terrain.TILLED_DRY
	assert_eq(_plant_at(next), "a tree cannot grow here")
	world.tile_overrides.erase(next)
	world.floors[next] = &"floor"
	assert_eq(_plant_at(next), "structure in the way")
	world.floors.erase(next)
	assert_eq(_plant_at(Vector2i(20, 20)), "out of reach")
	var item: ItemDef = ContentDB.item(&"sapling")
	for terrain: int in [Terrain.GRASS, Terrain.DIRT, Terrain.FOREST, Terrain.SNOW]:
		world.map.terrain[world.map.index_of(next)] = terrain
		assert_false(Stumps.tree_for(world, item, next).is_empty(), Terrain.name_of(terrain))
	assert_eq(Stumps.tree_for(world, item, next), &"snowy_pine", "in the snow")
	world.map.terrain[world.map.index_of(next)] = Terrain.SAND
	assert_eq(_plant_at(next), "a tree cannot grow here")


func test_planted_trees_and_stumps_are_saved() -> void:
	f.state.world.map.nodes.erase(T)
	_plant_at(T)
	var other: Vector2i = Vector2i(5, 5)
	MapFixture.set_node(f.state, other, &"oak_tree")
	f.state.world.node_state[other] = WorldState.make_node_entry(8, true, 99999, 2)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(f.state.world.to_dict()))
	var back: WorldState = WorldState.from_dict(parsed)
	assert_eq(back.planted, f.state.world.planted)
	assert_eq(back.node_state, f.state.world.node_state)
	assert_eq(f.state.world.frozen_copy().planted, back.planted)
