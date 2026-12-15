class_name PlayerController
extends Node
## Local player input -> commands, with client-side movement prediction (SPEC 5).
## View code only: reads GameServer.state, never changes it.
##
## Movement: on GameServer.pre_step (right before every simulation step) it reads the
## move_* actions (8-way, normalized), predicts the new feet position with
## Collision.move_and_slide (the same function MoveCommand validates with) and submits
## one MoveCommand for that step. Nothing is sent while the position, facing and
## sprint flag already match the authoritative state (standing still). Sprint is sent
## only while moving, `sprint_dodge` is held and stamina > 0. Facing follows the input
## axis (on diagonals it keeps the current facing when that is one of the two pressed
## directions, else horizontal); idle keeps the last facing. While fainted, input is
## ignored and nothing is sent.
##
## Corrections: `position_corrected` and `player_respawned` for this player snap the
## prediction (and the rendered position) to the given position.
##
## Rendering: render_position() interpolates between the previous and the current
## predicted position with GameServer.tick_fraction(), rounded to whole pixels the
## same way as InterpolatedBody (floor(x + 0.5)). `facing` is the facing of that same
## step, so a view that draws it with the position turns in step with the motion.
##
## Actions (temporary wiring until the HUD / held-item tasks):
## - `interact` held: a GatherCommand on the target tile in front of the predicted
##   feet when it holds a live resource node, only when the action cooldown is over and
##   stamina suffices (so holding E repeats on the cooldown without rejections).
## - `attack`: UseItemCommand on the selected hotbar slot when its item is usable
##   (food / heal).
## - `hotbar_1`..`hotbar_8`, `hotbar_next` / `hotbar_prev` (mouse wheel):
##   SelectHotbarCommand.

const HOTBAR_ACTIONS: Array[StringName] = [
	&"hotbar_1", &"hotbar_2", &"hotbar_3", &"hotbar_4",
	&"hotbar_5", &"hotbar_6", &"hotbar_7", &"hotbar_8",
]

var player_id: int = 1
## Predicted feet position after the last step.
var predicted: Vector2 = Vector2.ZERO
## Predicted feet position before the last step (interpolation start).
var previous: Vector2 = Vector2.ZERO
## Facing sent with the last MoveCommand (or the state's when idle since load).
var facing: Vector2i = Vector2i.DOWN

## Hotbar slot selected locally (last sent / confirmed), so several wheel ticks within
## one simulation step add up.
var _hotbar_index: int = 0


func _ready() -> void:
	GameServer.pre_step.connect(_on_pre_step)
	GameServer.position_corrected.connect(_on_position_corrected)
	GameServer.player_respawned.connect(_on_player_respawned)
	GameServer.hotbar_changed.connect(_on_hotbar_changed)
	sync_from_state()


func _exit_tree() -> void:
	if GameServer.pre_step.is_connected(_on_pre_step):
		GameServer.pre_step.disconnect(_on_pre_step)
		GameServer.position_corrected.disconnect(_on_position_corrected)
		GameServer.player_respawned.disconnect(_on_player_respawned)
		GameServer.hotbar_changed.disconnect(_on_hotbar_changed)


## Resets the prediction to the authoritative player state.
func sync_from_state() -> void:
	var player: PlayerState = _player()
	if player == null:
		return
	predicted = player.position
	previous = player.position
	facing = player.facing
	_hotbar_index = player.hotbar_index


## Interpolated feet position for drawing, in whole pixels.
func render_position() -> Vector2:
	return render_position_at(GameServer.tick_fraction())


## Feet position `fraction` (0..1) of the way from `previous` to `predicted`, rounded
## like InterpolatedBody (InterpolatedBody.pixel_round: halves up on both axes).
func render_position_at(fraction: float) -> Vector2:
	return InterpolatedBody.pixel_round(InterpolatedBody.interpolate(previous, predicted, fraction))


## The tile the player would interact with from the predicted position and facing.
func target_tile() -> Vector2i:
	return WorldMap.world_to_tile(Interaction.feet_center(predicted)) + facing


func _player() -> PlayerState:
	var state: GameState = GameServer.state
	if state == null or not state.players.has(player_id):
		return null
	return state.players[player_id]


