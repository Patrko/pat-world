class_name RaidSystem
extends EnemyAISystem
## The AI of raiders: the enemies of a blood moon's waves (BloodMoon, SPEC 11.7). A raider
## (EntityState.ai has KEY_RAID) does not idle, wander or go home: it marches to a player or a
## player's home, breaks what somebody built in its way, and fights like any other enemy
## (EnemyAISystem) once it sees a player.
##
## Marching (ai state `wander`):
## - The goal is looked for every GOAL_TICKS: the nearest player, or for every BASE_SHARE-th
##   raider first the nearest home (spawn point: the bed) until it has been there. Only
##   EnemyAI.nearest_player() decides which players it knows of.
## - It walks straight at the goal (EnemyAI.steer) and hits the first structure right in front
##   of it that stops it: walls, doors, gates and fences at once, other things only when it
##   does not get on. Structures.damage() with its attack power x SMASH_FACTOR, wound up like
##   any attack (`enemy_windup`, `enemy_attacked`), one hit per attack cooldown. Near its goal
##   it goes through a hole or an open door instead when it finds one.
## - When it gets no nearer over STALL_CHECK_TICKS, trees or water are in the way: it plans a
##   short way around them (EnemyAI.plan_path, at most one per PLAN_TICKS and raider). One
##   that does not get nearer LOST_CHECKS times, far from every player, gives up:
##   `enemy_despawned` reason "lost".
## NPCs and their houses are never hurt.

const KEY_RAID: String = "raid"
## Values of KEY_RAID: goes for a player / for a home first.
const FOR_PLAYER: float = 1.0
const FOR_HOME: float = 2.0
## Structure tile it hits [x, y], while it winds up.
const KEY_SMASH: String = "smash"
## Set while something stands in its way.
const KEY_BLOCKED: String = "blocked"
const KEY_GOAL: String = "goal"
const KEY_NEAREST: String = "nearest"
const KEY_STALLS: String = "stalls"

const BASE_SHARE: int = 3
## It looks at what is in front of it this often.
const PROBE_TICKS: int = 4
const GOAL_TICKS: int = 20
const GOAL_RADIUS_PX: float = 80.0 * 16.0
const HOME_REACHED: float = 24.0
const SMASH_FACTOR: float = 0.35
const SMASH_REACH_PX: float = 5.0
const STALL_CHECK_TICKS: int = 40
const NEARER_PX: float = 10.0
## Not 3 x STALL_CHECK_TICKS: the turns of _check_way() would always be the same one.
const PLAN_TICKS: int = 80
## This near to its goal it looks for an open door or a hole before it breaks a wall.
const HOLE_RADIUS_PX: float = 12.0 * 16.0
const HOLE_PLAN_TICKS: int = 300
const PLAN_AHEAD_PX: float = 96.0
const PLAN_REACH_PX: float = 20.0
const LOST_CHECKS: int = 15
const LOST_DISTANCE_PX: float = 12.0 * 16.0
const DESPAWN_LOST: String = "lost"


static func is_raider(entity: EntityState) -> bool:
	return entity.ai.has(KEY_RAID)


## Makes `entity` (with AI memory) a raider. Changes state.
static func enlist(entity: EntityState) -> void:
	entity.ai[KEY_RAID] = FOR_HOME if entity.id % BASE_SHARE == 0 else FOR_PLAYER
	entity.ai[EnemyAI.KEY_STATE] = String(EnemyAI.STATE_WANDER)
	entity.ai_state = EnemyAI.STATE_WANDER


func tick(state: GameState) -> Array[GameEvent]:
	if not state.world.events.moon_active:
		return [] as Array[GameEvent]
	return super.tick(state)


func _init() -> void:
	for_raiders = true


## True for a raider before a wall that does nothing in this tick: it neither looks nor tries again
## (_wander()), stands still and was not hit. Most of them, most of the time.
static func is_waiting(state: GameState, e: EntityState) -> bool:
	if not e.ai.has(KEY_BLOCKED) or e.ai_state != EnemyAI.STATE_WANDER:
		return false
	var turn: int = state.tick + e.id
	return turn % EnemyAI.SIGHT_CHECK_TICKS != 0 and turn % PROBE_TICKS != 0 and e.velocity == Vector2.ZERO \
			and e.ai.get(EnemyAI.KEY_LAST_HP) == float(e.hp)


