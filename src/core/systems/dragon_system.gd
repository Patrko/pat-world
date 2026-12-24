class_name DragonSystem
extends EnemyAISystem
## The dragon (SPEC 11.6), the boss of the lair "dragon_nest": the AI of the enemies whose
## EnemyDef.brain is BRAIN_DRAGON. On the ground it fights like any enemy (EnemyAISystem:
## notice, chase, wind up, strike, leash EnemyAI.BOSS_LEASH_PX around the middle of its
## arena), but which attack comes next depends on the phase, and in the last phase it flies.
## All numbers of the attacks are in its EnemyDef.attacks, found by id.
##
## Phases by share of its full HP (phase_of()): 1 above PHASE_2_BELOW, 2 above
## PHASE_3_BELOW, 3 below. The attacks of a phase come in the order of ROTATIONS:
##   "claw"    an arc in front of it;
##   "tail"    a sweep all around it;
##   "breath"  a long cone of fire that leaves burning ground (attack "fire_ticks").
## Phase 3 also flies, at once and then GROUND_TICKS after every landing:
##   takeoff   TAKEOFF_TICKS on the spot, still open to hits;
##   flying    FLIGHT_TICKS circling over the arena, nothing can hit it. Every BALL_EVERY
##             ticks a "fireball" is marked under each player near it and on BALLS_RANDOM
##             other spots; it falls windup_ticks later on whoever still stands there and
##             leaves burning ground;
##   landing   it comes down where a player stood when the landing began ("shockwave": a
##             circle, windup_ticks), and calls EnemyDef.summons: one helper and one more for
##             every player, at most MAX_HELPERS alive. Then it needs LANDED_TICKS to recover.
##
## Every dangerous area is announced with `danger_area` {entity_id, attack_id, shape
## (&"circle" / &"arc"), position (centre, pixels), radius, direction, arc_degrees, ticks,
## anchored} exactly `ticks` ticks before it hurts. `anchored`: it belongs to a wind-up on
## the dragon's body that `enemy_windup` announced as well. A fireball lands with
## `fireball_landed` {entity_id, position, radius}; claw, tail, breath and shockwave strike
## with `enemy_attacked`. Its states are EntityState.ai_state as for every enemy, plus
## STATE_TAKEOFF, STATE_FLYING and STATE_LANDING.
##
## Several players: every further living player near the arena adds HP_PER_PLAYER of its HP
## (the share it has left stays). It never gets smaller during a fight. Without a target it
## heals REST_HEAL_FRACTION of its HP every REST_TICKS.
##
## EntityState.ai keys: "rotation" (attacks made), "next_flight", "phase_until" (ticks),
## "land_at" [x, y], "marks" [[x, y, tick at which it hits], ...], "rest_tick";
## EntityState.data: "players" and Enemies.KEY_MAX_HP.

const STATE_TAKEOFF: StringName = &"takeoff"
const STATE_FLYING: StringName = &"flying"
const STATE_LANDING: StringName = &"landing"

const CLAW: StringName = &"claw"
const TAIL: StringName = &"tail"
const BREATH: StringName = &"breath"
const SHOCKWAVE: StringName = &"shockwave"
const FIREBALL: StringName = &"fireball"

const PHASE_2_BELOW: float = 0.66
const PHASE_3_BELOW: float = 0.33
const ROTATIONS: Dictionary = {
	1: [CLAW, CLAW, TAIL],
	2: [BREATH, CLAW, TAIL],
	3: [BREATH, TAIL, BREATH, CLAW],
}

const TAKEOFF_TICKS: int = 20
const FLIGHT_TICKS: int = 160
const GROUND_TICKS: int = 360
const LANDED_TICKS: int = 40
const BALL_EVERY: int = 16
const BALLS_RANDOM: int = 2
const FLIGHT_RADIUS_PX: float = 72.0
const FLIGHT_STEP_PX: float = 6.0
const FLIGHT_TURN_PER_TICK: float = 0.06
## Players this near the middle of its arena take part in the fight.
const ARENA_REACH_PX: float = 240.0
const HP_PER_PLAYER: float = 0.6
const MAX_HELPERS: int = 4
const HELPER_HP_FRACTION: float = 0.5
const REST_TICKS: int = 20
const REST_HEAL_FRACTION: float = 0.01

