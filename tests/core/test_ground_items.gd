extends TestCase
## PickupSystem and ground items: pickup radius, dropper delay, partial pickup, despawn.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165)
const FEET: Vector2 = Vector2(168, 165)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 9)
	_player = MapFixture.add_player(_state, START)
	_sim = Simulation.new(_state)


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


func test_spawn_fields() -> void:
	_state.tick = 100
	var e: EntityState = GroundItems.spawn(_state, &"wood", 5, Vector2(1, 2), 3)
	assert_eq(e.kind, EntityState.KIND_GROUND_ITEM)
	assert_eq(e.def_id, &"wood")
	assert_eq(e.data, {"count": 5.0, "despawn_tick": 6100.0, "pickup_blocked_player": 3.0, "pickup_blocked_until": 120.0})
	for key: String in e.data:
		assert_eq(typeof(e.data[key]), TYPE_FLOAT, "%s stored as float" % key)
	assert_eq(_state.next_entity_id, 2)
	var plain: EntityState = GroundItems.spawn(_state, &"wood", 1, Vector2.ZERO)
	assert_false(plain.data.has("pickup_blocked_player"))


func test_pickup_radius() -> void:
	var near: EntityState = GroundItems.spawn(_state, &"wood", 3, FEET + Vector2(12, 0))
	var far: EntityState = GroundItems.spawn(_state, &"stone", 2, FEET + Vector2(0, 12.5))
	var events: Array[GameEvent] = _sim.step()
	assert_false(_state.entities.has(near.id), "12 px: picked up")
	assert_true(_state.entities.has(far.id), "12.5 px: left")
	assert_eq(_player.inventory.count_of(&"wood"), 3)
	var gained: Array[GameEvent] = _events_of(events, &"items_gained")
	if assert_eq(gained.size(), 1):
		assert_eq(gained[0].data, {"items": {"wood": 3}, "source": "pickup"})
		assert_eq(gained[0].player_id, 1)
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)


func test_several_items_in_one_event() -> void:
	GroundItems.spawn(_state, &"wood", 3, FEET)
	GroundItems.spawn(_state, &"wood", 2, FEET)
	GroundItems.spawn(_state, &"fiber", 1, FEET)
	var gained: Array[GameEvent] = _events_of(_sim.step(), &"items_gained")
	if assert_eq(gained.size(), 1):
		assert_eq(gained[0].data["items"], {"wood": 5, "fiber": 1})
	assert_true(_state.entities.is_empty())


func test_dropper_delay() -> void:
	var e: EntityState = GroundItems.spawn(_state, &"wood", 4, FEET, 1)
	for i: int in GroundItems.DROPPER_PICKUP_DELAY_TICKS:
		_sim.step()
		assert_true(_state.entities.has(e.id), "still there after %d ticks" % (i + 1))
	_sim.step()
	assert_false(_state.entities.has(e.id), "picked up after 1 s")
	assert_eq(_player.inventory.count_of(&"wood"), 4)


func test_other_players_ignore_the_delay() -> void:
	var other: PlayerState = MapFixture.add_player(_state, START + Vector2(0, 40), 2)
	var e: EntityState = GroundItems.spawn(_state, &"wood", 4, Interaction.feet_center(other.position), 1)
	_sim.step()
	assert_false(_state.entities.has(e.id))
	assert_eq(other.inventory.count_of(&"wood"), 4)
	assert_eq(_player.inventory.count_of(&"wood"), 0)


func test_lowest_player_id_first() -> void:
	var other: PlayerState = MapFixture.add_player(_state, START, 2)
	GroundItems.spawn(_state, &"wood", 4, FEET)
	_sim.step()
	assert_eq(_player.inventory.count_of(&"wood"), 4)
	assert_eq(other.inventory.count_of(&"wood"), 0)


