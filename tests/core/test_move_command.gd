extends TestCase
## MoveCommand: validation (speed, facing, sprint, collision), apply, and the
## position_corrected event on rejection.

## Feet at the centre of tile (10, 10).
const START: Vector2 = Vector2(168, 168)

var _state: GameState
var _sim: Simulation
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20)
	_player = MapFixture.add_player(_state, START)
	_sim = Simulation.new(_state)


func _move(target: Vector2, facing: Vector2i = Vector2i.RIGHT, sprinting: bool = false,
		player_id: int = 1) -> MoveCommand:
	var cmd: MoveCommand = MoveCommand.new(target, facing, sprinting)
	cmd.player_id = player_id
	return cmd


func _events_of(events: Array[GameEvent], type: StringName) -> Array[GameEvent]:
	var out: Array[GameEvent] = []
	for e: GameEvent in events:
		if e.type == type:
			out.append(e)
	return out


## The player's state minus what SurvivalSystem changes on every tick (hunger drain,
## stamina regen); tests check those explicitly where it matters.
func _player_snapshot() -> Dictionary:
	var d: Dictionary = _player.to_dict()
	d.erase("hunger")
	d.erase("stamina")
	d.erase("stamina_regen_delay_ticks")
	return d


## Submits `cmd`, steps, and checks it was rejected: one command_rejected, one
## position_corrected with the old position, player unchanged.
func _assert_rejected(cmd: MoveCommand, label: String) -> void:
	var before: Dictionary = _player_snapshot()
	var old_position: Vector2 = _player.position
	assert_ne(cmd.validate(_state), "", label + ": validate gives a reason")
	_sim.submit(cmd)
	var events: Array[GameEvent] = _sim.step()
	var rejected: Array[GameEvent] = _events_of(events, &"command_rejected")
	if assert_eq(rejected.size(), 1, label + ": one rejection"):
		assert_eq(rejected[0].data["command"], MoveCommand.TYPE)
	var corrected: Array[GameEvent] = _events_of(events, &"position_corrected")
	if assert_eq(corrected.size(), 1, label + ": one position_corrected"):
		assert_eq(corrected[0].player_id, 1)
		assert_eq(corrected[0].data["position"], old_position, label + ": authoritative position")
		assert_true(events.find(corrected[0]) == events.find(rejected[0]) + 1, label + ": right after the rejection")
	assert_eq(_player_snapshot(), before, label + ": player unchanged")


func _assert_accepted(cmd: MoveCommand, label: String) -> Array[GameEvent]:
	assert_eq(cmd.validate(_state), "", label + ": validates")
	_sim.submit(cmd)
	var events: Array[GameEvent] = _sim.step()
	assert_eq(_events_of(events, &"command_rejected").size(), 0, label + ": not rejected")
	assert_eq(_events_of(events, &"position_corrected").size(), 0, label + ": no correction")
	return events


func test_max_step_values() -> void:
	assert_almost_eq(MoveCommand.max_step(false), 64.0 / 20.0 * 1.25 + 0.5)
	assert_almost_eq(MoveCommand.max_step(true), 64.0 * 1.6 / 20.0 * 1.25 + 0.5)
	assert_almost_eq(MoveCommand.speed(true), 102.4)


func test_accepts_walk_step() -> void:
	var target: Vector2 = START + Vector2(3.2, 0)
	_assert_accepted(_move(target, Vector2i.RIGHT), "walk")
	assert_eq(_player.position, target)
	assert_eq(_player.facing, Vector2i.RIGHT)
	assert_false(_player.is_sprinting)
	assert_eq(_player.last_move_tick, 0, "marked as moved on tick 0")
	# The longest allowed walk step, diagonally.
	var diagonal: Vector2 = _player.position + Vector2(-1, 1).normalized() * MoveCommand.max_step(false)
	_assert_accepted(_move(diagonal, Vector2i.DOWN), "max diagonal walk")
	assert_eq(_player.position, diagonal)
	assert_eq(_player.facing, Vector2i.DOWN)
	assert_eq(_player.last_move_tick, 1)


func test_accepts_sprint_step() -> void:
	var target: Vector2 = START + Vector2(0, -6.0)
	_assert_accepted(_move(target, Vector2i.UP, true), "sprint")
	assert_eq(_player.position, target)
	assert_eq(_player.facing, Vector2i.UP)
	assert_true(_player.is_sprinting)
	assert_eq(_player.stamina, 99.5, "one tick of sprint spent")


func test_standing_still_and_turning() -> void:
	_assert_accepted(_move(START, Vector2i.LEFT), "turn in place")
	assert_eq(_player.facing, Vector2i.LEFT)
	assert_eq(_player.position, START)
	assert_eq(_player.last_move_tick, -1, "not marked as moved")


