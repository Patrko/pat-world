extends Node
## Dev scene (task 8b): the real game scene with the player walking a square, driven
## through input actions on GameServer.pre_step. It first walks (DevPaths BFS) to the
## nearest tile with free tiles 3 to its left and 3 below it, stands SETTLE_TICKS, then
## walks down, left, up, right for LEG_TICKS each (0.5 s, 2 tiles), repeated, and prints
## the scene time the square starts at. Never quits: a capture_scene target. With
## --fixed-fps 60 the timing is exact, e.g. 4 walk frames per direction:
##   tools/godot.sh --path . --fixed-fps 60 -s tools/capture_scene.gd -- \
##     --scene=res://src/game/dev/player_walk_demo.tscn --out=docs/screenshots/task8b_walk.png \
##     --delay=<start + 0.06> --frames=16 --interval=0.125
## (frames 0-3 down, 4-7 left, 8-11 up, 12-15 right).

const MAIN_SCENE: String = "res://main.tscn"
const SETTLE_TICKS: int = 10
const LEG_TICKS: int = 10
const LEGS: Array[StringName] = [&"move_down", &"move_left", &"move_up", &"move_right"]
## Free area the square needs, as offsets of its top-left and size from the start tile.
const AREA_OFFSET: Vector2i = Vector2i(-3, 0)
const AREA_SIZE: Vector2i = Vector2i(4, 4)

enum Phase { SETTLE, GO, SETTLE_THERE, SQUARE }

var _phase: Phase = Phase.SETTLE
var _ticks: int = 0
var _path: Array[Vector2i] = []
var _path_index: int = 0
var _time: float = 0.0


func _ready() -> void:
	# Connected before the game scene exists, so input is set before the controller reads it.
	GameServer.pre_step.connect(_on_pre_step)
	add_child((load(MAIN_SCENE) as PackedScene).instantiate())


func _exit_tree() -> void:
	if GameServer.pre_step.is_connected(_on_pre_step):
		GameServer.pre_step.disconnect(_on_pre_step)
	_hold(&"")


func _process(delta: float) -> void:
	_time += delta


func _on_pre_step() -> void:
	_ticks += 1
	var player: PlayerState = GameServer.state.players[1]
	match _phase:
		Phase.SETTLE:
			_hold(&"")
			if _ticks >= SETTLE_TICKS:
				var start: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(player.position))
				_path = DevPaths.plan(GameServer.state, start, _is_square_start)
				if _path.is_empty():
					printerr("walk_demo: no open area; walking from here")
				_next(Phase.GO)
		Phase.GO:
			var steer: Array = DevPaths.steer(_path, _path_index, player.position)
			var action: StringName = steer[0]
			_path_index = steer[1]
			_hold(action)
			if action == &"":
				_next(Phase.SETTLE_THERE)
		Phase.SETTLE_THERE:
			_hold(&"")
			if _ticks >= SETTLE_TICKS:
				print("walk_demo: square starts at tick %d, scene time %.3f s, at %s" % [
						GameServer.state.tick, _time, player.position])
				_next(Phase.SQUARE)
				_on_pre_step()
		Phase.SQUARE:
			@warning_ignore("integer_division")
			_hold(LEGS[((_ticks - 1) / LEG_TICKS) % LEGS.size()])


func _is_square_start(tile: Vector2i) -> bool:
	return DevPaths.is_open_area(GameServer.state, tile + AREA_OFFSET, AREA_SIZE)


func _next(phase: Phase) -> void:
	_phase = phase
	_ticks = 0


## Holds move action `action` (&"" = none), releases the others.
func _hold(action: StringName) -> void:
	for a: StringName in DevPaths.MOVE_ACTIONS:
		if a == action:
			Input.action_press(a)
		else:
			Input.action_release(a)
