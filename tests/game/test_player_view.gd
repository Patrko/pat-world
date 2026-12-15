extends TestCase
## PlayerView (task 8b) driven without rendering: a PlayerController and a PlayerView
## that are not in the tree (no GameServer signals, no _process), a fake PlayerState,
## frames driven with PlayerView._update() and AnimatedCharacter._advance().

const WALK: float = MoveCommand.WALK_SPEED / float(ClockState.TICKS_PER_SECOND)

var _controller: PlayerController = null
var _view: PlayerView = null
var _player: PlayerState = null
var _frame: int = 0


func before_each() -> void:
	_controller = PlayerController.new()
	_view = PlayerView.new()
	_view.controller = _controller
	_player = PlayerState.new(1)
	_frame = Engine.get_process_frames()
	_set_step(Vector2(100.0, 100.0), Vector2(100.0, 100.0), Vector2i.DOWN)


func after_each() -> void:
	_view.free()
	_controller.free()


func _set_step(from: Vector2, to: Vector2, facing: Vector2i) -> void:
	_controller.previous = from
	_controller.predicted = to
	_controller.facing = facing


## One rendered frame at tick fraction `fraction`.
func _frame_at(fraction: float, delta: float = 1.0 / 60.0) -> void:
	_view._update(delta, fraction, _player)
	_frame += 1
	_view.visual._advance(delta, _frame)


func test_visual_is_an_animated_player() -> void:
	var visual: Node = _view.get_node(^"Visual")
	assert_true(visual is AnimatedCharacter, "Visual is an AnimatedCharacter")
	assert_eq(_view.visual.sheet_id, &"player")
	_frame_at(0.0)
	assert_eq(_view.visual.current_animation(), &"idle_down")


func test_walks_with_the_step_and_rounds_like_interpolated_body() -> void:
	_set_step(Vector2(100.0, 100.0), Vector2(100.0 + WALK, 100.0), Vector2i.RIGHT)
	_frame_at(0.5)
	assert_eq(_view.position, Vector2(102.0, 100.0), "101.6 rounds to 102")
	assert_eq(_view.visual.current_animation(), &"walk_right")
	assert_almost_eq(_view.visual._speed_scale, 1.0, 0.0001)
	_set_step(Vector2(-0.5, 2.5), Vector2(-0.5, 2.5), Vector2i.RIGHT)
	_frame_at(0.0)
	assert_eq(_view.position, InterpolatedBody.pixel_round(Vector2(-0.5, 2.5)), "floor(x + 0.5) on both axes")
	assert_eq(_view.position, Vector2(0.0, 3.0))


func test_sprint_speeds_the_walk_cycle() -> void:
	_set_step(Vector2(100.0, 100.0), Vector2(100.0, 100.0 + WALK * MoveCommand.SPRINT_MULTIPLIER), Vector2i.DOWN)
	_frame_at(0.2)
	assert_eq(_view.visual.current_animation(), &"walk_down")
	assert_almost_eq(_view.visual._speed_scale, MoveCommand.SPRINT_MULTIPLIER, 0.0001)


func test_walking_into_a_wall_idles_facing_it() -> void:
	_set_step(Vector2(100.0, 100.0), Vector2(100.0 + WALK, 100.0), Vector2i.RIGHT)
	_frame_at(0.5)
	assert_eq(_view.visual.current_animation(), &"walk_right")
	# Next tick: input up, but the tile above blocks: the controller turned, did not move.
	_set_step(Vector2(100.0 + WALK, 100.0), Vector2(100.0 + WALK, 100.0), Vector2i.UP)
	_frame_at(0.1)
	assert_eq(_view.visual.current_animation(), &"idle_up")


## Every frame in which the drawn pixel moves, it moves the way the visual faces, and
## the turn happens in the frame the drawn position starts the new segment.
func test_turn_is_in_step_with_the_drawn_position() -> void:
	var p0: Vector2 = Vector2(200.0, 200.0)
	var p1: Vector2 = p0 + Vector2(WALK, 0.0)
	var p2: Vector2 = p1 + Vector2(WALK, 0.0)
	var p3: Vector2 = p2 + Vector2(0.0, -WALK)
	var p4: Vector2 = p3 + Vector2(0.0, -WALK)
	var steps: Array[Array] = [[p0, p1, Vector2i.RIGHT], [p1, p2, Vector2i.RIGHT],
			[p2, p3, Vector2i.UP], [p3, p4, Vector2i.UP]]
	var last: Vector2 = InterpolatedBody.pixel_round(p0)
	var frames_per_tick: int = 7
	for step_index: int in steps.size():
		var step: Array = steps[step_index]
		_set_step(step[0], step[1], step[2])
		for i: int in frames_per_tick:
			_frame_at(float(i) / float(frames_per_tick), 1.0 / 144.0)
			var facing: Vector2i = _view.visual.get_facing()
			assert_eq(facing, step[2] as Vector2i, "tick %d frame %d faces the step's way" % [step_index, i])
			var moved: Vector2 = _view.position - last
			if moved != Vector2.ZERO:
				assert_eq(Vector2i(moved.sign()), facing, "tick %d frame %d: pixel moved %s" % [step_index, i, moved])
			last = _view.position


