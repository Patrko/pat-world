class_name PlayerController
extends Node
## Local player input -> commands, with client-side movement prediction (SPEC 5).
## View code only: reads GameServer.state, never changes it.
##
## Every GameServer.pre_step (right before each simulation step) it reads this tick's
## input (TickInput: keys held, presses since the last step, the aim point) and
## step_input() decides the commands for that step and the predicted feet position;
## they are submitted in order: movement first (MoveCommand / DodgeCommand; none on a
## dash-skill tick), then the skill, block, click and interact commands, so those
## validate against the position after this tick's move (a dodge or dash moves later,
## in MotionSystem: they see the position before it). Only commands that will validate are sent
## (CombatInput mirrors the cooldown / stamina / ammo checks, with the stamina the
## earlier commands of the tick leave), so holding a key never spams rejections.
##
## Movement prediction (contract of Motion, task 16), with `player` the authoritative
## PlayerState at pre_step:
## 1. player.forced_ticks_left > 0 (dodge, lunge or knockback running):
##    predicted = Motion.step_forced(state, player); no MoveCommand.
## 2. a dodge this tick: DodgeCommand(direction) instead of the MoveCommand,
##    predicted = Motion.predict_dodge(state, player, direction); later ticks: rule 1.
##    A dash skill (lunge) is the same: no MoveCommand, predicted = its first dash step
##    from player.position.
##    A grapple hook pulls from the walked position on: MoveCommand, then predicted = its
##    first step (Grapple.plan); later ticks: rule 1.
## 3. otherwise walk: move_* input (8-way, normalized) with Collision.move_and_slide at
##    MoveCommand.speed(sprint, blocking), blocking = Combat.is_blocking(player) (while
##    a hotbar change is still queued: the raised flag alone, the slower speed is always
##    accepted); no sprint while blocking. One MoveCommand, unless position, facing and
##    sprint flag already match the state (standing still).
## Facing follows the move input (on diagonals it keeps the current facing when that is
## one of the two pressed directions, else horizontal; idle keeps it); on a tick that
## sends an attack or skill and for SWING_FACING_TICKS after it, the aim drives it
## (CombatInput.aim_facing: the cardinal nearest the aim, what the server sets). While
## forced motion runs it is the state's. While fainted nothing is read or sent.
##
## Sprint / dodge (`sprint_dodge`, Shift): SprintDodgeInput: holding sprints from the
## 5th tick seen held (0.20-0.25 s after the press; a tap never sprints or spends sprint
## stamina); a tap (seen held at most 4 ticks, < 0.2 s) dodges on release along the
## move input. Sprint needs move input and stamina > 0. With set_sprint_toggle(true) a hold
## starts a sprint that goes on by itself (SprintDodgeInput.toggle).
##
## Actions:
## - `attack` (left click / Space), on press: CombatInput.click_command on the tile in
##   front (HeldItemActions.command_for: harvest, eat, gather, farm, place, remove, else
##   AttackCommand along the aim); attacks and gathering repeat while held, on their
##   cooldown. A placement is sent only while the placement ghost is valid
##   (CombatInput.can_place; the ghost is BuildPreview's, on target_tile()). The aim: from the predicted body centre (Interaction.feet_center) to the
##   mouse in world coordinates (the canvas transform), or `aim_override` for scripts.
## - `interact` (E): CombatInput.interact_command on the tile in front (door/chest/bed,
##   harvest, gather) on press; gathering repeats while held.
## - `secondary` (right click) held with a shield (Combat.active_shield):
##   SetBlockCommand(true); released or no shield: SetBlockCommand(false); sent only
##   when it differs from the state.
## - `skill_1` / `skill_2` (Q / R), on press: UseSkillCommand(slot, aim) when the slot's
##   skill is usable (CombatInput.usable_skill).
## Only one command using the action cooldown is sent per tick (click before interact),
## and click / interact / skills wait a tick while a hotbar selection is still queued
## (their checks read the held item from the state).
## - `hotbar_1`..`hotbar_8`, `hotbar_next` / `hotbar_prev` (mouse wheel):
##   SelectHotbarCommand at once.
## Presses are seen both as input events (latched until the next step, so a click or tap
## between two steps is not lost) and as held-state edges (scripted Input.action_press
## sends no events).
##
## Co-op client (GameServer.ROLE_CLIENT, `remote`): the state is behind by the time the
## network takes, so rules 1 and 2 do not apply. Walking goes on from the predicted position
## whatever the state does; a dodge or dash is sent next to the MoveCommand and shows when the
## host's frame brings it. After each step GameServer has the predicted position, and
## prediction_corrected moves it when the host decided otherwise: `correction` keeps the drawn
## player where it was and fades out in a moment (CORRECTION_SECONDS), or is dropped when the
## jump is big. Because an answer takes several ticks, the client also keeps what it sent in
## mind: the action cooldown (_action_wait), the raised shield (_block_sent) and the hotbar
## slot; a click while the slot is not confirmed yet waits for it.
##
## Corrections: `position_corrected` and `player_respawned` for this player snap the
## prediction (and the rendered position) to the given position.
##
## Rendering: render_position() interpolates between the previous and the current
## predicted position with GameServer.input_fraction(), rounded to whole pixels the
## same way as InterpolatedBody (floor(x + 0.5)). `facing` is the facing of that same
## step, so a view that draws it with the position turns in step with the motion.