# --- Instead of idling, wandering and going home ----------------------------------------

func _idle(_state: GameState, e: EntityState, _def: EnemyDef, _rng: RandomNumberGenerator, _look: bool,
		_was_hit: bool, events: Array[GameEvent]) -> void:
	_set_state(e, EnemyAI.STATE_WANDER, events)


func _return(_state: GameState, e: EntityState, _def: EnemyDef, _rng: RandomNumberGenerator, _was_hit: bool,
		_can_move: bool, events: Array[GameEvent]) -> void:
	_set_state(e, EnemyAI.STATE_WANDER, events)


func _start_return(_state: GameState, e: EntityState, events: Array[GameEvent]) -> void:
	EnemyAI.set_num(e, EnemyAI.KEY_TARGET, 0.0)
	EnemyAI.set_num(e, EnemyAI.KEY_WINDUP_LEFT, 0.0)
	_forget_way(e)
	_set_state(e, EnemyAI.STATE_WANDER, events)


## Its leash starts where it saw the player.
func _start_notice(state: GameState, e: EntityState, def: EnemyDef, target_id: int, alert_pack: bool,
		events: Array[GameEvent]) -> void:
	EnemyAI.set_vec(e, EnemyAI.KEY_HOME, e.position)
	_forget_way(e)
	super._start_notice(state, e, def, target_id, alert_pack, events)


func _forget_way(e: EntityState) -> void:
	for key: String in [KEY_GOAL, KEY_NEAREST, KEY_STALLS, KEY_BLOCKED, EnemyAI.KEY_PATH]:
		e.ai.erase(key)


func _wander(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator, look: bool,
		was_hit: bool, can_move: bool, events: Array[GameEvent]) -> void:
	var probes: bool = (state.tick + e.id) % PROBE_TICKS == 0
	if not look and not was_hit and not probes and e.ai.has(KEY_BLOCKED):
		return
	if (look or was_hit) and _try_notice(state, e, def, look, was_hit, events):
		return
	if not e.ai.has(KEY_GOAL) or (state.tick + e.id) % GOAL_TICKS == 0:
		_choose_goal(state, e)
	var center: Vector2 = Enemies.body_center(e)
	var to_goal: Vector2 = EnemyAI.get_vec(e, KEY_GOAL, center) - center
	var distance: float = to_goal.length()
	if distance <= HOME_REACHED:
		if EnemyAI.get_int(e, KEY_RAID) == int(FOR_HOME):
			e.ai[KEY_RAID] = FOR_PLAYER
			e.ai.erase(KEY_GOAL)
		return
	if (state.tick + e.id) % STALL_CHECK_TICKS == 0 and _check_way(state, e, distance, events):
		return
	if not can_move:
		return
	var stalls: int = EnemyAI.get_int(e, KEY_STALLS)
	var toward: Vector2 = to_goal / distance
	if _follow_way(state, e, def):
		return
	if not probes:
		if not e.ai.has(KEY_BLOCKED) and _hop_allows_move(e, def):
			_move(state, e, def, rng, toward, minf(_step_px(e, def), distance))
		return
	var tile: Vector2i = blocking_tile(state, e, toward, stalls > 0)
	if tile == Structures.NOWHERE:
		e.ai.erase(KEY_BLOCKED)
	else:
		e.ai[KEY_BLOCKED] = 1.0
		if distance <= HOLE_RADIUS_PX and _plan_way(state, e, center + to_goal, HOLE_PLAN_TICKS):
			return
		_face(e, WorldState.tile_center(tile) - center)
		if state.tick >= EnemyAI.get_int(e, EnemyAI.KEY_READY_TICK):
			_start_smash(state, e, def, tile, events)
		return
	if _hop_allows_move(e, def):
		_move(state, e, def, rng, toward, minf(_step_px(e, def), distance))