func test_gather_swing_faces_the_target_then_turns_back() -> void:
	# Feet (100, 100) stand on tile (6, 6); the tree is right of them.
	_frame_at(0.0)
	_view._on_node_hit(1, Vector2i(7, 6), &"oak_tree", 1, 4)
	assert_eq(_view.visual.get_action(), PlayerView.ATTACK_ACTION)
	assert_eq(_view.visual.current_animation(), &"attack_right")
	_frame_at(0.3)
	assert_eq(_view.visual.current_animation(), &"attack_right", "facing held for the swing")
	for i: int in 20:
		_frame_at(0.5)
	assert_eq(_view.visual.get_action(), &"")
	assert_eq(_view.visual.current_animation(), &"idle_down", "back to the step's facing")


func test_gather_failed_also_swings_and_other_players_are_ignored() -> void:
	_view._on_node_hit(2, Vector2i(7, 6), &"oak_tree", 1, 4)
	_view._on_gather_failed(2, Vector2i(7, 6), "needs axe")
	assert_eq(_view.visual.get_action(), &"", "player 2's swings are not ours")
	_view._on_gather_failed(1, Vector2i(6, 5), "needs pickaxe tier 1")
	assert_eq(_view.visual.current_animation(), &"attack_up")


func test_swing_fits_the_gather_cooldown() -> void:
	assert_true(PlayerView.ATTACK_SECONDS <= float(Gathering.COOLDOWN_TICKS) / float(ClockState.TICKS_PER_SECOND),
			"one whole swing per hit when holding E")


func test_item_used_without_a_use_action_does_nothing() -> void:
	assert_false(_view.visual.has_action(PlayerView.USE_ACTION), "the player sheet has no use action")
	_view._on_item_used(1, &"berries")
	assert_eq(_view.visual.get_action(), &"")


func test_faint_hurt_then_fade_then_respawn_unfades() -> void:
	_player.fainted = true
	_player.faint_ticks_left = 60
	_view._start_faint(_player, true)
	assert_true(_view.is_fainted_shown())
	assert_eq(_view.visual.current_animation(), &"hurt_down")
	_frame_at(0.0, 0.2)
	assert_almost_eq(_view.visual.modulate.a, 1.0, 0.0001, "opaque during the hurt pose")
	for i: int in 10:
		_frame_at(0.0, 0.1)
	assert_almost_eq(_view.visual.modulate.a, PlayerView.FAINTED_ALPHA, 0.0001, "faded")
	assert_eq(_view.visual.current_animation(), &"hurt_down", "pose held while fainted")
	# Respawn: the controller snapped (previous == predicted); state no longer fainted.
	_player.fainted = false
	var spawn: Vector2 = Vector2(300.0, 40.0)
	_controller._on_player_respawned(1, spawn)
	_view._on_player_respawned(1, spawn)
	_frame_at(0.4)
	assert_false(_view.is_fainted_shown())
	assert_almost_eq(_view.visual.modulate.a, 1.0, 0.0001, "unfaded at once")
	assert_eq(_view.position, spawn, "snapped, no slide")
	assert_eq(_view.visual.current_animation(), &"idle_down")


func test_loaded_fainted_state_shows_faded_at_once_and_ignores_swings() -> void:
	_player.fainted = true
	_player.faint_ticks_left = 30
	_frame_at(0.0)
	assert_true(_view.is_fainted_shown())
	assert_almost_eq(_view.visual.modulate.a, PlayerView.FAINTED_ALPHA, 0.0001)
	_view._on_node_hit(1, Vector2i(7, 6), &"oak_tree", 1, 4)
	_view.play_hurt()
	assert_eq(_view.visual.get_action(), PlayerView.HURT_ACTION, "still the faint pose")
	assert_false(_view.visual.is_flashing())
	# State says respawned without the signal: back to normal anyway.
	_player.fainted = false
	_frame_at(0.0)
	assert_false(_view.is_fainted_shown())
	assert_almost_eq(_view.visual.modulate.a, 1.0, 0.0001)


func test_play_hurt_flashes_and_returns_to_the_loop() -> void:
	_set_step(Vector2(100.0, 100.0), Vector2(100.0 - WALK, 100.0), Vector2i.LEFT)
	_frame_at(0.0)
	_view.play_hurt()
	assert_eq(_view.visual.current_animation(), &"hurt_left")
	assert_true(_view.visual.is_flashing())
	for i: int in 25:
		_frame_at(0.5)
	assert_eq(_view.visual.current_animation(), &"walk_left")
