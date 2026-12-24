class_name AttackCommand
extends Command
## One attack with the held item along `aim` (SPEC 4.9; rules in Combat): a melee
## weapon or tool swings its arc, a ranged weapon (bow) fires one of its ammo items as a
## projectile, anything else swings the fists. `aim` is the direction (normalized; zero
## = the facing); it also turns the player to the nearest cardinal direction.
##
## Weapons with an ItemDef.attack_style (bombs, staffs, boomerang, hook...) attack in their
## own way: SpecialWeapons. `distance` is how many pixels away the aimed place is, for a bomb;
## 0 = as far as it goes. It is cut to the weapon's reach.
##
## Any attack ends the player's invisibility (Stealth.reveal), and a hit that lands uses up
## the sure critical hit of a shadow step.
##
## Rejected when: SpecialWeapons.check() has a reason (no charges, boomerang in the air,
## nothing to grab); the player is unknown, fainted or at 0 HP; aim is not finite; the
## action cooldown is running (shared with gathering); a ranged weapon has no ammo in
## the inventory; stamina < the weapon's stamina_cost.
##
## Applied: spends the stamina, sets the action cooldown to the weapon's
## swing_cooldown_ticks, emits `attack_swung` {aim, item (item id, &"" = fists),
## ranged, style (ItemDef.attack_style)}, then the hits (Combat.melee_strike: `enemy_hit`, `enemy_killed`,
## `xp_gained`) or the shot (Combat.fire: `projectile_spawned`, `inventory_changed`).

const TYPE: StringName = &"attack"

var aim: Vector2 = Vector2.ZERO
var distance: int = 0


func _init(p_aim: Vector2 = Vector2.ZERO, p_distance: int = 0) -> void:
	aim = p_aim
	distance = p_distance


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
	if distance < 0:
		return "bad distance"
	if player.action_cooldown_ticks > 0:
		return "action on cooldown"
	var weapon: Combat.Weapon = Combat.weapon_of(player)
	if weapon.is_ranged() and weapon.ammo_id.is_empty():
		return "no ammo"
	if player.stamina < weapon.stamina_cost:
		return "not enough stamina"
	return SpecialWeapons.check(state, player, weapon, player.position,
			Combat.direction_or_facing(aim, player.facing))


func apply(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	var weapon: Combat.Weapon = Combat.weapon_of(player)
	var direction: Vector2 = Combat.direction_or_facing(aim, player.facing)
	SurvivalSystem.spend_stamina(player, weapon.stamina_cost)
	player.action_cooldown_ticks = weapon.cooldown_ticks
	player.facing = Combat.cardinal(direction)
	events.append(GameEvent.new(&"attack_swung",
			{"aim": direction, "item": weapon.item_id,
			"ranged": weapon.is_ranged() or SpecialWeapons.is_far_item(weapon.def), "style": weapon.style()}, player_id))
	if weapon.style() != ItemDef.STYLE_GRAPPLE:
		events.append_array(Stealth.reveal(player))
	if not weapon.style().is_empty():
		events.append_array(SpecialWeapons.attack(state, player, weapon, direction, float(distance)))
	elif weapon.is_ranged():
		events.append_array(Combat.fire(state, player, weapon, direction))
	else:
		events.append_array(Combat.melee_strike(state, player, direction, weapon.reach_px, weapon.arc_degrees,
				Combat.attack_power(player, weapon), weapon))
	# A shot took the critical hit with it (ProjectileSystem's crit_chance).
	if Combat.landed(events) or (weapon.is_ranged() or SpecialWeapons.is_far_item(weapon.def)):
		player.sure_crit_ticks = 0
	return events


func _args_to_dict() -> Dictionary:
	return {"aim": SerialUtil.vec2_to(aim), "distance": distance}


func _args_from_dict(args: Dictionary) -> void:
	aim = SerialUtil.vec2_from(args.get("aim"), Vector2(NAN, NAN))
	distance = SerialUtil.to_int(args.get("distance"), 0)
