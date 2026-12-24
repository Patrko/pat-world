extends TestCase
## GatherCommand and Gathering (SPEC 4.5): tools and tiers, hit counts, drops,
## overflow, depletion, walkability, cooldown and stamina.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
const NODE_TILE: Vector2i = Vector2i(11, 10) # right of the player

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 5)
	_player = MapFixture.add_player(_state, START)
	_player.facing = Vector2i.RIGHT
	_sim = Simulation.new(_state)


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


func _hold(item_id: StringName) -> void:
	_player.inventory.set_slot(0, null if item_id.is_empty() else ItemStack.new(item_id, 1))
	_player.hotbar_index = 0


## One swing applied directly (cooldown and stamina reset first). Returns its events,
## or a single "rejected" event with the reason.
func _swing(tile: Vector2i = NODE_TILE) -> Array[GameEvent]:
	_player.action_cooldown_ticks = 0
	_player.stamina = _player.max_stamina
	var cmd: GatherCommand = GatherCommand.new(tile)
	var reason: String = cmd.validate(_state)
	if not reason.is_empty():
		return [GameEvent.new(&"rejected", {"reason": reason})]
	return cmd.apply(_state)


## Swings until the node is depleted; returns the number of swings (-1 after 50).
func _swings_to_deplete(tile: Vector2i = NODE_TILE) -> int:
	for i: int in 50:
		var events: Array[GameEvent] = _swing(tile)
		if not _events_of(events, &"rejected").is_empty() or not _events_of(events, &"gather_failed").is_empty():
			return -1
		if not _events_of(events, &"node_depleted").is_empty():
			return i + 1
	return -1


func test_hits_per_node_and_tool() -> void:
	# [node, held item, swings to deplete (-1 = cannot gather)]
	var table: Array = [
		[&"oak_tree", &"", 8], [&"oak_tree", &"wooden_axe", 5], [&"oak_tree", &"stone_axe", 4],
		[&"oak_tree", &"copper_axe", 3], [&"oak_tree", &"iron_axe", 2], [&"oak_tree", &"iron_pickaxe", 8],
		[&"pine_tree", &"", 8], [&"pine_tree", &"stone_axe", 4],
		[&"rock", &"", -1], [&"rock", &"iron_axe", -1], [&"rock", &"wooden_pickaxe", 6],
		[&"rock", &"stone_pickaxe", 4], [&"rock", &"copper_pickaxe", 3], [&"rock", &"iron_pickaxe", 2],
		[&"copper_rock", &"wooden_pickaxe", -1], [&"copper_rock", &"stone_pickaxe", 8],
		[&"copper_rock", &"copper_pickaxe", 5], [&"copper_rock", &"iron_pickaxe", 4],
		[&"iron_rock", &"stone_pickaxe", -1], [&"iron_rock", &"copper_pickaxe", 10], [&"iron_rock", &"iron_pickaxe", 6],
		[&"berry_bush", &"", 1], [&"berry_bush", &"iron_axe", 1],
		[&"fiber_grass", &"", 1], [&"clay", &"", 2], [&"clay", &"iron_pickaxe", 2],
	]
	for row: Array in table:
		before_each()
		MapFixture.set_node(_state, NODE_TILE, row[0])
		_hold(row[1])
		assert_eq(_swings_to_deplete(), row[2], "%s with %s" % [row[0], "hand" if String(row[1]).is_empty() else row[1]])


func test_hits_needed_formula() -> void:
	var oak: NodeDef = ContentDB.node(&"oak_tree")
	assert_eq([Gathering.hits_needed(oak, 0), Gathering.hits_needed(oak, 1), Gathering.hits_needed(oak, 2),
			Gathering.hits_needed(oak, 3), Gathering.hits_needed(oak, 4)], [8, 5, 4, 3, 2])
	var bush: NodeDef = ContentDB.node(&"berry_bush")
	assert_eq(Gathering.hits_needed(bush, 4), 1, "never below 1")
	assert_eq(Gathering.effective_tier(ContentDB.node(&"rock"), ContentDB.item(&"iron_axe")), 0, "wrong tool = hand")
	assert_eq(Gathering.effective_tier(ContentDB.node(&"rock"), null), 0)
	assert_eq(Gathering.effective_tier(ContentDB.node(&"rock"), ContentDB.item(&"copper_pickaxe")), 3)
	assert_eq(Gathering.effective_tier(bush, ContentDB.item(&"iron_axe")), 0, "hand-only node")


