class_name SetDifficultyCommand
extends Command
## Changes how hard the world is (Difficulty), from the pause menu. Only the owner of the world
## (player GameState.OWNER_ID) can: rejected for anybody else and for an unknown difficulty.
##
## `difficulty_changed` {difficulty} (global). It counts for what happens from now on: living
## enemies keep their health. A world that becomes peaceful loses its enemies at once
## (BloodMoon.clear_enemies), and a running blood moon is over.

const TYPE: StringName = &"set_difficulty"

var difficulty: StringName = &""


func _init(p_difficulty: StringName = &"") -> void:
	difficulty = p_difficulty


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if player_id != GameState.OWNER_ID:
		return "only the owner of the world can do that"
	if not Difficulty.IDS.has(difficulty):
		return "unknown difficulty"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var e: WorldEvents = state.world.events
	e.difficulty = difficulty
	var events: Array[GameEvent] = [GameEvent.new(&"difficulty_changed", {"difficulty": difficulty}, 0)]
	if Difficulty.is_peaceful(state):
		events.append_array(BloodMoon.finish(state) if e.moon_active else BloodMoon.clear_enemies(state))
	else:
		BloodMoon.replan(state)
	return events


func _args_to_dict() -> Dictionary:
	return {"difficulty": String(difficulty)}


func _args_from_dict(args: Dictionary) -> void:
	difficulty = SerialUtil.to_string_name(args.get("difficulty"))
