extends TestCase
## Planted trees, stumps and what is dug up (SPEC 11.3, 11.4) in the WorldView: the growth
## stages, a grown one, digging out, the brackets around them; and the treasure's pictures.

const WorldViewScene: PackedScene = preload("res://src/game/world/world_view.tscn")
const TILE: Vector2i = Vector2i(5, 5)
const DAY: int = ClockState.TICKS_PER_DAY

var _state: GameState = null
var _view: WorldView = null


func before_each() -> void:
	_state = MapFixture.grass_state(12, 12)
	_view = WorldViewScene.instantiate() as WorldView


func after_each() -> void:
	_view.free()


func _apply(type: StringName) -> void:
	_view.apply_event(GameEvent.new(type, {"tile": TILE, "node_id": &"oak_tree"}, 1))


func test_three_stages_until_it_is_grown() -> void:
	assert_eq(PlantedTrees.stage_at(100, 400, 100), 0)
	assert_eq(PlantedTrees.stage_at(100, 400, 199), 0)
	assert_eq(PlantedTrees.stage_at(100, 400, 200), 1)
	assert_eq(PlantedTrees.stage_at(100, 400, 300), 2)
	assert_eq(PlantedTrees.stage_at(100, 400, 9999), 2)
	assert_eq(PlantedTrees.stage_at(100, 100, 100), 2, "never divides by zero")
	assert_eq(PlantedTrees.stage_at(100, 400, 0), 0)


func test_a_sapling_is_there_after_loading() -> void:
	_state.world.plant_node(TILE, &"oak_tree", 0, 3 * DAY)
	_view.build_world(_state.world)
	var sprite: Sprite2D = _view.node_sprite(TILE)
	if not assert_not_null(sprite):
		return
	assert_eq(sprite.texture.resource_path, PlantedTrees.ART)
	assert_eq(sprite.hframes, PlantedTrees.STAGES)


func test_planting_growing_and_digging_out() -> void:
	_view.build_world(_state.world)
	assert_null(_view.node_sprite(TILE))
	_state.world.plant_node(TILE, &"oak_tree", 0, 3 * DAY)
	_apply(&"sapling_planted")
	assert_not_null(_view.node_sprite(TILE))
	assert_eq(_view.node_sprite(TILE).texture.resource_path, PlantedTrees.ART)
	# Grown: like the ones that were always there.
	_state.world.planted[TILE]["grown"] = true
	_state.world.node_state.erase(TILE)
	_view.set_node_visual(TILE, WorldView.NODE_NORMAL)
	assert_eq(_view.node_sprite(TILE).texture.resource_path, str(WorldView.NODE_ART[&"oak_tree"]))
	assert_eq(_view.node_sprite(TILE).hframes, 1)
	_state.world.planted.erase(TILE)
	_apply(&"sapling_removed")
	assert_null(_view.node_sprite(TILE))


func test_a_dug_out_stump_is_gone_for_good() -> void:
	_state.world.map.nodes[TILE] = &"oak_tree"
	_state.world.node_state[TILE] = WorldState.make_node_entry(3, true, DAY)
	_view.build_world(_state.world)
	_view.set_node_visual(TILE, WorldView.NODE_STUMP)
	assert_eq(_view.node_sprite(TILE).texture.resource_path, WorldView.stump_art(&"oak_tree"))
	_state.world.map.nodes.erase(TILE)
	_state.world.node_state.erase(TILE)
	_apply(&"stump_removed")
	assert_null(_view.node_sprite(TILE))


func test_another_state_redraws_what_changed() -> void:
	_state.world.plant_node(TILE, &"pine_tree", 0, 3 * DAY)
	_view.build_world(_state.world)
	var copy: GameState = MapFixture.grass_state(12, 12)
	var other: Vector2i = TILE + Vector2i(2, 0)
	copy.world.plant_node(other, &"oak_tree", 0, 3 * DAY)
	_view.rebind(copy.world)
	assert_null(_view.node_sprite(TILE))
	assert_not_null(_view.node_sprite(other))


func test_every_tree_has_a_stump_picture() -> void:
	for id: StringName in [&"oak_tree", &"pine_tree", &"snowy_pine"]:
		assert_true(ResourceLoader.exists(WorldView.stump_art(id)), "%s" % id)


func test_brackets_fit_stump_and_sapling() -> void:
	_state.world.plant_node(TILE, &"oak_tree", 0, 3 * DAY)
	var stump: Vector2i = TILE + Vector2i(3, 0)
	_state.world.map.nodes[stump] = &"oak_tree"
	_state.world.node_state[stump] = WorldState.make_node_entry(3, true, DAY)
	_view.build_world(_state.world)
	_view.set_node_visual(stump, WorldView.NODE_STUMP)
	var npcs: NpcsView = NpcsView.new()
	for entry: Array in [[Interaction.KIND_SAPLING, TILE], [Interaction.KIND_STUMP, stump]]:
		var tile: Vector2i = entry[1]
		var bounds: Rect2i = TargetOutline.target_bounds({"tile": tile, "kind": entry[0], "id": &"oak_tree"}, _view, npcs)
		assert_true(bounds.size.x >= 8 and bounds.size.x <= 18, "%s: %s" % entry)
		assert_true(bounds.size.y <= 24, "not the whole tree: %s" % bounds)
		assert_true(bounds.has_point(tile * 16 + Vector2i(8, 10)), "on its tile: %s" % bounds)
	npcs.free()


func test_the_things_of_a_treasure_come_to_rest_side_by_side() -> void:
	var last: Vector2 = Vector2(-INF, 0)
	for i: int in 4:
		var at: Vector2 = TreasurePop.icon_at(i, 4, TreasurePop.TAKE_AT)
		assert_eq(at.y, TreasurePop.ICON_Y)
		assert_true(at.x - last.x >= 16.0, "clear of each other")
		last = at
	assert_eq(TreasurePop.icon_at(0, 4, 0.0), Vector2(0, -8), "out of the chest")


func test_a_treasure_goes_away_by_itself() -> void:
	var parent: Node2D = Node2D.new()
	var pop: TreasurePop = TreasurePop.spawn(parent, TILE, {"gold_coin": 3, "no_such_item": 1}, null)
	var alive: bool = true
	for i: int in 200:
		if alive:
			alive = pop.advance(1.0 / 60.0)
	assert_false(alive)
	parent.free()


func test_the_target_is_looked_up_once_per_tick() -> void:
	_state.players[1] = PlayerState.new(1)
	_state.players[1].position = Vector2(100, 100)
	var first: Dictionary = TargetFinder.find(_state, 1)
	assert_eq(first, Interaction.target(_state, 1))
	var player: PlayerState = _state.players[1]
	_state.world.map.nodes[Interaction.target(_state, 1)["tile"]] = &"rock"
	_state.tick += 1
	assert_eq(TargetFinder.find(_state, 1)["kind"], Interaction.KIND_NODE, "the next tick sees it")
	player.facing = -player.facing
	_state.tick += 1
	assert_eq(TargetFinder.find(_state, 1), Interaction.target(_state, 1))
