extends TestCase
## UseItemCommand, MoveItemCommand, SplitStackCommand, DropItemCommand.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 4)
	_player = MapFixture.add_player(_state, START)
	_sim = Simulation.new(_state)


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


func _run(cmd: Command) -> Array[GameEvent]:
	_sim.submit(cmd)
	return _sim.step()


func _rejection(events: Array[GameEvent]) -> String:
	var rejected: Array[GameEvent] = _events_of(events, &"command_rejected")
	return "" if rejected.is_empty() else str(rejected[0].data["reason"])


func _slot(i: int) -> Array:
	var s: ItemStack = _player.inventory.get_slot(i)
	return [] if s == null else [String(s.item_id), s.count]


# --- UseItemCommand -------------------------------------------------------------------

func test_eating_restores_hunger_and_consumes_one() -> void:
	_player.hunger = 50.0
	_player.inventory.set_slot(2, ItemStack.new(&"berries", 3))
	var events: Array[GameEvent] = _run(UseItemCommand.new(2))
	assert_eq(_rejection(events), "")
	var used: Array[GameEvent] = _events_of(events, &"item_used")
	if assert_eq(used.size(), 1):
		assert_eq(used[0].data["item_id"], &"berries")
		assert_eq(used[0].data["slot"], 2)
		assert_almost_eq(used[0].data["hunger"], 58.0, 0.001)
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)
	assert_almost_eq(_player.hunger, 58.0 - SurvivalSystem.HUNGER_PER_TICK, 0.0001, "then one tick of drain")
	assert_eq(_slot(2), ["berries", 2])


func test_hunger_and_hp_are_capped() -> void:
	_player.hunger = 90.0
	_player.hp = 98
	_player.inventory.set_slot(0, ItemStack.new(&"bread", 1))
	var used: Array[GameEvent] = _events_of(_run(UseItemCommand.new(0)), &"item_used")
	assert_eq(used[0].data["hunger"], 100.0, "hunger capped at 100")
	assert_eq(_player.hp, 100, "bread heals 3, capped at max")
	assert_eq(_slot(0), [], "last one consumed")


func test_healing_items() -> void:
	_player.hp = 40
	_player.inventory.set_slot(0, ItemStack.new(&"bandage", 2))
	_player.inventory.set_slot(1, ItemStack.new(&"health_potion", 1))
	var hunger_before: float = _player.hunger
	_run(UseItemCommand.new(0))
	assert_eq(_player.hp, 65)
	_run(UseItemCommand.new(1))
	assert_eq(_player.hp, 100, "potion capped at max HP")
	assert_true(_player.hunger <= hunger_before, "healing does not feed")
	assert_eq(_slot(0), ["bandage", 1])
	assert_eq(_slot(1), [])


func test_use_rejections() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 5))
	_player.inventory.set_slot(1, ItemStack.new(&"iron_sword", 1))
	_player.inventory.set_slot(2, ItemStack.new(&"no_such_item", 1))
	assert_eq(_rejection(_run(UseItemCommand.new(0))), "not usable")
	assert_eq(_rejection(_run(UseItemCommand.new(1))), "not usable")
	assert_eq(_rejection(_run(UseItemCommand.new(2))), "not usable")
	assert_eq(_rejection(_run(UseItemCommand.new(5))), "slot empty")
	assert_eq(_rejection(_run(UseItemCommand.new(24))), "slot out of range")
	assert_eq(_rejection(_run(UseItemCommand.new(-1))), "slot out of range")
	assert_eq(_slot(0), ["wood", 5], "nothing consumed")
	_player.inventory.set_slot(3, ItemStack.new(&"berries", 1))
	_player.fainted = true
	_player.faint_ticks_left = 100
	assert_eq(_rejection(_run(UseItemCommand.new(3))), "player fainted")
	var cmd: UseItemCommand = UseItemCommand.new(3)
	cmd.player_id = 9
	assert_eq(cmd.validate(_state), "unknown player")


# --- MoveItemCommand / SplitStackCommand ----------------------------------------------

func test_move_item() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"wood", 60))
	_player.inventory.set_slot(1, ItemStack.new(&"wood", 60))
	_player.inventory.set_slot(2, ItemStack.new(&"stone", 1))
	var events: Array[GameEvent] = _run(MoveItemCommand.new(0, 1))
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)
	assert_eq([_slot(0), _slot(1)], [["wood", 21], ["wood", 99]], "merged")
	_run(MoveItemCommand.new(2, 0))
	assert_eq([_slot(0), _slot(2)], [["stone", 1], ["wood", 21]], "swapped")
	_run(MoveItemCommand.new(0, 20))
	assert_eq([_slot(0), _slot(20)], [[], ["stone", 1]], "moved")
	assert_eq(_rejection(_run(MoveItemCommand.new(0, 3))), "slot empty")
	assert_eq(_rejection(_run(MoveItemCommand.new(1, 1))), "same slot")
	assert_eq(_rejection(_run(MoveItemCommand.new(1, 24))), "slot out of range")