## Where it goes now (class comment).
func _choose_goal(state: GameState, e: EntityState) -> void:
	var center: Vector2 = Enemies.body_center(e)
	var player: PlayerState = EnemyAI.nearest_player(state, center, GOAL_RADIUS_PX, false, Enemies.def_of(e))
	if player != null and EnemyAI.get_int(e, KEY_RAID) != int(FOR_HOME):
		EnemyAI.set_vec(e, KEY_GOAL, EnemyAI.player_center(player))
		return
	var best: Vector2 = center
	var best_distance: float = INF
	for player_id: int in state.players:
		var home: Vector2 = Interaction.feet_center(state.players[player_id].spawn_point)
		if home.distance_to(center) < best_distance:
			best = home
			best_distance = home.distance_to(center)
	EnemyAI.set_vec(e, KEY_GOAL, best)


## Every STALL_CHECK_TICKS: does it get nearer? Plans a way around when not. True when it gave
## up and is gone.
func _check_way(state: GameState, e: EntityState, distance: float, events: Array[GameEvent]) -> bool:
	var before: float = SerialUtil.to_float(e.ai.get(KEY_NEAREST), INF)
	if distance <= before - NEARER_PX:
		EnemyAI.set_num(e, KEY_NEAREST, distance)
		e.ai.erase(KEY_STALLS)
		return false
	if not e.ai.has(KEY_NEAREST):
		EnemyAI.set_num(e, KEY_NEAREST, distance)
	var stalls: int = EnemyAI.get_int(e, KEY_STALLS) + 1
	EnemyAI.set_num(e, KEY_STALLS, float(stalls))
	var center: Vector2 = Enemies.body_center(e)
	if stalls >= LOST_CHECKS and EnemyAI.nearest_player(state, center, LOST_DISTANCE_PX, false) == null:
		events.append(Enemies.despawn(state, e, DESPAWN_LOST))
		return true
	var toward: Vector2 = (EnemyAI.get_vec(e, KEY_GOAL, center) - center) / distance
	# Straight ahead first, then a bit to one side, then to the other.
	var turn: float = [0.0, 0.7, -0.7][stalls % 3]
	_plan_way(state, e, center + toward.rotated(turn) * minf(PLAN_AHEAD_PX, distance), PLAN_TICKS)
	return false


## Plans a way to `target_center`, not sooner than `every_ticks` after its last plan and not
## while it follows one. True when it has a new one.
func _plan_way(state: GameState, e: EntityState, target_center: Vector2, every_ticks: int) -> bool:
	if e.ai.has(EnemyAI.KEY_PATH) or state.tick < EnemyAI.get_int(e, EnemyAI.KEY_PLAN_TICK, -1000000) + every_ticks:
		return false
	EnemyAI.set_num(e, EnemyAI.KEY_PLAN_TICK, float(state.tick))
	var path: Array = []
	for waypoint: Vector2 in EnemyAI.plan_path(state, e, target_center, PLAN_REACH_PX, Enemies.is_flying(e)):
		path.append(SerialUtil.vec2_to(waypoint))
	if path.is_empty():
		return false
	e.ai[EnemyAI.KEY_PATH] = path
	return true


## One step along the planned way; false when there is none.
func _follow_way(state: GameState, e: EntityState, def: EnemyDef) -> bool:
	if not e.ai.has(EnemyAI.KEY_PATH):
		return false
	var path: Array = SerialUtil.to_array(e.ai[EnemyAI.KEY_PATH])
	while not path.is_empty() and e.position.distance_to(SerialUtil.vec2_from(path[0])) <= EnemyAI.PATH_ARRIVE_PX:
		path.pop_front()
	if path.is_empty():
		e.ai.erase(EnemyAI.KEY_PATH)
		return false
	if not _hop_allows_move(e, def):
		return true
	var to_waypoint: Vector2 = SerialUtil.vec2_from(path[0]) - e.position
	var step: float = minf(_step_px(e, def), to_waypoint.length())
	var start: Vector2 = e.position
	if def.move_style == EnemyDef.MOVE_GHOST:
		EnemyPowers.drift(state, e, to_waypoint / to_waypoint.length(), step)
	else:
		EnemyAI.steer(state, e, to_waypoint / to_waypoint.length(), step, def.move_style == EnemyDef.MOVE_FLY, false)
	if e.position.distance_to(start) < step * EnemyAI.STUCK_FRACTION:
		e.ai.erase(EnemyAI.KEY_PATH)
	return true


