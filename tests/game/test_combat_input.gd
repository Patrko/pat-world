extends TestCase
## Task 16a input: SprintDodgeInput (tap vs hold), CombatInput (aim, facing, which
## command a click produces, client-side checks) and PlayerController.step_input()
## driven with hand-made TickInputs against a real Simulation: every command it sends
## validates and its prediction equals the authoritative position after each step
## (walk, sprint, dodge, knockback, block-walk, lunge).

const FEET: Vector2 = Vector2(168, 168)
const WALK: float = MoveCommand.WALK_SPEED / float(ClockState.TICKS_PER_SECOND)

var _state: GameState = null
var _sim: Simulation = null
var _player: PlayerState = null
var _controller: PlayerController = null


func before_each() -> void:
	_state = MapFixture.grass_state(30, 30, 7)
	_player = MapFixture.add_player(_state, FEET)
	_player.facing = Vector2i.RIGHT
	_sim = Simulation.new(_state)
	_controller = PlayerController.new()
	_controller.predicted = _player.position
	_controller.previous = _player.position
	_controller.facing = _player.facing


func after_each() -> void:
	_controller.free()


func _input(move: Vector2i = Vector2i.ZERO, shift: bool = false) -> PlayerController.TickInput:
	var input: PlayerController.TickInput = PlayerController.TickInput.new()
	input.move_dir = move
	input.shift_down = shift
	return input


## One tick: the controller's commands, one simulation step; fails on any rejection or
## prediction mismatch. Returns the commands sent.
func _tick(input: PlayerController.TickInput) -> Array[Command]:
	var cmds: Array[Command] = _controller.step_input(_state, _player, input)
	for cmd: Command in cmds:
		_sim.submit(cmd)
	for e: GameEvent in _sim.step():
		if e.type == &"command_rejected" or e.type == &"position_corrected":
			fail("tick %d: %s %s" % [_state.tick, e.type, e.data])
	assert_eq(_controller.predicted, _player.position, "prediction at tick %d" % _state.tick)
	return cmds


static func _has(cmds: Array[Command], type: StringName) -> bool:
	for cmd: Command in cmds:
		if cmd.type_name() == type:
			return true
	return false


# --- SprintDodgeInput ---

func test_tap_dodges_on_release_without_sprinting() -> void:
	var g: SprintDodgeInput = SprintDodgeInput.new()
	for i: int in SprintDodgeInput.TAP_TICKS:
		assert_eq(g.step(true, Vector2i.RIGHT), SprintDodgeInput.Result.NONE, "tap tick %d does not sprint" % i)
	assert_eq(g.step(false, Vector2i.RIGHT), SprintDodgeInput.Result.DODGE)
	assert_eq(g.dodge_direction, Vector2i.RIGHT)
	assert_eq(g.step(false, Vector2i.RIGHT), SprintDodgeInput.Result.NONE, "one dodge per tap")


func test_hold_sprints_from_the_fifth_tick_and_release_does_nothing() -> void:
	var g: SprintDodgeInput = SprintDodgeInput.new()
	var results: Array[int] = []
	for i: int in 8:
		results.append(g.step(true, Vector2i.LEFT))
	assert_eq(results, [0, 0, 0, 0, 1, 1, 1, 1] as Array[int], "NONE x4 then SPRINT")
	assert_true(g.is_sprint_held())
	assert_eq(g.step(false, Vector2i.LEFT), SprintDodgeInput.Result.NONE, "a hold is not a tap")


func test_tap_direction_and_standing_still() -> void:
	var g: SprintDodgeInput = SprintDodgeInput.new()
	g.step(true, Vector2i.UP)
	assert_eq(g.step(false, Vector2i.ZERO), SprintDodgeInput.Result.DODGE, "released after letting go of the move key")
	assert_eq(g.dodge_direction, Vector2i.UP, "the last move input seen during the press")
	g.step(true, Vector2i.ZERO)
	assert_eq(g.step(false, Vector2i.ZERO), SprintDodgeInput.Result.NONE, "standing still: no dodge")
	g.step(true, Vector2i.DOWN)
	g.reset()
	assert_eq(g.step(false, Vector2i.DOWN), SprintDodgeInput.Result.NONE, "reset forgets the press")


# --- CombatInput ---

func test_aim_is_from_the_body_centre_and_facing_is_the_nearest_cardinal() -> void:
	var center: Vector2 = Interaction.feet_center(FEET)
	assert_almost_eq(CombatInput.aim(FEET, center + Vector2(10, 0)), Vector2.RIGHT)
	assert_eq(CombatInput.aim(FEET, center), Vector2.ZERO, "no aim on the centre")
	assert_eq(CombatInput.aim_facing(Vector2(1, 0.5).normalized(), Vector2i.UP), Vector2i.RIGHT)
	assert_eq(CombatInput.aim_facing(Vector2(0.2, -1).normalized(), Vector2i.RIGHT), Vector2i.UP)
	assert_eq(CombatInput.aim_facing(Vector2(-0.1, 1).normalized(), Vector2i.RIGHT), Vector2i.DOWN)
	assert_eq(CombatInput.aim_facing(Vector2(-1, -1).normalized(), Vector2i.UP), Vector2i.LEFT,
			"diagonal: horizontal, like Combat.cardinal")
	assert_eq(CombatInput.aim_facing(Vector2.ZERO, Vector2i.UP), Vector2i.UP, "no aim keeps the facing")