const KEY_ROTATION: String = "rotation"
const KEY_NEXT_FLIGHT: String = "next_flight"
const KEY_PHASE_UNTIL: String = "phase_until"
const KEY_LAND_AT: String = "land_at"
const KEY_MARKS: String = "marks"
const KEY_REST_TICK: String = "rest_tick"
const KEY_PLAYERS: String = "players"


## 1, 2 or 3 (class comment). Pure.
static func phase_of(e: EntityState) -> int:
	var share: float = float(e.hp) / float(Enemies.max_hp(e))
	if share > PHASE_2_BELOW:
		return 1
	return 2 if share > PHASE_3_BELOW else 3


## True while nothing can hit it because it is up in the air. Pure.
static func is_airborne(e: EntityState) -> bool:
	return e.ai_state == STATE_FLYING or e.ai_state == STATE_LANDING


## The attack of `def` with id `id`, {} when it has none. Pure.
static func attack_of(def: EnemyDef, id: StringName) -> Dictionary:
	for attack: Dictionary in def.attacks:
		if EnemyDef.attack_id(attack) == id:
			return attack
	return {}


func _handles(def: EnemyDef) -> bool:
	return def.brain == EnemyDef.BRAIN_DRAGON


func tick(state: GameState) -> Array[GameEvent]:
	# One look per kind: this runs every tick, a dragon is rarely there.
	var seen: Dictionary[StringName, bool] = {}
	for entity_id: int in state.entities:
		var e: EntityState = state.entities[entity_id]
		if e.kind == EntityState.KIND_ENEMY and not seen.has(e.def_id):
			seen[e.def_id] = true
			var def: EnemyDef = Enemies.def_of(e)
			if def != null and _handles(def):
				return super.tick(state)
	return [] as Array[GameEvent]


func _tick_enemy(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator,
		events: Array[GameEvent]) -> void:
	_drop_fireballs(state, e, def, events)
	match e.ai_state:
		STATE_TAKEOFF:
			_takeoff(state, e, events)
		STATE_FLYING:
			_fly(state, e, def, rng, events)
		STATE_LANDING:
			_land(state, e, def, rng, events)
		_:
			var fighting: bool = EnemyAI.target_of(e) != 0
			if fighting:
				_scale_to_players(state, e, def)
			else:
				_rest(state, e)
			var walking: bool = e.ai_state == EnemyAI.STATE_CHASE or e.ai_state == EnemyAI.STATE_COOLDOWN
			if fighting and walking and phase_of(e) == 3 and state.tick >= EnemyAI.get_int(e, KEY_NEXT_FLIGHT) \
					and not StatusEffects.has(e, StatusEffects.STUNNED):
				e.velocity = Vector2.ZERO
				EnemyAI.set_num(e, KEY_PHASE_UNTIL, float(state.tick + TAKEOFF_TICKS))
				_set_state(e, STATE_TAKEOFF, events)
				return
			super._tick_enemy(state, e, def, rng, events)


# --- On the ground ----------------------------------------------------------------------

## The attack it is winding up, else the next one of the phase's rotation.
func _next_attack_index(e: EntityState, def: EnemyDef) -> int:
	var id: StringName = EnemyAI.attack_id_of(e)
	if e.ai_state != EnemyAI.STATE_WINDUP:
		var rotation: Array = ROTATIONS[phase_of(e)]
		id = rotation[posmod(EnemyAI.get_int(e, KEY_ROTATION), rotation.size())]
	for i: int in def.attacks.size():
		if EnemyDef.attack_id(def.attacks[i]) == id:
			return i
	return 0


