class_name SetBlockCommand
extends Command
## Raises (`active` true) or lowers the shield (SPEC 4.9; rules in Combat: frontal hits
## reduced by the shield's block_fraction for stamina per hit, walking slowed).
##
## Rejected when: the player is unknown; raising while fainted or at 0 HP, or without a
## shield (Combat.active_shield: equipped in the "shield" slot, else held). Lowering is
## always accepted.
##
## Applied: sets PlayerState.blocking; emits `block_changed` {active} only when it
## changed.

const TYPE: StringName = &"set_block"

var active: bool = false


func _init(p_active: bool = false) -> void:
	active = p_active


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	if not active:
		return ""
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if player.mount != 0:
		return "you are riding"
	if Combat.active_shield(player) == null:
		return "no shield"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	if player.blocking == active:
		return []
	player.blocking = active
	return [GameEvent.new(&"block_changed", {"active": active}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"active": active}


func _args_from_dict(args: Dictionary) -> void:
	active = SerialUtil.to_bool(args.get("active"), false)
