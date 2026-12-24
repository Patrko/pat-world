class_name MovePrediction
extends RefCounted
## Client side: where the own player is after every move it already made, although the host
## has not confirmed them yet (SPEC 10.3: walking is immediate at any ping). Pure: no
## sockets, never changes the game state.
##
## Every move gets a number and waits here until a frame acknowledges it. reconcile(), after
## each frame, starts from the player's position in the state and walks the waiting moves
## again with PeerInput.walk(), exactly what the host will do with them. When nothing
## unexpected happened the result is the position already shown; else the difference is the
## prediction error. While a forced motion runs in the state (dodge, lunge, knockback) its
## remaining ticks come first, and the host uses up one waiting move for each of them.
##
## Raising the shield makes slower. The moves after such a command (shield()) are walked the way it
## wants from the start, not only once the state says so: else a short tap on the key would pull
## the player back and push it forward again.

## Moves kept at most (a stalled connection): the oldest are forgotten.
const MAX_WAITING: int = 200


class Move:
	extends RefCounted
	var seq: int = 0
	var motion: Vector2 = Vector2.ZERO
	var sprinting: bool = false
	## The last shield command sent before it, and whether that raises the shield.
	var shield_seq: int = 0
	var shield_up: bool = false


## Predicted feet position now.
var position: Vector2 = Vector2.ZERO
## Difference (new - old position) found by the last reconcile().
var last_error: Vector2 = Vector2.ZERO
## The last move the state holds.
var acked_seq: int = 0
## A forced motion was part of the last reconcile(): the difference is a dash or a push, not
## a wrong prediction.
var last_was_forced: bool = false

var _moves: Array[Move] = []
var _was_forced: bool = false
## Stamina left after the waiting moves: a sprint ends on the way, not when a frame says so.
var _stamina: float = 0.0
var _shield_seq: int = 0
var _shield_up: bool = false


## Forgets every move and starts at `p_position`.
func reset(p_position: Vector2) -> void:
	position = p_position
	last_error = Vector2.ZERO
	last_was_forced = false
	_was_forced = false
	acked_seq = 0
	_shield_seq = 0
	_moves.clear()


func waiting() -> int:
	return _moves.size()


## Command number `seq` that raises (`up`) or lowers the shield was just sent.
func shield(seq: int, up: bool) -> void:
	_shield_seq = seq
	_shield_up = up


## Adds a move of one tick that was just sent as number `seq`, and walks it.
func add(state: GameState, player: PlayerState, seq: int, motion: Vector2, sprinting: bool) -> void:
	var move: Move = Move.new()
	move.seq = seq
	move.motion = motion
	move.sprinting = sprinting
	move.shield_seq = _shield_seq
	move.shield_up = _shield_up
	_moves.append(move)
	if _moves.size() > MAX_WAITING:
		_moves.pop_front()
	# The first moves of a forced motion are used up by it.
	if not player.fainted and _moves.size() > player.forced_ticks_left:
		position = _walk(state, player, position, move)


## Predicts again after a frame that contains the moves up to `p_acked_seq` (class comment).
func reconcile(state: GameState, player: PlayerState, p_acked_seq: int) -> void:
	acked_seq = maxi(acked_seq, p_acked_seq)
	while not _moves.is_empty() and _moves[0].seq <= acked_seq:
		_moves.pop_front()
	var from: Vector2 = player.position
	_stamina = player.stamina
	var forced: int = player.forced_ticks_left
	for i: int in forced:
		from = Motion.forced_step_from(state, player, from)
	if not player.fainted:
		for i: int in range(mini(forced, _moves.size()), _moves.size()):
			from = _walk(state, player, from, _moves[i])
	last_error = from - position
	last_was_forced = forced > 0 or _was_forced
	_was_forced = forced > 0
	position = from


func _walk(state: GameState, player: PlayerState, from: Vector2, move: Move) -> Vector2:
	# Once the host used the command, the state knows better: it may have been refused.
	var blocking: bool = Combat.is_blocking_when(player, move.shield_up if move.shield_seq > acked_seq else player.blocking)
	var sprint: bool = move.sprinting and _stamina > 0.0 and not blocking and player.mount == 0
	if sprint and move.motion != Vector2.ZERO:
		_stamina -= SurvivalSystem.SPRINT_STAMINA_PER_SECOND / float(ClockState.TICKS_PER_SECOND)
	return PeerInput.walk_blocking(state, player, from, move.motion, sprint, blocking)
