extends TestCase
## StateHash: the same for equal states, also after saving and loading, and it notices
## every change and names the part.


func test_the_same_after_loading() -> void:
	var fixture: SaveFixture = SaveFixture.new()
	var state: GameState = fixture.state
	for tile: Vector2i in [Vector2i(9, 3), Vector2i(2, 8), Vector2i(5, 5)]:
		state.world.removed_nodes[tile] = true
	state.world.defeated_bosses[&"yeti"] = true
	state.world.defeated_bosses[&"forest_troll"] = true
	var loaded: GameState = GameState.from_dict(state.to_dict())
	for slot: int in StateHash.slots():
		assert_eq(StateHash.of_slot(loaded, slot), StateHash.of_slot(state, slot), "slot %d, %s" % [slot, StateHash.part_of(slot)])
	assert_eq(StateHash.of_state(loaded), StateHash.of_state(state))


func test_a_change_is_noticed_and_named() -> void:
	var fixture: SaveFixture = SaveFixture.new()
	var state: GameState = fixture.state
	var enemy: EntityState = Enemies.living(state)[0]
	var changes: Array[Array] = [
		[&"rules", func() -> void: state.clock.tick_in_day += 1],
		[&"rules", func() -> void: state.rng.stream(&"loot").randi()],
		[&"rules", func() -> void: state.next_entity_id += 1],
		[&"rules", func() -> void: state.world.defeated_bosses[&"yeti"] = true],
		[&"rules", func() -> void: state.world.boss_returns[&"yeti"] = 5],
		[&"players", func() -> void: state.players[1].hunger -= 0.000001],
		[&"players", func() -> void: state.players[1].inventory.set_slot(20, ItemStack.new(&"wood", 1))],
		[&"entities", func() -> void: enemy.position.x += 0.001],
		[&"entities", func() -> void: enemy.ai["x"] = 1.0],
		[&"structures", func() -> void: state.world.structures[fixture.door_tile][WorldState.KEY_OPEN] = false],
		[&"structures", func() -> void: state.world.container_at(fixture.chest_tile).set_slot(0, null)],
		[&"nodes", func() -> void: state.world.node_state[state.world.node_state.keys()[0]]["regrow_tick"] += 1],
		[&"nodes", func() -> void: state.world.node_state[state.world.node_state.keys()[0]][WorldState.KEY_STUMP_HITS] = 1],
		[&"rules", func() -> void: state.world.animal_day += 1],
		[&"players", func() -> void: state.players[1].buffs[&"luck"] = 5],
		[&"players", func() -> void: state.players[1].last_ping_tick = state.tick],
		[&"entities", func() -> void: Animals.all(state)[0].data[Animals.KEY_SADDLED] = true],
		[&"ground", func() -> void: state.world.eggs[Vector2i(4, 4)] = Pets.make_egg(1, 5)],
		[&"ground", func() -> void: state.world.planted[Vector2i(4, 5)] = WorldState.make_planted_entry(&"oak_tree", 5, true)],
		[&"crops", func() -> void: state.world.crops[fixture.crop_tiles[0]]["stage"] += 1],
		[&"ground", func() -> void: state.world.floors[Vector2i(3, 3)] = &"floor"],
		[&"ground", func() -> void: state.world.tile_overrides.erase(state.world.tile_overrides.keys()[0])],
		[&"ground", func() -> void: state.world.removed_nodes[Vector2i(3, 3)] = true],
		[&"ground", func() -> void: state.world.tilled_idle_days[Vector2i(3, 3)] = 2],
	]
	for change: Array in changes:
		var before: Array[int] = _all(state)
		(change[1] as Callable).call()
		var after: Array[int] = _all(state)
		var parts: Dictionary[StringName, bool] = {}
		for slot: int in before.size():
			if before[slot] != after[slot]:
				parts[StateHash.part_of(slot)] = true
		assert_eq(parts.keys(), [change[0]], "changed part")


func test_every_slot_comes_once_in_a_period() -> void:
	assert_true(StateHash.slots() <= StateHash.PERIOD_TICKS)
	var seen: Array[int] = []
	for tick: int in range(1000, 1000 + StateHash.PERIOD_TICKS):
		var slot: int = StateHash.slot_at(tick)
		if slot >= 0:
			seen.append(slot)
	assert_eq(seen.size(), StateHash.slots())
	assert_eq([StateHash.part_of(-1), StateHash.part_of(StateHash.slots())], [&"", &""])


func _all(state: GameState) -> Array[int]:
	var out: Array[int] = []
	for slot: int in StateHash.slots():
		out.append(StateHash.of_slot(state, slot))
	return out
