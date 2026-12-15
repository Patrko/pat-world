extends TestCase
## Collision: tile-grid move-and-slide for the player's feet box (SPEC 5, task 6a).
## Map tiles are 16 px; the player box is 10 x 6 px with its bottom edge at position.y.

const BOX: Vector2 = Collision.PLAYER_BOX

var _state: GameState


func before_each() -> void:
	_state = MapFixture.grass_state(10, 10)


func _wall_column(col: int) -> void:
	for row: int in 10:
		MapFixture.set_water(_state, Vector2i(col, row))


func _wall_row(row: int) -> void:
	for col: int in 10:
		MapFixture.set_water(_state, Vector2i(col, row))


func _move(pos: Vector2, motion: Vector2) -> Vector2:
	return Collision.move_and_slide(_state, pos, motion, BOX)


func test_box_and_tiles_under() -> void:
	assert_eq(Collision.body_rect(Vector2(40, 40), BOX), Rect2(35, 34, 10, 6))
	assert_eq(Collision.tiles_under(Vector2(40, 40), BOX), [Vector2i(2, 2)])
	# Edges exactly on a tile border do not touch the tile beyond it.
	assert_eq(Collision.tiles_under(Vector2(43, 48), BOX), [Vector2i(2, 2)])
	assert_eq(Collision.tiles_under(Vector2(37, 38), BOX), [Vector2i(2, 2)])
	# Straddling a corner overlaps four tiles.
	assert_eq(Collision.tiles_under(Vector2(48, 50), BOX).size(), 4)


func test_free_movement() -> void:
	assert_eq(_move(Vector2(40, 40), Vector2(3, -2)), Vector2(43, 38))
	assert_eq(_move(Vector2(40, 40), Vector2.ZERO), Vector2(40, 40))
	assert_eq(_move(Vector2(40, 40), Vector2(30, 30)), Vector2(70, 70), "several tiles at once")


func test_slides_along_wall_in_x() -> void:
	_wall_column(5) # x 80..96
	_wall_column(1) # x 16..32
	assert_eq(_move(Vector2(70, 40), Vector2(10, 3)), Vector2(75, 43), "right: stops flush, keeps y motion")
	assert_eq(_move(Vector2(40, 40), Vector2(-10, 2)), Vector2(37, 42), "left: stops flush, keeps y motion")
	assert_eq(_move(Vector2(75, 40), Vector2(2, 5)), Vector2(75, 45), "already flush: slides")
	assert_eq(_move(Vector2(40, 40), Vector2(100, 0)), Vector2(75, 40), "long move stops at the first wall")


func test_slides_along_wall_in_y() -> void:
	_wall_row(5) # y 80..96
	_wall_row(1) # y 16..32
	assert_eq(_move(Vector2(40, 76), Vector2(3, 10)), Vector2(43, 80), "down: stops flush, keeps x motion")
	assert_eq(_move(Vector2(40, 40), Vector2(2, -10)), Vector2(42, 38), "up: stops flush, keeps x motion")
	assert_eq(_move(Vector2(40, 80), Vector2(-4, 3)), Vector2(36, 80), "already flush: slides")


func test_diagonal_into_corner() -> void:
	_wall_column(5)
	_wall_row(5)
	var end: Vector2 = _move(Vector2(70, 76), Vector2(10, 10))
	assert_eq(end, Vector2(75, 80), "stops against both walls")
	assert_false(Collision.is_box_blocked(_state, end, BOX))


func test_diagonal_into_single_corner_tile() -> void:
	MapFixture.set_water(_state, Vector2i(5, 5))
	# x moves past the tile's column first, then y is stopped by the tile.
	var end: Vector2 = _move(Vector2(70, 76), Vector2(10, 10))
	assert_eq(end, Vector2(80, 80))
	assert_false(Collision.is_box_blocked(_state, end, BOX))
	# A move that stays above the tile's row is not stopped.
	var end2: Vector2 = _move(Vector2(70, 76), Vector2(10, 2))
	assert_eq(end2, Vector2(80, 78))


func test_out_of_bounds_is_blocked() -> void:
	assert_true(Collision.is_tile_blocked(_state, Vector2i(-1, 0)))
	assert_true(Collision.is_tile_blocked(_state, Vector2i(0, 10)))
	assert_eq(_move(Vector2(8, 40), Vector2(-10, 0)), Vector2(5, 40), "left map edge")
	assert_eq(_move(Vector2(150, 40), Vector2(10, 0)), Vector2(155, 40), "right map edge")
	assert_eq(_move(Vector2(40, 8), Vector2(0, -10)), Vector2(40, 6), "top map edge")
	assert_eq(_move(Vector2(40, 158), Vector2(0, 10)), Vector2(40, 160), "bottom map edge")
	assert_true(Collision.is_box_blocked(_state, Vector2(2, 40), BOX))