const HOTBAR_ACTIONS: Array[StringName] = [
	&"hotbar_1", &"hotbar_2", &"hotbar_3", &"hotbar_4",
	&"hotbar_5", &"hotbar_6", &"hotbar_7", &"hotbar_8",
]
const SKILL_ACTIONS: Array[StringName] = [&"skill_1", &"skill_2"]
## Ticks the aim keeps driving the facing after an attack or skill: the drawn swing
## (PlayerView.ATTACK_SECONDS).
const SWING_FACING_TICKS: int = 6
## Co-op client: time constant of the fading `correction`, and the ticks after which an
## unconfirmed hotbar slot or shield is taken from the state / sent again.
const CORRECTION_SECONDS: float = 0.08
const CONFIRM_TICKS: int = 30


## One tick of input, as read at pre_step (tests build it by hand).
class TickInput:
	extends RefCounted
	## move_* keys, components -1..1.
	var move_dir: Vector2i = Vector2i.ZERO
	## Sprint/dodge key held now or pressed since the last tick.
	var shift_down: bool = false
	var attack_down: bool = false
	## Pressed since the last tick (event or edge).
	var attack_pressed: bool = false
	var interact_down: bool = false
	var interact_pressed: bool = false
	var block_down: bool = false
	## Per skill slot: pressed since the last tick.
	var skill_pressed: Array[bool] = [false, false]
	## World point aimed at (mouse), valid when has_aim.
	var aim_point: Vector2 = Vector2.ZERO
	var has_aim: bool = false


var player_id: int = GameServer.local_player_id
## Co-op client (class comment).
var remote: bool = false
## Drawn position - predicted position while an error is smoothed (co-op client).
var correction: Vector2 = Vector2.ZERO
## Predicted feet position after the last step.
var predicted: Vector2 = Vector2.ZERO
## Predicted feet position before the last step (interpolation start).
var previous: Vector2 = Vector2.ZERO
## Facing sent with the last MoveCommand (or the state's when idle since load).
var facing: Vector2i = Vector2i.DOWN
## Aim of the last step (normalized; zero = none).
var aim: Vector2 = Vector2.ZERO
## Dev scripts: aim at `aim_override` (world point) instead of the mouse.
var aim_override_enabled: bool = false
var aim_override: Vector2 = Vector2.ZERO
## Set while a UI panel is open (PanelManager.panel_changed): attack, interact, block
## and skill input is ignored (the mouse works the panel); movement, sprint/dodge and
## the hotbar keys still work. The panel's full-screen catcher takes the wheel.
var actions_blocked: bool = false