func test_wrong_tool_fails_but_costs_stamina_and_cooldown() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"copper_rock")
	_hold(&"wooden_pickaxe")
	_sim.submit(GatherCommand.new(NODE_TILE))
	var events: Array[GameEvent] = _sim.step()
	var failed: Array[GameEvent] = _events_of(events, &"gather_failed")
	if assert_eq(failed.size(), 1):
		assert_eq(failed[0].data["reason"], "needs pickaxe tier 2")
		assert_eq(failed[0].data["tile"], NODE_TILE)
		assert_eq(failed[0].player_id, 1)
	assert_true(_events_of(events, &"node_hit").is_empty(), "no hit")
	assert_false(_state.world.node_state.has(NODE_TILE), "no hit recorded")
	assert_eq(_player.stamina, 100.0 - Gathering.STAMINA_COST, "stamina spent")
	assert_eq(_player.action_cooldown_ticks, Gathering.COOLDOWN_TICKS - 1, "cooldown started")
	MapFixture.set_node(_state, Vector2i(10, 11), &"rock")
	_player.facing = Vector2i.DOWN
	_hold(&"")
	var hand: Array[GameEvent] = _swing(Vector2i(10, 11))
	assert_eq(hand[0].data["reason"], "needs pickaxe tier 1")


func test_node_hit_events_and_depletion() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"oak_tree")
	_hold(&"iron_axe")
	var first: Array[GameEvent] = _swing()
	var hit: Array[GameEvent] = _events_of(first, &"node_hit")
	if assert_eq(hit.size(), 1):
		assert_eq(hit[0].data, {"tile": NODE_TILE, "node_id": &"oak_tree", "hits_taken": 1, "hits_needed": 2})
	assert_eq(_state.world.node_state[NODE_TILE], {"hits_taken": 1, "depleted": false, "regrow_tick": 0})
	assert_true(_events_of(first, &"node_depleted").is_empty())
	var total_before: int = _state.clock.total_ticks()
	var second: Array[GameEvent] = _swing()
	var types: Array = []
	for e: GameEvent in second:
		types.append(e.type)
	assert_eq(types, [&"node_hit", &"node_depleted", &"items_gained", &"inventory_changed", &"xp_gained"])
	assert_eq(second[1].data, {"tile": NODE_TILE, "node_id": &"oak_tree", "depleted_to": &"stump"})
	var gained: Dictionary = second[2].data["items"]
	var wood: int = _player.inventory.count_of(&"wood")
	assert_eq(gained, {"wood": wood})
	assert_eq(second[2].data["source"], "gather")
	assert_true(wood >= 2 and wood <= 4, "wood 2-4, got %d" % wood)
	assert_true(_state.world.is_node_depleted(NODE_TILE))
	assert_eq(_state.world.node_state[NODE_TILE]["regrow_tick"], total_before + 3 * ClockState.TICKS_PER_DAY)
	assert_eq(_swing()[0].type, &"stump_hit", "the axe goes on with the stump (test_stumps.gd)")


func test_hits_carry_over_when_switching_tools() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"oak_tree")
	_hold(&"")
	for i: int in 3:
		_swing()
	_hold(&"copper_axe") # needs 3: the 4th hit depletes
	var events: Array[GameEvent] = _swing()
	assert_eq(_events_of(events, &"node_depleted").size(), 1)


func test_drop_ranges() -> void:
	for i: int in 40:
		before_each()
		MapFixture.set_node(_state, NODE_TILE, &"copper_rock")
		_hold(&"iron_pickaxe")
		_swings_to_deplete()
		var ore: int = _player.inventory.count_of(&"copper_ore")
		assert_true(ore >= 1 and ore <= 2, "copper ore 1-2, got %d" % ore)
		assert_eq(_player.inventory.count_of(&"stone"), 1)
	var bushes: int = 0
	_state.world.node_state.clear()
	for x: int in 20:
		for y: int in 20:
			if Vector2i(x, y) != Vector2i(10, 10):
				MapFixture.set_node(_state, Vector2i(x, y), &"berry_bush")
	for x: int in range(9, 12):
		for y: int in range(9, 12):
			if Vector2i(x, y) != Vector2i(10, 10):
				_swings_to_deplete(Vector2i(x, y))
				bushes += 1
	var seeds: int = _player.inventory.count_of(&"berry_seeds")
	var berries: int = _player.inventory.count_of(&"berries")
	assert_true(berries >= 2 * bushes and berries <= 3 * bushes, "berries 2-3 per bush")
	assert_true(seeds <= bushes)


