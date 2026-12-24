class_name AttackCommand
extends Command
## One attack with the held item along `aim` (SPEC 4.9; rules in Combat): a melee
## weapon or tool swings its arc, a ranged weapon (bow) fires one of its ammo items as a
## projectile, anything else swings the fists. `aim` is the direction (normalized; zero
## = the facing); it also turns the player to the nearest cardinal direction.
##
## Rejected when: the player is unknown, fainted or at 0 HP; aim is not finite; the
## action cooldown is running (shared with gathering); a ranged weapon has no ammo in
## the inventory; stamina < the weapon's stamina_cost.
##
## Applied: spends the stamina, sets the action cooldown to the weapon's
## swing_cooldown_ticks, emits `attack_swung` {aim, item (item id, &"" = fists),
## ranged}, then the hits (Combat.melee_strike: `enemy_hit`, `enemy_killed`,
## `xp_gained`) or the shot (Combat.fire: `projectile_spawned`, `inventory_changed`).

const TYPE: StringName = &"attack"

var aim: Vector2 = Vector2.ZERO


func _init(p_aim: Vector2 = Vector2.ZERO) -> void:
	aim = p_aim


func type_name() -> StringName:
	return TYPE


func validate(state: GameState) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if not aim.is_finite():
		return "aim is not finite"
	if player.action_cooldown_ticks > 0:
		return "action on cooldown"
	var weapon: Combat.Weapon = Combat.weapon_of(player)
	if weapon.is_ranged() and not player.inventory.has(weapon.ammo_item):
		return "no ammo"
	if player.stamina < weapon.stamina_cost:
		return "not enough stamina"
	return ""


func apply(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	var weapon: Combat.Weapon = Combat.weapon_of(player)
	var direction: Vector2 = Combat.direction_or_facing(aim, player.facing)
	SurvivalSystem.spend_stamina(player, weapon.stamina_cost)
	player.action_cooldown_ticks = weapon.cooldown_ticks
	player.facing = Combat.cardinal(direction)
	events.append(GameEvent.new(&"attack_swung",
			{"aim": direction, "item": weapon.item_id, "ranged": weapon.is_ranged()}, player_id))
	if weapon.is_ranged():
		events.append_array(Combat.fire(state, player, weapon, direction))
	else:
		events.append_array(Combat.melee_strike(state, player, direction, weapon.reach_px, weapon.arc_degrees,
				Combat.attack_power(player, weapon), weapon))
	return events


func _args_to_dict() -> Dictionary:
	return {"aim": SerialUtil.vec2_to(aim)}


func _args_from_dict(args: Dictionary) -> void:
	aim = SerialUtil.vec2_from(args.get("aim"), Vector2(NAN, NAN))