## Hotbar slot selected locally (last sent / confirmed), so several wheel ticks within
## one simulation step add up.
var _hotbar_index: int = 0
var _shift: SprintDodgeInput = SprintDodgeInput.new()
## Input-event latches: pressed since the last pre_step.
var _shift_latch: bool = false
var _attack_latch: bool = false
var _interact_latch: bool = false
var _skill_latch: Array[bool] = [false, false]
## Held state at the last pre_step (press edges for scripted input).
var _attack_was_down: bool = false
var _interact_was_down: bool = false
var _skill_was_down: Array[bool] = [false, false]
## The last click / interact command repeats while its key is held.
var _click_repeats: bool = false
var _interact_repeats: bool = false
var _aim_facing_left: int = 0
## Co-op client: ticks until the action cooldown is over by the own count; the last sent
## shield state and hotbar slot and how long to wait for their confirmation.
var _action_wait: int = 0
var _block_sent: bool = false
var _block_wait: int = 0
var _hotbar_wait: int = 0


func _ready() -> void:
	remote = GameServer.role == GameServer.ROLE_CLIENT
	GameServer.prediction_corrected.connect(_on_prediction_corrected)
	GameServer.pre_step.connect(_on_pre_step)
	GameServer.position_corrected.connect(_on_position_corrected)
	GameServer.player_respawned.connect(_on_player_respawned)
	GameServer.hotbar_changed.connect(_on_hotbar_changed)
	GameServer.event.connect(_on_event)
	sync_from_state()


func _exit_tree() -> void:
	if GameServer.pre_step.is_connected(_on_pre_step):
		GameServer.pre_step.disconnect(_on_pre_step)
		GameServer.position_corrected.disconnect(_on_position_corrected)
		GameServer.player_respawned.disconnect(_on_player_respawned)
		GameServer.hotbar_changed.disconnect(_on_hotbar_changed)
		GameServer.event.disconnect(_on_event)
		GameServer.prediction_corrected.disconnect(_on_prediction_corrected)


func _process(delta: float) -> void:
	if correction != Vector2.ZERO:
		correction *= exp(-delta / CORRECTION_SECONDS)
		if correction.length_squared() < 0.01:
			correction = Vector2.ZERO


## Resets the prediction to the authoritative player state.
func sync_from_state() -> void:
	var player: PlayerState = _player()
	if player == null:
		return
	predicted = GameServer.predicted_position() if remote else player.position
	previous = predicted
	correction = Vector2.ZERO
	facing = player.facing
	_hotbar_index = player.hotbar_index


## Interpolated feet position for drawing, in whole pixels.
func render_position() -> Vector2:
	return render_position_at(GameServer.input_fraction())


## Feet position `fraction` (0..1) of the way from `previous` to `predicted`, rounded
## like InterpolatedBody (InterpolatedBody.pixel_round: halves up on both axes).
func render_position_at(fraction: float) -> Vector2:
	return InterpolatedBody.pixel_round(InterpolatedBody.interpolate(previous, predicted, fraction) + correction)


## The tile the player would interact with from the predicted position and facing.
func target_tile() -> Vector2i:
	return CombatInput.tile_in_front(predicted, facing)


## The "Sprint" setting: hold the key (false) or toggle (true).
func set_sprint_toggle(on: bool) -> void:
	_shift.toggle = on


## Hotbar slot selected locally (may be ahead of the state by one queued command).
func hotbar_index() -> int:
	return _hotbar_index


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
	var input: TickInput = _read_input()
	if remote:
		_wait_for_answers(player)
	for cmd: Command in step_input(state, player, input):
		GameServer.submit(cmd)
	if remote:
		predicted = GameServer.predicted_position()


## Co-op client: counts down what was sent and is not confirmed yet (class comment).
func _wait_for_answers(player: PlayerState) -> void:
	_action_wait = maxi(_action_wait - 1, 0)
	_block_wait = maxi(_block_wait - 1, 0)
	_hotbar_wait = maxi(_hotbar_wait - 1, 0)
	if _block_wait == 0:
		_block_sent = player.blocking
	if _hotbar_wait == 0:
		_hotbar_index = player.hotbar_index


