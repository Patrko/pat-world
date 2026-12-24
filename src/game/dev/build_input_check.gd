extends "res://src/game/dev/build_stage.gd"
## Dev check (SPEC 11.5): building in the real game, driven only by input the way it reaches
## a player: keys and mouse pushed into the viewport. Run from the project root:
##   tools/godot.sh --headless --path . res://src/game/dev/build_input_check.tscn
## 1 B opens the build menu, E and Q switch tabs, an arrow and the mouse move the choice;
## 2 Enter (later: a click) chooses it: the menu closes, build mode runs, the controller's actions are off;
## 3 the button held and moved places a line, a wall per tile, and takes the bricks;
## 4 the wheel goes to the next piece, B back to the menu, Esc, a right click and a number leave;
## 5 the hammer mends a damaged wall, then takes it away and gives it back;
## 6 at a camera zoom of 2 the ghost is still under the mouse.
## Prints one line per check; exit code 0 when all pass, 1 otherwise.

const SETTLE_TICKS: int = 4
const WALL: StringName = &"brick_wall"

var _failures: int = 0
var _mouse: Vector2 = Vector2.ZERO


func _ready() -> void:
	stand = Vector2i(14, 13)
	super()
	if _main != null:
		_run()


func _process(_delta: float) -> void:
	pass


