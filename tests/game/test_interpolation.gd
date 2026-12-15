extends TestCase
## InterpolatedBody: interpolation math, pixel rounding and push/snap timing (task 8a).
## Frames are driven by calling _advance(delta, frame) with explicit frame numbers.

var _body: InterpolatedBody = null
var _frame: int = 0


func before_each() -> void:
	_body = InterpolatedBody.new()
	_frame = Engine.get_process_frames()


func after_each() -> void:
	_body.free()


## Pushes `p` for `tick` as if it happened during frame _frame.
func _push(p: Vector2, tick: int) -> void:
	_body._push(p, tick, _frame)


## Runs the next frame's _process.
func _next_frame(delta: float) -> void:
	_frame += 1
	_body._advance(delta, _frame)


func test_interpolate_endpoints_and_middle() -> void:
	var a: Vector2 = Vector2(10.0, 20.0)
	var b: Vector2 = Vector2(13.2, 16.0)
	assert_eq(InterpolatedBody.interpolate(a, b, 0.0), a)
	assert_eq(InterpolatedBody.interpolate(a, b, 1.0), b)
	assert_almost_eq(InterpolatedBody.interpolate(a, b, 0.5), Vector2(11.6, 18.0))
	assert_almost_eq(InterpolatedBody.interpolate(a, b, 0.25), Vector2(10.8, 19.0))


func test_interpolate_never_overshoots() -> void:
	var a: Vector2 = Vector2(0.0, 0.0)
	var b: Vector2 = Vector2(3.2, 0.0)
	assert_eq(InterpolatedBody.interpolate(a, b, 1.7), b, "alpha > 1 stays at the newest position")
	assert_eq(InterpolatedBody.interpolate(a, b, -0.3), a, "alpha < 0 stays at the previous position")


func test_sample_clamps_and_interpolates() -> void:
	var ticks: PackedInt32Array = PackedInt32Array([4, 5, 7])
	var points: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(3, 6)])
	assert_eq(InterpolatedBody.sample(ticks, points, 2.0), Vector2(0, 0), "before the first: first")
	assert_eq(InterpolatedBody.sample(ticks, points, 4.0), Vector2(0, 0))
	assert_almost_eq(InterpolatedBody.sample(ticks, points, 4.5), Vector2(1.5, 0.0))
	assert_eq(InterpolatedBody.sample(ticks, points, 5.0), Vector2(3, 0))
	assert_almost_eq(InterpolatedBody.sample(ticks, points, 6.0), Vector2(3.0, 3.0), 0.00001, "2-tick gap")
	assert_eq(InterpolatedBody.sample(ticks, points, 9.0), Vector2(3, 6), "after the last: last")
	assert_eq(InterpolatedBody.sample(PackedInt32Array(), PackedVector2Array(), 1.0), Vector2.ZERO)


func test_pixel_round_is_whole_and_even_across_zero() -> void:
	var cases: Array[Array] = [
		[0.0, 0.0], [0.49, 0.0], [0.5, 1.0], [1.5, 2.0], [2.99, 3.0],
		[-0.49, 0.0], [-0.5, 0.0], [-0.51, -1.0], [-1.5, -1.0], [-1.51, -2.0],
	]
	for c: Array in cases:
		var v: float = c[0]
		var expected: float = c[1]
		assert_eq(InterpolatedBody.pixel_round(Vector2(v, v)), Vector2(expected, expected), "round %s" % v)
	# A steady slide from -4 to 4 in 0.25 px steps changes by at most 1 px per step,
	# and every pixel is shown for the same number of steps (4).
	var counts: Dictionary[int, int] = {}
	var last: float = InterpolatedBody.pixel_round(Vector2(-4.0, 0.0)).x
	for i: int in range(1, 33):
		var x: float = InterpolatedBody.pixel_round(Vector2(-4.0 + 0.25 * i, 0.0)).x
		assert_true(x - last >= 0.0 and x - last <= 1.0, "step at %d" % i)
		last = x
		counts[int(x)] = counts.get(int(x), 0) + 1
	for px: int in range(-3, 4):
		assert_eq(counts.get(px, 0), 4, "pixel %d shown 4 steps" % px)


