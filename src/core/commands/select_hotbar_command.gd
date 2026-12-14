class_name SelectHotbarCommand
extends Command
## Selects hotbar slot `index` (0..Inventory.HOTBAR_SIZE - 1) for the player.
## Emits `hotbar_changed` {index}.

const TYPE: StringName = &"select_hotbar"

var index: int = 0


func _init(p_index: int = 0) -> void:
	index = p_index


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if index < 0 or index >= Inventory.HOTBAR_SIZE:
		return "hotbar index out of range"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	state.players[player_id].hotbar_index = index
	return [GameEvent.new(&"hotbar_changed", {"index": index}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"index": index}


func _args_from_dict(args: Dictionary) -> void:
	index = SerialUtil.to_int(args.get("index"), -1)
