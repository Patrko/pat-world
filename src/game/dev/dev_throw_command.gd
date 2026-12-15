class_name DevThrowCommand
extends Command
## Dev only (combat sandbox, task 16a): an enemy-team projectile (a goblin spear by
## default) thrown from `from` toward `target` at Combat.PROJECTILE_SPEED_PX with attack
## power `power`, owned by enemy entity `owner_id`. It goes through the simulation like
## a goblin's throw will (ProjectileSystem flies it this tick, after MotionSystem), so a
## hit on the player (Combat.damage_player: damage, block, knockback from the next
## tick) is the real rule path. Not registered in CommandRegistry: never saved.

const TYPE: StringName = &"dev_throw"

var from: Vector2 = Vector2.ZERO
var target: Vector2 = Vector2.ZERO
var owner_id: int = 0
var power: int = 6
var def_id: StringName = &"goblin_spear"
var range_px: float = 160.0


func _init(p_from: Vector2 = Vector2.ZERO, p_target: Vector2 = Vector2.ZERO, p_owner_id: int = 0,
		p_power: int = 6) -> void:
	from = p_from
	target = p_target
	owner_id = p_owner_id
	power = p_power


func type_name() -> StringName:
	return TYPE


func validate(_state: GameState) -> String:
	if not from.is_finite() or not target.is_finite() or from == target:
		return "bad throw"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var projectile: EntityState = ProjectileSystem.spawn(state, ProjectileSystem.TEAM_ENEMY, owner_id, def_id,
			from, (target - from).normalized(), Combat.PROJECTILE_SPEED_PX, range_px, power, 0.0)
	return [ProjectileSystem.spawned_event(projectile)]