## Depletes fiber grass on many tiles and returns the item counts gathered, in order.
func _fiber_run(rng_seed: int) -> Array:
	_state = MapFixture.grass_state(20, 20, rng_seed)
	_player = MapFixture.add_player(_state, START)
	var out: Array = []
	for i: int in 60:
		_state.world.node_state.clear()
		MapFixture.set_node(_state, NODE_TILE, &"fiber_grass")
		var events: Array[GameEvent] = _swing()
		var gained: Array[GameEvent] = _events_of(events, &"items_gained")
		out.append(gained[0].data["items"] if not gained.is_empty() else {})
	return out


func test_drops_are_deterministic_per_seed() -> void:
	var a: Array = _fiber_run(11)
	var b: Array = _fiber_run(11)
	assert_eq(a, b, "same seed, same drops")
	assert_ne(_fiber_run(12), a, "another seed, other drops")
	var seeds_seen: int = 0
	for gained: Dictionary in a:
		var fiber: int = gained.get("fiber", 0)
		assert_true(fiber >= 1 and fiber <= 2)
		if gained.has("wheat_seeds") or gained.has("carrot_seeds"):
			seeds_seen += 1
	assert_true(seeds_seen > 0 and seeds_seen < 40, "seeds drop sometimes (%d of 60)" % seeds_seen)


func test_overflow_lands_on_the_node_tile() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"oak_tree")
	for i: int in Inventory.SIZE:
		_player.inventory.set_slot(i, ItemStack.new(&"stone", 99))
	_player.inventory.set_slot(0, ItemStack.new(&"iron_axe", 1))
	_player.inventory.set_slot(5, ItemStack.new(&"wood", 98))
	var events: Array[GameEvent] = _swing()
	events.append_array(_swing())
	var gained: Array[GameEvent] = _events_of(events, &"items_gained")
	if assert_eq(gained.size(), 1, "one wood fit"):
		assert_eq(gained[0].data["items"], {"wood": 1})
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)
	assert_eq(_player.inventory.get_slot(5).count, 99)
	assert_eq(_state.entities.size(), 1, "the rest is on the ground")
	for id: int in _state.entities:
		var e: EntityState = _state.entities[id]
		assert_eq(e.kind, EntityState.KIND_GROUND_ITEM)
		assert_eq(e.def_id, &"wood")
		assert_true(GroundItems.count_of(e) >= 1 and GroundItems.count_of(e) <= 3)
		assert_eq(e.position, WorldMap.tile_to_world(NODE_TILE))


func test_full_inventory_gets_no_items_event() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"fiber_grass")
	for i: int in Inventory.SIZE:
		_player.inventory.set_slot(i, ItemStack.new(&"stone", 99))
	var events: Array[GameEvent] = _swing()
	assert_eq(_events_of(events, &"node_depleted").size(), 1)
	assert_true(_events_of(events, &"items_gained").is_empty())
	assert_true(_events_of(events, &"inventory_changed").is_empty())
	assert_true(_state.entities.size() >= 1)


func test_depletion_changes_walkability_and_interaction() -> void:
	# [node, blocks while depleted]
	for row: Array in [[&"oak_tree", false], [&"berry_bush", true], [&"rock", false]]:
		before_each()
		MapFixture.set_node(_state, NODE_TILE, row[0])
		_hold(&"iron_pickaxe")
		assert_true(Collision.is_tile_blocked(_state, NODE_TILE), "%s blocks" % row[0])
		assert_eq(Interaction.target(_state, 1)["kind"], Interaction.KIND_NODE)
		_swings_to_deplete()
		assert_eq(Collision.is_tile_blocked(_state, NODE_TILE), row[1], "depleted %s blocks" % row[0])
		if row[0] == &"oak_tree":
			assert_eq(Interaction.target(_state, 1)["kind"], Interaction.KIND_STUMP, "its stump can be dug out")
		else:
			assert_eq(Interaction.target(_state, 1), {"tile": NODE_TILE, "kind": &"none", "id": &""},
					"depleted %s is not a target" % row[0])
		assert_eq(_state.world.node_id_at(NODE_TILE), row[0], "the base node is still known")
		assert_eq(_state.world.live_node_at(NODE_TILE), &"")


