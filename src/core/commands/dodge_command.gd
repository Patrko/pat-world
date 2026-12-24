class_name DodgeCommand
extends Command
## A dodge (SPEC 4.9): a dash of Motion.DODGE_DISTANCE_PX along `direction` over
## Motion.DASH_TICKS ticks with collision (MotionSystem; first step this tick), with
## Combat.DODGE_INVULNERABLE_TICKS of invulnerability. `direction` zero = the facing;
## the player turns to its nearest cardinal direction. MoveCommands during the dash are
## accepted without moving. Client prediction: Motion.predict_dodge / step_forced.
##
## Rejected when: the player is unknown, fainted or at 0 HP; direction is not finite;
## a forced motion (dash, knockback) is running; the dodge cooldown is running;
## stamina < Combat.DODGE_STAMINA_COST.
##
## Applied: spends the stamina, dodge cooldown Combat.DODGE_COOLDOWN_TICKS, starts the
## dash, emits `dodged` {direction (normalized), position (start)}.

const TYPE: StringName = &"dodge"

var direction: Vector2 = Vector2.ZERO


func _init(p_direction: Vector2 = Vector2.ZERO) -> void:
	direction = p_direction


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if not direction.is_finite():
		return "direction is not finite"
	if player.mount != 0:
		return "you are riding"
	if player.forced_ticks_left > 0:
		return "already dashing"
	if player.dodge_cooldown_ticks > 0:
		return "dodge on cooldown"
	if player.stamina < Combat.DODGE_STAMINA_COST:
		return "not enough stamina"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var dir: Vector2 = Combat.direction_or_facing(direction, player.facing)
	SurvivalSystem.spend_stamina(player, Combat.DODGE_STAMINA_COST)
	player.dodge_cooldown_ticks = Combat.DODGE_COOLDOWN_TICKS
	player.invulnerable_ticks = maxi(player.invulnerable_ticks, Combat.DODGE_INVULNERABLE_TICKS)
	player.facing = Combat.cardinal(dir)
	Motion.start(player, Motion.dodge_motion(dir), Motion.DASH_TICKS)
	return [GameEvent.new(&"dodged", {"direction": dir, "position": player.position}, player_id)]


func _args_to_dict() -> Dictionary:
	return {"direction": SerialUtil.vec2_to(direction)}


func _args_from_dict(args: Dictionary) -> void:
	direction = SerialUtil.vec2_from(args.get("direction"), Vector2(NAN, NAN))
