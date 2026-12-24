class_name BuildMode
extends Node
## Build mode (SPEC 11.5): after a piece is chosen in the build menu its ghost follows the
## mouse on the grid, green where it fits and red where not, with the price or the reason at
## the pointer. The main scene adds it as the last node with input, so while it runs it sees
## every key first, and calls update_view() once a frame after the camera moved.
##
## - `attack` places; held and moved it draws a line, one try per tile, PER_TICK pieces a
##   tick (BuildModeRules). The tile under the pointer is tried again while the button is
##   down, so holding it and walking up to a spot builds there.
## - `secondary` or `pause` (right click, Esc) leaves. So do the hotbar keys (which still
##   select their slot), fainting and sleeping.
## - `skill_1` / `interact` and the wheel go to the piece before / after in its tab.
## - `build_menu` leaves and asks for the menu (menu_wanted).
## - While a panel or the pause menu is open (`is_covered`) it waits, unseen.
##
## Walking goes on; the main scene blocks the controller's other actions while
## blocks_actions(): also after leaving, until the mouse buttons are up again, so the click
## that left does not swing an axe or raise a shield.
##
## The commands go out in GameServer.pre_step, after the controller's move of that tick. In
## co-op the host answers later: what is on its way is drawn as a ghost and not sent twice.
## View only: reads the state and submits BuildCommands.

## Started, left, or free of its last mouse button: the main scene blocks actions again.
signal changed
## The player wants the build menu, with `piece` picked.
signal menu_wanted

const STEPS: Dictionary[StringName, int] = {
	&"skill_1": -1, &"interact": 1, &"hotbar_prev": -1, &"hotbar_next": 1,
}
const REFUSED_SECONDS: float = 1.5
## Roofs stay visible this much over the player's head while he builds roofs.
const ROOF_ALPHA: float = 0.45
const PENDING_ALPHA: float = 0.55

var player_id: int = GameServer.local_player_id
## The piece being built (&"" = build mode is off).
var piece: StringName = &""
## () -> bool: a panel or the pause menu is over the game.
var is_covered: Callable = Callable()
var controller: PlayerController = null
var world_view: WorldView = null
var ghost: PlacementGhost = null
var screen: BuildHud = null
## The tile under the pointer and why the piece does not fit there ("" = it does).
var tile: Vector2i = Vector2i.ZERO
var reason: String = ""
var pending: BuildModeRules.Pending = BuildModeRules.Pending.new()

var _holding: bool = false
var _waits_for_release: bool = false
## Tiles of the running line still to try, and all it had.
var _queue: Array[Vector2i] = []
var _tried: Dictionary[Vector2i, bool] = {}
var _line_end: Vector2i = Vector2i.ZERO
var _pointer: Vector2 = Vector2.ZERO
var _pointer_known: bool = false
var _pointer_staged: bool = false
## The last refusal of the host, shown for a moment.
var _refused: String = ""
var _refused_left: float = 0.0
var _pending_ghosts: Array[PlacementGhost] = []


func _init() -> void:
	name = "BuildMode"
	ghost = PlacementGhost.new()
	screen = BuildHud.new()
	add_child(screen)


## Puts the ghost into `p_world_view`, over everything that stands there.
func setup(p_world_view: WorldView, p_controller: PlayerController) -> void:
	world_view = p_world_view
	controller = p_controller
	player_id = p_controller.player_id
	world_view.add_child(ghost)


func _ready() -> void:
	GameServer.pre_step.connect(_on_pre_step)
	GameServer.event.connect(_on_event)
	GameServer.command_rejected.connect(_on_command_rejected)


func _exit_tree() -> void:
	if GameServer.pre_step.is_connected(_on_pre_step):
		GameServer.pre_step.disconnect(_on_pre_step)
		GameServer.event.disconnect(_on_event)
		GameServer.command_rejected.disconnect(_on_command_rejected)


func is_active() -> bool:
	return not piece.is_empty()


## True while the controller must not attack, use, block or throw.
func blocks_actions() -> bool:
	return is_active() or _waits_for_release


