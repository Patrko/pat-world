class_name PeerInput
extends RefCounted
## What one client asked for and the host has not applied yet: its moves (motions of one
## tick each) and its other commands, in the order they were sent. Host side, pure: no
## sockets, and it never changes the game state; take() gives the commands for the next step.
##
## Moves: the client never says where it is, only how far it walked in one tick. The host
## walks that motion itself (walk(): speed limit of the player's state, collision) from the
## position it knows, so a client cannot jump, cross a wall or walk through one.
## Per host tick:
## - one waiting move is used. When more than KEEP_WAITING wait (they came in a bunch after
##   a delay), up to MoveCommand.MAX_TICKS are walked one after the other and become one
##   MoveCommand (its `ticks` scales the allowed step), until the queue is short again;
## - every move costs one credit; a tick gives one, and at most MAX_CREDIT are saved. So a
##   client gets as many moves as time has passed, and silence is worth at most
##   MAX_CREDIT ticks of walking;
## - more than MAX_WAITING_MOVES waiting: the oldest are thrown away (the client is put
##   back by its prediction).
## Moves are used up without effect while the player is fainted or pushed around
## (forced motion), like the host's own.
##
## Other commands keep their place between the moves, at most MAX_ACTIONS_PER_TICK a tick
## (and of these at most BuildCommand.MAX_PER_TICK that build).
## A command that needs the action cooldown and comes a little early (the ticks of client and
## host drift by a tick or two) waits up to MAX_COOLDOWN_WAIT ticks for it instead of being
## rejected.

## A move waiting this long is normal: it smooths out uneven arrival.
const KEEP_WAITING: int = 2
const MAX_WAITING_MOVES: int = 14
const MAX_CREDIT: int = 12
const MAX_ACTIONS_PER_TICK: int = 12
const MAX_WAITING_ACTIONS: int = 120
const MAX_COOLDOWN_WAIT: int = 4
## Longest motion a client may send, in pixels (a tick of sprinting is about 5).
const MAX_MOTION_PX: float = 16.0
const NEEDS_COOLDOWN: Array[StringName] = [&"attack", &"gather", &"harvest", &"till", &"plant", &"water",
		&"repair_structure", &"dig_sand", &"dig", &"plant_sapling"]


## One entry of the queue: a move, or a command when `command` is set.
class Entry:
	extends RefCounted
	var seq: int = 0
	var motion: Vector2 = Vector2.ZERO
	var facing: Vector2i = Vector2i.DOWN
	var sprinting: bool = false
	var command: Command = null


var player_id: int = 0
## Number of the last entry used (or thrown away): sent back with every frame, so the
## client knows which of its moves are in the state.
var acked_seq: int = 0
## Moves thrown away because too many waited.
var dropped_moves: int = 0

var _queue: Array[Entry] = []
var _waiting_moves: int = 0
var _waiting_actions: int = 0
var _credit: int = 1
var _last_seq: int = 0
## A command waiting for the action cooldown, and the ticks it may still wait.
var _early: Command = null
var _early_ticks: int = 0


func _init(p_player_id: int = 0) -> void:
	player_id = p_player_id


func waiting_moves() -> int:
	return _waiting_moves


## Queues a move. False when it cannot come from an honest client (number not rising,
## motion too long); it is then ignored.
func add_move(seq: int, motion: Vector2, facing: Vector2i, sprinting: bool) -> bool:
	if seq <= _last_seq or not motion.is_finite() or motion.length() > MAX_MOTION_PX \
			or absi(facing.x) + absi(facing.y) != 1:
		return false
	_last_seq = seq
	var entry: Entry = Entry.new()
	entry.seq = seq
	entry.motion = motion
	entry.facing = facing
	entry.sprinting = sprinting
	_queue.append(entry)
	_waiting_moves += 1
	return true


