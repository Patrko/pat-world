class_name EnemyAISystem
extends System
## Runs every living enemy's state machine once per tick (SPEC 4.9), in ascending entity
## id; states, keys and tuning are documented in EnemyAI. Randomness only from the RNG
## stream EnemyAI.RNG_STREAM (`ai`). Runs after ProjectileSystem and before
## CooldownSystem (see Combat), so hits it lands use the same invulnerability windows as
## the player's.
##
## Per enemy and tick:
## 1. An enemy without AI memory (created by Enemies.spawn) gets it: idle at its
##    position, no pack. One in an unknown state starts over the same way (its pack
##    kept).
## 2. A night-only enemy (EnemyDef.night_only, skeletons) crumbles when it is not night:
##    removed, `enemy_despawned` {entity_id, def_id, reason: "dawn"}.
## 3. Hit detection: HP below the last tick's means it was hit (ai.hit_tick = tick); an
##    unaware enemy (idle, wander, or returning within its leash) that was hit notices
##    the nearest player within EnemyAI.HIT_AGGRO_SIGHT_FACTOR x sight, sight or not.
##    Unaware enemies look for players (sight radius and line of sight) once every
##    (sight is shorter in fog, Weather.sight_factor)
##    EnemyAI.SIGHT_CHECK_TICKS ticks, on ticks where (tick + entity id) is a multiple
##    of it (bounds the line-of-sight work; a hit is noticed at once). Time slicing:
##    an idle enemy is not processed at all on its other ticks unless it is
##    invulnerable (just hit) or knocked back, so its idle time ends on its next
##    sight-check tick (up to SIGHT_CHECK_TICKS - 1 ticks late).
## 4. The state's rule runs (dispatched on EntityState.ai_state, the mirror of
##    ai.state). While knocked back (forced_ticks_left > 0) it does not walk, but its
##    timers (wind-up included) keep running.
## Movement: EnemyAI.steer at EnemyDef.speed (wander: x WANDER_SPEED_FACTOR) with the
## enemy's box; hop enemies only move during the first hop_move_ticks of every
## hop_move_ticks + hop_rest_ticks ticks they want to move; jitter_degrees turns each
## step by a random angle; flyers use the flying collision rules. `velocity` is the
## displacement of the tick, `facing` its nearest cardinal (or toward the target/aim
## while standing in a fight).
##
## Fights: the target is a player id. Chase and cooldown give up (return) when the
## target is unknown, fainted or at 0 HP, farther than LOSE_SIGHT_FACTOR x sight, or the
## enemy is farther than EnemyAI.leash_px() from home. The next attack is
## EnemyDef.attacks[next_attack], rotating through the list after each strike (the troll
## alternates smash and slam). It starts (wind-up) when the cooldown is over, the target is
## in that attack's range (EnemyAI.in_attack_range) and in line of sight. Chasing stops
## just inside that range; with keep_min/max_px it keeps that band instead (backs off
## when closer than keep_min_px). Without line of sight it neither stops nor backs off
## there (it could never wind up; checked once its cooldown is over): it keeps closing in.
## Blocked chase: closing in that way, or stalled (EnemyAI.STALL_TICKS without getting
## EnemyAI.STALL_PROGRESS_PX closer and no line of sight at the end), it plans a path
## (EnemyAI.plan_path, reach = the attack's range + Combat.PLAYER_BODY_RADIUS_PX - 1, at
## most one plan per EnemyAI.PLAN_INTERVAL_TICKS) to a spot in range and in sight, and
## walks it waypoint by waypoint at full speed (sliding; no detours, no jitter) instead
## of stepping straight at the target. The path is dropped when a step along it is stuck,
## after EnemyAI.PATH_MAX_TICKS, or when the enemy leaves chase and cooldown.
## The strike, when windup_left reaches 0:
## - melee: every valid player whose body circle (Combat.PLAYER_BODY_RADIUS_PX around
##   the feet centre) intersects the sector at the enemy's body centre (radius range_px,
##   centred on ai.aim, arc_degrees wide; 360 = a circle) and is in line of sight is hit
##   with Combat.damage_player (attack power = round(strength x power), source = the
##   body centre; invulnerable players, e.g. dodging, are not hurt);
## - projectile: ProjectileSystem.spawn(TEAM_ENEMY) from the body centre toward
##   ai.aim_point (the target's feet centre when the wind-up started), at
##   projectile_speed_px, range range_px + PROJECTILE_EXTRA_RANGE_PX, same power;
##   `projectile_spawned`. It moves from the next tick on.
## Then it may attack again cooldown_ticks later (ai.ready_tick) and stands in the attack
## state for ATTACK_RECOVERY_TICKS.
## Pack alert (EnemyDef.pack_alert): an enemy that notices a player by itself alerts its
## pack mates (same ai.pack) that are idle or wandering within
## PACK_ALERT_SIGHT_FACTOR x their sight: they notice the same target.
##
## Special kinds: a stunned enemy does nothing (its wind-up waits); a teleporting one
## (EnemyDef.blink_tiles) blinks away in a fight (EnemyPowers.try_blink); an enemy with a
## `brain` belongs to another system (DragonSystem, which extends this one), and so do the
## raiders of a blood moon (RaidSystem, the same way). What an elite does differently is in
## Elites; Difficulty changes the attack power.
##
## Events (global, player_id 0): `enemy_state_changed` {entity_id, state} on every
## state change; `enemy_windup` {entity_id, attack_id, ticks} when a wind-up starts;
## `enemy_attacked` {entity_id, attack_id} when it strikes (before the hit or
## projectile events); `enemy_despawned` (crumbling).