func _start_windup(state: GameState, e: EntityState, def: EnemyDef, attack: Dictionary, target_center: Vector2,
		events: Array[GameEvent]) -> void:
	super._start_windup(state, e, def, attack, target_center, events)
	events.append(_danger(e, attack, Enemies.body_center(e), EnemyAI.aim_of(e), true))


func _strike(state: GameState, e: EntityState, def: EnemyDef, events: Array[GameEvent]) -> void:
	super._strike(state, e, def, events)
	EnemyAI.set_num(e, KEY_ROTATION, float(EnemyAI.get_int(e, KEY_ROTATION) + 1))


func _scale_to_players(state: GameState, e: EntityState, def: EnemyDef) -> void:
	var count: int = maxi(_players_near(state, e).size(), 1)
	if count <= SerialUtil.to_int(e.data.get(KEY_PLAYERS), 1):
		return
	var old_max: int = Enemies.max_hp(e)
	var new_max: int = roundi(float(Difficulty.hp(state, def.hp)) * (1.0 + HP_PER_PLAYER * float(count - 1)))
	e.data[KEY_PLAYERS] = float(count)
	e.data[Enemies.KEY_MAX_HP] = float(new_max)
	e.hp = ceili(float(e.hp) * float(new_max) / float(old_max))
	EnemyAI.set_num(e, EnemyAI.KEY_LAST_HP, float(e.hp))


func _rest(state: GameState, e: EntityState) -> void:
	if state.tick < EnemyAI.get_int(e, KEY_REST_TICK):
		return
	EnemyAI.set_num(e, KEY_REST_TICK, float(state.tick + REST_TICKS))
	var full: int = Enemies.max_hp(e)
	e.hp = mini(e.hp + ceili(float(full) * REST_HEAL_FRACTION), full)


# --- In the air -------------------------------------------------------------------------

func _takeoff(state: GameState, e: EntityState, events: Array[GameEvent]) -> void:
	e.velocity = Vector2.ZERO
	if state.tick >= EnemyAI.get_int(e, KEY_PHASE_UNTIL):
		EnemyAI.set_num(e, KEY_PHASE_UNTIL, float(state.tick + FLIGHT_TICKS))
		_stay_untouchable(e)
		_set_state(e, STATE_FLYING, events)


func _fly(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator,
		events: Array[GameEvent]) -> void:
	_stay_untouchable(e)
	var home: Vector2 = EnemyAI.home_of(e)
	var start: Vector2 = e.position
	e.position = start.move_toward(home + Vector2.from_angle(float(state.tick) * FLIGHT_TURN_PER_TICK) * FLIGHT_RADIUS_PX,
			FLIGHT_STEP_PX)
	e.velocity = e.position - start
	_face(e, e.velocity)
	var players: Array[PlayerState] = _players_near(state, e)
	var left: int = EnemyAI.get_int(e, KEY_PHASE_UNTIL) - state.tick
	if left <= 0 or players.is_empty():
		_start_landing(state, e, def, players, events)
		return
	if left % BALL_EVERY != 0:
		return
	var ball: Dictionary = attack_of(def, FIREBALL)
	if ball.is_empty():
		return
	for player: PlayerState in players:
		_mark(state, e, ball, EnemyAI.player_center(player), events)
	for i: int in BALLS_RANDOM:
		var away: float = rng.randf_range(16.0, FLIGHT_RADIUS_PX * 1.5)
		_mark(state, e, ball, home + Vector2.from_angle(rng.randf() * TAU) * away, events)


func _mark(state: GameState, e: EntityState, ball: Dictionary, at: Vector2, events: Array[GameEvent]) -> void:
	var marks: Array = SerialUtil.to_array(e.ai.get(KEY_MARKS))
	marks.append([at.x, at.y, float(state.tick + EnemyDef.attack_windup_ticks(ball))])
	e.ai[KEY_MARKS] = marks
	events.append(_danger(e, ball, at, Vector2.DOWN, false))


