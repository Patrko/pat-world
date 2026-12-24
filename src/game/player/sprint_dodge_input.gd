class_name SprintDodgeInput
extends RefCounted
## Tap vs hold of the sprint/dodge key (SPEC 4.9, 4.14: holding Shift sprints, a tap
## shorter than 0.2 s while moving dodges), decided once per simulation tick from the
## key state PlayerController sees at GameServer.pre_step. Pure: no nodes, no input reads.
##
## A press is measured in ticks: `held_ticks` counts the consecutive pre_steps that saw
## the key down (a press and release between two pre_steps is seen once, through the
## controller's input-event latch).
## - Sprint: step() returns SPRINT from the tick the key is seen down for the
##   (TAP_TICKS + 1)th time, i.e. 0.20-0.25 s after the press, for as long as it stays
##   down. So a tap never sprints (no sprint ticks, no sprint stamina); a hold starts
##   sprinting a fifth of a second late.
## - Dodge: a press released after being seen down at most TAP_TICKS times (a tap of
##   under 0.2 s, to the 50 ms tick) returns DODGE on the tick the release is seen, with
##   `dodge_direction` = this tick's move input, else the last non-zero move input seen
##   during the press. No move input at all (standing still) = no dodge. The dodge
##   therefore starts when the key comes up, 0.05-0.25 s after the press.
## - A press released after it sprinted does nothing.
## - With `toggle` (the "Sprint: Toggle" setting) a hold that reached sprinting keeps going
##   after the release, until STOP_TICKS without move input (the player stopped; changing
##   direction takes a tick or two) or the next hold, which ends it. A tap dodges as ever,
##   and the sprint goes on after it.

enum Result { NONE, SPRINT, DODGE }

## Longest press (in ticks seen down) that still counts as a tap: 4 ticks = 0.2 s.
const TAP_TICKS: int = 4
## `toggle`: ticks without move input that end a sprint: 0.25 s.
const STOP_TICKS: int = 5

## Consecutive ticks the key has been seen down (0 = up).
var held_ticks: int = 0
## Class comment.
var toggle: bool = false
## Move direction of the dodge step() just returned (zero otherwise).
var dodge_direction: Vector2i = Vector2i.ZERO

var _press_direction: Vector2i = Vector2i.ZERO
## `toggle`: sprinting goes on without the key.
var _latched: bool = false
var _still_ticks: int = 0
## `toggle`: this press ends the sprint.
var _ending: bool = false


## Feeds one tick: `down` = the key is held now or was pressed since the last tick,
## `move_dir` = this tick's move input (components -1..1).
func step(down: bool, move_dir: Vector2i) -> Result:
	dodge_direction = Vector2i.ZERO
	_still_ticks = _still_ticks + 1 if move_dir == Vector2i.ZERO and not down else 0
	if not toggle or _still_ticks >= STOP_TICKS:
		_latched = false
	if down:
		held_ticks += 1
		if move_dir != Vector2i.ZERO:
			_press_direction = move_dir
		if held_ticks <= TAP_TICKS:
			return Result.SPRINT if _latched else Result.NONE
		if toggle and held_ticks == TAP_TICKS + 1:
			_ending = _latched
			_latched = not _latched
		return Result.NONE if _ending else Result.SPRINT
	_ending = false
	var seen: int = held_ticks
	var direction: Vector2i = move_dir if move_dir != Vector2i.ZERO else _press_direction
	held_ticks = 0
	_press_direction = Vector2i.ZERO
	if seen > 0 and seen <= TAP_TICKS and direction != Vector2i.ZERO:
		dodge_direction = direction
		return Result.DODGE
	return Result.SPRINT if _latched else Result.NONE


## True while the key is held long enough to sprint, or a toggled sprint goes on.
func is_sprint_held() -> bool:
	return _latched or (held_ticks > TAP_TICKS and not _ending)


## Forgets the current press (fainted, or input taken away): no dodge on its release.
func reset() -> void:
	held_ticks = 0
	dodge_direction = Vector2i.ZERO
	_press_direction = Vector2i.ZERO
	_latched = false
	_ending = false