func test_first_push_snaps() -> void:
	_push(Vector2(100.4, 50.6), 7)
	assert_eq(_body.position, Vector2(100.0, 51.0))
	assert_eq(_body.authoritative_position(), Vector2(100.4, 50.6))
	_next_frame(0.02)
	assert_eq(_body.position, Vector2(100.0, 51.0), "nothing to interpolate yet")


func test_interpolates_one_tick_behind() -> void:
	var t: float = InterpolatedBody.TICK_SECONDS
	_push(Vector2(0.0, 0.0), 1)
	_push(Vector2(6.0, -3.0), 2)
	assert_eq(_body.position, Vector2(0.0, 0.0), "render clock starts a tick before the first push")
	_next_frame(t)
	assert_eq(_body.position, Vector2(0.0, 0.0), "at tick 1")
	_next_frame(t / 3.0)
	assert_almost_eq(_body.smooth_position(), Vector2(2.0, -1.0))
	assert_eq(_body.position, Vector2(2.0, -1.0))
	_next_frame(t / 3.0)
	assert_almost_eq(_body.smooth_position(), Vector2(4.0, -2.0))
	_next_frame(t / 3.0)
	assert_eq(_body.position, Vector2(6.0, -3.0))
	_next_frame(t)
	assert_eq(_body.position, Vector2(6.0, -3.0), "no extrapolation past the newest tick")


func test_push_frame_adds_no_time_either_order() -> void:
	# Body A: push, then _process in the same frame. Body B: _process, then push.
	var other: InterpolatedBody = InterpolatedBody.new()
	var t: float = InterpolatedBody.TICK_SECONDS
	var points: Array[Vector2] = []
	for i: int in range(12):
		points.append(Vector2(3.2 * i, 0.0))
	for i: int in range(12):
		_frame += 1
		_body._push(points[i], i, _frame)
		_body._advance(t, _frame)
		other._advance(t, _frame)
		other._push(points[i], i, _frame)
		assert_eq(_body.position, other.position, "frame %d" % i)
	assert_almost_eq(_body.render_tick(), 10.0, 0.0001, "one tick behind the newest (11)")
	other.free()


func test_tick_gap_spreads_over_the_ticks() -> void:
	var t: float = InterpolatedBody.TICK_SECONDS
	_push(Vector2(0.0, 0.0), 10)
	_frame += 1
	_push(Vector2(8.0, 0.0), 12)
	_next_frame(t)
	assert_eq(_body.position, Vector2(0.0, 0.0), "at tick 10")
	_next_frame(t)
	assert_eq(_body.position, Vector2(4.0, 0.0), "tick 11: halfway between 10 and 12")
	_next_frame(t)
	assert_eq(_body.position, Vector2(8.0, 0.0))


func test_long_gap_snaps() -> void:
	_push(Vector2(0.0, 0.0), 10)
	_frame += 1
	_push(Vector2(80.0, 0.0), 10 + InterpolatedBody.MAX_INTERPOLATED_TICKS + 1)
	assert_eq(_body.position, Vector2(80.0, 0.0))
	_next_frame(0.01)
	assert_eq(_body.position, Vector2(80.0, 0.0))


func test_stale_push_ignored_and_same_tick_replaces() -> void:
	var t: float = InterpolatedBody.TICK_SECONDS
	_push(Vector2(0.0, 0.0), 5)
	_frame += 1
	_push(Vector2(4.0, 0.0), 6)
	_push(Vector2(-50.0, 0.0), 4)
	assert_eq(_body.authoritative_position(), Vector2(4.0, 0.0), "older tick ignored")
	_push(Vector2(6.0, 0.0), 6)
	assert_eq(_body.authoritative_position(), Vector2(6.0, 0.0), "same tick replaces")
	_next_frame(t * 1.5)
	assert_eq(_body.position, Vector2(3.0, 0.0), "halfway from tick 5 to tick 6")