const _UNAWARE: Array[StringName] = [EnemyAI.STATE_IDLE, EnemyAI.STATE_WANDER]

## During a blood moon the raiders belong to RaidSystem, which has true here, and everybody else
## to the other systems.
var for_raiders: bool = false


## True for the enemies this system runs.
func _handles(def: EnemyDef) -> bool:
	return def.brain.is_empty()


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var enemies: Array[EntityState] = Enemies.living(state)
	if enemies.is_empty():
		return events
	var rng: RandomNumberGenerator = state.rng.stream(EnemyAI.RNG_STREAM)
	var moon: bool = state.world.events.moon_active
	var night: bool = state.clock.is_night()
	# The kinds this system runs, looked up once per tick; the others are not in it.
	var defs: Dictionary[StringName, EnemyDef] = {}
	for def_id: StringName in state.enemy_kinds():
		var kind: EnemyDef = ContentDB.enemy(def_id)
		if kind != null and not kind.attacks.is_empty() and _handles(kind):
			defs[def_id] = kind
	for enemy: EntityState in enemies:
		var def: EnemyDef = defs.get(enemy.def_id)
		if def == null or (moon and enemy.ai.has(RaidSystem.KEY_RAID) != for_raiders) or not state.entities.has(enemy.id):
			continue
		# Time slicing: an idle enemy only acts on its sight-check tick, unless it was just
		# hit (a hit sets invulnerable_ticks) or is being knocked back.
		if enemy.ai_state == EnemyAI.STATE_IDLE and (state.tick + enemy.id) % EnemyAI.SIGHT_CHECK_TICKS != 0 \
				and enemy.invulnerable_ticks <= 0 and enemy.forced_ticks_left <= 0 \
				and (night or not def.night_only):
			continue
		if for_raiders and night and RaidSystem.is_waiting(state, enemy):
			continue
		_tick_enemy(state, enemy, def, rng, events)
	return events


func _tick_enemy(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator,
		events: Array[GameEvent]) -> void:
	if e.ai_state.is_empty() or not e.ai.has(EnemyAI.KEY_STATE):
		EnemyAI.init_ai(e, e.position, 0, rng, state.tick)
	if def.night_only and not state.clock.is_night():
		events.append(Enemies.despawn(state, e, Enemies.DESPAWN_DAWN))
		return
	if e.effects.has(StatusEffects.STUNNED):
		e.velocity = Vector2.ZERO
		return
	var last_hp: Variant = e.ai.get(EnemyAI.KEY_LAST_HP)
	var was_hit: bool = false
	if not last_hp is float or last_hp != float(e.hp):
		was_hit = _was_hit(state, e)
	var can_move: bool = e.forced_ticks_left <= 0
	var look: bool = (state.tick + e.id) % EnemyAI.SIGHT_CHECK_TICKS == 0
	e.velocity = Vector2.ZERO
	# The most common ones first.
	match e.ai_state:
		EnemyAI.STATE_WANDER:
			_wander(state, e, def, rng, look, was_hit, can_move, events)
		EnemyAI.STATE_CHASE, EnemyAI.STATE_COOLDOWN:
			_fight(state, e, def, rng, can_move, events)
		EnemyAI.STATE_IDLE:
			_idle(state, e, def, rng, look, was_hit, events)
		EnemyAI.STATE_NOTICE:
			_notice(state, e, def, events)
		EnemyAI.STATE_WINDUP:
			_windup(state, e, def, events)
		EnemyAI.STATE_ATTACK:
			_attack(state, e, events)
		EnemyAI.STATE_RETURN:
			_return(state, e, def, rng, was_hit, can_move, events)
		EnemyAI.STATE_FLEE:
			_flee(state, e, def, rng, can_move, events)
		_:
			# Unknown state (a malformed save): start over, idle where it stands.
			EnemyAI.init_ai(e, e.position, EnemyAI.pack_of(e), rng, state.tick)


