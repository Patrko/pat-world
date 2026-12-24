extends TestCase
## Build mode (SPEC 11.5): the tiles of a drawn line, how many pieces go out per tick, what
## the ghost says about a tile, what is on its way to the host, and what starts and ends it.

const WorldViewScene: PackedScene = preload("res://src/game/world/world_view.tscn")
const FEET: Vector2 = Vector2(15 * 16 + 8, 15 * 16 + 12)

var _state: GameState = null
var _player: PlayerState = null
var _view: WorldView = null
var _controller: PlayerController = null
var _mode: BuildMode = null


func before_each() -> void:
	_state = MapFixture.grass_state(30, 30)
	_player = MapFixture.add_player(_state, FEET)


func after_each() -> void:
	for node: Node in [_mode, _view, _controller]:
		if node != null:
			node.free()
	_mode = null
	_view = null
	_controller = null


func _start(piece: StringName, count: int) -> BuildMode:
	if count > 0:
		_player.inventory.add(piece, count)
	_view = WorldViewScene.instantiate() as WorldView
	_view.build_world(_state.world)
	_controller = PlayerController.new()
	_controller.player_id = 1
	_controller.predicted = FEET
	_mode = BuildMode.new()
	_mode.setup(_view, _controller)
	_mode.start(piece)
	return _mode


func _point(tile: Vector2i) -> void:
	_mode.tile = tile


## One tick: sends, and lets the core apply it like the offline game.
func _tick() -> Array[Vector2i]:
	_mode.update_view(_state, 0.05)
	var out: Array[Vector2i] = []
	for cmd: BuildCommand in _mode.commands(_state, _controller.predicted):
		assert_eq(cmd.validate(_state), "", "never sends what the core refuses")
		for e: GameEvent in cmd.apply(_state):
			_mode._on_event(e)
			_view.apply_event(e)
		out.append(cmd.tile)
	return out


func _press(action: StringName, down: bool = true) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = down
	return event


# --- Rules -------------------------------------------------------------------------

func test_a_line_has_no_holes_and_no_corners_to_slip_through() -> void:
	for to: Vector2i in [Vector2i(7, 0), Vector2i(0, -5), Vector2i(4, 3), Vector2i(-6, 2), Vector2i(-3, -3)]:
		var tiles: Array[Vector2i] = BuildModeRules.line(Vector2i.ZERO, to)
		assert_eq(tiles[0], Vector2i.ZERO)
		assert_eq(tiles[tiles.size() - 1], to)
		assert_eq(tiles.size(), absi(to.x) + absi(to.y) + 1)
		for i: int in range(1, tiles.size()):
			var step: Vector2i = (tiles[i] - tiles[i - 1]).abs()
			assert_eq(step.x + step.y, 1, "%s" % to)
	assert_eq(BuildModeRules.line(Vector2i(3, 3), Vector2i(3, 3)), [Vector2i(3, 3)] as Array[Vector2i])


func test_the_check_says_what_the_core_says() -> void:
	_player.inventory.add(&"stone_wall", 2)
	var none: BuildModeRules.Pending = BuildModeRules.Pending.new()
	var near: Vector2i = Vector2i(17, 15)
	assert_eq(BuildModeRules.check(_state, 1, &"stone_wall", near, FEET, none), "")
	assert_eq(BuildModeRules.check(_state, 1, &"stone_wall", Vector2i(25, 15), FEET, none), "out of reach")
	assert_eq(BuildModeRules.check(_state, 1, &"stone_wall", Vector2i(15, 15), FEET, none), "something is in the way")
	assert_eq(BuildModeRules.check(_state, 1, &"brick_wall", near, FEET, none), "needs a workbench nearby")
	assert_true(BuildModeRules.is_price_reason("needs a workbench nearby"))
	assert_false(BuildModeRules.is_price_reason("needs a wall behind it"))
	assert_false(BuildModeRules.is_price_reason("needs a wall within 4 tiles"))


func test_reach_counts_from_the_predicted_position() -> void:
	_player.inventory.add(&"stone_wall", 1)
	var none: BuildModeRules.Pending = BuildModeRules.Pending.new()
	var far: Vector2i = Vector2i(22, 15)
	assert_eq(BuildModeRules.check(_state, 1, &"stone_wall", far, FEET, none), "out of reach")
	assert_eq(BuildModeRules.check(_state, 1, &"stone_wall", far, FEET + Vector2(60, 0), none), "")


func test_every_reason_of_the_core_has_friendly_words() -> void:
	for reason: String in ["out of reach", "blocked", "structure in the way", "missing materials", "needs a workbench nearby",
			"cannot build on water", "needs a wall within 4 tiles"]:
		var text: String = BuildTexts.reason_text(reason)
		assert_eq(text.left(1), text.left(1).to_upper(), reason)
	assert_eq(BuildTexts.reason_text("out of reach"), "Too far away")
	assert_eq(BuildTexts.reason_text("structure in the way"), "Something is in the way")
	assert_eq(BuildTexts.reason_text(""), "")


# --- Placing -----------------------------------------------------------------------

