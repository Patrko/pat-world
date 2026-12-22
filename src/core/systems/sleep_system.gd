class_name SleepSystem
extends System
## Players waiting in bed for the others (rules in Sleep). Runs before ClockSystem: gets
## up everyone whose bed no longer counts (fainted, pushed, bed gone, morning came), then
## skips the night when every living player in the world is in bed - for example because
## the last one awake left or fainted. Nothing to do in single-player, where going to bed
## skips the night at once.


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var sleepers: Array[int] = Sleep.sleepers(state)
	if sleepers.is_empty():
		return events
	for player_id: int in sleepers:
		if not Sleep.can_stay_in_bed(state, state.players[player_id]):
			events.append_array(Sleep.get_up(state, state.players[player_id]))
	if Sleep.everyone_sleeps(state):
		events.append_array(Sleep.skip_night(state, true))
	return events