func test_blocking_nodes_and_structures() -> void:
	MapFixture.set_node(_state, Vector2i(3, 2), NodeTypes.OAK_TREE)
	assert_eq(_move(Vector2(40, 40), Vector2(10, 0)), Vector2(43, 40), "tree blocks")
	_state.world.map.nodes.erase(Vector2i(3, 2))
	MapFixture.set_node(_state, Vector2i(3, 2), NodeTypes.FIBER_GRASS)
	assert_eq(_move(Vector2(40, 40), Vector2(10, 0)), Vector2(50, 40), "fiber grass does not block")
	_state.world.structures[Vector2i(3, 2)] = WorldState.make_structure_entry(&"wall")
	assert_eq(_move(Vector2(40, 40), Vector2(10, 0)), Vector2(43, 40), "blocking structure")
	_state.world.structures[Vector2i(3, 2)] = WorldState.make_structure_entry(&"torch")
	assert_eq(_move(Vector2(40, 40), Vector2(10, 0)), Vector2(50, 40), "non-blocking structure")
	_state.world.structures.erase(Vector2i(3, 2))
	_state.world.floors[Vector2i(3, 2)] = &"floor"
	assert_false(Collision.is_tile_blocked(_state, Vector2i(3, 2)), "floors never block")
	_state.world.structures[Vector2i(3, 2)] = {"id": &"rug"}
	assert_false(Collision.is_tile_blocked(_state, Vector2i(3, 2)), "unknown structure id: free")


func test_doors_block_only_when_closed() -> void:
	var door: Vector2i = Vector2i(3, 2)
	_state.world.structures[door] = WorldState.make_structure_entry(&"door")
	assert_false(_state.world.is_door_open(door), "a new door is closed")
	assert_true(Collision.is_tile_blocked(_state, door), "closed door blocks")
	assert_eq(_move(Vector2(40, 40), Vector2(10, 0)), Vector2(43, 40), "stopped by the closed door")
	_state.world.structures[door][WorldState.KEY_OPEN] = true
	assert_false(Collision.is_tile_blocked(_state, door), "open door does not block")
	assert_eq(_move(Vector2(40, 40), Vector2(10, 0)), Vector2(50, 40), "walks through the open door")


func test_can_walk_out_of_a_blocked_tile() -> void:
	_state.world.structures[Vector2i(2, 2)] = WorldState.make_structure_entry(&"wall")
	assert_true(Collision.is_box_blocked(_state, Vector2(40, 40), BOX))
	var end: Vector2 = _move(Vector2(40, 40), Vector2(20, 0))
	assert_eq(end, Vector2(60, 40))
	assert_false(Collision.is_box_blocked(_state, end, BOX))


func test_non_finite_input_keeps_position() -> void:
	assert_eq(_move(Vector2(40, 40), Vector2(NAN, 1)), Vector2(40, 40))
	assert_eq(_move(Vector2(40, 40), Vector2(INF, 0)), Vector2(40, 40))


func test_random_moves_never_end_blocked() -> void:
	var state: GameState = GameState.create(4242)
	var rng: RandomNumberGenerator = RngService.new(4242).stream(&"test_collision")
	var pos: Vector2 = WorldMap.tile_to_world(state.world.map.spawn_tile)
	if not assert_false(Collision.is_box_blocked(state, pos, BOX), "spawn is free"):
		return
	var heading: float = 0.0
	var slid: int = 0
	var bad: int = 0
	for i: int in 1000:
		if i % 20 == 0:
			heading = rng.randf_range(0.0, TAU)
		var length: float = rng.randf_range(0.0, 24.0)
		var motion: Vector2 = Vector2.from_angle(heading + rng.randf_range(-0.5, 0.5)) * length
		var end: Vector2 = Collision.move_and_slide(state, pos, motion, BOX)
		if not end.is_equal_approx(pos + motion):
			slid += 1
		if Collision.is_box_blocked(state, end, BOX):
			bad += 1
			if bad <= 3:
				fail("move %d from %s by %s ended blocked at %s" % [i, pos, motion, end])
		pos = end
	assert_eq(bad, 0, "never ends inside a blocked tile")
	assert_true(slid > 0, "the walk hit obstacles (%d slides)" % slid)