func test_aim_picks_the_attack_row() -> void:
	var view: PlayerView = PlayerView.new()
	view.controller = _controller
	view.play_swing(Vector2(0.3, -1).normalized())
	assert_eq(view.visual.current_animation(), &"attack_up")
	view.play_swing(Vector2(-1, 0.4).normalized())
	assert_eq(view.visual.current_animation(), &"attack_left")
	view.free()


func test_click_command_by_held_item() -> void:
	var tile: Vector2i = CombatInput.tile_in_front(FEET, Vector2i.RIGHT)
	var aim: Vector2 = Vector2(0.6, 0.8)
	_player.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
	var click: Command = CombatInput.click_command(_state, 1, tile, aim)
	assert_true(click is AttackCommand, "sword on an empty tile attacks")
	assert_almost_eq((click as AttackCommand).aim, aim)
	_player.inventory.set_slot(0, null)
	assert_true(CombatInput.click_command(_state, 1, tile, aim) is AttackCommand, "empty hand: fists")
	_player.inventory.set_slot(0, ItemStack.new(&"bread", 2))
	assert_true(CombatInput.click_command(_state, 1, tile, aim) is UseItemCommand, "food is eaten")
	_player.inventory.set_slot(0, ItemStack.new(&"hoe", 1))
	assert_true(CombatInput.click_command(_state, 1, tile, aim) is TillCommand, "hoe tills")
	assert_true(CombatInput.repeats_on_hold(AttackCommand.new()))
	assert_false(CombatInput.repeats_on_hold(TillCommand.new()))


func test_client_checks_mirror_validation() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"bow", 1))
	assert_false(CombatInput.can_attack(_player, 100.0), "bow without arrows")
	_player.inventory.set_slot(1, ItemStack.new(&"arrow", 3))
	assert_true(CombatInput.can_attack(_player, 100.0))
	assert_false(CombatInput.can_attack(_player, 1.0), "not enough stamina")
	_player.action_cooldown_ticks = 1
	assert_false(CombatInput.can_attack(_player, 100.0), "cooldown")
	_player.action_cooldown_ticks = 0
	assert_true(CombatInput.can_dodge(_player, 100.0))
	assert_false(CombatInput.can_dodge(_player, Combat.DODGE_STAMINA_COST - 1.0))
	_player.dodge_cooldown_ticks = 2
	assert_false(CombatInput.can_dodge(_player, 100.0))
	_player.skill_slots[0] = &"lunge"
	_player.level = 1
	assert_null(CombatInput.usable_skill(_player, 0, 100.0, false), "locked")
	_player.level = 10
	assert_not_null(CombatInput.usable_skill(_player, 0, 100.0, false))
	assert_null(CombatInput.usable_skill(_player, 0, 100.0, true), "a dash while dashing")
	_player.skill_cooldowns[&"lunge"] = 3
	assert_null(CombatInput.usable_skill(_player, 0, 100.0, false), "on cooldown")
	assert_null(CombatInput.usable_skill(_player, 1, 100.0, false), "empty slot")


# --- PlayerController.step_input against the simulation ---

func test_click_sends_one_attack_and_faces_the_aim() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"iron_sword", 1))
	var input: PlayerController.TickInput = _input()
	input.attack_down = true
	input.attack_pressed = true
	input.has_aim = true
	input.aim_point = Interaction.feet_center(FEET) + Vector2(0, -30)
	var cmds: Array[Command] = _tick(input)
	assert_true(_has(cmds, AttackCommand.TYPE))
	assert_eq(_controller.facing, Vector2i.UP)
	assert_eq(_player.facing, Vector2i.UP)
	# Held: no attack while the cooldown runs, then one again (no rejections).
	input.attack_pressed = false
	var attacks: int = 0
	for i: int in 12:
		if _has(_tick(input), AttackCommand.TYPE):
			attacks += 1
	assert_eq(attacks, 1, "one repeat after the 10-tick sword cooldown")
	assert_eq(_controller.facing, Vector2i.UP, "the aim drives the facing while attacking")