## The fireballs whose time has come (also after it landed or walked home).
func _drop_fireballs(state: GameState, e: EntityState, def: EnemyDef, events: Array[GameEvent]) -> void:
	if not e.ai.has(KEY_MARKS):
		return
	var ball: Dictionary = attack_of(def, FIREBALL)
	var waiting: Array = []
	for value: Variant in SerialUtil.to_array(e.ai[KEY_MARKS]):
		var mark: Array = SerialUtil.to_array(value)
		if mark.size() != 3 or ball.is_empty():
			continue
		if state.tick < SerialUtil.to_int(mark[2], 0):
			waiting.append(mark)
			continue
		var at: Vector2 = SerialUtil.vec2_from([mark[0], mark[1]])
		events.append(GameEvent.new(&"fireball_landed",
				{"entity_id": e.id, "position": at, "radius": EnemyDef.attack_range(ball)}))
		_hit_circle(state, def, ball, at, events)
		events.append_array(BurningGround.ignite(state, BurningGround.tiles_within(at, EnemyDef.attack_range(ball)),
				EnemyDef.attack_fire_ticks(ball)))
	if waiting.is_empty():
		e.ai.erase(KEY_MARKS)
	else:
		e.ai[KEY_MARKS] = waiting


func _start_landing(state: GameState, e: EntityState, def: EnemyDef, players: Array[PlayerState],
		events: Array[GameEvent]) -> void:
	var box: Vector2 = Enemies.box_of(e)
	var spot: Vector2 = EnemyAI.home_of(e)
	var best: float = INF
	for player: PlayerState in players:
		var there: Vector2 = EnemyAI.player_center(player) + Vector2(0.0, box.y * 0.5)
		if e.position.distance_to(there) < best and spot.distance_to(there) <= EnemyAI.BOSS_LEASH_PX \
				and not Collision.is_box_blocked(state, there, box):
			best = e.position.distance_to(there)
			EnemyAI.set_num(e, EnemyAI.KEY_TARGET, float(player.id))
	if best < INF:
		spot = EnemyAI.player_center(state.players[EnemyAI.target_of(e)]) + Vector2(0.0, box.y * 0.5)
	var wave: Dictionary = attack_of(def, SHOCKWAVE)
	EnemyAI.set_vec(e, KEY_LAND_AT, spot)
	EnemyAI.set_num(e, KEY_PHASE_UNTIL, float(state.tick + EnemyDef.attack_windup_ticks(wave)))
	_set_state(e, STATE_LANDING, events)
	if not wave.is_empty():
		events.append(_danger(e, wave, spot - Vector2(0.0, box.y * 0.5), Vector2.DOWN, false))


func _land(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator,
		events: Array[GameEvent]) -> void:
	_stay_untouchable(e)
	var spot: Vector2 = EnemyAI.get_vec(e, KEY_LAND_AT, EnemyAI.home_of(e))
	var left: int = EnemyAI.get_int(e, KEY_PHASE_UNTIL) - state.tick
	var start: Vector2 = e.position
	e.position = spot if left <= 0 else start + (spot - start) / float(left + 1)
	e.velocity = e.position - start
	if left > 0:
		return
	e.velocity = Vector2.ZERO
	# Something may have been built there meanwhile.
	if Collision.is_box_blocked(state, spot, Enemies.box_of(e)):
		e.position = EnemyAI.home_of(e)
	e.invulnerable_ticks = 0
	events.append(GameEvent.new(&"enemy_attacked", {"entity_id": e.id, "attack_id": SHOCKWAVE}))
	var wave: Dictionary = attack_of(def, SHOCKWAVE)
	if not wave.is_empty():
		_hit_circle(state, def, wave, Enemies.body_center(e), events)
	_call_helpers(state, e, def, rng, events)
	EnemyAI.set_num(e, KEY_NEXT_FLIGHT, float(state.tick + GROUND_TICKS))
	EnemyAI.set_num(e, EnemyAI.KEY_READY_TICK, float(state.tick + LANDED_TICKS))
	EnemyAI.set_num(e, EnemyAI.KEY_UNTIL, float(state.tick + LANDED_TICKS))
	_set_state(e, EnemyAI.STATE_ATTACK, events)