## A raider that lost sight of the player behind a wall marches on (and breaks the wall).
func _fight(state: GameState, e: EntityState, def: EnemyDef, rng: RandomNumberGenerator, can_move: bool,
		events: Array[GameEvent]) -> void:
	var target: PlayerState = _target(state, e)
	if target != null and (state.tick + e.id) % GOAL_TICKS == 0 \
			and not EnemyAI.has_line_of_sight(state, Enemies.body_center(e), EnemyAI.player_center(target)):
		_start_return(state, e, events)
		return
	super._fight(state, e, def, rng, can_move, events)


# --- Breaking things --------------------------------------------------------------------

## The tile right in front of `e` (going `toward`) with a structure that stops it, or
## Structures.NOWHERE. Things that are no walls, doors or fences only with `anything`. Pure.
static func blocking_tile(state: GameState, e: EntityState, toward: Vector2, anything: bool) -> Vector2i:
	var def: EnemyDef = Enemies.def_of(e)
	if def == null or def.move_style == EnemyDef.MOVE_GHOST or state.world.structures.is_empty():
		return Structures.NOWHERE
	var center: Vector2 = Enemies.body_center(e)
	var box: Vector2 = Enemies.box_of(e)
	var half: Vector2 = box * 0.5 + Vector2(SMASH_REACH_PX, SMASH_REACH_PX)
	var upright: bool = absf(toward.y) > absf(toward.x)
	for i: int in 2:
		# Not what it only walks along.
		if i == 1 and minf(absf(toward.x), absf(toward.y)) < 0.35:
			break
		# The way it goes most first, then the other one.
		var ahead: Vector2 = Vector2(0.0, signf(toward.y) * half.y) if upright == (i == 0) \
				else Vector2(signf(toward.x) * half.x, 0.0)
		# The middle of its front, then the two corners.
		var front: Vector2 = center + ahead
		var side: Vector2 = box * 0.45 * (Vector2.DOWN if ahead.x != 0.0 else Vector2.RIGHT)
		for point: Vector2 in [front, front + side, front - side]:
			var tile: Vector2i = WorldMap.world_to_tile(point)
			if not state.world.structures.has(tile) or not state.world.structure_blocks(tile):
				continue
			if anything or is_barrier(state.world.structure_def_at(tile)):
				return tile
	return Structures.NOWHERE


## Walls, windows, doors, gates, fences and hedges. Pure.
static func is_barrier(def: StructureDef) -> bool:
	return def != null and not def.connect_group.is_empty()


func _start_smash(state: GameState, e: EntityState, def: EnemyDef, tile: Vector2i, events: Array[GameEvent]) -> void:
	EnemyAI.set_vec(e, KEY_SMASH, Vector2(tile))
	_start_windup(state, e, def, _next_attack(e, def), WorldState.tile_center(tile), events)


func _strike(state: GameState, e: EntityState, def: EnemyDef, events: Array[GameEvent]) -> void:
	if not e.ai.has(KEY_SMASH):
		super._strike(state, e, def, events)
		return
	var tile: Vector2i = Vector2i(EnemyAI.get_vec(e, KEY_SMASH, Vector2(Structures.NOWHERE)))
	e.ai.erase(KEY_SMASH)
	var attack: Dictionary = _next_attack(e, def)
	EnemyAI.set_num(e, EnemyAI.KEY_WINDUP_LEFT, 0.0)
	events.append(GameEvent.new(&"enemy_attacked", {"entity_id": e.id, "attack_id": EnemyDef.attack_id(attack)}))
	if state.world.structure_blocks(tile):
		var power: float = float(def.strength) * EnemyDef.attack_power(attack) * SMASH_FACTOR
		events.append_array(Structures.damage(state, tile, Difficulty.power(state, roundi(power)), e.def_id))
	# It got something done: that is no standing still.
	e.ai.erase(KEY_STALLS)
	EnemyAI.set_num(e, EnemyAI.KEY_READY_TICK, float(state.tick + EnemyDef.attack_cooldown_ticks(attack)))
	EnemyAI.set_num(e, EnemyAI.KEY_UNTIL, float(state.tick + EnemyAI.ATTACK_RECOVERY_TICKS))
	_set_state(e, EnemyAI.STATE_ATTACK, events)