func test_hold_shift_sprints_late_and_tap_dodges_with_exact_prediction() -> void:
	var sprinted: Array[bool] = []
	for i: int in 6:
		_tick(_input(Vector2i.RIGHT, true))
		sprinted.append(_player.is_sprinting)
	assert_eq(sprinted, [false, false, false, false, true, true] as Array[bool])
	_tick(_input(Vector2i.RIGHT, false))
	# Tap.
	var stamina: float = _player.stamina
	_tick(_input(Vector2i.DOWN, true))
	assert_false(_player.is_sprinting)
	var cmds: Array[Command] = _tick(_input(Vector2i.DOWN, false))
	assert_true(_has(cmds, DodgeCommand.TYPE), "the tap dodges on release")
	assert_false(_has(cmds, MoveCommand.TYPE), "no MoveCommand with the dodge")
	assert_true(_player.stamina < stamina, "dodge stamina spent")
	for i: int in Motion.DASH_TICKS + 2:
		cmds = _tick(_input(Vector2i.DOWN))
		if i < Motion.DASH_TICKS - 1:
			assert_false(_has(cmds, MoveCommand.TYPE), "no MoveCommand while dashing")


func test_knockback_and_block_walk_predict_exactly() -> void:
	_player.equipment[&"shield"] = &"iron_shield"
	_tick(_input(Vector2i.UP))
	Combat.damage_player(_state, 1, 10, Interaction.feet_center(_player.position) + Vector2(20, 0))
	assert_true(_player.forced_ticks_left > 0, "knocked back")
	for i: int in Motion.KNOCKBACK_TICKS + 2:
		_tick(_input(Vector2i.UP))
	var block: PlayerController.TickInput = _input(Vector2i.LEFT)
	block.block_down = true
	var cmds: Array[Command] = _tick(block)
	assert_true(_has(cmds, SetBlockCommand.TYPE))
	assert_true(Combat.is_blocking(_player))
	var before: Vector2 = _player.position
	_tick(block)
	assert_almost_eq(before.distance_to(_player.position), MoveCommand.speed(false, true) / 20.0, 0.0001,
			"block-walk speed")
	block.block_down = false
	cmds = _tick(block)
	assert_true(_has(cmds, SetBlockCommand.TYPE), "lowered on release")
	assert_false(_player.blocking)


func test_lunge_predicts_its_dash() -> void:
	_player.level = 10
	_player.skill_slots[1] = &"lunge"
	var input: PlayerController.TickInput = _input(Vector2i.RIGHT)
	input.skill_pressed[1] = true
	input.has_aim = true
	input.aim_point = Interaction.feet_center(FEET) + Vector2(50, 0)
	var cmds: Array[Command] = _tick(input)
	assert_true(_has(cmds, UseSkillCommand.TYPE))
	assert_false(_has(cmds, MoveCommand.TYPE), "no walk on the dash tick")
	input.skill_pressed[1] = false
	for i: int in Motion.DASH_TICKS + 1:
		_tick(input)
	assert_true(_player.position.x > FEET.x + 30.0, "dashed right")


func _click_at(offset: Vector2) -> PlayerController.TickInput:
	var input: PlayerController.TickInput = _input(Vector2i.ZERO)
	input.attack_down = true
	input.attack_pressed = true
	input.has_aim = true
	input.aim_point = Interaction.feet_center(_player.position) + offset
	return input


func test_hook_pull_is_predicted_over_water() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"grapple_hook", 1))
	for x: int in range(12, 15):
		for y: int in 30:
			MapFixture.set_water(_state, Vector2i(x, y))
	MapFixture.set_node(_state, Vector2i(16, 10), &"oak_tree")
	# Walking on while it is thrown: the pull starts from the walked position.
	var input: PlayerController.TickInput = _click_at(Vector2(90, 0))
	input.move_dir = Vector2i.UP
	assert_true(_has(_tick(input), AttackCommand.TYPE))
	assert_true(_player.forced_ticks_left > 0, "pulled")
	input.attack_pressed = false
	for i: int in 12:
		_tick(input)
	assert_true(_player.position.x > 15 * 16, "on the other side")


func test_click_without_a_chance_is_sent_once_for_the_reason() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"fire_staff", 1))
	var input: PlayerController.TickInput = _click_at(Vector2(50, 0))
	assert_true(_has(_controller.step_input(_state, _player, input), AttackCommand.TYPE), "the server says why")
	input.attack_pressed = false
	assert_false(_has(_controller.step_input(_state, _player, input), AttackCommand.TYPE), "not again while held")


func test_aim_carries_the_distance() -> void:
	_player.inventory.set_slot(0, ItemStack.new(&"bomb", 2))
	for cmd: Command in _tick(_click_at(Vector2(60, 0))):
		if cmd is AttackCommand:
			assert_eq((cmd as AttackCommand).distance, 60)
	_player.level = 18
	_player.skill_slots[0] = &"meteor_strike"
	var input: PlayerController.TickInput = _click_at(Vector2(0, 40))
	input.attack_down = false
	input.attack_pressed = false
	input.skill_pressed[0] = true
	_tick(input)
	assert_almost_eq(_player.skill_targets[&"meteor_strike"].y, Interaction.feet_center(_player.position).y + 40.0, 0.01)