func test_partial_pickup() -> void:
	for i: int in Inventory.SIZE:
		_player.inventory.set_slot(i, ItemStack.new(&"stone", 99))
	_player.inventory.set_slot(3, ItemStack.new(&"berries", 18))
	var e: EntityState = GroundItems.spawn(_state, &"berries", 5, FEET)
	var gained: Array[GameEvent] = _events_of(_sim.step(), &"items_gained")
	if assert_eq(gained.size(), 1):
		assert_eq(gained[0].data["items"], {"berries": 2})
	assert_eq(_player.inventory.get_slot(3).count, 20)
	assert_true(_state.entities.has(e.id), "the rest stays")
	assert_eq(GroundItems.count_of(e), 3)
	assert_true(_events_of(_sim.step(), &"items_gained").is_empty(), "nothing fits: no event")
	assert_eq(GroundItems.count_of(e), 3)


func test_fainted_players_do_not_pick_up() -> void:
	_player.fainted = true
	_player.faint_ticks_left = 100
	var e: EntityState = GroundItems.spawn(_state, &"wood", 1, FEET)
	_sim.step()
	assert_true(_state.entities.has(e.id))


func test_despawn_after_6000_ticks() -> void:
	var e: EntityState = GroundItems.spawn(_state, &"wood", 1, Vector2(24, 24))
	_state.tick += GroundItems.DESPAWN_TICKS - 1
	_sim.step()
	assert_true(_state.entities.has(e.id), "alive at 5999 ticks")
	_sim.step()
	assert_false(_state.entities.has(e.id), "gone at 6000 ticks")


func test_old_items_get_a_despawn_tick() -> void:
	var e: EntityState = EntityState.new(7, EntityState.KIND_GROUND_ITEM, &"wood")
	e.position = Vector2(24, 24)
	e.data = {"count": 2.0} # as loaded from JSON
	_state.entities[7] = e
	_state.tick = 50
	_sim.step()
	assert_eq(SerialUtil.to_int(e.data.get("despawn_tick"), -1), 50 + GroundItems.DESPAWN_TICKS)
	e.position = FEET
	_sim.step()
	assert_eq(_player.inventory.count_of(&"wood"), 2, "float counts from a save work")


func test_faint_drops_despawn_too() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 5))
	_player.spawn_point = Vector2(40, 40)
	_player.hp = 0
	for i: int in SurvivalSystem.FAINT_TICKS + 1:
		_sim.step()
	assert_eq(_state.entities.size(), 1)
	for id: int in _state.entities:
		assert_true(_state.entities[id].data.has("despawn_tick"))


func test_unknown_or_empty_items() -> void:
	var unknown: EntityState = GroundItems.spawn(_state, &"no_such_item", 1, FEET)
	var empty: EntityState = GroundItems.spawn(_state, &"wood", 0, Vector2(24, 24))
	_sim.step()
	assert_true(_state.entities.has(unknown.id), "an unknown item cannot be picked up")
	assert_false(_state.entities.has(empty.id), "an empty pile is removed")


func test_item_data() -> void:
	var plain: EntityState = GroundItems.spawn(_state, &"wood", 1, Vector2.ZERO)
	assert_false(plain.data.has(GroundItems.KEY_ITEM_DATA), "no data, no key")
	assert_true(GroundItems.item_data_of(plain).is_empty())
	var data: Dictionary = {"uses": 2.0}
	var can: EntityState = GroundItems.spawn(_state, &"watering_can_full", 1, FEET)
	can.data[GroundItems.KEY_ITEM_DATA] = data
	_player.inventory.set_slot(0, ItemStack.new(&"watering_can_full", 1, {"uses": 5.0}))
	_sim.step()
	assert_false(_state.entities.has(can.id), "picked up")
	assert_eq(_player.inventory.get_slot(1).data, {"uses": 2.0}, "into its own slot, with its data")
	assert_eq(_player.inventory.get_slot(0).data, {"uses": 5.0})


func test_faint_drops_keep_item_data() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"watering_can_full", 1, {"uses": 4.0}))
	_player.spawn_point = Vector2(40, 40)
	_player.hp = 0
	for i: int in SurvivalSystem.FAINT_TICKS + 1:
		_sim.step()
	assert_eq(_state.entities.size(), 1)
	for id: int in _state.entities:
		assert_eq(GroundItems.item_data_of(_state.entities[id]), {"uses": 4.0})
