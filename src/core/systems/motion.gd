class_name Motion
extends RefCounted
## Forced motion: the dodge dash, the lunge dash and knockback. Static; the functions
## marked pure read state and never change it, so the client's movement prediction
## can run exactly the same steps as the server.
##
## A forced motion is a constant per-tick vector (`forced_motion`, pixels per tick) for
## `forced_ticks_left` ticks, moved with Collision.move_and_slide (players with
## Collision.PLAYER_BOX, enemies with Enemies.box_of(), flying enemies with the flying
## rules), so it slides along walls and never enters a blocked tile. MotionSystem moves
## every body with forced_ticks_left > 0 once per tick (after the commands, before
## CooldownSystem):
## a motion started by a command (DodgeCommand, the lunge) makes its first step in the
## same tick; one started by a system that runs after MotionSystem (projectile hits,
## enemy attacks) makes its first step in the next tick.
##
## Client prediction (task 16), per GameServer.pre_step, with `player` the
## authoritative PlayerState (from GameServer.state):
## - player.forced_ticks_left > 0 (a dash or knockback in progress): predicted =
##   Motion.step_forced(state, player); send no MoveCommand (one would be accepted and
##   ignored).
## - sending a DodgeCommand(direction) this tick (instead of this tick's MoveCommand):
##   predicted = Motion.predict_dodge(state, player, direction) (the position after the
##   dodge's first step); later ticks follow the rule above.
## Both are exact as long as `predicted` equals player.position when the motion starts.

## The pull of a grapple hook (Grapple; forced_skill PULL) goes over water, lava and
## everything else in a straight line to a landing place that was checked before. It is
## never left half way: whatever ends or replaces it first puts the player there (stop()).

## Marks a pull in PlayerState.forced_skill; not a skill.
const PULL: StringName = &"grapple"
## Ticks of a dash (dodge and lunge).
const DASH_TICKS: int = 4
## Dodge dash length in pixels.
const DODGE_DISTANCE_PX: float = 40.0
## Knockback length in pixels, over KNOCKBACK_TICKS.
const KNOCKBACK_DISTANCE_PX: float = 6.0
const KNOCKBACK_TICKS: int = 3


## Per-tick motion of a dash of `distance` pixels along `direction` over DASH_TICKS
## ticks. Zero for a zero or non-finite direction. Pure.
static func dash_motion(direction: Vector2, distance: float) -> Vector2:
	if not direction.is_finite() or direction == Vector2.ZERO:
		return Vector2.ZERO
	return direction.normalized() * distance / float(DASH_TICKS)


## Per-tick motion of a dodge along `direction`. Pure.
static func dodge_motion(direction: Vector2) -> Vector2:
	return dash_motion(direction, DODGE_DISTANCE_PX)


## Per-tick motion of a knockback along `direction` (away from the hit). Pure.
static func knockback_motion(direction: Vector2) -> Vector2:
	if not direction.is_finite() or direction == Vector2.ZERO:
		return Vector2.ZERO
	return direction.normalized() * KNOCKBACK_DISTANCE_PX / float(KNOCKBACK_TICKS)


## The player's feet position after this tick's forced step: player.position moved by
## player.forced_motion with collision, or player.position when no forced motion is
## running. Pure: what MotionSystem will set this tick.
static func step_forced(state: GameState, player: PlayerState) -> Vector2:
	if player.forced_ticks_left <= 0:
		return player.position
	return forced_step_from(state, player, player.position)


## One forced step of `player` from `from` (co-op clients predict several). Pure.
static func forced_step_from(state: GameState, player: PlayerState, from: Vector2) -> Vector2:
	if player.forced_skill == PULL:
		return from + player.forced_motion
	return Collision.move_and_slide(state, from, player.forced_motion, Collision.PLAYER_BOX)


## The feet position of `entity` after this tick's forced step (see step_forced). Pure.
static func step_forced_entity(state: GameState, entity: EntityState) -> Vector2:
	if entity.forced_ticks_left <= 0:
		return entity.position
	return Collision.move_and_slide(state, entity.position, entity.forced_motion, Enemies.box_of(entity),
			entity.kind == EntityState.KIND_ENEMY and Enemies.is_flying(entity))


## The player's feet position after the first step of a dodge along `direction`
## started this tick (zero direction: the facing). Pure; does not check whether the
## dodge is allowed (DodgeCommand.validate does).
static func predict_dodge(state: GameState, player: PlayerState, direction: Vector2) -> Vector2:
	var motion: Vector2 = dodge_motion(Combat.direction_or_facing(direction, player.facing))
	return Collision.move_and_slide(state, player.position, motion, Collision.PLAYER_BOX)


## Starts a forced motion on `player`, replacing any running one. `skill` is a skill
## whose hit lands when it ends (&"" = none). Changes state.
static func start(player: PlayerState, motion: Vector2, ticks: int, skill: StringName = &"") -> void:
	if motion == Vector2.ZERO or ticks <= 0:
		stop(player)
		return
	stop(player)
	player.forced_motion = motion
	player.forced_ticks_left = ticks
	player.forced_skill = skill
	player.is_sprinting = false


## Ends the player's forced motion (and drops a pending lunge hit). Changes state.
static func stop(player: PlayerState) -> void:
	if player.forced_skill == PULL:
		player.position += player.forced_motion * float(player.forced_ticks_left)
	player.forced_motion = Vector2.ZERO
	player.forced_ticks_left = 0
	player.forced_skill = &""


## Starts a knockback on `entity`, replacing any running one. Changes state.
static func start_entity(entity: EntityState, motion: Vector2, ticks: int) -> void:
	if motion == Vector2.ZERO or ticks <= 0:
		entity.forced_motion = Vector2.ZERO
		entity.forced_ticks_left = 0
		return
	entity.forced_motion = motion
	entity.forced_ticks_left = ticks


## Moves the player one forced step (step_forced) and counts the tick. Returns the
## skill whose hit lands now when the motion ended this tick with one pending, else
## &"". Changes state.
static func advance(state: GameState, player: PlayerState) -> StringName:
	if player.forced_ticks_left <= 0:
		return &""
	player.position = step_forced(state, player)
	player.forced_ticks_left -= 1
	if player.forced_ticks_left > 0:
		return &""
	var skill: StringName = player.forced_skill
	stop(player)
	return skill


## Moves `entity` one forced step (step_forced_entity) and counts the tick. Changes state.
static func advance_entity(state: GameState, entity: EntityState) -> void:
	if entity.forced_ticks_left <= 0:
		return
	entity.position = step_forced_entity(state, entity)
	entity.forced_ticks_left -= 1
	if entity.forced_ticks_left <= 0:
		entity.forced_motion = Vector2.ZERO
		entity.forced_ticks_left = 0
