extends TestCase
## RegrowSystem: depleted nodes regrow on the in-game clock, never onto a body.

const START: Vector2 = Vector2(168, 168) # feet on tile (10, 10)
const NODE_TILE: Vector2i = Vector2i(11, 10)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 3)
	_player = MapFixture.add_player(_state, START)
	_sim = Simulation.new(_state)


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


## Depletes the node on NODE_TILE with the best tools; returns its regrow_tick.
func _deplete(node_id: StringName) -> int:
	MapFixture.set_node(_state, NODE_TILE, node_id)
	var tool: StringName = &"iron_pickaxe" if ContentDB.node(node_id).tool_kind == &"pickaxe" else &"iron_axe"
	_player.inventory.set_slot(_player.hotbar_index, ItemStack.new(tool, 1))
	for i: int in 20:
		_player.action_cooldown_ticks = 0
		_player.stamina = _player.max_stamina
		var cmd: GatherCommand = GatherCommand.new(NODE_TILE)
		if not cmd.validate(_state).is_empty() or _state.world.is_node_depleted(NODE_TILE):
			break
		cmd.apply(_state)
	assert_true(_state.world.is_node_depleted(NODE_TILE), "%s depleted" % node_id)
	return SerialUtil.to_int(_state.world.node_state[NODE_TILE]["regrow_tick"], -1)


## Sets the clock so that total_ticks() == total.
func _set_clock_total(total: int) -> void:
	@warning_ignore("integer_division")
	_state.clock.day = ClockState.START_DAY + total / ClockState.TICKS_PER_DAY
	_state.clock.tick_in_day = total % ClockState.TICKS_PER_DAY


func test_regrows_exactly_at_regrow_tick() -> void:
	var start: int = _state.clock.total_ticks()
	var regrow: int = _deplete(&"berry_bush")
	assert_eq(regrow, start + 2 * ClockState.TICKS_PER_DAY, "berry bush: 2 days")
	_set_clock_total(regrow - 2)
	var events: Array[GameEvent] = _sim.step() # clock -> regrow - 1
	assert_true(_events_of(events, &"node_regrown").is_empty())
	assert_true(_state.world.is_node_depleted(NODE_TILE))
	events = _sim.step() # clock -> regrow
	var regrown: Array[GameEvent] = _events_of(events, &"node_regrown")
	if assert_eq(regrown.size(), 1):
		assert_eq(regrown[0].data, {"tile": NODE_TILE, "node_id": &"berry_bush"})
		assert_eq(regrown[0].player_id, 0, "global event")
	assert_false(_state.world.node_state.has(NODE_TILE), "entry removed")
	assert_eq(Interaction.contents(_state, NODE_TILE)["kind"], Interaction.KIND_NODE)
	assert_true(Collision.is_tile_blocked(_state, NODE_TILE))


func test_regrow_days_per_node() -> void:
	for row: Array in [[&"oak_tree", 3], [&"rock", 5], [&"copper_rock", 7], [&"iron_rock", 10],
			[&"fiber_grass", 2], [&"clay", 4]]:
		before_each()
		var start: int = _state.clock.total_ticks()
		assert_eq(_deplete(row[0]), start + int(row[1]) * ClockState.TICKS_PER_DAY, "%s" % row[0])


func test_regrown_rock_blocks_again() -> void:
	var regrow: int = _deplete(&"rock")
	assert_false(Collision.is_tile_blocked(_state, NODE_TILE), "gathered rock is gone")
	_set_clock_total(regrow - 1)
	_sim.step()
	assert_true(Collision.is_tile_blocked(_state, NODE_TILE), "regrown rock blocks")


func test_postponed_while_a_player_stands_on_the_tile() -> void:
	var regrow: int = _deplete(&"oak_tree")
	_player.position = WorldMap.tile_to_world(NODE_TILE) + Vector2(0, 4) # on the stump
	_set_clock_total(regrow - 1)
	var events: Array[GameEvent] = _sim.step()
	assert_true(_events_of(events, &"node_regrown").is_empty(), "not onto the player")
	assert_true(_state.world.is_node_depleted(NODE_TILE))
	assert_eq(_state.world.node_state[NODE_TILE]["regrow_tick"], regrow + RegrowSystem.POSTPONE_TICKS)
	for i: int in RegrowSystem.POSTPONE_TICKS:
		events = _sim.step()
	assert_true(_events_of(events, &"node_regrown").is_empty(), "still standing there after 1 s")
	assert_eq(_state.world.node_state[NODE_TILE]["regrow_tick"], regrow + 2 * RegrowSystem.POSTPONE_TICKS)
	_player.position = START # walks away
	var regrown_after: int = -1
	for i: int in RegrowSystem.POSTPONE_TICKS + 1:
		if not _events_of(_sim.step(), &"node_regrown").is_empty():
			regrown_after = i + 1
			break
	assert_eq(regrown_after, RegrowSystem.POSTPONE_TICKS, "retried 1 s later")
	assert_true(Collision.is_tile_blocked(_state, NODE_TILE))


func test_box_overlap_counts() -> void:
	var regrow: int = _deplete(&"oak_tree")
	_player.position = Vector2(181.5, 168) # box 176.5..186.5: tile 11 only
	_set_clock_total(regrow - 1)
	assert_true(_events_of(_sim.step(), &"node_regrown").is_empty())
	_player.position = Vector2(171.5, 168) # box 166.5..176.5: edge of tile 11
	assert_true(RegrowSystem.is_tile_occupied(_state, NODE_TILE), "partial overlap occupies")
	_player.position = Vector2(170.5, 168)
	assert_false(RegrowSystem.is_tile_occupied(_state, NODE_TILE))


func test_postponed_by_ground_items_and_enemies() -> void:
	var regrow: int = _deplete(&"rock")
	var item: EntityState = GroundItems.spawn(_state, &"stone", 1, WorldMap.tile_to_world(NODE_TILE))
	_player.position = Vector2(40, 40) # far away
	_set_clock_total(regrow - 1)
	assert_true(_events_of(_sim.step(), &"node_regrown").is_empty(), "not onto a ground item")
	_state.entities.erase(item.id)
	var enemy: EntityState = EntityState.new(_state.next_entity_id, EntityState.KIND_ENEMY, &"slime")
	_state.next_entity_id += 1
	enemy.position = WorldMap.tile_to_world(NODE_TILE) + Vector2(-7, 0) # box overlaps the tile
	_state.entities[enemy.id] = enemy
	assert_true(RegrowSystem.is_tile_occupied(_state, NODE_TILE), "enemy box")
	_state.entities.erase(enemy.id)
	assert_false(RegrowSystem.is_tile_occupied(_state, NODE_TILE))


func test_non_blocking_node_regrows_under_a_player() -> void:
	var regrow: int = _deplete(&"fiber_grass")
	_player.position = WorldMap.tile_to_world(NODE_TILE) + Vector2(0, 4)
	_set_clock_total(regrow - 1)
	assert_eq(_events_of(_sim.step(), &"node_regrown").size(), 1)


func test_partial_hits_do_not_regrow_or_vanish() -> void:
	MapFixture.set_node(_state, NODE_TILE, &"oak_tree")
	GatherCommand.new(NODE_TILE).apply(_state)
	_set_clock_total(_state.clock.total_ticks() + 30 * ClockState.TICKS_PER_DAY)
	_sim.step()
	assert_eq(_state.world.node_state[NODE_TILE]["hits_taken"], 1, "hits stay recorded")
