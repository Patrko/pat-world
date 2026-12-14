extends TestCase
## Interaction.target: the tile in front of the player's feet and what it holds.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)

var _state: GameState
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20)
	_player = MapFixture.add_player(_state, START)
	MapFixture.set_node(_state, Vector2i(11, 10), NodeTypes.OAK_TREE) # right
	_state.world.structures[Vector2i(10, 9)] = {"id": "wood_wall", "blocks": true} # up
	_state.world.map.dwellings[&"hermit"] = Rect2i(7, 9, 3, 3) # covers (9, 10) on the left


func _target(facing: Vector2i) -> Dictionary:
	_player.facing = facing
	return Interaction.target(_state, 1)


func test_each_facing_direction() -> void:
	assert_eq(_target(Vector2i.RIGHT), {"tile": Vector2i(11, 10), "kind": &"node", "id": &"oak_tree"})
	assert_eq(_target(Vector2i.UP), {"tile": Vector2i(10, 9), "kind": &"structure", "id": &"wood_wall"})
	assert_eq(_target(Vector2i.LEFT), {"tile": Vector2i(9, 10), "kind": &"dwelling", "id": &"hermit"})
	assert_eq(_target(Vector2i.DOWN), {"tile": Vector2i(10, 11), "kind": &"none", "id": &""})


func test_uses_the_feet_centre_tile() -> void:
	# Feet at y 161: the box spans y 155..161, its centre (y 158) is on tile row 9.
	_player.position = Vector2(168, 161)
	assert_eq(_target(Vector2i.DOWN)["tile"], Vector2i(10, 10))
	assert_eq(_target(Vector2i.RIGHT)["tile"], Vector2i(11, 9))
	# Feet x on a tile border: the centre belongs to the tile on the right.
	_player.position = Vector2(176, 168)
	assert_eq(_target(Vector2i.UP)["tile"], Vector2i(11, 9))


func test_non_blocking_node_and_kind_constants() -> void:
	MapFixture.set_node(_state, Vector2i(10, 11), NodeTypes.FIBER_GRASS)
	var t: Dictionary = _target(Vector2i.DOWN)
	assert_eq(t["kind"], Interaction.KIND_NODE)
	assert_eq(t["id"], NodeTypes.FIBER_GRASS)


func test_unknown_player_and_purity() -> void:
	var before: Dictionary = _state.to_dict()
	assert_eq(Interaction.target(_state, 2), {"tile": Vector2i.ZERO, "kind": &"none", "id": &""})
	Interaction.target(_state, 1)
	assert_eq(_state.to_dict(), before)