func test_walk_onto_a_stump() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"oak_tree")
	_hold(&"iron_axe")
	var step: Vector2 = Vector2(3, 0)
	var target: Vector2 = Vector2(174, 168) # box right edge at 179: overlaps tile 11
	_sim.submit(MoveCommand.new(START + step, Vector2i.RIGHT))
	_sim.step()
	_sim.submit(MoveCommand.new(target, Vector2i.RIGHT))
	var blocked: Array[GameEvent] = _events_of(_sim.step(), &"position_corrected")
	assert_eq(blocked.size(), 1, "the tree blocks")
	_swings_to_deplete()
	_sim.submit(MoveCommand.new(target, Vector2i.RIGHT))
	assert_true(_events_of(_sim.step(), &"position_corrected").is_empty(), "the stump does not")
	assert_eq(_player.position, target)


func test_validation() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"oak_tree")
	MapFixture.set_node(_state, Vector2i(13, 10), &"oak_tree")
	MapFixture.set_node(_state, Vector2i(11, 11), &"oak_tree")
	var cmd: GatherCommand = GatherCommand.new(NODE_TILE)
	assert_eq(cmd.validate(_state), "")
	assert_eq(GatherCommand.new(Vector2i(11, 11)).validate(_state), "", "a diagonal neighbour is in reach")
	assert_eq(GatherCommand.new(Vector2i(13, 10)).validate(_state), "out of reach")
	assert_eq(GatherCommand.new(Vector2i(10, 12)).validate(_state), "out of reach", "two tiles down")
	assert_eq(GatherCommand.new(Vector2i(10, 11)).validate(_state), "no resource node")
	_player.action_cooldown_ticks = 1
	assert_eq(cmd.validate(_state), "action on cooldown")
	_player.action_cooldown_ticks = 0
	_player.stamina = 1.9
	assert_eq(cmd.validate(_state), "not enough stamina")
	_player.stamina = 2.0
	assert_eq(cmd.validate(_state), "")
	_player.fainted = true
	assert_eq(cmd.validate(_state), "player fainted")
	_player.fainted = false
	_player.hp = 0
	assert_eq(cmd.validate(_state), "player fainted")
	cmd.player_id = 2
	assert_eq(cmd.validate(_state), "unknown player")


func test_interaction_target_is_always_in_reach() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"oak_tree")
	MapFixture.set_node(_state, Vector2i(10, 11), &"oak_tree")
	MapFixture.set_node(_state, Vector2i(9, 10), &"oak_tree")
	MapFixture.set_node(_state, Vector2i(10, 9), &"oak_tree")
	# Feet centres (position - (0, 3)) at the corners of the feet tile (10, 10).
	for pos: Vector2 in [Vector2(160, 163), Vector2(160, 178.9), Vector2(175.9, 163), Vector2(175.9, 178.9)]:
		for facing: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			_player.position = pos
			_player.facing = facing
			var target: Dictionary = Interaction.target(_state, 1)
			if target["kind"] == Interaction.KIND_NODE:
				assert_eq(GatherCommand.new(target["tile"]).validate(_state), "", "%s facing %s" % [pos, facing])


func test_cooldown_paces_swings_through_the_simulation() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"oak_tree")
	var accepted_ticks: Array = []
	for i: int in 20:
		_sim.submit(GatherCommand.new(NODE_TILE))
		var tick: int = _state.tick
		if not _events_of(_sim.step(), &"node_hit").is_empty():
			accepted_ticks.append(tick)
	assert_eq(accepted_ticks, [0, 8, 16], "one swing every %d ticks" % Gathering.COOLDOWN_TICKS)
	assert_eq(_state.world.node_state[NODE_TILE]["hits_taken"], 3)


func test_command_round_trip() -> void:
	var cmd: GatherCommand = GatherCommand.new(Vector2i(-3, 7))
	var restored: Command = Command.from_dict(JSON.parse_string(JSON.stringify(cmd.to_dict())))
	if assert_true(restored is GatherCommand):
		var g: GatherCommand = restored
		assert_eq(g.tile, Vector2i(-3, 7))
	var bad: Command = Command.from_dict({"type": "gather", "player_id": 1, "args": {"tile": "x"}})
	assert_eq(bad.validate(_state), "out of reach")
