class_name ClockSystem
extends System
## Advances the in-game clock by one tick. Emits `day_started` {day} when the day
## counter increments (at 05:00) and `phase_changed` {phase} when the phase changes,
## once per transition. Both are global events (player_id 0).


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var clock: ClockState = state.clock
	var phase_before: StringName = clock.phase()
	clock.tick_in_day += 1
	if clock.tick_in_day >= ClockState.TICKS_PER_DAY:
		clock.tick_in_day = 0
		clock.day += 1
		events.append(GameEvent.new(&"day_started", {"day": clock.day}))
	var phase_after: StringName = clock.phase()
	if phase_after != phase_before:
		events.append(GameEvent.new(&"phase_changed", {"phase": phase_after}))
	return events