func _on_pre_step() -> void:
	var state: GameState = GameServer.state
	var player: PlayerState = _player()
	if player == null:
		return
	previous = predicted
	if player.fainted:
		return
	var dir_i: Vector2i = Vector2i(
			int(Input.is_action_pressed(&"move_right")) - int(Input.is_action_pressed(&"move_left")),
			int(Input.is_action_pressed(&"move_down")) - int(Input.is_action_pressed(&"move_up")))
	var moving: bool = dir_i != Vector2i.ZERO
	var sprint: bool = moving and Input.is_action_pressed(&"sprint_dodge") and player.stamina > 0.0
	facing = _facing_for(dir_i, facing)
	if moving:
		var motion: Vector2 = Vector2(dir_i).normalized() * MoveCommand.speed(sprint) / float(ClockState.TICKS_PER_SECOND)
		predicted = Collision.move_and_slide(state, predicted, motion, Collision.PLAYER_BOX)
	if predicted != player.position or facing != player.facing or sprint != player.is_sprinting:
		var move: MoveCommand = MoveCommand.new(predicted, facing, sprint)
		move.player_id = player_id
		GameServer.submit(move)
	if Input.is_action_pressed(&"interact"):
		_try_gather(state, player)


## Submits a GatherCommand for the target tile when the server would accept it (checked
## against the state the step will see after this tick's MoveCommand).
func _try_gather(state: GameState, player: PlayerState) -> void:
	var tile: Vector2i = target_tile()
	var target: Dictionary = Interaction.contents(state, tile)
	if target["kind"] != Interaction.KIND_NODE:
		return
	if player.hp <= 0 or player.action_cooldown_ticks > 0 or player.stamina < Gathering.STAMINA_COST:
		return
	if not Gathering.in_reach(predicted, tile):
		return
	var gather: GatherCommand = GatherCommand.new(tile)
	gather.player_id = player_id
	GameServer.submit(gather)


func _unhandled_input(event: InputEvent) -> void:
	var player: PlayerState = _player()
	if player == null or player.fainted:
		return
	for i: int in HOTBAR_ACTIONS.size():
		if event.is_action_pressed(HOTBAR_ACTIONS[i]):
			_select_hotbar(i)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"hotbar_next"):
		_select_hotbar((_hotbar_index + 1) % Inventory.HOTBAR_SIZE)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"hotbar_prev"):
		_select_hotbar((_hotbar_index + Inventory.HOTBAR_SIZE - 1) % Inventory.HOTBAR_SIZE)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"attack"):
		_use_held_item(player)
		get_viewport().set_input_as_handled()


func _select_hotbar(index: int) -> void:
	_hotbar_index = index
	var cmd: SelectHotbarCommand = SelectHotbarCommand.new(index)
	cmd.player_id = player_id
	GameServer.submit(cmd)


func _use_held_item(player: PlayerState) -> void:
	var stack: ItemStack = player.inventory.get_slot(_hotbar_index)
	if stack == null:
		return
	var def: ItemDef = ContentDB.item(stack.item_id)
	if def == null or not def.is_usable():
		return
	var cmd: UseItemCommand = UseItemCommand.new(_hotbar_index)
	cmd.player_id = player_id
	GameServer.submit(cmd)


func _on_position_corrected(p_player_id: int, position: Vector2) -> void:
	if p_player_id == player_id:
		_snap(position)


func _on_player_respawned(p_player_id: int, position: Vector2) -> void:
	if p_player_id == player_id:
		_snap(position)


func _on_hotbar_changed(p_player_id: int, index: int) -> void:
	if p_player_id == player_id:
		_hotbar_index = index


func _snap(position: Vector2) -> void:
	predicted = position
	previous = position


## Facing for input direction `dir` (components -1..1) given the current facing.
static func _facing_for(dir: Vector2i, current: Vector2i) -> Vector2i:
	if dir == Vector2i.ZERO:
		return current
	if dir.x != 0 and dir.y != 0:
		if current == Vector2i(dir.x, 0) or current == Vector2i(0, dir.y):
			return current
		return Vector2i(dir.x, 0)
	return dir
