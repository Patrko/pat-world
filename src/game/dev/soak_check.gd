extends Node
## Dev check (task 22): a soak run of the real game scene (main.tscn) driven only by
## input events fed to Input (Input.parse_input_event() with the first InputMap event of
## each action: held keys count as held, the way real keys and clicks reach the game). Run from the project root:
##   tools/godot.sh --headless --path . --fixed-fps 60 --quit-after 7200 \
##       res://src/game/dev/soak_check.tscn
## Starts an unsaved seed-42 game and plays IN_GAME_HOURS in-game hours: walks in a
## changing pattern (sometimes sprinting, sometimes dodging), swings at whatever is in
## front, presses E, uses the skills and hotbar keys, and now and then opens and closes
## each panel (inventory, crafting, character, quest log, map) and the pause menu.
## Counts every error and warning logged meanwhile (a Logger), prints the end state and
## exits 0 when none was logged and the game reached the target tick, 1 otherwise.
## --quit-after is only the safety net (60 frames = 20 ticks at --fixed-fps 60).

const IN_GAME_HOURS: int = 3
const SEGMENT_FRAMES: int = 45
const PANEL_EVERY_FRAMES: int = 420
const MOVES: Array[StringName] = [&"move_up", &"move_right", &"move_down", &"move_left"]
const PANELS: Array[StringName] = [&"inventory", &"crafting", &"character", &"quests", &"map"]
const SKILLS: Array[StringName] = [&"skill_1", &"skill_2"]

var _capture: LogCapture = LogCapture.new()
var _frame: int = 0
var _held: Array[StringName] = []
var _panel_index: int = 0
var _target_tick: int = 0
var _panels_opened: int = 0
var _pauses: int = 0
var _swings: int = 0
var _walked_px: float = 0.0
var _last_position: Vector2 = Vector2.INF
var _events: Dictionary[StringName, int] = {}


## Counts errors and warnings logged during the run (engine and script).
class LogCapture extends Logger:
	var _mutex: Mutex = Mutex.new()
	var errors: int = 0
	var warnings: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		if error_type == ERROR_TYPE_WARNING:
			warnings += 1
		else:
			errors += 1
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _ready() -> void:
	OS.add_logger(_capture)
	GameServer.new_game("", 42)
	GameServer.event.connect(_on_event)
	var game: Node = (load("res://main.tscn") as PackedScene).instantiate()
	get_tree().root.add_child.call_deferred(game)
	_set_current.call_deferred(game)
	_target_tick = GameServer.state.tick + IN_GAME_HOURS * ClockState.TICKS_PER_HOUR
	print("soak_check: seed 42, %d in-game hours (tick %d -> %d)" % [IN_GAME_HOURS, GameServer.state.tick,
			_target_tick])


func _set_current(game: Node) -> void:
	get_tree().current_scene = game


func _process(_delta: float) -> void:
	_frame += 1
	var state: GameState = GameServer.state
	if state == null:
		_finish("no game")
		return
	if state.tick >= _target_tick:
		_finish("")
		return
	var position: Vector2 = state.players[1].position
	if _last_position.is_finite():
		_walked_px += position.distance_to(_last_position)
	_last_position = position
	if _frame < 10:
		return
	if GameServer.paused:
		if _frame % 20 == 0:
			_tap(&"pause") # resume
		return
	if _frame % PANEL_EVERY_FRAMES == 0:
		_release_all()
		if _panel_index < PANELS.size():
			_tap(PANELS[_panel_index])
			_panels_opened += 1
		else:
			_tap(&"pause")
			_pauses += 1
		_panel_index = (_panel_index + 1) % (PANELS.size() + 1)
		return
	if _frame % PANEL_EVERY_FRAMES == 30:
		if _panel_index > 0 and _panel_index <= PANELS.size():
			_tap(PANELS[_panel_index - 1]) # the same key closes it
		return
	if _frame % SEGMENT_FRAMES == 0:
		_new_segment()
	if _frame % 9 == 0:
		_tap(&"attack")
		_swings += 1
	if _frame % 31 == 0:
		_tap(&"interact")
	if _frame % 157 == 0:
		_tap(SKILLS[_div(_frame, 157) % SKILLS.size()])
	if _frame % 211 == 0:
		_tap(StringName("hotbar_%d" % (1 + _div(_frame, 211) % 8)))


## Releases the held keys and holds a new direction (one or two keys, sometimes sprint).
func _new_segment() -> void:
	_release_all()
	var segment: int = _div(_frame, SEGMENT_FRAMES)
	var first: StringName = MOVES[segment % MOVES.size()]
	_hold(first)
	if segment % 3 == 1:
		_hold(MOVES[(segment + 1) % MOVES.size()])
	if segment % 5 == 2:
		_hold(&"sprint_dodge")
	elif segment % 7 == 3:
		_tap(&"sprint_dodge") # a dodge


@warning_ignore("integer_division")
static func _div(a: int, b: int) -> int:
	return a / b


func _hold(action: StringName) -> void:
	if _push(action, true):
		_held.append(action)


func _release_all() -> void:
	for action: StringName in _held:
		_push(action, false)
	_held.clear()


func _tap(action: StringName) -> void:
	if _push(action, true):
		_push(action, false)


## Pushes the first InputMap event of `action`, pressed or released. False when the
## action does not exist or has no event.
func _push(action: StringName, pressed: bool) -> bool:
	if not InputMap.has_action(action) or InputMap.action_get_events(action).is_empty():
		return false
	var event: InputEvent = InputMap.action_get_events(action)[0].duplicate()
	if event is InputEventKey:
		(event as InputEventKey).pressed = pressed
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		button.pressed = pressed
		var center: Vector2 = get_viewport().get_visible_rect().size / 2.0 + Vector2(20, 0)
		button.position = center
		button.global_position = center
		button.button_mask = MouseButtonMask.MOUSE_BUTTON_MASK_LEFT if pressed else 0
	else:
		return false
	Input.parse_input_event(event)
	return true


func _on_event(e: GameEvent) -> void:
	if e.type in [&"items_gained", &"enemy_hit", &"player_hit", &"item_used", &"dodged", &"skill_used",
			&"node_hit", &"enemy_killed"]:
		_events[e.type] = _events.get(e.type, 0) + 1


func _finish(problem: String) -> void:
	set_process(false)
	_release_all()
	OS.remove_logger(_capture)
	var state: GameState = GameServer.state
	var ok: bool = problem.is_empty() and _capture.errors == 0 and _capture.warnings == 0
	if state != null:
		var p: PlayerState = state.players[1]
		print("soak_check: tick %d (day %d %02d:%02d), %d frames, player at %s hp %d/%d hunger %.0f, %d entities"
				% [state.tick, state.clock.day, state.clock.hour(), state.clock.minute(), _frame, p.position, p.hp,
				p.max_hp, p.hunger, state.entities.size()])
	print("soak_check: walked %.0f px, %d swings, %d panels opened, %d pauses, events %s" % [_walked_px, _swings,
			_panels_opened, _pauses, _events])
	print("soak_check: %d error(s), %d warning(s) logged" % [_capture.errors, _capture.warnings])
	print("soak_check: %s%s" % ["PASS" if ok else "FAIL", "" if problem.is_empty() else " (%s)" % problem])
	get_tree().quit(0 if ok else 1)
