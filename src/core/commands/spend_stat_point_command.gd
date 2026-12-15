class_name SpendStatPointCommand
extends Command
## Spends one unspent stat point on `stat` (str / def / vit / agi; SPEC 4.10; rules in
## Progression).
##
## Rejected when: the player is unknown, fainted or at 0 HP; `stat` is not one of
## PlayerState.STAT_KEYS; the player has no stat points.
##
## Applied: the stat +1 (Vitality also raises max HP and HP, Agility max stamina:
## Progression.spend_stat_point); emits `stat_spent` {stat, value, points}.

const TYPE: StringName = &"spend_stat_point"

var stat: StringName = &""


func _init(p_stat: StringName = &"") -> void:
	stat = p_stat


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	return Progression.spend_check(player, stat)


func apply(state: GameState) -> Array[GameEvent]:
	return [Progression.spend_stat_point(state.players[player_id], stat)]


func _args_to_dict() -> Dictionary:
	return {"stat": String(stat)}


func _args_from_dict(args: Dictionary) -> void:
	stat = SerialUtil.to_string_name(args.get("stat"))