## Notes the new HP of `e`; true when it has less than in the tick before.
func _was_hit(state: GameState, e: EntityState) -> bool:
	var last_hp: int = EnemyAI.get_int(e, EnemyAI.KEY_LAST_HP, e.hp)
	if e.hp != last_hp:
		EnemyAI.set_num(e, EnemyAI.KEY_LAST_HP, float(e.hp))
	if e.hp < last_hp:
		EnemyAI.set_num(e, EnemyAI.KEY_HIT_TICK, float(state.tick))
	return e.hp < last_hp


# --- States -----------------------------------------------------------------------------

func _idle(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator, look: bool,
		was_hit: bool, events: Array[GameEvent]) -> void:
	if (look or was_hit) and _try_notice(state, e, def, look, was_hit, events):
		return
	if state.tick >= EnemyAI.get_int(e, EnemyAI.KEY_UNTIL):
		_start_wander(state, e, rng, events)


func _wander(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator, look: bool,
		was_hit: bool, can_move: bool, events: Array[GameEvent]) -> void:
	if (look or was_hit) and _try_notice(state, e, def, look, was_hit, events):
		return
	if look and e.position.distance_to(EnemyAI.home_of(e)) > EnemyAI.leash_px(def):
		_start_return(state, e, events)
		return
	var to_goal: Vector2 = EnemyAI.get_vec(e, EnemyAI.KEY_WANDER_TO, e.position) - e.position
	if state.tick >= EnemyAI.get_int(e, EnemyAI.KEY_UNTIL) or to_goal.length() <= 1.0:
		_start_idle(state, e, rng, events)
		return
	if can_move and _hop_allows_move(e, def):
		_move(state, e, def, rng, to_goal.normalized(),
				minf(_step_px(e, def) * EnemyAI.WANDER_SPEED_FACTOR, to_goal.length()))


func _notice(state: GameState, e: EntityState, def: EnemyDef, events: Array[GameEvent]) -> void:
	var target: PlayerState = _target(state, e)
	if target == null:
		_start_return(state, e, events)
		return
	_face(e, EnemyAI.player_center(target) - Enemies.body_center(e))
	if _should_flee(e, def):
		_set_state(e, EnemyAI.STATE_FLEE, events)
		return
	if state.tick >= EnemyAI.get_int(e, EnemyAI.KEY_UNTIL):
		_set_state(e, EnemyAI.STATE_CHASE, events)


## Chase and cooldown.
func _fight(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator, can_move: bool,
		events: Array[GameEvent]) -> void:
	var target: PlayerState = _target(state, e)
	if target == null or e.position.distance_to(EnemyAI.get_vec(e, EnemyAI.KEY_HOME, e.position)) > EnemyAI.leash_px(def):
		_start_return(state, e, events)
		return
	var center: Vector2 = Enemies.body_center(e)
	var target_center: Vector2 = EnemyAI.player_center(target)
	var dist: float = center.distance_to(target_center)
	if dist > def.sight_radius_px * EnemyAI.LOSE_SIGHT_FACTOR:
		_start_return(state, e, events)
		return
	if _should_flee(e, def):
		_set_state(e, EnemyAI.STATE_FLEE, events)
		return
	if def.blink_tiles > 0 and EnemyPowers.try_blink(state, e, def, dist, rng, events):
		return
	var ready: bool = state.tick >= EnemyAI.get_int(e, EnemyAI.KEY_READY_TICK)
	if ready and e.ai_state == EnemyAI.STATE_COOLDOWN:
		_set_state(e, EnemyAI.STATE_CHASE, events)
	var attack: Dictionary = _next_attack(e, def)
	var in_range: bool = EnemyAI.in_attack_range(attack, dist)
	# Sight only matters where it would wind up or stop walking (in range, in its band),
	# and only once it may attack (during its cooldown it stands there anyway).
	var near: bool = ready and (in_range or dist <= def.keep_max_px)
	var sighted: bool = near and EnemyAI.has_line_of_sight(state, center, target_center)
	if sighted and in_range:
		_start_windup(state, e, def, attack, target_center, events)
		return
	_face(e, target_center - center)
	if can_move:
		_approach(state, e, def, rng, attack, target_center - center, dist, near and not sighted)