func test_a_click_places_one_piece() -> void:
	_start(&"stone_wall", 5)
	_point(Vector2i(17, 15))
	_mode.hold(true)
	assert_eq(_tick(), [Vector2i(17, 15)] as Array[Vector2i])
	assert_eq(_tick(), [] as Array[Vector2i], "held on the same tile: nothing more")
	_mode.hold(false)
	assert_eq(_player.inventory.count_of(&"stone_wall"), 4)


func test_a_quick_click_between_two_ticks_still_places() -> void:
	_start(&"stone_wall", 5)
	_point(Vector2i(17, 15))
	_mode.hold(true)
	_mode.hold(false)
	assert_eq(_tick().size(), 1)


func test_a_drawn_line_runs_along_at_the_allowed_rate() -> void:
	_start(&"stone_wall", 20)
	_point(Vector2i(12, 17))
	_mode.hold(true)
	assert_eq(_tick().size(), 1)
	_point(Vector2i(19, 17))
	var placed: Array[Vector2i] = []
	for i: int in 6:
		var now: Array[Vector2i] = _tick()
		assert_true(now.size() <= BuildModeRules.PER_TICK)
		assert_true(now.size() <= BuildCommand.MAX_PER_TICK)
		placed.append_array(now)
	assert_eq(placed.size(), 7, "one piece per tile")
	for x: int in range(12, 20):
		assert_eq(_state.world.structure_id_at(Vector2i(x, 17)), &"stone_wall")


func test_a_line_passes_over_what_is_in_the_way() -> void:
	_state.world.put_structure(Vector2i(14, 17), WorldState.make_structure_entry(&"chest"))
	_start(&"stone_wall", 20)
	_point(Vector2i(12, 17))
	_mode.hold(true)
	_tick()
	_point(Vector2i(16, 17))
	_tick()
	_tick()
	assert_eq(_state.world.structure_id_at(Vector2i(14, 17)), &"chest")
	assert_eq(_state.world.structure_id_at(Vector2i(16, 17)), &"stone_wall")


func test_out_of_material_it_stays_and_says_so() -> void:
	_start(&"stone_wall", 2)
	_point(Vector2i(12, 17))
	_mode.hold(true)
	_tick()
	_point(Vector2i(18, 17))
	for i: int in 4:
		_tick()
	assert_eq(_player.inventory.count_of(&"stone_wall"), 0)
	assert_true(_mode.is_active(), "still building")
	_mode.update_view(_state, 0.05)
	assert_true(BuildModeRules.is_price_reason(_mode.reason) or not _mode.reason.is_empty())
	assert_false(_mode.ghost.valid)
	assert_eq(BuildHud.left_text(0), "none left")


func test_holding_and_walking_up_builds_there() -> void:
	_start(&"stone_wall", 2)
	_point(Vector2i(22, 15))
	_mode.hold(true)
	assert_eq(_tick().size(), 0, "too far")
	_controller.predicted = FEET + Vector2(60, 0)
	_player.position = _controller.predicted
	assert_eq(_tick().size(), 1)


# --- Co-op -------------------------------------------------------------------------

func test_a_piece_on_its_way_is_not_sent_twice() -> void:
	_start(&"stone_wall", 5)
	_point(Vector2i(17, 15))
	_mode.hold(true)
	assert_eq(_mode.commands(_state, FEET).size(), 1)
	assert_eq(_mode.commands(_state, FEET).size(), 0, "waits for the host")
	assert_true(_mode.pending.has(Vector2i(17, 15)))
	_mode._on_event(GameEvent.new(&"structure_placed", {"tile": Vector2i(17, 15), "id": &"stone_wall"}, 1))
	assert_eq(_mode.pending.size(), 0)


func test_the_pieces_on_their_way_count_as_spent() -> void:
	_start(&"stone_wall", 2)
	_point(Vector2i(12, 17))
	_mode.hold(true)
	_mode.update_view(_state, 0.05)
	_point(Vector2i(18, 17))
	_mode.update_view(_state, 0.05)
	assert_eq(_mode.commands(_state, FEET).size(), 2, "he has two")
	assert_eq(_mode.commands(_state, FEET).size(), 0)


func test_answers_come_in_order_and_a_lost_one_is_forgotten() -> void:
	var pending: BuildModeRules.Pending = BuildModeRules.Pending.new()
	for x: int in 4:
		pending.add(Vector2i(x, 0), &"wall")
	pending.refused()
	assert_false(pending.has(Vector2i(0, 0)))
	pending.placed(Vector2i(2, 0))
	assert_eq(pending.tiles(), [Vector2i(3, 0)] as Array[Vector2i], "the ones before it are answered too")
	for i: int in BuildModeRules.PENDING_TICKS:
		pending.tick()
	assert_eq(pending.size(), 0)


func test_the_reason_of_the_host_is_shown() -> void:
	_start(&"stone_wall", 5)
	_point(Vector2i(17, 15))
	_mode._on_command_rejected(1, BuildCommand.TYPE, "blocked")
	_mode.update_view(_state, 0.05)
	assert_eq(_mode.screen.reason_label.text, "Something is in the way")
	_mode.update_view(_state, 5.0)
	assert_eq(_mode.screen.reason_label.text, "")


