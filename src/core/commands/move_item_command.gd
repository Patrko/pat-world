class_name MoveItemCommand
extends Command
## Moves the stack in inventory slot `from` onto slot `to` (Inventory.move(): move,
## merge up to max_stack, or swap).
##
## Rejected when: the player is unknown or fainted; a slot is out of range; the slots
## are the same; `from` is empty. Emits `inventory_changed`.

const TYPE: StringName = &"move_item"

var from: int = 0
var to: int = 0


func _init(p_from: int = 0, p_to: int = 0) -> void:
	from = p_from
	to = p_to


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted:
		return "player fainted"
	if from < 0 or from >= Inventory.SIZE or to < 0 or to >= Inventory.SIZE:
		return "slot out of range"
	if from == to:
		return "same slot"
	if player.inventory.get_slot(from) == null:
		return "slot empty"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	state.players[player_id].inventory.move(from, to)
	return [GameEvent.new(&"inventory_changed", {}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"from": from, "to": to}


func _args_from_dict(args: Dictionary) -> void:
	from = SerialUtil.to_int(args.get("from"), -1)
	to = SerialUtil.to_int(args.get("to"), -1)