## Starts building `id` (or goes on with another piece).
func start(id: StringName) -> void:
	if ContentDB.structure(id) == null:
		return
	piece = id
	_end_line()
	_refused = ""
	changed.emit()


func leave() -> void:
	if not is_active():
		return
	piece = &""
	_end_line()
	_waits_for_release = true
	_hide()
	changed.emit()


## The piece `by` steps further in its tab.
func step_piece(by: int) -> void:
	start(BuildMenuModel.neighbour(piece, by))


## Fixes the pointer at `point` (screen pixels), for scripts and captures.
func stage_pointer(point: Vector2) -> void:
	_pointer = point
	_pointer_known = true
	_pointer_staged = true


## GameServer.state is another object now (a co-op resync).
func resync() -> void:
	pending.clear()


## Presses or lets go of the building button (input events, scripts).
func hold(is_down: bool) -> void:
	if is_down and is_active():
		_holding = true
		_queue.clear()
		_tried.clear()
		_line_end = pointer_tile()
		_queue.append(_line_end)
	elif not is_down:
		_holding = false


func is_holding() -> bool:
	return _holding


## The tile under the pointer.
func pointer_tile() -> Vector2i:
	if not is_inside_tree():
		return tile
	var viewport: Viewport = get_viewport()
	var at: Vector2 = _pointer if _pointer_known else viewport.get_mouse_position()
	return WorldMap.world_to_tile(viewport.get_canvas_transform().affine_inverse() * at)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_end_line()
	elif what == NOTIFICATION_PREDELETE and is_instance_valid(ghost) and ghost.get_parent() == null:
		ghost.free()


func _input(event: InputEvent) -> void:
	var mouse: InputEventMouse = event as InputEventMouse
	if mouse != null and not _pointer_staged:
		_pointer = mouse.position
		_pointer_known = true
	if not is_active() or _covered():
		return
	if handle_input(event):
		get_viewport().set_input_as_handled()


## One input event while the mode runs; true when it is used up.
func handle_input(event: InputEvent) -> bool:
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"secondary"):
		leave()
		return true
	if event.is_action_pressed(&"build_menu"):
		leave()
		menu_wanted.emit()
		return true
	if event.is_action(&"attack"):
		if event.is_action_pressed(&"attack"):
			hold(true)
		elif event.is_action_released(&"attack"):
			hold(false)
		return true
	for action: StringName in STEPS:
		if event.is_action(action):
			if event.is_action_pressed(action):
				step_piece(STEPS[action])
			return true
	for action: StringName in PlayerController.HOTBAR_ACTIONS:
		if event.is_action_pressed(action):
			leave()
			return false
	return false


func _covered() -> bool:
	return is_covered.is_valid() and bool(is_covered.call())


func _process(_delta: float) -> void:
	if _waits_for_release and not Input.is_action_pressed(&"attack") and not Input.is_action_pressed(&"secondary"):
		_waits_for_release = false
		changed.emit()


## One frame: line, ghost, label and bar.
func update_view(state: GameState, delta: float) -> void:
	_refused_left = maxf(_refused_left - delta, 0.0)
	var player: PlayerState = null if state == null else state.players.get(player_id, null)
	if is_active() and (player == null or player.fainted or player.hp <= 0 or player.sleeping):
		leave()
	var is_shown: bool = is_active() and not _covered()
	if world_view != null and world_view.roofs != null:
		var is_roof: bool = is_shown and ContentDB.structure(piece).is_roof()
		world_view.roofs.least_alpha = ROOF_ALPHA if is_roof else 0.0
	if not is_shown:
		_holding = false
		_hide()
		return
	tile = pointer_tile()
	if _holding and tile != _line_end:
		for at: Vector2i in BuildModeRules.line(_line_end, tile):
			if not _tried.has(at) and at not in _queue:
				_queue.append(at)
		_line_end = tile
	reason = BuildModeRules.check(state, player_id, piece, tile, controller.predicted, pending)
	var is_sent: bool = pending.has(tile)
	ghost.show_piece(state.world, piece, tile, reason.is_empty() or is_sent)
	ghost.visible = ghost.visible and not is_sent
	_show_pending(state.world)
	var entry: BuildMenu.Entry = BuildMenu.entry_for(state, player, ContentDB.structure(piece))
	screen.show_bar(piece, BuildMenuModel.pieces_left(entry, player.inventory) - pending.count_of(piece))
	var shown: String = "" if is_sent else reason
	if shown.is_empty() and _refused_left > 0.0:
		shown = _refused
	screen.show_label(_pointer_px(), BuildTexts.reason_text(shown), price_of(entry, shown, player.inventory))
	screen.visible = true