func test_rejects_too_far() -> void:
	_assert_rejected(_move(START + Vector2(MoveCommand.max_step(false) + 0.01, 0)), "walk too far")
	_assert_rejected(_move(START + Vector2(5.0, 0)), "sprint distance without sprinting")
	_assert_rejected(_move(START + Vector2(0, MoveCommand.max_step(true) + 0.01), Vector2i.DOWN, true), "sprint too far")
	_assert_rejected(_move(START + Vector2(160, 0)), "teleport")


func test_rejects_non_cardinal_facing() -> void:
	_assert_rejected(_move(START + Vector2(1, 1), Vector2i(1, 1)), "diagonal facing")
	_assert_rejected(_move(START, Vector2i.ZERO), "zero facing")
	_assert_rejected(_move(START, Vector2i(2, 0)), "long facing")


func test_rejects_non_finite_target() -> void:
	_assert_rejected(_move(Vector2(NAN, 168)), "NaN")
	_assert_rejected(_move(Vector2(INF, 168)), "INF")


func test_rejects_into_tree_and_water() -> void:
	# Tree on (11, 10): x 176..192. Box right edge at 175 -> a 3 px step enters it.
	MapFixture.set_node(_state, Vector2i(11, 10), NodeTypes.OAK_TREE)
	_player.position = Vector2(170, 168)
	_assert_rejected(_move(Vector2(173, 168), Vector2i.RIGHT), "into tree")
	_assert_accepted(_move(Vector2(171, 168), Vector2i.RIGHT), "flush against tree")
	# Water on (9, 10): x 144..160.
	MapFixture.set_water(_state, Vector2i(9, 10))
	_player.position = Vector2(166, 168)
	_assert_rejected(_move(Vector2(163, 168), Vector2i.LEFT), "into water")
	_assert_rejected(_move(Vector2(-3, 168), Vector2i.LEFT), "teleport out of the map")


func test_rejects_sprint_without_stamina() -> void:
	_player.stamina = 0.0
	_assert_rejected(_move(START + Vector2(2, 0), Vector2i.RIGHT, true), "sprint at 0 stamina")
	assert_eq(_player.stamina, 0.75, "only regenerated, nothing spent")
	_player.stamina = 0.0
	_assert_accepted(_move(START + Vector2(2, 0), Vector2i.RIGHT, false), "walking still works")


func test_rejects_unknown_player_without_correction() -> void:
	_sim.submit(_move(START + Vector2(1, 0), Vector2i.RIGHT, false, 2))
	var events: Array[GameEvent] = _sim.step()
	assert_eq(_events_of(events, &"command_rejected").size(), 1)
	assert_eq(_events_of(events, &"position_corrected").size(), 0, "no authoritative position to send")


func test_validate_does_not_change_state() -> void:
	var before: Dictionary = _state.to_dict()
	_move(START + Vector2(2, 0)).validate(_state)
	_move(START + Vector2(50, 0)).validate(_state)
	_move(START + Vector2(2, 0)).on_rejected(_state)
	assert_eq(_state.to_dict(), before)


func test_body_caught_in_a_blocked_tile_can_leave() -> void:
	# A structure appeared under the player: it may move, but not into new blocked tiles.
	_state.world.structures[Vector2i(10, 10)] = WorldState.make_structure_entry(&"wall")
	_state.world.structures[Vector2i(11, 10)] = WorldState.make_structure_entry(&"wall")
	_assert_accepted(_move(START + Vector2(0, 2), Vector2i.DOWN), "wiggle inside")
	_assert_rejected(_move(_player.position + Vector2(4, 0)), "into a second blocked tile")
	for i: int in 3:
		_assert_accepted(_move(_player.position + Vector2(0, 4), Vector2i.DOWN), "out of it, step %d" % i)
	assert_eq(_player.position, START + Vector2(0, 14))
	assert_false(Collision.is_box_blocked(_state, _player.position, Collision.PLAYER_BOX), "free again")


func test_registry_round_trip() -> void:
	var cmd: MoveCommand = _move(Vector2(12.25, -3.5), Vector2i.LEFT, true)
	var parsed: Variant = JSON.parse_string(JSON.stringify(cmd.to_dict()))
	if not assert_true(parsed is Dictionary):
		return
	var parsed_dict: Dictionary = parsed
	var restored: Command = Command.from_dict(parsed_dict)
	if not assert_true(restored is MoveCommand):
		return
	var move: MoveCommand = restored as MoveCommand
	assert_eq(move.target_position, Vector2(12.25, -3.5))
	assert_eq(move.facing, Vector2i.LEFT)
	assert_true(move.sprinting)
	assert_eq(move.player_id, 1)
	assert_true(CommandRegistry.type_names().has(MoveCommand.TYPE))
	var bad: Command = Command.from_dict({"type": "move", "player_id": 1, "args": {"target_position": "x", "facing": 3}})
	if assert_not_null(bad):
		assert_ne(bad.validate(_state), "", "malformed args are rejected")
