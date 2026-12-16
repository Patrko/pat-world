extends TestCase
## GameServer.pre_step / tick_fraction() (task 6b) and the player controller's facing
## rule. Uses a fresh GameServer instance driven by calling _process directly.

const GameServerScript: GDScript = preload("res://src/game/autoload/game_server.gd")

var _server: Node


func before_each() -> void:
	_server = GameServerScript.new()
	_server.call("new_game", "", 1)


func after_each() -> void:
	_server.free()


func _state() -> GameState:
	return _server.get("state")


func test_pre_step_fires_once_before_each_step() -> void:
	var ticks_seen: Array[int] = []
	_server.connect("pre_step", func() -> void: ticks_seen.append(_state().tick))
	_server.call("_process", 0.049)
	assert_eq(ticks_seen, [] as Array[int], "no step, no pre_step")
	_server.call("_process", 0.09)
	assert_eq(ticks_seen, [0, 1] as Array[int], "one pre_step per step, before the tick advances")


func test_command_submitted_in_pre_step_applies_in_that_step() -> void:
	_server.connect("pre_step", func() -> void: _server.call("submit", SelectHotbarCommand.new(3)))
	_server.call("_process", 0.05)
	assert_eq(_state().tick, 1)
	assert_eq(_state().players[1].hotbar_index, 3)


func test_tick_fraction() -> void:
	assert_eq(_server.call("tick_fraction"), 0.0)
	_server.call("_process", 0.025)
	assert_true(is_equal_approx(float(_server.call("tick_fraction")), 0.5), "half a step accumulated")
	_server.call("_process", 0.035)
	assert_eq(_state().tick, 1)
	assert_true(is_equal_approx(float(_server.call("tick_fraction")), 0.2), "remainder after the step")
	_server.call("_process", 10.0)
	assert_eq(_server.call("tick_fraction"), 0.0, "dropped backlog resets the fraction")


func test_facing_rule() -> void:
	assert_eq(PlayerController._facing_for(Vector2i.ZERO, Vector2i.LEFT), Vector2i.LEFT, "idle keeps facing")
	assert_eq(PlayerController._facing_for(Vector2i.UP, Vector2i.LEFT), Vector2i.UP)
	assert_eq(PlayerController._facing_for(Vector2i(1, 1), Vector2i.DOWN), Vector2i.DOWN,
			"diagonal keeps a matching facing")
	assert_eq(PlayerController._facing_for(Vector2i(1, 1), Vector2i.RIGHT), Vector2i.RIGHT)
	assert_eq(PlayerController._facing_for(Vector2i(-1, 1), Vector2i.UP), Vector2i.LEFT,
			"diagonal from an unrelated facing turns horizontal")