func _pointer_px() -> Vector2i:
	var at: Vector2 = _pointer if _pointer_known or not is_inside_tree() else get_viewport().get_mouse_position()
	return Vector2i(at.round())


## The price beside the pointer: the finished piece he carries, else the materials. Nothing
## when the tile is wrong: then only the reason counts.
static func price_of(entry: BuildMenu.Entry, p_reason: String, inventory: Inventory) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not p_reason.is_empty() and not BuildModeRules.is_price_reason(p_reason):
		return out
	if entry.owned > 0:
		out.append({"icon": ItemInfo.icon_of(entry.item_id), "need": 1, "missing": false})
		return out
	for cost: Dictionary in BuildMenuModel.costs_of(entry, inventory):
		out.append({"icon": cost["icon"], "need": cost["need"], "missing": cost["missing"]})
	return out


func _hide() -> void:
	ghost.visible = false
	screen.visible = false
	for sent: PlacementGhost in _pending_ghosts:
		sent.visible = false


## Faint ghosts on the tiles the host has not answered yet.
func _show_pending(world: WorldState) -> void:
	var tiles: Array[Vector2i] = pending.tiles()
	while _pending_ghosts.size() < tiles.size():
		var sent: PlacementGhost = PlacementGhost.new()
		sent.modulate.a = PENDING_ALPHA
		world_view.add_child(sent)
		_pending_ghosts.append(sent)
	for i: int in _pending_ghosts.size():
		if i < tiles.size():
			_pending_ghosts[i].show_piece(world, pending.id_on(tiles[i]), tiles[i], true)
		else:
			_pending_ghosts[i].visible = false


func _end_line() -> void:
	_holding = false
	_queue.clear()
	_tried.clear()


## This tick's pieces.
func _on_pre_step() -> void:
	pending.tick()
	var state: GameState = GameServer.state
	if not is_active() or state == null or _covered():
		return
	for cmd: BuildCommand in commands(state, controller.predicted):
		GameServer.submit(cmd)


## The commands for one tick with the player's feet at `position`: the tiles of the line in
## order, then the one under the pointer while the button is down. What does not fit is
## passed over; without materials the rest of the line is dropped.
func commands(state: GameState, position: Vector2) -> Array[BuildCommand]:
	var out: Array[BuildCommand] = []
	while not _queue.is_empty() and out.size() < BuildModeRules.PER_TICK:
		var next: Vector2i = _queue.pop_front()
		_tried[next] = true
		var why: String = _try(state, next, position, out)
		if BuildModeRules.is_price_reason(why):
			_queue.clear()
	if _holding and _queue.is_empty() and out.size() < BuildModeRules.PER_TICK:
		_try(state, _line_end, position, out)
	return out


func _try(state: GameState, at: Vector2i, position: Vector2, out: Array[BuildCommand]) -> String:
	var why: String = BuildModeRules.check(state, player_id, piece, at, position, pending)
	if why.is_empty():
		var cmd: BuildCommand = BuildCommand.new(piece, at)
		cmd.player_id = player_id
		out.append(cmd)
		pending.add(at, piece)
	return why


func _on_event(e: GameEvent) -> void:
	if e.type != &"structure_placed" or e.player_id != player_id:
		return
	var at: Variant = e.data.get("tile")
	if at is Vector2i:
		pending.placed(at)


func _on_command_rejected(who: int, command: StringName, why: String) -> void:
	if who != player_id or command != BuildCommand.TYPE:
		return
	pending.refused()
	_refused = why
	_refused_left = REFUSED_SECONDS
