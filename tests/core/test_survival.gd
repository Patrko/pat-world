extends TestCase
## SurvivalSystem (SPEC 4.4): hunger, starvation, HP regen, stamina, fainting, respawn.

const START: Vector2 = Vector2(168, 168) # feet at the centre of tile (10, 10)
const SPAWN: Vector2 = Vector2(88, 88) # centre of tile (5, 5)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 77)
	_player = MapFixture.add_player(_state, START, 1, SPAWN)
	_sim = Simulation.new(_state)


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


func _steps(n: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for i: int in n:
		events.append_array(_sim.step())
	return events


## One tick in which the player sprints (as if a sprint MoveCommand moved it).
func _sprint_step() -> Array[GameEvent]:
	_player.is_sprinting = true
	_player.last_move_tick = _state.tick
	return _sim.step()


# --- hunger ---------------------------------------------------------------------------

func test_hunger_empties_in_one_and_a_half_days_idle() -> void:
	var ticks: int = 0
	var started: int = 0
	while _player.hunger > 0.0 and ticks < 30000:
		started += _events_of(_sim.step(), &"starving_started").size()
		ticks += 1
	assert_true(absi(ticks - 21600) <= 1, "hunger 0 after %d ticks (expected 21600 +-1)" % ticks)
	assert_eq(started, 1, "starving_started once when hunger hits 0")
	assert_true(_player.starving)
	started += _events_of(_steps(200), &"starving_started").size()
	assert_eq(started, 1, "not repeated while starving")


func test_hunger_drains_twice_as_fast_sprinting() -> void:
	var ticks: int = 0
	while _player.hunger > 0.0 and ticks < 30000:
		_player.stamina = _player.max_stamina # keep sprinting
		_sprint_step()
		ticks += 1
	assert_true(absi(ticks - 10800) <= 1, "hunger 0 after %d sprint ticks (expected 10800 +-1)" % ticks)


func test_sprint_flag_without_moving_costs_nothing() -> void:
	_player.is_sprinting = true
	_steps(20)
	assert_eq(_player.stamina, 100.0)
	assert_almost_eq(_player.hunger, 100.0 - 20 * SurvivalSystem.HUNGER_PER_TICK, 0.0000001)


func test_starving_started_again_after_eating() -> void:
	_player.hunger = 0.0
	var first: Array[GameEvent] = _sim.step()
	assert_eq(_events_of(first, &"starving_started").size(), 1)
	assert_eq(_events_of(first, &"starving_started")[0].player_id, 1)
	_player.hunger = 10.0 # ate something
	_sim.step()
	assert_false(_player.starving, "reset when hunger rises")
	_player.hunger = 0.0
	assert_eq(_events_of(_sim.step(), &"starving_started").size(), 1, "emitted again")


# --- health ---------------------------------------------------------------------------

func test_starvation_loses_one_hp_every_two_seconds() -> void:
	_player.hunger = 0.0
	_steps(39)
	assert_eq(_player.hp, 100, "nothing before 2 s")
	_sim.step()
	assert_eq(_player.hp, 99, "1 HP at 2 s")
	_steps(360)
	assert_eq(_player.hp, 90, "10 HP in 20 s")


func test_hp_regenerates_above_half_hunger() -> void:
	_player.hunger = 80.0
	_player.hp = 50
	_steps(79)
	assert_eq(_player.hp, 50, "nothing before 4 s")
	_sim.step()
	assert_eq(_player.hp, 51, "1 HP at 4 s")
	_steps(720)
	assert_eq(_player.hp, 60, "10 HP in 40 s")
	_player.hp = 99
	_steps(200)
	assert_eq(_player.hp, 100, "capped at max")


func test_no_hp_regen_at_or_below_half_hunger() -> void:
	_player.hunger = 50.0
	_player.hp = 50
	_steps(400)
	assert_eq(_player.hp, 50)
	_player.hunger = 30.0
	_steps(400)
	assert_eq(_player.hp, 50)


# --- stamina --------------------------------------------------------------------------

func test_sprint_drains_ten_per_second() -> void:
	for i: int in 20:
		_sprint_step()
	assert_almost_eq(_player.stamina, 90.0)
	assert_true(_player.is_sprinting)


func test_stamina_regen_delay_then_fifteen_per_second() -> void:
	_player.stamina = 50.0
	_sprint_step()
	assert_eq(_player.stamina, 49.5)
	_steps(19)
	assert_eq(_player.stamina, 49.5, "no regen during the 1 s delay")
	_sim.step()
	assert_eq(_player.stamina, 50.25, "regen starts 1 s after the last spend")
	_steps(19)
	assert_almost_eq(_player.stamina, 64.5, 0.000001, "15 per second")
	_steps(200)
	assert_eq(_player.stamina, 100.0, "capped at max")


func test_stamina_regen_halved_when_hungry() -> void:
	_player.stamina = 50.0
	_player.hunger = 24.0
	_steps(20)
	assert_almost_eq(_player.stamina, 57.5, 0.000001, "7.5 per second below 25 hunger")
	_player.hunger = 26.0
	_steps(20)
	assert_almost_eq(_player.stamina, 72.5, 0.000001, "15 per second at 25+ hunger")


func test_sprint_stops_at_zero_stamina() -> void:
	_player.stamina = 1.0
	_sprint_step()
	assert_true(_player.is_sprinting)
	_sprint_step()
	assert_eq(_player.stamina, 0.0)
	assert_false(_player.is_sprinting, "sprint stops at 0")
	# A remainder smaller than one tick of sprint is spent and stops the sprint too.
	_player.stamina = 0.3
	_sprint_step()
	assert_eq(_player.stamina, 0.0)
	assert_false(_player.is_sprinting)


func test_spend_stamina() -> void:
	_player.stamina = 10.0
	assert_true(SurvivalSystem.spend_stamina(_player, 4.0))
	assert_eq(_player.stamina, 6.0)
	assert_eq(_player.stamina_regen_delay_ticks, SurvivalSystem.STAMINA_REGEN_DELAY_TICKS, "restarts the delay")
	_player.stamina_regen_delay_ticks = 0
	assert_false(SurvivalSystem.spend_stamina(_player, 7.0), "not enough")
	assert_eq(_player.stamina, 6.0, "nothing spent")
	assert_eq(_player.stamina_regen_delay_ticks, 0, "delay untouched")
	assert_false(SurvivalSystem.spend_stamina(_player, -1.0), "negative")
	assert_false(SurvivalSystem.spend_stamina(_player, NAN), "NaN")
	assert_true(SurvivalSystem.spend_stamina(_player, 0.0), "zero is free")
	assert_eq(_player.stamina_regen_delay_ticks, 0)
	assert_true(SurvivalSystem.spend_stamina(_player, 6.0), "exactly all")
	assert_eq(_player.stamina, 0.0)
	_player.stamina = 50.0
	_player.fainted = true
	assert_false(SurvivalSystem.spend_stamina(_player, 1.0), "fainted")


func test_spend_from_a_command_has_the_same_delay() -> void:
	# A spend made before the systems run (by a Command) regenerates 20 ticks later.
	_player.stamina = 50.0
	SurvivalSystem.spend_stamina(_player, 10.0)
	_steps(20)
	assert_eq(_player.stamina, 40.0)
	_sim.step()
	assert_eq(_player.stamina, 40.75)


func test_sprinting_with_move_commands() -> void:
	for i: int in 10:
		var dx: float = 5.0 if i % 2 == 0 else -5.0
		_sim.submit(MoveCommand.new(_player.position + Vector2(dx, 0), Vector2i.RIGHT, true))
		_sim.step()
	assert_eq(_player.stamina, 95.0, "0.5 per sprinting tick")
	assert_almost_eq(_player.hunger, 100.0 - 20 * SurvivalSystem.HUNGER_PER_TICK, 0.0000001, "double drain")


# --- fainting -------------------------------------------------------------------------

func _fill_inventory(count: int) -> void:
	for i: int in count:
		_player.inventory.set_slot(i * 2, ItemStack.new(StringName("item_%d" % i), i + 1))


func _item_totals(stacks: Array) -> Dictionary:
	var out: Dictionary = {}
	for pair: Array in stacks:
		out[pair[0]] = out.get(pair[0], 0) + pair[1]
	return out


func _inventory_pairs() -> Array:
	var out: Array = []
	for stack: ItemStack in _player.inventory.slots:
		if stack != null:
			out.append([String(stack.item_id), stack.count])
	return out


func _ground_pairs() -> Array:
	var out: Array = []
	for id: int in _state.entities:
		var e: EntityState = _state.entities[id]
		if e.kind == EntityState.KIND_GROUND_ITEM:
			out.append([String(e.def_id), SerialUtil.to_int(e.data.get("count"), -1)])
	return out


func test_faints_at_zero_hp_and_respawns_after_three_seconds() -> void:
	_player.hp = 0
	_player.hunger = 80.0
	var events: Array[GameEvent] = _sim.step()
	var fainted: Array[GameEvent] = _events_of(events, &"player_fainted")
	if assert_eq(fainted.size(), 1):
		assert_eq(fainted[0].player_id, 1)
	assert_true(_player.fainted)
	var faint_tick: int = _state.tick - 1
	# Fainted: moves are ignored and survival is paused.
	_sim.submit(MoveCommand.new(START + Vector2(2, 0), Vector2i.RIGHT, false))
	events = _sim.step()
	assert_eq(_events_of(events, &"command_rejected").size(), 1, "move rejected while fainted")
	var corrected: Array[GameEvent] = _events_of(events, &"position_corrected")
	if assert_eq(corrected.size(), 1):
		assert_eq(corrected[0].data["position"], START)
	assert_eq(_player.position, START)
	assert_eq(_player.hunger, 80.0, "hunger paused while fainted")
	events = _steps(58)
	assert_true(_player.fainted, "still fainted 59 ticks after the faint")
	assert_eq(_events_of(events, &"player_respawned").size(), 0)
	events = _sim.step()
	assert_eq(_state.tick - 1 - faint_tick, 60, "respawn tick is 60 ticks after the faint")
	var respawned: Array[GameEvent] = _events_of(events, &"player_respawned")
	if assert_eq(respawned.size(), 1, "respawned"):
		assert_eq(respawned[0].player_id, 1)
		assert_eq(respawned[0].data["position"], SPAWN)
	assert_false(_player.fainted)
	assert_eq(_player.position, SPAWN)
	assert_eq(_player.hp, 50, "half of max HP")
	assert_eq(_player.hunger, 50.0)
	assert_eq(_player.stamina, _player.max_stamina)
	assert_false(_player.is_sprinting)
	_sim.submit(MoveCommand.new(SPAWN + Vector2(2, 0), Vector2i.RIGHT, false))
	assert_eq(_events_of(_sim.step(), &"command_rejected").size(), 0, "moves work again")


func test_starvation_leads_to_fainting() -> void:
	_player.hunger = 0.0
	_player.hp = 1
	var events: Array[GameEvent] = _steps(40)
	assert_eq(_events_of(events, &"player_fainted").size(), 1)
	assert_true(_player.fainted)
	assert_eq(_player.hp, 0)


func test_respawn_drops_about_half_the_stacks() -> void:
	# Water and a tree near the faint spot: drops must avoid them.
	for row: int in 20:
		MapFixture.set_water(_state, Vector2i(8, row))
	MapFixture.set_node(_state, Vector2i(11, 9), NodeTypes.OAK_TREE)
	_fill_inventory(6)
	_player.equipment[&"weapon"] = &"stone_sword"
	_player.equipment[&"armor"] = &"leather_armor"
	var before: Array = _inventory_pairs()
	_state.next_entity_id = 10
	_player.hp = 0
	var events: Array[GameEvent] = _steps(61)
	var respawned: Array[GameEvent] = _events_of(events, &"player_respawned")
	if not assert_eq(respawned.size(), 1):
		return
	assert_eq(_inventory_pairs().size(), 3, "3 of 6 stacks kept")
	assert_eq(_ground_pairs().size(), 3, "3 of 6 stacks dropped")
	var all: Array = _inventory_pairs() + _ground_pairs()
	assert_eq(_item_totals(all), _item_totals(before), "no item lost or duplicated")
	assert_eq(_player.equipment.size(), 2, "equipment untouched")
	assert_eq(_player.equipment.get(&"weapon"), &"stone_sword")
	assert_eq(_player.equipment.get(&"armor"), &"leather_armor")
	assert_eq(_state.next_entity_id, 13)
	var dropped: Array = respawned[0].data["dropped"]
	assert_eq(dropped, [10, 11, 12])
	var faint_tile: Vector2i = Vector2i(10, 10)
	for id: int in _state.entities:
		var e: EntityState = _state.entities[id]
		assert_eq(e.kind, EntityState.KIND_GROUND_ITEM)
		assert_eq(e.id, id)
		var tile: Vector2i = WorldMap.world_to_tile(e.position)
		assert_eq(e.position, WorldMap.tile_to_world(tile), "at a tile centre")
		var dist: int = maxi(absi(tile.x - faint_tile.x), absi(tile.y - faint_tile.y))
		assert_true(dist >= 1 and dist <= 2, "entity %d within 1-2 tiles (%s)" % [id, tile])
		assert_false(Collision.is_tile_blocked(_state, tile), "entity %d on a walkable tile (%s)" % [id, tile])
		assert_true(e.data.get("count") is float, "count is stored as a float (JSON-stable, see GroundItems)")


func test_odd_and_empty_inventories() -> void:
	_fill_inventory(5)
	_player.hp = 0
	_steps(61)
	assert_eq(_ground_pairs().size(), 3, "half of 5 rounded up")
	assert_eq(_inventory_pairs().size(), 2)
	_state.entities.clear()
	_player.inventory = Inventory.new()
	_player.hp = 0
	_steps(61)
	assert_false(_player.fainted)
	assert_eq(_state.entities.size(), 0, "nothing to drop")


func test_drop_is_deterministic() -> void:
	var a: Array = _drop_run(5)
	var b: Array = _drop_run(5)
	assert_eq(a, b, "same seed, same drops")
	var differs: bool = false
	for other_seed: int in [6, 7, 8, 9, 10]:
		if _drop_run(other_seed) != a:
			differs = true
	assert_true(differs, "other seeds give other drops")


func _drop_run(rng_seed: int) -> Array:
	before_each()
	_state.rng = RngService.new(rng_seed)
	_fill_inventory(8)
	_player.hp = 0
	_steps(61)
	var entities: Array = []
	for id: int in _state.entities:
		entities.append(_state.entities[id].to_dict())
	return [entities, _player.inventory.to_dict()]
