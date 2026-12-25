class_name CoopActor
extends CoopBot
## A CoopBot that does everything version 2.0 has (CoopBrain), in a world of CoopLand.

var brain: CoopBrain = CoopBrain.new()
## Does nothing for so long (--feel).
var still_ticks: int = 0


func _read_input() -> TickInput:
	var started: int = Time.get_ticks_usec()
	var input: TickInput = TickInput.new()
	var state: GameState = GameServer.state
	brain.player_id = player_id
	brain.rng = rng
	brain.done = done
	brain.send = _give
	if still_ticks > 0:
		still_ticks -= 1
		return input
	brain.think(state, state.players[player_id], predicted, input)
	spent_usec += Time.get_ticks_usec() - started
	return input


## Hotbar changes go through the controller, like the number keys.
func _give(cmd: Command) -> void:
	if cmd is SelectHotbarCommand and (cmd as SelectHotbarCommand).index >= 0 and (cmd as SelectHotbarCommand).index < Inventory.HOTBAR_SIZE:
		_select_hotbar((cmd as SelectHotbarCommand).index)
	else:
		GameServer.submit(cmd)