func _windup(state: GameState, e: EntityState, def: EnemyDef, events: Array[GameEvent]) -> void:
	var left: int = EnemyAI.windup_left_of(e) - 1
	EnemyAI.set_num(e, EnemyAI.KEY_WINDUP_LEFT, float(maxi(left, 0)))
	if left <= 0:
		_strike(state, e, def, events)


func _attack(state: GameState, e: EntityState, events: Array[GameEvent]) -> void:
	if state.tick >= EnemyAI.get_int(e, EnemyAI.KEY_UNTIL):
		_set_state(e, EnemyAI.STATE_COOLDOWN, events)


func _return(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator, was_hit: bool,
		can_move: bool, events: Array[GameEvent]) -> void:
	var home: Vector2 = EnemyAI.home_of(e)
	if was_hit and e.position.distance_to(home) <= EnemyAI.leash_px(def) \
			and _try_notice(state, e, def, false, true, events):
		return
	var to_home: Vector2 = home - e.position
	if to_home.length() <= EnemyAI.HOME_REACHED_PX:
		_start_idle(state, e, rng, events)
		return
	if state.tick >= EnemyAI.get_int(e, EnemyAI.KEY_UNTIL):
		EnemyAI.set_vec(e, EnemyAI.KEY_HOME, e.position)
		_start_idle(state, e, rng, events)
		return
	if can_move and _hop_allows_move(e, def):
		_move(state, e, def, rng, to_home.normalized(), minf(_step_px(e, def), to_home.length()))


func _flee(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator, can_move: bool,
		events: Array[GameEvent]) -> void:
	var target: PlayerState = _target(state, e)
	if Elites.runs_away(e) and Elites.has_escaped(state, e):
		events.append(Enemies.despawn(state, e, Elites.DESPAWN_ESCAPED))
		return
	if target == null:
		_start_return(state, e, events)
		return
	var away: Vector2 = Enemies.body_center(e) - EnemyAI.player_center(target)
	if away.length() >= def.sight_radius_px * EnemyAI.FLEE_SAFE_SIGHT_FACTOR:
		if Elites.runs_away(e):
			# It does not come back.
			EnemyAI.set_vec(e, EnemyAI.KEY_HOME, e.position)
		_start_return(state, e, events)
		return
	var direction: Vector2 = away.normalized() if away.length_squared() > 0.000001 else -Vector2(e.facing)
	if can_move and _hop_allows_move(e, def):
		_move(state, e, def, rng, direction, _step_px(e, def))


# --- Transitions ------------------------------------------------------------------------

func _set_state(e: EntityState, new_state: StringName, events: Array[GameEvent]) -> void:
	if e.ai_state == new_state:
		return
	if new_state != EnemyAI.STATE_CHASE and new_state != EnemyAI.STATE_COOLDOWN:
		e.ai.erase(EnemyAI.KEY_PATH)
	e.ai[EnemyAI.KEY_STATE] = String(new_state)
	e.ai_state = new_state
	events.append(GameEvent.new(&"enemy_state_changed", {"entity_id": e.id, "state": new_state}))


func _start_idle(state: GameState, e: EntityState, rng: RandomNumberGenerator, events: Array[GameEvent]) -> void:
	EnemyAI.set_num(e, EnemyAI.KEY_UNTIL,
			float(state.tick + rng.randi_range(EnemyAI.IDLE_MIN_TICKS, EnemyAI.IDLE_MAX_TICKS)))
	EnemyAI.set_num(e, EnemyAI.KEY_TARGET, 0.0)
	EnemyAI.set_num(e, EnemyAI.KEY_WINDUP_LEFT, 0.0)
	e.ai[EnemyAI.KEY_ATTACK_ID] = ""
	_set_state(e, EnemyAI.STATE_IDLE, events)