## This tick's input from the Input singleton and the event latches (cleared here).
func _read_input() -> TickInput:
	var input: TickInput = TickInput.new()
	input.move_dir = Vector2i(
			int(Input.is_action_pressed(&"move_right")) - int(Input.is_action_pressed(&"move_left")),
			int(Input.is_action_pressed(&"move_down")) - int(Input.is_action_pressed(&"move_up")))
	input.shift_down = Input.is_action_pressed(&"sprint_dodge") or _shift_latch
	input.attack_down = Input.is_action_pressed(&"attack")
	input.attack_pressed = _attack_latch or (input.attack_down and not _attack_was_down)
	input.interact_down = Input.is_action_pressed(&"interact")
	input.interact_pressed = _interact_latch or (input.interact_down and not _interact_was_down)
	input.block_down = Input.is_action_pressed(&"secondary")
	for i: int in SKILL_ACTIONS.size():
		var down: bool = Input.is_action_pressed(SKILL_ACTIONS[i])
		input.skill_pressed[i] = _skill_latch[i] or (down and not _skill_was_down[i])
		_skill_was_down[i] = down
		_skill_latch[i] = false
	_attack_was_down = input.attack_down
	_interact_was_down = input.interact_down
	_shift_latch = false
	_attack_latch = false
	_interact_latch = false
	if aim_override_enabled:
		input.aim_point = aim_override
		input.has_aim = true
	elif is_inside_tree():
		var viewport: Viewport = get_viewport()
		input.aim_point = viewport.get_canvas_transform().affine_inverse() * viewport.get_mouse_position()
		input.has_aim = true
	if actions_blocked:
		input.attack_down = false
		input.attack_pressed = false
		input.interact_down = false
		input.interact_pressed = false
		input.block_down = false
		input.skill_pressed.fill(false)
	return input


