extends Node
## Autoload `GameServer`: the single authority that runs the Simulation.
##
## Views read `state` (never change it), call `submit(command)` to request changes and
## listen to the signals. Runs the simulation at a fixed 20 Hz from _process with an
## accumulator, catching up at most MAX_STEPS_PER_FRAME steps per frame (older backlog
## is dropped). Every event is emitted on `event`; events with a typed signal are also
## emitted on it, after `event`.

## Every event, in the order the simulation produced it.
signal event(e: GameEvent)
## A player's selected hotbar slot changed.
signal hotbar_changed(player_id: int, index: int)
## The day phase changed (ClockState.PHASE_*).
signal phase_changed(phase: StringName)
## A new in-game day started (at 05:00).
signal day_started(day: int)
## A submitted command was rejected; `command` is its type name.
signal command_rejected(player_id: int, command: StringName, reason: String)
## A MoveCommand was rejected: the player's authoritative position, to snap back to.
signal position_corrected(player_id: int, position: Vector2)
## A player's HP reached 0; it ignores moves until it respawns.
signal player_fainted(player_id: int)
## A fainted player respawned at `position` (its spawn point).
signal player_respawned(player_id: int, position: Vector2)
## A player's hunger reached 0; it now loses HP over time.
signal starving_started(player_id: int)

const STEP_SECONDS: float = 1.0 / ClockState.TICKS_PER_SECOND
const MAX_STEPS_PER_FRAME: int = 5
## Seed of the game started automatically until the main menu exists (task 21).
const DEFAULT_SEED: int = 1

## Current game state, for reading only. Null before a game exists.
var state: GameState:
	get:
		return null if _sim == null else _sim.state
	set(_value):
		push_error("GameServer.state is read-only; submit a Command instead.")

var _sim: Simulation = null
var _accumulator: float = 0.0


func _ready() -> void:
	if _sim == null:
		new_game(DEFAULT_SEED)


## Starts a new game for `world_seed`, replacing the current one.
func new_game(world_seed: int) -> void:
	_sim = Simulation.new_game(world_seed)
	_accumulator = 0.0


## Queues `cmd` for the next tick. Ignored when no game is running.
func submit(cmd: Command) -> void:
	if _sim == null:
		push_warning("GameServer.submit: no game running; command ignored.")
		return
	_sim.submit(cmd)


func _process(delta: float) -> void:
	if _sim == null:
		return
	_accumulator += delta
	var steps: int = 0
	while _accumulator >= STEP_SECONDS and steps < MAX_STEPS_PER_FRAME:
		_accumulator -= STEP_SECONDS
		steps += 1
		_dispatch(_sim.step())
	if _accumulator >= STEP_SECONDS:
		_accumulator = 0.0


func _dispatch(events: Array[GameEvent]) -> void:
	for e: GameEvent in events:
		event.emit(e)
		match e.type:
			&"hotbar_changed":
				hotbar_changed.emit(e.player_id, SerialUtil.to_int(e.data.get("index"), 0))
			&"phase_changed":
				phase_changed.emit(SerialUtil.to_string_name(e.data.get("phase")))
			&"day_started":
				day_started.emit(SerialUtil.to_int(e.data.get("day"), 0))
			&"command_rejected":
				command_rejected.emit(e.player_id, SerialUtil.to_string_name(e.data.get("command")),
						str(e.data.get("reason", "")))
			&"position_corrected":
				position_corrected.emit(e.player_id, _vec2(e.data.get("position")))
			&"player_fainted":
				player_fainted.emit(e.player_id)
			&"player_respawned":
				player_respawned.emit(e.player_id, _vec2(e.data.get("position")))
			&"starving_started":
				starving_started.emit(e.player_id)


static func _vec2(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	return Vector2.ZERO