func _start_wander(state: GameState, e: EntityState, rng: RandomNumberGenerator, events: Array[GameEvent]) -> void:
	var angle: float = rng.randf() * TAU
	var distance: float = rng.randf_range(EnemyAI.WANDER_RADIUS_PX * 0.25, EnemyAI.WANDER_RADIUS_PX)
	EnemyAI.set_vec(e, EnemyAI.KEY_WANDER_TO, EnemyAI.home_of(e) + Vector2.from_angle(angle) * distance)
	EnemyAI.set_num(e, EnemyAI.KEY_UNTIL, float(state.tick + EnemyAI.WANDER_MAX_TICKS))
	_set_state(e, EnemyAI.STATE_WANDER, events)


func _start_return(state: GameState, e: EntityState, events: Array[GameEvent]) -> void:
	EnemyAI.set_num(e, EnemyAI.KEY_TARGET, 0.0)
	EnemyAI.set_num(e, EnemyAI.KEY_WINDUP_LEFT, 0.0)
	EnemyAI.set_num(e, EnemyAI.KEY_UNTIL, float(state.tick + EnemyAI.RETURN_MAX_TICKS))
	_set_state(e, EnemyAI.STATE_RETURN, events)


## Notices the nearest valid player in sight (`by_sight`), else, when `was_hit`, the
## nearest within HIT_AGGRO_SIGHT_FACTOR x sight. True when it noticed one.
func _try_notice(state: GameState, e: EntityState, def: EnemyDef, by_sight: bool, was_hit: bool,
		events: Array[GameEvent]) -> bool:
	var center: Vector2 = Enemies.body_center(e)
	var seen: PlayerState = null
	if by_sight:
		seen = EnemyAI.nearest_player(state, center, def.sight_radius_px * Weather.sight_factor(state, center), true, def)
	if seen == null and was_hit:
		seen = EnemyAI.nearest_player(state, center, def.sight_radius_px * EnemyAI.HIT_AGGRO_SIGHT_FACTOR, false, def)
	if seen == null:
		return false
	_start_notice(state, e, def, seen.id, true, events)
	return true


func _start_notice(state: GameState, e: EntityState, def: EnemyDef, target_id: int, alert_pack: bool,
		events: Array[GameEvent]) -> void:
	EnemyAI.set_num(e, EnemyAI.KEY_TARGET, float(target_id))
	EnemyAI.set_num(e, EnemyAI.KEY_UNTIL, float(state.tick + EnemyAI.NOTICE_TICKS))
	var target: PlayerState = state.players.get(target_id)
	if target != null:
		_face(e, EnemyAI.player_center(target) - Enemies.body_center(e))
	_set_state(e, EnemyAI.STATE_NOTICE, events)
	var pack: int = EnemyAI.pack_of(e)
	if not alert_pack or not def.pack_alert or pack == 0:
		return
	for other: EntityState in Enemies.living(state):
		if other.id == e.id or EnemyAI.pack_of(other) != pack or not _UNAWARE.has(EnemyAI.state_of(other)):
			continue
		var other_def: EnemyDef = Enemies.def_of(other)
		if other_def == null \
				or other.position.distance_to(e.position) > other_def.sight_radius_px * EnemyAI.PACK_ALERT_SIGHT_FACTOR:
			continue
		_start_notice(state, other, other_def, target_id, false, events)


func _start_windup(state: GameState, e: EntityState, def: EnemyDef, attack: Dictionary, target_center: Vector2,
		events: Array[GameEvent]) -> void:
	var to_target: Vector2 = target_center - Enemies.body_center(e)
	var aim: Vector2 = to_target.normalized() if to_target.length_squared() > 0.000001 else Vector2(e.facing)
	var attack_id: StringName = EnemyDef.attack_id(attack)
	var ticks: int = EnemyDef.attack_windup_ticks(attack)
	EnemyAI.set_vec(e, EnemyAI.KEY_AIM, aim)
	EnemyAI.set_vec(e, EnemyAI.KEY_AIM_POINT, target_center)
	EnemyAI.set_num(e, EnemyAI.KEY_WINDUP_LEFT, float(ticks))
	e.ai[EnemyAI.KEY_ATTACK_ID] = String(attack_id)
	_face(e, aim)
	_set_state(e, EnemyAI.STATE_WINDUP, events)
	events.append(GameEvent.new(&"enemy_windup", {"entity_id": e.id, "attack_id": attack_id, "ticks": ticks}))
	if ticks <= 0:
		_strike(state, e, def, events)


