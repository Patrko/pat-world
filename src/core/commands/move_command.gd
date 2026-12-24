class_name MoveCommand
extends Command
## The client's movement for one tick: the player's new feet position, facing and
## whether it is sprinting. The client predicts the position with
## Collision.move_and_slide() and sends the result; the server checks it.
##
## Rejected when: the player is unknown or fainted; facing is not cardinal; the
## position is not finite; sprinting with no stamina; the step from the authoritative
## position is longer than max_step(); or the target box overlaps a blocked tile it
## did not already overlap (see Collision). A rejection for a known player also emits
## `position_corrected` {position} with the authoritative position, so the client can
## snap back. No event on success (views read the state), but a sleeping player whose
## position changes gets out of bed (Sleep.get_up).
##
## While a forced motion runs (PlayerState.forced_ticks_left > 0: dodge, lunge,
## knockback; see Motion) a move that passes the unknown/fainted/cardinal/finite checks
## is accepted and changes nothing (no correction). While blocking (Combat.is_blocking)
## the speed is WALK_SPEED * Combat.BLOCK_SPEED_FACTOR, sprint or not, and the player
## does not count as sprinting. Status effects multiply the speed (StatusEffects.speed_factor);
## a stunned player cannot change its position.
##
## Riding (PlayerState.mount) and buffs change the speed too, see speed_of(); a rider never
## counts as sprinting.
##
## `ticks` is how many ticks of movement the step stands for: 1 for a player at this
## computer. The host of a co-op world sets it when it puts several late moves of a client
## into one command (PeerInput); a client cannot send it. It scales the allowed step, up to
## MAX_TICKS.

const TYPE: StringName = &"move"

## Walking speed in pixels per second.
const WALK_SPEED: float = 64.0
## Sprinting speed = WALK_SPEED * SPRINT_MULTIPLIER.
const SPRINT_MULTIPLIER: float = 1.6
## Allowed step = one tick of movement * STEP_TOLERANCE + STEP_SLACK_PX.
const STEP_TOLERANCE: float = 1.25
const STEP_SLACK_PX: float = 0.5
## Most ticks of movement one command may stand for.
const MAX_TICKS: int = 4

## New feet position in pixels.
var target_position: Vector2 = Vector2.ZERO
## Vector2i.UP / DOWN / LEFT / RIGHT.
var facing: Vector2i = Vector2i.DOWN
var sprinting: bool = false
var ticks: int = 1


func _init(p_target_position: Vector2 = Vector2.ZERO, p_facing: Vector2i = Vector2i.DOWN,
		p_sprinting: bool = false) -> void:
	target_position = p_target_position
	facing = p_facing
	sprinting = p_sprinting


## Movement speed in pixels per second (`p_blocking`: Combat.is_blocking(player);
## `p_factor`: StatusEffects.speed_factor(player)).
static func speed(p_sprinting: bool, p_blocking: bool = false, p_factor: float = 1.0) -> float:
	if p_blocking:
		return WALK_SPEED * Combat.BLOCK_SPEED_FACTOR * p_factor
	return WALK_SPEED * (SPRINT_MULTIPLIER if p_sprinting else 1.0) * p_factor


## Movement speed of `player` in pixels per second: on foot speed() times its buffs and
## status effects, on a horse Riding.SPEED_FACTOR times the walking speed. The client's prediction uses this too.
static func speed_of(player: PlayerState, p_sprinting: bool, p_blocking: bool = false) -> float:
	var factor: float = StatusEffects.speed_factor(player)
	if player.mount != 0:
		return WALK_SPEED * Riding.SPEED_FACTOR * factor
	return speed(p_sprinting, p_blocking, factor) * Buffs.speed_factor(player)


## Longest step `player` may make with one MoveCommand for `p_ticks` ticks.
static func max_step_of(player: PlayerState, p_sprinting: bool, p_ticks: int = 1) -> float:
	return speed_of(player, p_sprinting, Combat.is_blocking(player)) / float(ClockState.TICKS_PER_SECOND) \
			* STEP_TOLERANCE * float(p_ticks) + STEP_SLACK_PX


## Longest step one MoveCommand for `p_ticks` ticks of movement may make without buffs and
## horse, in pixels.
static func max_step(p_sprinting: bool, p_blocking: bool = false, p_ticks: int = 1) -> float:
	return speed(p_sprinting, p_blocking) / float(ClockState.TICKS_PER_SECOND) * STEP_TOLERANCE * float(p_ticks) \
			+ STEP_SLACK_PX


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted:
		return "player fainted"
	if absi(facing.x) + absi(facing.y) != 1:
		return "facing is not cardinal"
	if not target_position.is_finite():
		return "position is not finite"
	if ticks < 1 or ticks > MAX_TICKS:
		return "bad tick count"
	if player.forced_ticks_left > 0:
		return ""
	if sprinting and player.stamina <= 0.0:
		return "no stamina to sprint"
	if player.position != target_position and StatusEffects.speed_factor(player) <= 0.0:
		return "stunned"
	if player.position.distance_to(target_position) > max_step_of(player, sprinting, ticks):
		return "step too long"
	var blocked: Array[Vector2i] = Collision.blocked_tiles(state, target_position, Collision.PLAYER_BOX)
	if not blocked.is_empty():
		# A body already caught in a blocked tile may move, but not into new ones.
		var current: Array[Vector2i] = Collision.blocked_tiles(state, player.position, Collision.PLAYER_BOX)
		for tile: Vector2i in blocked:
			if not current.has(tile):
				return "position blocked"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	if player.forced_ticks_left > 0:
		return []
	var events: Array[GameEvent] = []
	if player.position != target_position:
		player.last_move_tick = state.tick
		events = Sleep.get_up(state, player)
	player.position = target_position
	player.facing = facing
	player.is_sprinting = sprinting and not Combat.is_blocking(player) and player.mount == 0
	return events


func on_rejected(state: GameState) -> Array[GameEvent]:
	if not state.players.has(player_id):
		return []
	var player: PlayerState = state.players[player_id]
	return [GameEvent.new(&"position_corrected", {"position": player.position}, player_id)]


func _args_to_dict() -> Dictionary:
	return {
		"target_position": SerialUtil.vec2_to(target_position),
		"facing": SerialUtil.vec2i_to(facing),
		"sprinting": sprinting,
		"ticks": ticks,
	}


func _args_from_dict(args: Dictionary) -> void:
	target_position = SerialUtil.vec2_from(args.get("target_position"), Vector2(NAN, NAN))
	facing = SerialUtil.vec2i_from(args.get("facing"), Vector2i.ZERO)
	sprinting = SerialUtil.to_bool(args.get("sprinting"), false)
	ticks = SerialUtil.to_int(args.get("ticks"), 1)