## One tick: updates previous / predicted / facing / aim from `input` and returns the
## commands to submit for this step, in order (see the class description). Reads
## `state` and `player` (the authoritative state before the step); never changes them.
func step_input(state: GameState, player: PlayerState, input: TickInput) -> Array[Command]:
	var out: Array[Command] = []
	previous = predicted
	if player.fainted:
		_shift.reset()
		_click_repeats = false
		_interact_repeats = false
		_aim_facing_left = 0
		return out
	var gesture: SprintDodgeInput.Result = _shift.step(input.shift_down, input.move_dir)
	var stamina: float = player.stamina
	var hotbar_pending: bool = _hotbar_index != player.hotbar_index
	var forced: bool = player.forced_ticks_left > 0 and not remote
	var dash_running: bool = player.forced_ticks_left > 0
	var dodge: DodgeCommand = null
	var move_facing: Vector2i = facing
	var walked: Vector2 = player.position
	var sprint: bool = false
	if forced:
		walked = player.position
		move_facing = player.facing
	elif gesture == SprintDodgeInput.Result.DODGE and CombatInput.can_dodge(player, stamina):
		var dir: Vector2 = Vector2(_shift.dodge_direction).normalized()
		dodge = DodgeCommand.new(dir)
		dodge.player_id = player_id
		stamina -= Combat.DODGE_STAMINA_COST
		move_facing = Combat.cardinal(dir)
	if not forced and (dodge == null or remote):
		var blocking: bool = _walk_blocking(player, hotbar_pending)
		var moving: bool = input.move_dir != Vector2i.ZERO
		sprint = moving and gesture == SprintDodgeInput.Result.SPRINT and player.stamina > 0.0 and not blocking \
				and player.mount == 0
		move_facing = _facing_for(input.move_dir, facing)
		walked = predicted
		if moving:
			var motion: Vector2 = Vector2(input.move_dir).normalized() * MoveCommand.speed_of(player, sprint, blocking) \
					/ float(ClockState.TICKS_PER_SECOND)
			walked = Collision.move_and_slide(state, predicted, motion, Collision.PLAYER_BOX)
	# Where the body is when this tick's other commands apply: after the move (a dodge or
	# dash moves later, in MotionSystem).
	var origin: Vector2 = walked if remote or (dodge == null and not forced) else player.position
	aim = CombatInput.aim(origin, input.aim_point) if input.has_aim else Vector2.ZERO
	var actions: Array[Command] = []
	if remote:
		if dodge != null:
			actions.append(dodge)
		if hotbar_pending:
			_attack_latch = _attack_latch or input.attack_pressed
			_interact_latch = _interact_latch or input.interact_pressed
			for slot: int in input.skill_pressed.size():
				_skill_latch[slot] = _skill_latch[slot] or input.skill_pressed[slot]
	var cooldown: int = _action_wait if remote else -1
	var action_used: bool = false
	var aimed: bool = false
	# Skill first (one per tick): a dash skill replaces this tick's walk.
	var dash_skill: SkillDef = null
	if not hotbar_pending:
		for slot: int in PlayerState.SKILL_SLOT_COUNT:
			if not input.skill_pressed[slot]:
				continue
			var skill: SkillDef = CombatInput.usable_skill(player, slot, stamina, dash_running or dodge != null)
			if skill == null:
				continue
			if skill.shape == SkillDef.SHAPE_DASH and not remote:
				dash_skill = skill
				origin = player.position
				aim = CombatInput.aim(origin, input.aim_point) if input.has_aim else Vector2.ZERO
			var use: UseSkillCommand = UseSkillCommand.new(slot, aim,
					CombatInput.aim_distance(origin, input.aim_point) if input.has_aim else 0)
			use.player_id = player_id
			actions.append(use)
			stamina -= skill.stamina_cost
			aimed = true
			_aim_facing_left = SWING_FACING_TICKS
			break
	var tile: Vector2i = CombatInput.tile_in_front(origin, move_facing)
	# Block (after the move, which validates with the pre-step blocking state).
	var want_block: bool = input.block_down and CombatInput.can_act(player) and player.mount == 0 \
			and Combat.active_shield(player) != null
	var blocking_now: bool = _block_sent if remote else player.blocking
	if want_block != blocking_now and not (want_block and hotbar_pending):
		_block_sent = want_block
		_block_wait = CONFIRM_TICKS
		var block: SetBlockCommand = SetBlockCommand.new(want_block)
		block.player_id = player_id
		actions.append(block)
	var pull: Grapple.Plan = null
	# Click.
	if not input.attack_down:
		_click_repeats = false
	if not hotbar_pending and (input.attack_pressed or (input.attack_down and _click_repeats)):
		var click: Command = CombatInput.click_command(state, player_id, tile, aim)
		if click != null and (input.attack_pressed or CombatInput.repeats_on_hold(click)):
			if click is AttackCommand:
				aimed = true
				(click as AttackCommand).distance = CombatInput.aim_distance(origin, input.aim_point) if input.has_aim else 0
			var hook: bool = click is AttackCommand and Combat.weapon_of(player).style() == ItemDef.STYLE_GRAPPLE
			if hook and (dodge != null or dash_skill != null or dash_running):
				pass
			elif CombatInput.is_ready(click, state, player, origin, stamina, cooldown):
				pull = CombatInput.pull_of(click, state, player, origin)
				_action_wait = maxi(_action_wait, CombatInput.cooldown_of(click, player))
				stamina -= CombatInput.stamina_cost(click, player)
				action_used = CombatInput.uses_action_cooldown(click)
				actions.append(click)
				if click is AttackCommand:
					_aim_facing_left = SWING_FACING_TICKS
			elif input.attack_pressed and CombatInput.wants_answer(click, state, player, stamina, cooldown):
				actions.append(click)
			if input.attack_pressed:
				_click_repeats = CombatInput.repeats_on_hold(click)
	# Interact.
	if not input.interact_down:
		_interact_repeats = false
	if not hotbar_pending and (input.interact_pressed or (input.interact_down and _interact_repeats)):
		var interact: Command = CombatInput.interact_command(state, player_id, tile)
		if interact != null and (input.interact_pressed or CombatInput.repeats_on_hold(interact)):
			var gated: bool = CombatInput.uses_action_cooldown(interact)
			if not (gated and action_used) and CombatInput.is_ready(interact, state, player, origin, stamina, cooldown):
				_action_wait = maxi(_action_wait, CombatInput.cooldown_of(interact, player))
				stamina -= CombatInput.stamina_cost(interact, player)
				action_used = action_used or gated
				actions.append(interact)
			if input.interact_pressed:
				_interact_repeats = CombatInput.repeats_on_hold(interact)
	# Facing: the aim's while attacking, else the movement's (the state's while forced).
	if aimed or _aim_facing_left > 0:
		facing = CombatInput.aim_facing(aim, move_facing)
	else:
		facing = move_facing
	if _aim_facing_left > 0:
		_aim_facing_left -= 1
	# Movement first, then the actions.
	if forced:
		predicted = Motion.step_forced(state, player)
	elif dodge != null and not remote:
		predicted = Motion.predict_dodge(state, player, dodge.direction)
		out.append(dodge)
	elif dash_skill != null:
		var dir: Vector2 = Combat.direction_or_facing(aim, player.facing)
		predicted = Collision.move_and_slide(state, player.position, Motion.dash_motion(dir, dash_skill.dash_px),
				Collision.PLAYER_BOX)
	else:
		predicted = walked
		if predicted != player.position or facing != player.facing or sprint != player.is_sprinting:
			var move: MoveCommand = MoveCommand.new(predicted, facing, sprint)
			move.player_id = player_id
			out.append(move)
		if pull != null and not remote:
			# The hook pulls in the same tick, after the move.
			predicted += pull.motion
	out.append_array(actions)
	return out