## The strike at the end of the wind-up (see the class comment).
func _strike(state: GameState, e: EntityState, def: EnemyDef, events: Array[GameEvent]) -> void:
	var index: int = _next_attack_index(e, def)
	var attack: Dictionary = Elites.attack_of(e, def.attacks[index])
	var attack_id: StringName = EnemyDef.attack_id(attack)
	EnemyAI.set_num(e, EnemyAI.KEY_WINDUP_LEFT, 0.0)
	events.append(GameEvent.new(&"enemy_attacked", {"entity_id": e.id, "attack_id": attack_id}))
	var power: int = Difficulty.power(state, roundi(float(def.strength) * EnemyDef.attack_power(attack)))
	var center: Vector2 = Enemies.body_center(e)
	var aim: Vector2 = EnemyAI.aim_of(e)
	if EnemyDef.attack_kind(attack) == EnemyDef.ATTACK_PROJECTILE:
		var to_point: Vector2 = EnemyAI.get_vec(e, EnemyAI.KEY_AIM_POINT, center + aim) - center
		var direction: Vector2 = to_point if to_point.length_squared() > 0.000001 else aim
		var projectile: EntityState = ProjectileSystem.spawn(state, ProjectileSystem.TEAM_ENEMY, e.id,
				EnemyDef.attack_projectile_item(attack), center, direction, EnemyDef.attack_projectile_speed(attack),
				EnemyDef.attack_range(attack) + EnemyAI.PROJECTILE_EXTRA_RANGE_PX, power, 0.0)
		ProjectileSystem.set_effect(projectile, EnemyDef.attack_effect(attack),
				EnemyDef.attack_effect_chance(attack), EnemyDef.attack_effect_ticks(attack))
		events.append(ProjectileSystem.spawned_event(projectile))
	else:
		var reach: float = EnemyDef.attack_range(attack)
		var arc: float = EnemyDef.attack_arc_degrees(attack)
		var ids: Array[int] = []
		ids.assign(state.players.keys())
		ids.sort()
		for player_id: int in ids:
			var player: PlayerState = state.players[player_id]
			if not EnemyAI.is_valid_target(player):
				continue
			var player_center: Vector2 = EnemyAI.player_center(player)
			if Combat.sector_hits_circle(center, aim, reach, arc, player_center, Combat.PLAYER_BODY_RADIUS_PX) \
					and EnemyAI.has_line_of_sight(state, center, player_center):
				var before: int = events.size()
				_hit_player(state, player, attack, power, center, events)
				if Elites.is_elite(e):
					events.append_array(Elites.after_hit(state, e, player, events.slice(before)))
		events.append_array(Pets.strike(state, center, aim, reach, arc, power))
		var fire: int = EnemyDef.attack_fire_ticks(attack)
		if fire > 0:
			events.append_array(BurningGround.ignite(state, _tiles_in_sector(state, center, aim, reach, arc), fire))
	EnemyAI.set_num(e, EnemyAI.KEY_READY_TICK, float(state.tick + EnemyDef.attack_cooldown_ticks(attack)))
	EnemyAI.set_num(e, EnemyAI.KEY_NEXT_ATTACK, float((index + 1) % def.attacks.size()))
	EnemyAI.set_num(e, EnemyAI.KEY_UNTIL, float(state.tick + EnemyAI.ATTACK_RECOVERY_TICKS))
	_set_state(e, EnemyAI.STATE_ATTACK, events)


# --- Helpers ----------------------------------------------------------------------------

## `attack` lands on `player` from `center`: damage, then its status effect.
func _hit_player(state: GameState, player: PlayerState, attack: Dictionary, power: int, center: Vector2,
		events: Array[GameEvent]) -> void:
	var hit: Array[GameEvent] = Combat.damage_player(state, player.id, power, center)
	events.append_array(hit)
	events.append_array(StatusEffects.from_hit(state, player, hit, EnemyDef.attack_effect(attack),
			EnemyDef.attack_effect_chance(attack), EnemyDef.attack_effect_ticks(attack)))


