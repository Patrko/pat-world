class_name PlaybackClock
extends RefCounted
## Client side: when to run the next of the host's ticks (SPEC 10.3). Frames arrive
## unevenly; a few are kept waiting so the world runs smoothly, and the speed is adjusted by
## a few percent to keep that many. Pure: time is passed in, tests need no clock.
##
## - The wanted number of waiting ticks follows the measured unevenness of the arrival
##   times (JITTER_PERCENTILE of the last WINDOW frames), between MIN_WAITING and
##   MAX_WAITING.
## - Speed = 1 + SPEED_PER_TICK * (waiting - wanted), at most MAX_ADJUST faster or slower.
##   After a stall (more than FAR_BEHIND ticks too many) it runs faster, up to
##   CATCH_UP_SPEED, so a second is made up in about two instead of in one jump. More than
##   JUMP_BEHIND ticks too many (just joined, or the window was dragged) run at once.
## - With nothing waiting the world stands still at the last tick.

const TICK_SECONDS: float = 1.0 / ClockState.TICKS_PER_SECOND
const MIN_WAITING: float = 1.2
const MAX_WAITING: float = 8.0
const WINDOW: int = 100
const JITTER_PERCENTILE: float = 0.95
const SPEED_PER_TICK: float = 0.04
const MAX_ADJUST: float = 0.1
const FAR_BEHIND: float = 4.0
const CATCH_UP_SPEED: float = 1.6
const JUMP_BEHIND: float = 60.0
## Most steps advance() asks for at once.
const MAX_STEPS: int = 5
const MAX_JUMP_STEPS: int = 30

## Waiting ticks aimed at now.
var wanted: float = 2.0
## Speed used by the last advance(), 1 = the host's.
var speed: float = 1.0
## How often the clock had to stand still because no frame had come.
var stalls: int = 0

## Part of the way to the next tick (0..1).
var _progress: float = 0.0
var _arrivals: Array[float] = []
var _standing: bool = true


func reset() -> void:
	_progress = 0.0
	_arrivals.clear()
	wanted = 2.0
	speed = 1.0
	_standing = true


## 0..1: how far the shown world is between the last tick and the next.
func fraction() -> float:
	return clampf(_progress, 0.0, 1.0)


## A frame for `tick` arrived at `now` (seconds, any steady clock).
func frame_arrived(tick: int, now: float) -> void:
	_arrivals.append(now - float(tick) * TICK_SECONDS)
	if _arrivals.size() > WINDOW:
		_arrivals.pop_front()
	if _arrivals.size() % 10 == 0:
		_measure()


## `delta` seconds pass with `waiting` frames ready. Returns how many ticks to run now.
func advance(delta: float, waiting: int) -> int:
	var extra: float = float(waiting) - _progress - wanted
	if extra > JUMP_BEHIND:
		speed = 1.0
		return mini(MAX_JUMP_STEPS, waiting - int(wanted))
	if extra > FAR_BEHIND:
		speed = minf(1.0 + MAX_ADJUST + (extra - FAR_BEHIND) * 0.05, CATCH_UP_SPEED)
	else:
		speed = 1.0 + clampf(extra * SPEED_PER_TICK, -MAX_ADJUST, MAX_ADJUST)
	_progress += delta / TICK_SECONDS * speed
	var steps: int = 0
	while _progress >= 1.0 and steps < waiting and steps < MAX_STEPS:
		_progress -= 1.0
		steps += 1
	if _progress >= 1.0:
		_progress = 1.0
		if not _standing:
			_standing = true
			stalls += 1
	if steps > 0:
		_standing = false
	return steps


func _measure() -> void:
	var sorted: Array[float] = _arrivals.duplicate()
	sorted.sort()
	var spread: float = sorted[int(float(sorted.size() - 1) * JITTER_PERCENTILE)] - sorted[0]
	wanted = clampf(spread / TICK_SECONDS + 1.0, MIN_WAITING, MAX_WAITING)