func _run() -> void:
	var state: GameState = GameServer.state
	var player: PlayerState = state.players[1]
	var panels: PanelManager = _main.get("panels") as PanelManager
	var controller: PlayerController = _main.get("controller") as PlayerController
	var mode: BuildMode = _main.get("build_mode") as BuildMode
	var feet: Vector2i = _origin + stand
	for y: int in range(-3, 4):
		for x: int in range(-6, 7):
			if not state.world.node_id_at(feet + Vector2i(x, y)).is_empty():
				state.world.remove_node(feet + Vector2i(x, y))
	state.world.put_structure(feet + Vector2i(3, -1), WorldState.make_structure_entry(&"workbench"))
	await _ticks(SETTLE_TICKS)

	# 1: the menu.
	var menu: BuildMenuPanel = panels.build_panel
	_key(KEY_B)
	await _frames(2)
	_check(panels.open_panel() == PanelRules.BUILD, "B opens the build menu")
	_check(controller.actions_blocked, "actions are off while it is open")
	var first: StringName = menu.model.tab
	_key(KEY_E)
	await _frames(1)
	_check(menu.model.tab != first, "E goes to the next tab")
	_key(KEY_Q)
	await _frames(1)
	_check(menu.model.tab == first, "Q goes back")
	var before: StringName = menu.selected()
	_key(KEY_RIGHT)
	await _frames(1)
	_check(menu.selected() != before, "an arrow moves the choice")
	var cell: BuildCell = _cell_of(menu, WALL)
	if cell != null:
		_motion(cell.get_global_rect().get_center().floor(), 0)
		await _frames(1)
	_check(menu.selected() == WALL, "the mouse picks the brick wall")

	# 2: build mode.
	_key(KEY_ENTER)
	await _frames(2)
	_check(panels.open_panel() == PanelRules.NONE and mode.is_active() and mode.piece == WALL, "Enter starts building it")
	_check(controller.actions_blocked, "attacking is off while building")

	# 3: a line of five south of the player.
	var bricks: int = player.inventory.count_of(&"brick")
	var from: Vector2i = feet + Vector2i(-2, 1)
	_motion(_screen(from), 0)
	await _frames(2)
	_check(mode.tile == from and mode.reason.is_empty() and mode.ghost.visible, "the ghost is under the mouse")
	_button(_screen(from), MOUSE_BUTTON_LEFT, true)
	await _frames(1)
	for x: int in range(1, 5):
		_motion(_screen(from + Vector2i(x, 0)), MOUSE_BUTTON_MASK_LEFT)
		await _frames(1)
	await _ticks(SETTLE_TICKS)
	_button(_screen(from + Vector2i(4, 0)), MOUSE_BUTTON_LEFT, false)
	var placed: int = 0
	for x: int in 5:
		placed += 1 if state.world.structure_id_at(from + Vector2i(x, 0)) == WALL else 0
	_check(placed == 5, "holding and moving places a line (%d of 5)" % placed)
	_check(player.inventory.count_of(&"brick") == bricks - 10, "each wall took its two bricks")
	_check(mode.pending.size() == 0, "nothing is left waiting")
	await _frames(1)
	_check(mode.reason == "structure in the way", "the ghost says why not on a wall")

	# 4: other pieces and ways out.
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await _frames(1)
	_check(mode.is_active() and mode.piece != WALL, "the wheel goes to the next piece")
	var next: StringName = mode.piece
	_key(KEY_B)
	await _frames(2)
	_check(panels.open_panel() == PanelRules.BUILD and menu.selected() == next, "B opens the menu with that piece")
	cell = _cell_of(menu, next)
	if cell != null:
		_click(cell.get_global_rect().get_center().floor(), MOUSE_BUTTON_LEFT)
	await _frames(2)
	_check(mode.is_active() and mode.piece == next and not mode.is_holding(), "a click on a piece starts building it")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not mode.is_active() and not mode.ghost.visible and not (_main.get("pause_menu") as PauseMenu).is_open(),
			"Esc ends building and opens nothing")
	mode.start(WALL)
	await _frames(1)
	_button(_screen(from), MOUSE_BUTTON_RIGHT, true)
	await _frames(2)
	_check(not mode.is_active() and controller.actions_blocked, "a right click ends it; the button does nothing else")
	_button(_screen(from), MOUSE_BUTTON_RIGHT, false)
	await _frames(2)
	_check(not controller.actions_blocked, "the hands are free again")

	mode.start(WALL)
	_key(KEY_3)
	await _frames(2)
	_check(not mode.is_active() and controller.hotbar_index() == 2, "a number key ends it and takes that slot in hand")
	_key(KEY_1)
	await _ticks(SETTLE_TICKS)

	# 5: the hammer on the wall in front of the player.
	var front: Vector2i = feet + Vector2i(0, 1)
	var most: int = Structures.max_hp_of(state.world, front)
	state.world.structures[front][WorldState.KEY_HP] = 1
	var bars: StructureBars = (_main.get("structure_feedback") as StructureFeedback).bars
	bars.rebuild(state.world)
	await _frames(2)
	_check(bars.tiles_shown(state.world, true, Rect2(-1e6, -1e6, 2e6, 2e6)) == ([front] as Array[Vector2i]),
			"a damaged wall has a bar while the hammer is held")
	_motion(_screen(front), 0)
	for i: int in 40:
		if not Structures.is_damaged(state.world, front):
			break
		await _hammer(front)
	_check(Structures.hp_of(state.world, front) == most, "the hammer mends the wall")
	var owned: int = player.inventory.count_of(WALL)
	await _hammer(front)
	_check(state.world.structure_id_at(front).is_empty() and player.inventory.count_of(WALL) == owned + 1,
			"and takes it away: back in the bag")

	# 6: close up.
	(_main.get("camera") as Camera2D).zoom = Vector2.ONE * 2.0
	mode.start(WALL)
	await _frames(3)
	_motion(_screen(front), 0)
	await _frames(2)
	_check(mode.tile == front and mode.reason.is_empty(), "at zoom 2 the ghost is under the mouse")
	_click(_screen(front), MOUSE_BUTTON_LEFT)
	await _ticks(SETTLE_TICKS)
	_check(state.world.structure_id_at(front) == WALL and player.inventory.count_of(WALL) == owned,
			"a click places the finished wall from the bag")
	print("build_input_check: %s (%d failed)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


## One swing of the hammer at `tile`, and the wait for the next.
func _hammer(tile: Vector2i) -> void:
	_button(_screen(tile), MOUSE_BUTTON_LEFT, true)
	await _ticks(2)
	_button(_screen(tile), MOUSE_BUTTON_LEFT, false)
	await _ticks(Gathering.COOLDOWN_TICKS + 1)


static func _cell_of(menu: BuildMenuPanel, id: StringName) -> BuildCell:
	for node: Node in menu.find_children("*", "", true, false):
		var cell: BuildCell = node as BuildCell
		if cell != null and cell.is_visible_in_tree() and cell.structure_id == id:
			return cell
	return null


## Screen point of the middle of `tile`.
func _screen(tile: Vector2i) -> Vector2:
	return (get_viewport().get_canvas_transform() * WorldState.tile_center(tile)).round()


func _check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _click(at: Vector2, button: MouseButton) -> void:
	_motion(at, 0)
	_button(at, button, true)
	_button(at, button, false)


func _motion(at: Vector2, mask: int) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.button_mask = mask
	event.relative = at - _mouse
	_mouse = at
	get_viewport().push_input(event, true)


## The event, and the held state the controller polls.
func _button(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var action: StringName = &"attack" if button == MOUSE_BUTTON_LEFT else &"secondary"
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = button
	event.pressed = pressed
	if pressed:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	get_viewport().push_input(event, true)


func _wheel(button: MouseButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = get_viewport().get_visible_rect().size / 2.0
		event.global_position = event.position
		event.button_index = button
		event.pressed = pressed
		get_viewport().push_input(event, true)


func _key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		get_viewport().push_input(event, true)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _ticks(count: int) -> void:
	var target: int = GameServer.state.tick + count
	while GameServer.state.tick < target:
		await get_tree().process_frame