## Queues a command (already decoded, so of an allowed type). False when its number does not
## rise or too many wait; it is then ignored.
func add_command(seq: int, command: Command) -> bool:
	if seq <= _last_seq or command == null or command.host_only() or _waiting_actions >= MAX_WAITING_ACTIONS:
		return false
	_last_seq = seq
	command.player_id = player_id
	var entry: Entry = Entry.new()
	entry.seq = seq
	entry.command = command
	_queue.append(entry)
	_waiting_actions += 1
	return true


## The commands of this player for the next step of `state` (class comment), the move first.
func take(state: GameState) -> Array[Command]:
	var out: Array[Command] = []
	_credit = mini(_credit + 1, MAX_CREDIT)
	var player: PlayerState = state.players.get(player_id, null)
	if player == null:
		return out
	_drop_oldest_moves()
	var budget: int = 1 if _waiting_moves <= KEEP_WAITING else _waiting_moves - KEEP_WAITING + 1
	budget = mini(mini(budget, MoveCommand.MAX_TICKS), _credit)
	var can_walk: bool = not player.fainted and player.forced_ticks_left <= 0
	var position: Vector2 = player.position
	var facing: Vector2i = player.facing
	var sprinting: bool = false
	var moves: int = 0
	var commands: Array[Command] = []
	var builds: int = 0
	while not _queue.is_empty():
		var entry: Entry = _queue[0]
		if entry.command == null:
			if moves == budget:
				break
			moves += 1
			_waiting_moves -= 1
			if can_walk:
				position = walk(state, player, position, entry.motion, entry.sprinting)
				facing = entry.facing
				sprinting = sprinting or (entry.sprinting and player.stamina > 0.0)
		else:
			if commands.size() == MAX_ACTIONS_PER_TICK:
				break
			if entry.command is BuildCommand:
				if builds == BuildCommand.MAX_PER_TICK:
					break
				builds += 1
			_waiting_actions -= 1
			commands.append(entry.command)
		acked_seq = entry.seq
		_queue.pop_front()
	_credit -= moves
	if moves > 0 and can_walk and (position != player.position or facing != player.facing
			or sprinting != player.is_sprinting):
		var move: MoveCommand = MoveCommand.new(position, facing, sprinting)
		move.player_id = player_id
		move.ticks = moves
		out.append(move)
	_add_early(player, out)
	for command: Command in commands:
		if _early == null and player.action_cooldown_ticks > 0 and NEEDS_COOLDOWN.has(command.type_name()):
			_early = command
			_early_ticks = MAX_COOLDOWN_WAIT
		else:
			out.append(command)
	return out


## The feet position after one tick of walking `motion` from `from`: cut to the speed the
## player has in `state` (no sprint without stamina), with collision. The client predicts
## with the same function. Pure.
static func walk(state: GameState, player: PlayerState, from: Vector2, motion: Vector2, sprinting: bool) -> Vector2:
	return walk_blocking(state, player, from, motion, sprinting, Combat.is_blocking(player))


## walk() for a player who walks behind a raised shield or not, whatever `state` says.
static func walk_blocking(state: GameState, player: PlayerState, from: Vector2, motion: Vector2, sprinting: bool,
		blocking: bool) -> Vector2:
	if motion == Vector2.ZERO:
		return from
	var speed: float = MoveCommand.speed_of(player, sprinting and player.stamina > 0.0, blocking)
	if speed <= 0.0:
		return from
	var step: Vector2 = motion.limit_length(speed / float(ClockState.TICKS_PER_SECOND) + 0.01)
	return Collision.move_and_slide(state, from, step, Collision.PLAYER_BOX)


func _add_early(player: PlayerState, out: Array[Command]) -> void:
	if _early == null:
		return
	_early_ticks -= 1
	if player.action_cooldown_ticks <= 0 or _early_ticks <= 0:
		out.append(_early)
		_early = null


func _drop_oldest_moves() -> void:
	while _waiting_moves > MAX_WAITING_MOVES:
		for i: int in _queue.size():
			if _queue[i].command == null:
				acked_seq = maxi(acked_seq, _queue[i].seq)
				_queue.remove_at(i)
				_waiting_moves -= 1
				dropped_moves += 1
				break
