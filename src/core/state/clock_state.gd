class_name ClockState
extends RefCounted
## In-game time (SPEC 4.3). One in-game day = 720 real seconds = 14400 ticks at 20 Hz;
## one in-game hour = 600 ticks.
##
## An in-game day starts at dawn (05:00), so `tick_in_day` 0 is 05:00 and the day
## counter increments when `tick_in_day` wraps. Phases:
##   dawn 05:00-06:00, day 06:00-20:00, dusk 20:00-21:00, night 21:00-05:00.
## A new game starts on day 1 at 07:00.

const TICKS_PER_SECOND: int = 20
const TICKS_PER_HOUR: int = 600
const HOURS_PER_DAY: int = 24
const TICKS_PER_DAY: int = TICKS_PER_HOUR * HOURS_PER_DAY

const DAWN_HOUR: int = 5
const DAY_HOUR: int = 6
const DUSK_HOUR: int = 20
const NIGHT_HOUR: int = 21

const PHASE_DAWN: StringName = &"dawn"
const PHASE_DAY: StringName = &"day"
const PHASE_DUSK: StringName = &"dusk"
const PHASE_NIGHT: StringName = &"night"

const START_DAY: int = 1
const START_HOUR: int = 7

# Phase boundaries as tick_in_day values (tick 0 = DAWN_HOUR).
const _DAY_START_TICK: int = (DAY_HOUR - DAWN_HOUR) * TICKS_PER_HOUR
const _DUSK_START_TICK: int = (DUSK_HOUR - DAWN_HOUR) * TICKS_PER_HOUR
const _NIGHT_START_TICK: int = (NIGHT_HOUR - DAWN_HOUR) * TICKS_PER_HOUR

## Ticks since 05:00 of the current day, 0..TICKS_PER_DAY - 1.
var tick_in_day: int = (START_HOUR - DAWN_HOUR) * TICKS_PER_HOUR
## Day counter, starts at 1.
var day: int = START_DAY


## The tick_in_day value for a clock time (hour 0..23, minute 0..59).
static func ticks_at(p_hour: int, p_minute: int = 0) -> int:
	@warning_ignore("integer_division")
	return posmod(p_hour - DAWN_HOUR, HOURS_PER_DAY) * TICKS_PER_HOUR + p_minute * TICKS_PER_HOUR / 60


## Phase at a tick_in_day value.
static func phase_at(p_tick_in_day: int) -> StringName:
	var t: int = posmod(p_tick_in_day, TICKS_PER_DAY)
	if t < _DAY_START_TICK:
		return PHASE_DAWN
	if t < _DUSK_START_TICK:
		return PHASE_DAY
	if t < _NIGHT_START_TICK:
		return PHASE_DUSK
	return PHASE_NIGHT


## Hour of the clock, 0..23.
func hour() -> int:
	@warning_ignore("integer_division")
	return (DAWN_HOUR + tick_in_day / TICKS_PER_HOUR) % HOURS_PER_DAY


## Minute of the clock, 0..59.
func minute() -> int:
	@warning_ignore("integer_division")
	return (tick_in_day % TICKS_PER_HOUR) * 60 / TICKS_PER_HOUR


func phase() -> StringName:
	return phase_at(tick_in_day)


## In-game time as one number: ticks since 05:00 of day START_DAY. Moves with the
## clock (so time skipped by sleeping counts), used for in-game-day timers such as
## resource node regrowth.
func total_ticks() -> int:
	return (day - START_DAY) * TICKS_PER_DAY + tick_in_day


func is_night() -> bool:
	return phase() == PHASE_NIGHT


## Light level for the screen tint: 1 during the day, 0 at night, smooth (smoothstep)
## through dawn and dusk.
func daylight() -> float:
	match phase():
		PHASE_DAWN:
			return smoothstep(0.0, float(_DAY_START_TICK), float(tick_in_day))
		PHASE_DAY:
			return 1.0
		PHASE_DUSK:
			return 1.0 - smoothstep(float(_DUSK_START_TICK), float(_NIGHT_START_TICK), float(tick_in_day))
	return 0.0


func to_dict() -> Dictionary:
	return {
		"tick_in_day": tick_in_day,
		"day": day,
	}


static func from_dict(d: Dictionary) -> ClockState:
	var c: ClockState = ClockState.new()
	c.tick_in_day = posmod(SerialUtil.to_int(d.get("tick_in_day"), c.tick_in_day), TICKS_PER_DAY)
	c.day = maxi(SerialUtil.to_int(d.get("day"), START_DAY), START_DAY)
	return c