func test_split_stack() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"stone", 10))
	_player.inventory.set_slot(1, ItemStack.new(&"wood", 1))
	var events: Array[GameEvent] = _run(SplitStackCommand.new(0, 3))
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)
	assert_eq([_slot(0), _slot(2)], [["stone", 7], ["stone", 3]])
	assert_eq(_rejection(_run(SplitStackCommand.new(0, 7))), "bad count")
	assert_eq(_rejection(_run(SplitStackCommand.new(0, 0))), "bad count")
	assert_eq(_rejection(_run(SplitStackCommand.new(5, 1))), "slot empty")
	for i: int in Inventory.SIZE:
		if _player.inventory.get_slot(i) == null:
			_player.inventory.set_slot(i, ItemStack.new(&"fiber", 1))
	assert_eq(_rejection(_run(SplitStackCommand.new(0, 2))), "inventory full")
	assert_eq(_slot(0), ["stone", 7])


# --- DropItemCommand ------------------------------------------------------------------

func test_drop_in_front_with_pickup_delay() -> void:
	_player.facing = Vector2i.DOWN
	_player.inventory.set_slot(4, ItemStack.new(&"wood", 10))
	var events: Array[GameEvent] = _run(DropItemCommand.new(4, 6))
	assert_eq(_events_of(events, &"inventory_changed").size(), 1)
	assert_eq(_slot(4), ["wood", 4])
	if not assert_eq(_state.entities.size(), 1):
		return
	var e: EntityState = _state.entities.values()[0]
	assert_eq(e.def_id, &"wood")
	assert_eq(GroundItems.count_of(e), 6)
	assert_eq(e.position, Vector2(168, 165 + DropItemCommand.DROP_DISTANCE_PX), "one tile in front of the feet")
	# Stand on it: the dropper must wait 1 s, counted from the drop tick (tick 0), so the
	# steps at ticks 1..19 leave it and the step at tick 20 picks it up.
	_player.position = e.position + Vector2(0, 3)
	for i: int in GroundItems.DROPPER_PICKUP_DELAY_TICKS - 1:
		_sim.step()
	assert_eq(_state.entities.size(), 1, "not picked up before 1 s")
	_sim.step()
	assert_true(_state.entities.is_empty(), "picked up 1 s after the drop")
	assert_eq(_player.inventory.count_of(&"wood"), 10)


func test_drop_whole_stack_and_blocked_front() -> void:
	_player.facing = Vector2i.RIGHT
	MapFixture.set_water(_state, Vector2i(11, 10))
	_player.inventory.set_slot(0, ItemStack.new(&"stone", 3))
	_run(DropItemCommand.new(0, 3))
	assert_eq(_slot(0), [], "whole stack dropped")
	var e: EntityState = _state.entities.values()[0]
	assert_eq(e.position, Interaction.feet_center(START), "water in front: dropped at the feet")


func test_drop_rejections() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"stone", 3))
	assert_eq(_rejection(_run(DropItemCommand.new(0, 4))), "bad count")
	assert_eq(_rejection(_run(DropItemCommand.new(0, 0))), "bad count")
	assert_eq(_rejection(_run(DropItemCommand.new(1, 1))), "slot empty")
	assert_eq(_rejection(_run(DropItemCommand.new(30, 1))), "slot out of range")
	assert_true(_state.entities.is_empty())


func test_commands_round_trip_and_malformed_args() -> void:
	var commands: Array[Command] = [UseItemCommand.new(3), MoveItemCommand.new(1, 9),
			SplitStackCommand.new(2, 5), DropItemCommand.new(7, 2), GatherCommand.new(Vector2i(4, 5))]
	for cmd: Command in commands:
		var saved: Dictionary = JSON.parse_string(JSON.stringify(cmd.to_dict()))
		var restored: Command = Command.from_dict(saved)
		if assert_not_null(restored, "%s restored" % cmd.type_name()):
			assert_eq(restored.to_dict(), cmd.to_dict(), "%s round trip" % cmd.type_name())
		var bad: Command = Command.from_dict({"type": String(cmd.type_name()), "player_id": 1, "args": {"slot": "x", "from": [], "tile": 3}})
		assert_ne(bad.validate(_state), "", "%s malformed args rejected" % cmd.type_name())
	for type: StringName in [&"gather", &"use_item", &"move_item", &"split_stack", &"drop_item"]:
		assert_true(CommandRegistry.type_names().has(type), "%s registered" % type)


func test_drop_and_pickup_keep_item_data() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"watering_can_full", 1, {"uses": 3.0}))
	_run(DropItemCommand.new(0, 1))
	assert_null(_player.inventory.get_slot(0))
	var pile: EntityState = null
	for id: int in _state.entities:
		pile = _state.entities[id]
	if not assert_not_null(pile):
		return
	assert_eq(GroundItems.item_data_of(pile), {"uses": 3.0}, "the ground item keeps the data")
	# Walk onto it after the dropper delay.
	_player.position = pile.position + Vector2(0, Collision.PLAYER_BOX.y * 0.5)
	for i: int in GroundItems.DROPPER_PICKUP_DELAY_TICKS + 1:
		_sim.step()
	assert_true(_state.entities.is_empty(), "picked up")
	var slot: int = -1
	for i: int in Inventory.SIZE:
		if _player.inventory.get_slot(i) != null:
			slot = i
	if assert_true(slot >= 0):
		assert_eq(_player.inventory.get_slot(slot).item_id, &"watering_can_full")
		assert_eq(_player.inventory.get_slot(slot).data, {"uses": 3.0}, "the data is back")
