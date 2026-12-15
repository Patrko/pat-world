extends TestCase
## CharacterMotion (task 8b): walk/idle and walk-cycle rate from the drawn segment,
## facing decision, facing toward a swing target, faint fade.

const WALK: float = MoveCommand.WALK_SPEED / float(ClockState.TICKS_PER_SECOND)


func test_moving_only_when_the_segment_has_length() -> void:
	var p: Vector2 = Vector2(100.0, 100.0)
	assert_false(CharacterMotion.is_moving(p, p), "zero segment (walking into a wall) idles")
	assert_false(CharacterMotion.is_moving(p, p + Vector2(0.005, 0.0)), "below the epsilon")
	assert_true(CharacterMotion.is_moving(p, p + Vector2(0.3, 0.0)), "sub-pixel slide into contact")
	assert_true(CharacterMotion.is_moving(p, p + Vector2(0.0, -WALK)))


func test_walk_speed_scale_follows_the_step_length() -> void:
	var p: Vector2 = Vector2(50.0, 50.0)
	assert_almost_eq(CharacterMotion.walk_speed_scale(p, p + Vector2(WALK, 0.0)), 1.0, 0.0001, "walking")
	var sprint: float = WALK * MoveCommand.SPRINT_MULTIPLIER
	assert_almost_eq(CharacterMotion.walk_speed_scale(p, p + Vector2(0.0, sprint)), 1.6, 0.0001, "sprint x1.6")
	var diagonal: Vector2 = Vector2(1.0, 1.0).normalized() * WALK
	assert_almost_eq(CharacterMotion.walk_speed_scale(p, p + diagonal), 1.0, 0.0001, "diagonal walk")
	assert_almost_eq(CharacterMotion.walk_speed_scale(p, p + Vector2(diagonal.x, 0.0)), 0.7071, 0.001,
			"sliding along a wall keeps the feet on the ground")
	assert_almost_eq(CharacterMotion.walk_speed_scale(p, p + Vector2(0.2, 0.0)), CharacterMotion.MIN_WALK_SCALE,
			0.0001, "clamped low")
	assert_almost_eq(CharacterMotion.walk_speed_scale(p, p + Vector2(40.0, 0.0)), CharacterMotion.MAX_WALK_SCALE,
			0.0001, "clamped high")
	assert_almost_eq(CharacterMotion.walk_speed_scale(p, p), 1.0, 0.0001, "standing")


func test_visual_facing_held_wins() -> void:
	assert_eq(CharacterMotion.visual_facing(Vector2i.LEFT, Vector2i.ZERO), Vector2i.LEFT)
	assert_eq(CharacterMotion.visual_facing(Vector2i.LEFT, Vector2i.UP), Vector2i.UP)


func test_facing_toward_tile() -> void:
	# Feet (100, 100): feet centre (100, 97), tile (6, 6).
	var feet: Vector2 = Vector2(100.0, 100.0)
	assert_eq(CharacterMotion.facing_toward_tile(feet, Vector2i(7, 6), Vector2i.DOWN), Vector2i.RIGHT)
	assert_eq(CharacterMotion.facing_toward_tile(feet, Vector2i(5, 6), Vector2i.DOWN), Vector2i.LEFT)
	assert_eq(CharacterMotion.facing_toward_tile(feet, Vector2i(6, 5), Vector2i.DOWN), Vector2i.UP)
	assert_eq(CharacterMotion.facing_toward_tile(feet, Vector2i(6, 7), Vector2i.LEFT), Vector2i.DOWN)
	assert_eq(CharacterMotion.facing_toward_tile(feet, Vector2i(6, 6), Vector2i.LEFT), Vector2i.LEFT,
			"own tile keeps the facing")
	# Diagonal tile (7, 7): centre (120, 120), delta (20, 23) -> vertical.
	assert_eq(CharacterMotion.facing_toward_tile(feet, Vector2i(7, 7), Vector2i.RIGHT), Vector2i.DOWN)
	# Feet centre (104, 104) -> tile (6, 6); tile (7, 7) centre (120, 120): a tie.
	var tie: Vector2 = Vector2(104.0, 107.0)
	assert_eq(CharacterMotion.facing_toward_tile(tie, Vector2i(7, 7), Vector2i.DOWN), Vector2i.DOWN,
			"tie keeps a matching facing")
	assert_eq(CharacterMotion.facing_toward_tile(tie, Vector2i(7, 7), Vector2i.UP), Vector2i.RIGHT,
			"tie from an unrelated facing turns horizontal")


func test_faint_alpha() -> void:
	assert_almost_eq(CharacterMotion.faint_alpha(0.0, 0.3, 0.5, 0.5), 1.0)
	assert_almost_eq(CharacterMotion.faint_alpha(0.3, 0.3, 0.5, 0.5), 1.0, 0.00001, "opaque through the hurt pose")
	assert_almost_eq(CharacterMotion.faint_alpha(0.55, 0.3, 0.5, 0.5), 0.75, 0.00001, "halfway")
	assert_almost_eq(CharacterMotion.faint_alpha(5.0, 0.3, 0.5, 0.5), 0.5, 0.00001, "faded")
	assert_almost_eq(CharacterMotion.faint_alpha(0.4, 0.3, 0.0, 0.2), 0.2, 0.00001, "no fade time")
