extends TestCase
## HeldItemActions.command_for: which command the held item and target tile give.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
const T: Vector2i = Vector2i(11, 10)

var _state: GameState
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 2)
	_player = MapFixture.add_player(_state, START)
	_player.facing = Vector2i.RIGHT
	_player.hotbar_index = 2


func _hold(item_id: StringName) -> void:
	_player.inventory.set_slot(2, null if item_id.is_empty() else ItemStack.new(item_id, 1))


## [type name, tile or slot] of the command for the held item on `tile`; [] for null.
func _pick(tile: Vector2i = T, player_id: int = 1) -> Array:
	var cmd: Command = HeldItemActions.command_for(_state, player_id, tile)
	if cmd == null:
		return []
	assert_eq(cmd.player_id, player_id, "player id set")
	if cmd is UseItemCommand:
		var use: UseItemCommand = cmd
		return [cmd.type_name(), use.slot]
	return [cmd.type_name(), cmd.get("tile")]


func _crop(stage: int, crop_id: StringName = &"wheat") -> void:
	_state.world.tile_overrides[T] = Terrain.TILLED_DRY
	_state.world.crops[T] = WorldState.make_crop_entry(crop_id, stage, 0, false)


func test_farming_tools_on_ground() -> void:
	_hold(&"hoe")
	assert_eq(_pick(), [&"till", T])
	_hold(&"wheat_seeds")
	assert_eq(_pick(), [&"plant", T])
	_hold(&"berry_seeds")
	assert_eq(_pick(), [&"plant", T])
	_hold(&"watering_can")
	assert_eq(_pick(), [&"water", T])
	_hold(&"watering_can_full")
	assert_eq(_pick(), [&"water", T])
	MapFixture.set_water(_state, T)
	assert_eq(_pick(), [&"water", T], "refill at water")


func test_usable_items() -> void:
	for item: StringName in [&"berries", &"bread", &"cooked_meat", &"carrot", &"bandage", &"health_potion"]:
		_hold(item)
		assert_eq(_pick(), [&"use_item", 2], String(item))
	MapFixture.set_node(_state, T, &"oak_tree")
	_hold(&"berries")
	assert_eq(_pick(), [&"use_item", 2], "eating works facing a tree")


func test_mature_crop_is_harvested_with_any_item() -> void:
	_crop(3)
	for item: StringName in [&"", &"hoe", &"wheat_seeds", &"watering_can_full", &"berries", &"wood", &"iron_sword"]:
		_hold(item)
		assert_eq(_pick(), [&"harvest", T], "holding %s" % item)


func test_growing_crop() -> void:
	_crop(1, &"berry_bush")
	_hold(&"")
	assert_eq(_pick(), [], "nothing to do by hand")
	_hold(&"watering_can_full")
	assert_eq(_pick(), [&"water", T])
	_hold(&"wheat_seeds")
	assert_eq(_pick(), [&"plant", T], "the server rejects it: already planted")


func test_resource_nodes_are_gathered() -> void:
	MapFixture.set_node(_state, T, &"oak_tree")
	for item: StringName in [&"", &"wooden_axe", &"hoe", &"wheat_seeds", &"watering_can", &"wood"]:
		_hold(item)
		assert_eq(_pick(), [&"gather", T], "holding %s" % item)
	_state.world.node_state[T] = WorldState.make_node_entry(8, true, 999999)
	_hold(&"")
	assert_eq(_pick(), [], "a depleted node: nothing")
	_hold(&"hoe")
	assert_eq(_pick(), [&"till", T], "the server rejects it: node in the way")


func test_nothing_to_do() -> void:
	for item: StringName in [&"", &"wood", &"stone", &"iron_sword", &"workbench", &"leather_armor"]:
		_hold(item)
		assert_eq(_pick(), [], "holding %s" % item)
	_hold(&"no_such_item")
	assert_eq(_pick(), [], "unknown item")
	assert_eq(_pick(T, 7), [], "unknown player")


func test_player_id_and_selected_slot() -> void:
	var second: PlayerState = MapFixture.add_player(_state, START, 2)
	second.hotbar_index = 5
	second.inventory.set_slot(5, ItemStack.new(&"bread", 1))
	assert_eq(_pick(T, 2), [&"use_item", 5])
	second.inventory.set_slot(5, ItemStack.new(&"hoe", 1))
	assert_eq(_pick(T, 2), [&"till", T])


func test_commands_match_validation() -> void:
	# The picked command is accepted when the action is possible.
	_hold(&"hoe")
	var till: Command = HeldItemActions.command_for(_state, 1, T)
	assert_eq(till.validate(_state), "")
	till.apply(_state)
	_player.action_cooldown_ticks = 0
	_hold(&"carrot_seeds")
	var plant: Command = HeldItemActions.command_for(_state, 1, T)
	assert_eq(plant.validate(_state), "")
	plant.apply(_state)
	_player.action_cooldown_ticks = 0
	_hold(&"watering_can_full")
	assert_eq(HeldItemActions.command_for(_state, 1, T).validate(_state), "")
	var before: Dictionary = _state.to_dict()
	HeldItemActions.command_for(_state, 1, T)
	assert_eq(_state.to_dict(), before, "command_for changes nothing")