func test_resyncs_after_pushes_stop() -> void:
	var t: float = InterpolatedBody.TICK_SECONDS
	_push(Vector2(0.0, 0.0), 1)
	for i: int in range(10):
		_next_frame(t)
	assert_eq(_body.position, Vector2(0.0, 0.0), "waits at the newest position")
	_frame += 1
	_push(Vector2(4.0, 0.0), 2)
	assert_almost_eq(_body.render_tick(), 1.0, 0.0001, "clock pulled back to one tick behind")
	assert_eq(_body.position, Vector2(0.0, 0.0), "no jump")
	_next_frame(t / 2.0)
	assert_eq(_body.position, Vector2(2.0, 0.0))


func test_snap_jumps_and_next_push_slides_from_there() -> void:
	var t: float = InterpolatedBody.TICK_SECONDS
	_push(Vector2(0.0, 0.0), 1)
	_frame += 1
	_push(Vector2(3.0, 0.0), 2)
	_next_frame(t * 1.5)
	_body.snap(Vector2(200.2, 99.7))
	assert_eq(_body.position, Vector2(200.0, 100.0))
	assert_eq(_body.authoritative_position(), Vector2(200.2, 99.7))
	_next_frame(t)
	assert_eq(_body.position, Vector2(200.0, 100.0))
	_frame += 1
	_push(Vector2(204.2, 99.7), 3)
	assert_eq(_body.position, Vector2(200.0, 100.0))
	_next_frame(t / 2.0)
	assert_eq(_body.position, Vector2(202.0, 100.0), "after a snap the next tick slides from the snap point")


## Walking right at 64 px/s, pushed at 20 Hz by a GameServer-style accumulator (before
## the body's _process, like the autoload), drawn
## at `fps`: the drawn x is whole, never goes back, never jumps more than the distance
## of one frame (rounded up, plus rounding), never stalls long and covers the distance.
func _check_steady_walk(fps: float) -> void:
	var speed: float = 64.0
	var delta: float = 1.0 / fps
	var acc: float = 0.0
	var tick: int = 0
	_push(Vector2(0.0, 0.0), tick)
	var px_per_frame: float = speed / fps
	var max_jump: float = ceilf(px_per_frame + 0.5)
	var last_x: float = _body.position.x
	var still_frames: int = 0
	var max_still: int = 0
	for i: int in range(int(fps * 2.0)):
		_frame += 1
		acc += delta
		while acc >= InterpolatedBody.TICK_SECONDS:
			acc -= InterpolatedBody.TICK_SECONDS
			tick += 1
			_push(Vector2(speed * tick * InterpolatedBody.TICK_SECONDS, 0.0), tick)
		_body._advance(delta, _frame)
		var x: float = _body.position.x
		assert_eq(x, roundf(x), "whole pixel at frame %d" % i)
		assert_true(x >= last_x, "no backward step at frame %d (%s -> %s)" % [i, last_x, x])
		assert_true(x - last_x <= max_jump, "no jump at frame %d (%s -> %s)" % [i, last_x, x])
		# The first tick and a bit is the start-up lag (render clock a tick behind).
		if float(i) * delta > 2.0 * InterpolatedBody.TICK_SECONDS:
			still_frames = still_frames + 1 if x == last_x else 0
			max_still = maxi(max_still, still_frames)
		last_x = x
	assert_true(max_still <= ceili(1.0 / px_per_frame) + 1, "stalls at most a frame beyond pixel spacing (%d)" % max_still)
	assert_true(last_x >= speed * 2.0 - 2.0 * speed * InterpolatedBody.TICK_SECONDS - 1.0, "covered the distance (%s)" % last_x)


func test_steady_walk_60_fps() -> void:
	_check_steady_walk(60.0)


func test_steady_walk_144_fps() -> void:
	_check_steady_walk(144.0)


func test_steady_walk_30_fps() -> void:
	_check_steady_walk(30.0)
