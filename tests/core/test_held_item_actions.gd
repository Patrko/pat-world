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
	if cmd is AttackCommand:
		return [cmd.type_name()]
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
	assert_eq(_pick(), [&"attack"], "nothing else to do by hand: fists")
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
	assert_eq(_pick(), [&"attack"], "a depleted node: nothing else to do")
	_hold(&"hoe")
	assert_eq(_pick(), [&"till", T], "the server rejects it: node in the way")


func test_otherwise_attack() -> void:
	for item: StringName in [&"", &"wood", &"stone", &"iron_sword", &"bow", &"spear", &"stone_axe", &"hammer",
			&"leather_armor", &"iron_shield"]:
		_hold(item)
		assert_eq(_pick(), [&"attack"], "holding %s" % item)
	_hold(&"no_such_item")
	assert_eq(_pick(), [&"attack"], "unknown item: fists")
	assert_eq(_pick(T, 7), [], "unknown player")
	_hold(&"iron_sword")
	var aimed: AttackCommand = HeldItemActions.command_for(_state, 1, T, Vector2(0.0, -3.0))
	assert_eq(aimed.aim, Vector2(0.0, -3.0), "aim passed on")
	assert_eq(aimed.validate(_state), "", "the attack is accepted")
	MapFixture.set_node(_state, T, &"oak_tree")
	assert_eq(_pick(), [&"gather", T], "a live node comes first (existing priority)")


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


func test_placeable_items_are_placed() -> void:
	for item: StringName in [&"wall", &"fence", &"floor", &"door", &"chest", &"workbench", &"campfire", &"furnace",
			&"bed", &"torch"]:
		_hold(item)
		assert_eq(_pick(), [&"place_structure", T], "holding %s" % item)
	_state.world.structures[T] = WorldState.make_structure_entry(&"wall")
	_hold(&"torch")
	assert_eq(_pick(), [&"place_structure", T], "the server rejects it: structure in the way")
	MapFixture.set_node(_state, T, &"oak_tree")
	assert_eq(_pick(), [&"gather", T], "a live node comes first")


func test_hammer_removes_structures_and_floors() -> void:
	_hold(&"hammer")
	assert_eq(_pick(), [&"attack"], "nothing to remove: the hammer swings")
	_state.world.floors[T] = &"floor"
	assert_eq(_pick(), [&"remove_structure", T], "a floor")
	_state.world.structures[T] = WorldState.make_structure_entry(&"chest")
	assert_eq(_pick(), [&"remove_structure", T], "an object")
	_hold(&"")
	assert_eq(_pick(), [&"attack"], "by hand: fists (interacting is the E key)")


func _interact(tile: Vector2i = T, player_id: int = 1) -> Array:
	var cmd: Command = HeldItemActions.interact_for(_state, player_id, tile)
	if cmd == null:
		return []
	assert_eq(cmd.player_id, player_id, "player id set")
	return [cmd.type_name(), cmd.get("tile")]


func test_interact_for() -> void:
	assert_eq(_interact(), [], "nothing there")
	for id: StringName in [&"door", &"chest", &"bed"]:
		_state.world.structures[T] = WorldState.make_structure_entry(id)
		for item: StringName in [&"", &"hammer", &"wall", &"bread"]:
			_hold(item)
			assert_eq(_interact(), [&"interact", T], "%s holding %s" % [id, item])
	for id: StringName in [&"wall", &"workbench", &"torch"]:
		_state.world.structures[T] = WorldState.make_structure_entry(id)
		assert_eq(_interact(), [], "%s has no interaction" % id)
	_state.world.structures.erase(T)
	_state.world.floors[T] = &"floor"
	assert_eq(_interact(), [], "a floor")
	_state.world.floors.erase(T)
	_crop(3)
	assert_eq(_interact(), [&"harvest", T], "mature crop")
	_crop(1)
	assert_eq(_interact(), [], "growing crop")
	_state.world.crops.erase(T)
	_state.world.tile_overrides.erase(T)
	MapFixture.set_node(_state, T, &"rock")
	assert_eq(_interact(), [&"gather", T], "live node")
	_state.world.node_state[T] = WorldState.make_node_entry(6, true, 999999)
	assert_eq(_interact(), [], "depleted node")
	assert_eq(_interact(T, 7), [], "unknown player")
	var second: PlayerState = MapFixture.add_player(_state, START, 2)
	second.facing = Vector2i.RIGHT
	_state.world.structures[T] = WorldState.make_structure_entry(&"door")
	assert_eq(_interact(T, 2), [&"interact", T])
	var before: Dictionary = _state.to_dict()
	HeldItemActions.interact_for(_state, 1, T)
	assert_eq(_state.to_dict(), before, "interact_for changes nothing")


func test_a_foe_in_the_aim_comes_before_the_tree_in_front() -> void:
	MapFixture.set_node(_state, T, &"oak_tree")
	var slime: EntityState = Enemies.spawn(_state, &"slime", START + Vector2(-16, 0))
	for item: StringName in [&"", &"stone_axe", &"iron_sword", &"bow"]:
		_hold(item)
		assert_eq(_aimed(Vector2.LEFT), &"attack", "%s: at the slime" % item)
		assert_eq(_aimed(Vector2.RIGHT), &"gather", "%s: at the tree" % item)
		assert_eq(_aimed(Vector2.ZERO), &"gather", "%s: no aim" % item)
	slime.position = START + Vector2(-90, 0)
	_hold(&"iron_sword")
	assert_eq(_aimed(Vector2.LEFT), &"gather", "too far for the sword")
	_hold(&"bow")
	assert_eq(_aimed(Vector2.LEFT), &"attack", "not for the bow")
	slime.position = START + Vector2(-16, 0)
	_hold(&"bread")
	assert_eq(_aimed(Vector2.LEFT), &"use_item", "food is still eaten")
	_hold(&"wheat_seeds")
	assert_eq(_aimed(Vector2.LEFT), &"gather", "seeds are no weapon")


func test_the_line_goes_to_the_water_also_next_to_a_tree() -> void:
	MapFixture.set_node(_state, T, &"oak_tree")
	MapFixture.set_water(_state, Vector2i(10, 12))
	_hold(&"fishing_rod")
	assert_eq(_aimed(Vector2.DOWN), &"fish")
	assert_eq(_aimed(Vector2.RIGHT), &"gather", "at the tree")


func _aimed(aim: Vector2) -> StringName:
	return HeldItemActions.command_for(_state, 1, T, aim).type_name()