func _call_helpers(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator,
		events: Array[GameEvent]) -> void:
	var helper_def: EnemyDef = ContentDB.enemy(def.summons)
	var players: Array[PlayerState] = _players_near(state, e)
	if helper_def == null or players.is_empty():
		return
	var room: int = MAX_HELPERS
	for enemy: EntityState in Enemies.living(state):
		if enemy.def_id == def.summons and Enemies.is_minor(enemy):
			room -= 1
	var count: int = mini(1 + players.size(), room)
	var box: Vector2 = Enemies.box_for_radius(helper_def.body_radius_px)
	for i: int in count:
		var side: Vector2 = Vector2.from_angle(TAU * float(i) / float(count)) * (e.radius + 20.0)
		var position: Vector2 = e.position + side
		if Collision.is_box_blocked(state, position, box):
			position = e.position
		var helper: EntityState = Enemies.spawn(state, def.summons, position)
		Enemies.make_minor(helper, roundi(float(helper_def.hp) * HELPER_HP_FRACTION))
		EnemyAI.init_ai(helper, EnemyAI.home_of(e), 0, rng, state.tick)
		events.append(SpawnSystem.spawned_event(helper))
		_start_notice(state, helper, helper_def, players[i % players.size()].id, false, events)


# --- Helpers ----------------------------------------------------------------------------

## Hits of the ticks until its next turn are ignored.
func _stay_untouchable(e: EntityState) -> void:
	e.invulnerable_ticks = maxi(e.invulnerable_ticks, 2)


## Living players near the middle of its arena, by id.
func _players_near(state: GameState, e: EntityState) -> Array[PlayerState]:
	var out: Array[PlayerState] = []
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		var player: PlayerState = state.players[player_id]
		if EnemyAI.is_valid_target(player) and player.position.distance_to(EnemyAI.home_of(e)) <= ARENA_REACH_PX:
			out.append(player)
	return out


## Hits every player in the circle of `attack` around `center`; walls do not help against
## what comes from above.
func _hit_circle(state: GameState, def: EnemyDef, attack: Dictionary, center: Vector2,
		events: Array[GameEvent]) -> void:
	var power: int = Difficulty.power(state, roundi(float(def.strength) * EnemyDef.attack_power(attack)))
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		var player: PlayerState = state.players[player_id]
		if EnemyAI.is_valid_target(player) and EnemyAI.in_attack_range(attack, center.distance_to(EnemyAI.player_center(player))):
			_hit_player(state, player, attack, power, center, events)


## Dragon fire does half the damage to a player with a fire potion.
func _hit_player(state: GameState, player: PlayerState, attack: Dictionary, power: int, center: Vector2,
		events: Array[GameEvent]) -> void:
	var is_fire: bool = EnemyDef.attack_effect(attack) == StatusEffects.BURNING
	super(state, player, attack, maxi(1, roundi(float(power) * 0.5)) if is_fire and Buffs.is_fire_proof(player) else power,
			center, events)


func _danger(e: EntityState, attack: Dictionary, position: Vector2, direction: Vector2, anchored: bool) -> GameEvent:
	var arc: float = EnemyDef.attack_arc_degrees(attack)
	return GameEvent.new(&"danger_area", {
		"entity_id": e.id, "attack_id": EnemyDef.attack_id(attack), "shape": &"circle" if arc >= 360.0 else &"arc",
		"position": position, "radius": EnemyDef.attack_range(attack), "direction": direction, "arc_degrees": arc,
		"ticks": EnemyDef.attack_windup_ticks(attack), "anchored": anchored,
	})
