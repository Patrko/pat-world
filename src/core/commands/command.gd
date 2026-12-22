@abstract
class_name Command
extends RefCounted
## A request to change game state. The only way state changes (besides Systems on the
## tick). Submitted to GameServer, applied by Simulation at the start of the next tick:
## validate() first; apply() only when validate() returned "".
##
## A subclass implements type_name() and apply(), usually validate(), and, when it has
## arguments, _args_to_dict()/_args_from_dict(). It must be registered in
## CommandRegistry and constructible with no arguments.

## Player who sent the command. Always 1 in single-player; in a co-op world the host sets
## it for every command it takes from a client.
var player_id: int = 1


## Unique type name, used for serialization.
@abstract func type_name() -> StringName


## True for the commands only the host of a co-op world may create (JoinCommand, SetNameCommand,
## LeaveCommand): GameServer.submit() refuses them and clients can never send them.
func host_only() -> bool:
	return false


## Returns "" when the command can be applied to `state`, else a short rejection reason.
## Must not change state.
func validate(_state: GameState) -> String:
	return ""


## Changes `state` and returns the resulting events. Only called after validate()
## returned "".
@abstract func apply(state: GameState) -> Array[GameEvent]


## Extra events to emit after this command was rejected (Simulation adds them right
## after its `command_rejected` event), e.g. so a client can undo a prediction.
## Called instead of apply(); must not change state.
func on_rejected(_state: GameState) -> Array[GameEvent]:
	return []


func to_dict() -> Dictionary:
	return {
		"type": String(type_name()),
		"player_id": player_id,
		"args": _args_to_dict(),
	}


## Builds the command described by `d` (from to_dict()). Returns null for an unknown
## or malformed command.
static func from_dict(d: Dictionary) -> Command:
	return CommandRegistry.from_dict(d)


## The command's own arguments, JSON-safe.
func _args_to_dict() -> Dictionary:
	return {}


## Reads the command's own arguments. Must accept malformed input (any Variant values)
## without errors; validate() rejects the result.
func _args_from_dict(_args: Dictionary) -> void:
	pass