## The tiles whose centre lies in the sector and in line of sight from `center`.
func _tiles_in_sector(state: GameState, center: Vector2, aim: Vector2, reach: float, arc: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for tile: Vector2i in BurningGround.tiles_within(center, reach):
		var tile_center: Vector2 = WorldState.tile_center(tile)
		if Combat.sector_hits_circle(center, aim, reach, arc, tile_center, 0.0) \
				and EnemyAI.has_line_of_sight(state, center, tile_center):
			out.append(tile)
	return out


## The target player when it is still valid, else null.
func _target(state: GameState, e: EntityState) -> PlayerState:
	var player: PlayerState = state.players.get(EnemyAI.get_int(e, EnemyAI.KEY_TARGET))
	if not EnemyAI.is_valid_target(player):
		return null
	return player if player.buffs.is_empty() or not Stealth.is_hidden_from(player, Enemies.def_of(e)) else null


## Pixels per tick `e` can walk: its kind's speed and its own power (Elites).
func _step_px(e: EntityState, def: EnemyDef) -> float:
	return EnemyAI.step_px(def) * Elites.speed_factor(e, def) if Elites.is_elite(e) else EnemyAI.step_px(def)


func _should_flee(e: EntityState, def: EnemyDef) -> bool:
	if def.flee_below_hp_fraction <= 0.0 and not Elites.is_elite(e):
		return false
	return Elites.runs_away(e) or def.flee_below_hp_fraction > 0.0 and float(e.hp) < def.flee_below_hp_fraction * float(Enemies.max_hp(e))


func _next_attack_index(e: EntityState, def: EnemyDef) -> int:
	return posmod(EnemyAI.get_int(e, EnemyAI.KEY_NEXT_ATTACK), def.attacks.size())


func _next_attack(e: EntityState, def: EnemyDef) -> Dictionary:
	return Elites.attack_of(e, def.attacks[_next_attack_index(e, def) if def.attacks.size() > 1 else 0])


## Moves toward (or, with a keep band, away from) the target `to_target` (body centre
## to feet centre, length `dist`) for this tick (see the class comment). `unseen`: ready
## to attack and in its range or band, but without line of sight; then it neither stops
## nor backs off (it could never wind up there) but closes in at full step.
func _approach(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator, attack: Dictionary,
		to_target: Vector2, dist: float, unseen: bool) -> void:
	var toward: Vector2 = to_target / dist if dist > 0.001 else Vector2(e.facing)
	var step: float = _step_px(e, def)
	var direction: Vector2 = Vector2.ZERO
	var distance: float = 0.0
	if unseen:
		direction = toward
		distance = minf(step, dist)
	elif def.keep_max_px > 0.0:
		if dist < def.keep_min_px:
			direction = -toward
			distance = step
		elif dist > def.keep_max_px:
			direction = toward
			distance = minf(step, dist - def.keep_max_px + 1.0)
	else:
		var stop: float = maxf(EnemyDef.attack_range(attack) + Combat.PLAYER_BODY_RADIUS_PX - 1.0, 0.0)
		if dist > stop:
			direction = toward
			distance = minf(step, dist - stop)
	if distance > 0.0 and _hop_allows_move(e, def):
		if direction == toward and _path_step(state, e, def, attack, to_target, dist, unseen):
			return
		_move(state, e, def, rng, direction, distance)


## Blocked chase (see the class comment): one step along the planned path, planning one
## first when it is `unseen` or stalled. False when it has no path (then it steps
## straight at the target). Changes state.
func _path_step(state: GameState, e: EntityState, def: EnemyDef, attack: Dictionary, to_target: Vector2,
		dist: float, unseen: bool) -> bool:
	if def.move_style == EnemyDef.MOVE_GHOST:
		return false
	# Nearly always: no path, and too soon to say that it is stuck (_stalled()).
	if not unseen and not e.ai.has(EnemyAI.KEY_PATH) \
			and state.tick - EnemyAI.get_int(e, EnemyAI.KEY_STALL_TICK, -1000000) < EnemyAI.STALL_TICKS:
		return false
	var flying: bool = def.move_style == EnemyDef.MOVE_FLY
	var path_value: Variant = e.ai.get(EnemyAI.KEY_PATH)
	var path: Array = path_value if path_value is Array else []
	var planned_at: int = EnemyAI.get_int(e, EnemyAI.KEY_PLAN_TICK, -1000000)
	if not path.is_empty() and state.tick >= planned_at + EnemyAI.PATH_MAX_TICKS:
		path = []
	if path.is_empty():
		e.ai.erase(EnemyAI.KEY_PATH)
		var center: Vector2 = Enemies.body_center(e)
		if not (unseen or _stalled(state, e, dist, center, center + to_target)) \
				or state.tick < planned_at + EnemyAI.PLAN_INTERVAL_TICKS:
			return false
		EnemyAI.set_num(e, EnemyAI.KEY_PLAN_TICK, float(state.tick))
		e.ai.erase(EnemyAI.KEY_STALL_TICK)
		var reach: float = maxf(EnemyDef.attack_range(attack) + Combat.PLAYER_BODY_RADIUS_PX - 1.0, 0.0)
		for waypoint: Vector2 in EnemyAI.plan_path(state, e, center + to_target, reach, flying):
			path.append(SerialUtil.vec2_to(waypoint))
		if path.is_empty():
			return false
		e.ai[EnemyAI.KEY_PATH] = path
		EnemyAI.set_num(e, EnemyAI.KEY_DETOUR_LEFT, 0.0)
	while not path.is_empty() and e.position.distance_to(SerialUtil.vec2_from(path[0])) <= EnemyAI.PATH_ARRIVE_PX:
		path.pop_front()
	if path.is_empty():
		e.ai.erase(EnemyAI.KEY_PATH)
		return false
	var to_waypoint: Vector2 = SerialUtil.vec2_from(path[0]) - e.position
	var step: float = minf(_step_px(e, def), to_waypoint.length())
	var start: Vector2 = e.position
	EnemyAI.steer(state, e, to_waypoint / to_waypoint.length(), step, flying, false)
	if e.position.distance_to(start) < step * EnemyAI.STUCK_FRACTION:
		e.ai.erase(EnemyAI.KEY_PATH)
	elif e.position.distance_to(SerialUtil.vec2_from(path[0])) <= EnemyAI.PATH_ARRIVE_PX:
		path.pop_front()
	return true


## Counts the no-progress window of a chase step (see the class comment): true at the
## end of a window in which it got less than STALL_PROGRESS_PX closer to the target
## (`dist` away now) and has no line of sight from `center` to `target_center`. Writes
## the window keys only when a window starts.
func _stalled(state: GameState, e: EntityState, dist: float, center: Vector2, target_center: Vector2) -> bool:
	var since: int = state.tick - EnemyAI.get_int(e, EnemyAI.KEY_STALL_TICK, -1000000)
	if since < EnemyAI.STALL_TICKS:
		return false
	var stalled: bool = since <= EnemyAI.STALL_TICKS * 2 \
			and dist > SerialUtil.to_float(e.ai.get(EnemyAI.KEY_STALL_DIST), 0.0) - EnemyAI.STALL_PROGRESS_PX \
			and not EnemyAI.has_line_of_sight(state, center, target_center)
	EnemyAI.set_num(e, EnemyAI.KEY_STALL_TICK, float(state.tick))
	EnemyAI.set_num(e, EnemyAI.KEY_STALL_DIST, dist)
	return stalled


## Hop enemies: counts the hop phase and returns true during its moving part. Others:
## always true.
func _hop_allows_move(e: EntityState, def: EnemyDef) -> bool:
	if def.move_style != EnemyDef.MOVE_HOP:
		return true
	var phase: int = EnemyAI.get_int(e, EnemyAI.KEY_HOP)
	EnemyAI.set_num(e, EnemyAI.KEY_HOP, float((phase + 1) % (def.hop_move_ticks + def.hop_rest_ticks)))
	return phase < def.hop_move_ticks


## One step along `direction`, turned by the def's jitter.
func _move(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator, direction: Vector2,
		distance: float) -> void:
	var dir: Vector2 = direction
	if def.jitter_degrees > 0.0:
		dir = dir.rotated(deg_to_rad(rng.randf_range(-def.jitter_degrees, def.jitter_degrees)))
	if def.move_style == EnemyDef.MOVE_GHOST:
		EnemyPowers.drift(state, e, dir, distance)
	else:
		EnemyAI.steer(state, e, dir, distance, def.move_style == EnemyDef.MOVE_FLY)


func _face(e: EntityState, direction: Vector2) -> void:
	if direction.is_finite() and direction.length_squared() > 0.000001:
		e.facing = Combat.cardinal(direction)