## Walking speed rule: blocking slows the walk (MoveCommand.speed). While a queued
## hotbar change may add or remove the shield, the raised flag alone decides: the slower
## speed is always accepted. A co-op client goes by what it sent (MovePrediction.shield).
func _walk_blocking(player: PlayerState, hotbar_pending: bool) -> bool:
	var raised: bool = _block_sent if remote else player.blocking
	if hotbar_pending:
		return raised and CombatInput.can_act(player)
	return Combat.is_blocking_when(player, raised)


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
		_attack_latch = true
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"interact"):
		_interact_latch = true
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"sprint_dodge"):
		_shift_latch = true
	else:
		for i: int in SKILL_ACTIONS.size():
			if event.is_action_pressed(SKILL_ACTIONS[i]):
				_skill_latch[i] = true
				get_viewport().set_input_as_handled()
				return


func _select_hotbar(index: int) -> void:
	_hotbar_index = index
	_hotbar_wait = CONFIRM_TICKS
	var cmd: SelectHotbarCommand = SelectHotbarCommand.new(index)
	cmd.player_id = player_id
	GameServer.submit(cmd)


func _on_position_corrected(p_player_id: int, position: Vector2) -> void:
	if p_player_id == player_id and not remote:
		_snap(position)


## Co-op client: the host had the player elsewhere (class comment).
func _on_prediction_corrected(offset: Vector2, snap: bool) -> void:
	previous += offset
	predicted += offset
	correction = Vector2.ZERO if snap else correction - offset


func _on_player_respawned(p_player_id: int, position: Vector2) -> void:
	if p_player_id == player_id:
		_snap(position)


## A teleporter put the player somewhere else (a co-op client hears it as a corrected
## prediction).
func _on_event(e: GameEvent) -> void:
	if e.type == &"player_teleported" and e.player_id == player_id and not remote:
		var position: Variant = e.data.get("position")
		if position is Vector2:
			_snap(position)


func _on_hotbar_changed(p_player_id: int, index: int) -> void:
	if p_player_id == player_id and not (remote and _hotbar_wait > 0 and index != _hotbar_index):
		_hotbar_index = index


func _snap(position: Vector2) -> void:
	correction = Vector2.ZERO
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