# --- Starting and leaving ----------------------------------------------------------

func test_right_click_and_esc_leave() -> void:
	for action: StringName in [&"secondary", &"pause"]:
		if _mode != null:
			after_each()
			before_each()
		_start(&"wall", 1)
		assert_true(_mode.blocks_actions())
		assert_true(_mode.handle_input(_press(action)), "used up: no pause menu, no shield")
		assert_false(_mode.is_active())
		assert_true(_mode.blocks_actions(), "until the button is up")
		_mode._process(0.0)
		assert_false(_mode.blocks_actions())


func test_q_and_e_and_the_wheel_step_through_the_tab() -> void:
	_start(&"wall", 1)
	assert_true(_mode.handle_input(_press(&"interact")))
	assert_eq(_mode.piece, &"fence")
	_mode.handle_input(_press(&"skill_1"))
	_mode.handle_input(_press(&"hotbar_prev"))
	assert_eq(_mode.piece, &"tile_roof")
	assert_true(_mode.handle_input(_press(&"hotbar_next", false)), "the wheel's release too")
	assert_eq(_mode.piece, &"tile_roof")


func test_b_asks_for_the_menu_and_a_hotbar_key_goes_back_to_the_hands() -> void:
	_start(&"wall", 1)
	var asked: Array[bool] = []
	_mode.menu_wanted.connect(func() -> void: asked.append(true))
	assert_true(_mode.handle_input(_press(&"build_menu")))
	assert_eq(asked.size(), 1)
	assert_false(_mode.is_active())
	_mode.start(&"wall")
	assert_false(_mode.handle_input(_press(&"hotbar_2")), "the slot is still selected")
	assert_false(_mode.is_active())


func test_fainting_ends_it() -> void:
	_start(&"wall", 1)
	_player.fainted = true
	_mode.update_view(_state, 0.05)
	assert_false(_mode.is_active())
	assert_false(_mode.ghost.visible)


func test_a_panel_over_it_makes_it_wait() -> void:
	_start(&"wall", 3)
	_point(Vector2i(17, 15))
	_mode.is_covered = func() -> bool: return true
	_mode.update_view(_state, 0.05)
	assert_false(_mode.ghost.visible)
	assert_false(_mode.screen.visible)
	assert_true(_mode.is_active())
	_mode.is_covered = Callable()
	_mode.update_view(_state, 0.05)
	assert_true(_mode.ghost.visible)


# --- Ghost and screen --------------------------------------------------------------

func test_the_ghost_joins_its_neighbours() -> void:
	_state.world.put_structure(Vector2i(16, 17), WorldState.make_structure_entry(&"brick_wall"))
	_state.world.floors[Vector2i(16, 18)] = &"gravel_path"
	_start(&"stone_wall", 1)
	_point(Vector2i(17, 17))
	_mode.update_view(_state, 0.05)
	assert_true(_mode.ghost.valid)
	assert_eq(_ghost_frame(), WorldChanges.W)
	_mode.start(&"gravel_path")
	_point(Vector2i(17, 18))
	_mode.update_view(_state, 0.05)
	assert_eq(_ghost_frame(), WorldChanges.W)


func _ghost_frame() -> int:
	return (_mode.ghost.get_node(^"Sprite") as Sprite2D).frame


func test_the_roof_overhead_stays_visible_while_building_roofs() -> void:
	_start(&"thatch_roof", 1)
	_mode.update_view(_state, 0.05)
	assert_almost_eq(_view.roofs.least_alpha, BuildMode.ROOF_ALPHA)
	_mode.start(&"wall")
	_mode.update_view(_state, 0.05)
	assert_almost_eq(_view.roofs.least_alpha, 0.0)


func test_the_label_shows_the_price_or_the_reason() -> void:
	_start(&"workbench", 0)
	_player.inventory.add(&"wood", 50)
	_point(Vector2i(17, 15))
	_mode.update_view(_state, 0.05)
	assert_false(_mode.screen.reason_label.visible)
	assert_true(_mode.screen.price_row.get_child_count() > 0)
	_point(Vector2i(28, 15))
	_mode.update_view(_state, 0.05)
	assert_eq(_mode.screen.reason_label.text, "Too far away")
	assert_false(_mode.screen.price_row.visible)


func test_the_label_stays_on_the_screen() -> void:
	var screen: Vector2i = Vector2i(480, 270)
	var size: Vector2i = Vector2i(90, 30)
	for at: Vector2i in [Vector2i(0, 0), Vector2i(479, 0), Vector2i(479, 269), Vector2i(0, 269), Vector2i(240, 230)]:
		var rect: Rect2i = Rect2i(BuildHud.label_position(at, size, screen, 244), size)
		assert_true(Rect2i(Vector2i.ZERO, screen).encloses(rect), "%s" % at)
		assert_false(rect.has_point(at), "never under the pointer: %s" % at)
