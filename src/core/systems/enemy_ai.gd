class_name EnemyAI
extends RefCounted
## Enemy AI memory and helpers (SPEC 4.9), used by EnemyAISystem (the state machine)
## and SpawnSystem. Static. Views read an enemy's AI only through the documented keys
## below (or the *_of() readers), never change it.
##
## `EntityState.ai` is JSON-safe: Strings, bools, numbers stored as floats (as they come
## back from a save; read them with SerialUtil) and vectors as [x, y]. EntityState.ai_state
## mirrors ai.state as a StringName.
##
## Keys for views (read-only):
##   "state": String        one of the STATE_* names below;
##   "target": float        id of the player it fights (0 = none);
##   "attack_id": String    the attack being wound up or struck (EnemyDef attack "id";
##                          "" when none), kept during attack and cooldown;
##   "windup_left": float   ticks until the hit lands (state windup; 0 otherwise);
##   "aim": [x, y]          normalized direction of the attack (fixed when the wind-up
##                          starts; melee arcs are centred on it).
## Internal keys: "home" [x, y] (where it idles, wanders and returns to), "until"
## (state.tick at which the current idle/wander/notice/attack/return time is up),
## "wander_to" [x, y], "ready_tick" (state.tick from which it may attack again),
## "next_attack" (index
## into EnemyDef.attacks, rotating), "aim_point" [x, y] (the target's feet centre at the
## wind-up start: projectiles fly there), "hop" (slime hop phase), "detour_left",
## "detour_dir" [x, y] and "side" (stuck fallback), "last_hp" and "hit_tick" (hit
## detection; -1 = never hit), "pack" (pack id = the first member's entity id; 0 = none).
## Blocked chase (EnemyAISystem; written only once used): "path" (feet waypoints
## [[x, y], ...] from plan_path, consumed from the front; only in chase and cooldown),
## "plan_tick" (state.tick of the last plan), "stall_tick" and "stall_dist" (start tick
## and target distance of the current no-progress window).
##
## States:
##   idle      stands at home until `until`, then wanders;
##   wander    walks (WANDER_SPEED_FACTOR of its speed) to a random point within
##             WANDER_RADIUS_PX of home, then idles;
##   notice    a player came within sight_radius_px with line of sight (or hit it):
##             stands NOTICE_TICKS facing it, then chases;
##   chase     steps toward the target at full speed (goblins keep keep_min..max_px),
##             starts the next attack when the target is in its range and in sight
##             (in range or band without sight it keeps closing in);
##   windup    stands facing `aim` for the attack's windup_ticks (the telegraph);
##   attack    the hit landed (melee: arc check at the end of the wind-up; projectile:
##             thrown at `aim_point`); stands ATTACK_RECOVERY_TICKS;
##   cooldown  follows the target like chase but cannot attack before ready_tick, then
##             chases;
##   return    the leash: gives up (target fainted or gone, out of sight, or farther
##             than leash_px() from home) and walks home ignoring players; idles there;
##   flee      HP below flee_below_hp_fraction: runs away from the target until
##             FLEE_SAFE_SIGHT_FACTOR x sight away, then returns home.
## Death is Combat.kill_enemy(); night-only enemies crumble at dawn (EnemyAISystem).

const RNG_STREAM: StringName = &"ai"

const STATE_IDLE: StringName = &"idle"
const STATE_WANDER: StringName = &"wander"
const STATE_NOTICE: StringName = &"notice"
const STATE_CHASE: StringName = &"chase"
const STATE_WINDUP: StringName = &"windup"
const STATE_ATTACK: StringName = &"attack"
const STATE_COOLDOWN: StringName = &"cooldown"
const STATE_RETURN: StringName = &"return"
const STATE_FLEE: StringName = &"flee"
const STATES: Array[StringName] = [STATE_IDLE, STATE_WANDER, STATE_NOTICE, STATE_CHASE, STATE_WINDUP,
		STATE_ATTACK, STATE_COOLDOWN, STATE_RETURN, STATE_FLEE]

const KEY_STATE: String = "state"
const KEY_TARGET: String = "target"
const KEY_ATTACK_ID: String = "attack_id"
const KEY_WINDUP_LEFT: String = "windup_left"
const KEY_AIM: String = "aim"
const KEY_HOME: String = "home"
const KEY_UNTIL: String = "until"
const KEY_WANDER_TO: String = "wander_to"
const KEY_READY_TICK: String = "ready_tick"
const KEY_NEXT_ATTACK: String = "next_attack"
const KEY_AIM_POINT: String = "aim_point"
const KEY_HOP: String = "hop"
const KEY_DETOUR_LEFT: String = "detour_left"
const KEY_DETOUR_DIR: String = "detour_dir"
const KEY_SIDE: String = "side"
const KEY_LAST_HP: String = "last_hp"
const KEY_HIT_TICK: String = "hit_tick"
const KEY_PACK: String = "pack"
const KEY_PATH: String = "path"
const KEY_PLAN_TICK: String = "plan_tick"
const KEY_STALL_TICK: String = "stall_tick"
const KEY_STALL_DIST: String = "stall_dist"

## Idle time before the next wander, drawn from the `ai` stream.
const IDLE_MIN_TICKS: int = 40
const IDLE_MAX_TICKS: int = 120
const WANDER_RADIUS_PX: float = 48.0
const WANDER_SPEED_FACTOR: float = 0.5
## A wander gives up after this many ticks.
const WANDER_MAX_TICKS: int = 60
const NOTICE_TICKS: int = 6
## Unaware enemies look for players once every this many ticks (staggered by id).
const SIGHT_CHECK_TICKS: int = 4
const ATTACK_RECOVERY_TICKS: int = 6
## Leash: gives up beyond LEASH_SIGHT_FACTOR x sight_radius_px from home (a lair boss:
## BOSS_LEASH_PX).
const LEASH_SIGHT_FACTOR: float = 2.0
const BOSS_LEASH_PX: float = 160.0
## Loses its target beyond LOSE_SIGHT_FACTOR x sight_radius_px.
const LOSE_SIGHT_FACTOR: float = 1.5
## A fleeing enemy stops fleeing this far from its target (x sight_radius_px).
const FLEE_SAFE_SIGHT_FACTOR: float = 1.5
## Hit while unaware: takes the nearest player within this factor x sight_radius_px.
const HIT_AGGRO_SIGHT_FACTOR: float = 2.0
## Pack mates within this factor x their sight_radius_px join a pack alert.
const PACK_ALERT_SIGHT_FACTOR: float = 2.0
## Home counts as reached within this distance.
const HOME_REACHED_PX: float = 4.0
## A return home gives up (and makes the current spot home) after this many ticks.
const RETURN_MAX_TICKS: int = 300
## Stuck: a step that moves less than this share of its length.
const STUCK_FRACTION: float = 0.3
## Ticks it keeps a perpendicular detour after getting stuck.
const DETOUR_TICKS: int = 10
## Blocked chase: a chase that got less than STALL_PROGRESS_PX closer over STALL_TICKS
## ticks without line of sight is stalled and plans a path (at most one plan per
## PLAN_INTERVAL_TICKS, found or not); a path is dropped after PATH_MAX_TICKS (then
## planned again if needed).
const STALL_TICKS: int = 20
const STALL_PROGRESS_PX: float = 8.0
const PLAN_INTERVAL_TICKS: int = 40
const PATH_MAX_TICKS: int = 60
## plan_path explores at most this many body positions.
const PATH_MAX_NODES: int = 192
## A waypoint counts as reached this close (feet).
const PATH_ARRIVE_PX: float = 0.5
## A projectile flies its attack range plus this.
const PROJECTILE_EXTRA_RANGE_PX: float = 32.0

const _TPS: float = float(ClockState.TICKS_PER_SECOND)
const _TILE: float = float(WorldMap.TILE_SIZE)
const _PATH_DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const _NO_WAY: Vector2i = Vector2i(-1000000, -1000000)


## Fresh AI memory for `entity` at state.tick `tick`: idle at `home` for a random time
## (stream `rng`), in pack `pack_id` (0 = none), ready to attack. Sets ai_state. Changes
## state.
static func init_ai(entity: EntityState, home: Vector2, pack_id: int, rng: RandomNumberGenerator,
		tick: int) -> void:
	entity.ai = {
		KEY_STATE: String(STATE_IDLE),
		KEY_TARGET: 0.0,
		KEY_ATTACK_ID: "",
		KEY_WINDUP_LEFT: 0.0,
		KEY_AIM: SerialUtil.vec2_to(Vector2(entity.facing)),
		KEY_HOME: SerialUtil.vec2_to(home),
		KEY_UNTIL: float(tick + rng.randi_range(IDLE_MIN_TICKS, IDLE_MAX_TICKS)),
		KEY_WANDER_TO: SerialUtil.vec2_to(home),
		KEY_READY_TICK: 0.0,
		KEY_NEXT_ATTACK: 0.0,
		KEY_AIM_POINT: SerialUtil.vec2_to(home),
		KEY_HOP: 0.0,
		KEY_DETOUR_LEFT: 0.0,
		KEY_DETOUR_DIR: SerialUtil.vec2_to(Vector2.ZERO),
		KEY_SIDE: 1.0,
		KEY_LAST_HP: float(entity.hp),
		KEY_HIT_TICK: -1.0,
		KEY_PACK: float(pack_id),
	}
	entity.ai_state = STATE_IDLE


## True when `entity` has AI memory (init_ai ran).
static func has_ai(entity: EntityState) -> bool:
	return STATES.has(entity.ai_state) and entity.ai.has(KEY_STATE)


# --- Readers (for views and tests) ------------------------------------------------------

## The AI state (EntityState.ai_state, the mirror of ai.state); &"" before init_ai.
static func state_of(entity: EntityState) -> StringName:
	return entity.ai_state


static func target_of(entity: EntityState) -> int:
	return get_int(entity, KEY_TARGET)


static func attack_id_of(entity: EntityState) -> StringName:
	return SerialUtil.to_string_name(entity.ai.get(KEY_ATTACK_ID))


static func windup_left_of(entity: EntityState) -> int:
	return get_int(entity, KEY_WINDUP_LEFT)


static func aim_of(entity: EntityState) -> Vector2:
	return get_vec(entity, KEY_AIM, Vector2(entity.facing))


static func home_of(entity: EntityState) -> Vector2:
	return get_vec(entity, KEY_HOME, entity.position)


static func pack_of(entity: EntityState) -> int:
	return get_int(entity, KEY_PACK)


## state.tick of the last hit it took; -1 = never.
static func hit_tick_of(entity: EntityState) -> int:
	return get_int(entity, KEY_HIT_TICK, -1)


## Hot path: numbers are floats (as stored and as loaded); anything else goes through
## SerialUtil.
static func get_int(entity: EntityState, key: String, fallback: int = 0) -> int:
	var value: Variant = entity.ai.get(key)
	if value is float:
		return int(value)
	return SerialUtil.to_int(value, fallback)


static func get_vec(entity: EntityState, key: String, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	var value: Variant = entity.ai.get(key)
	if value is Array:
		var a: Array = value
		if a.size() == 2 and a[0] is float and a[1] is float:
			return Vector2(a[0], a[1])
	return SerialUtil.vec2_from(value, fallback)


static func set_num(entity: EntityState, key: String, value: float) -> void:
	entity.ai[key] = value


static func set_vec(entity: EntityState, key: String, value: Vector2) -> void:
	entity.ai[key] = SerialUtil.vec2_to(value)


# --- Rules ------------------------------------------------------------------------------

## Pixels per tick at `def`'s speed.
static func step_px(def: EnemyDef) -> float:
	return def.speed / _TPS


## How far from home it may fight before it gives up (see the class comment).
static func leash_px(def: EnemyDef) -> float:
	if def.lair_boss:
		return BOSS_LEASH_PX
	return def.sight_radius_px * LEASH_SIGHT_FACTOR


## The point enemies aim at and measure to on a player: its feet centre.
static func player_center(player: PlayerState) -> Vector2:
	return player.position - Vector2(0.0, Collision.PLAYER_BOX.y * 0.5) # Interaction.feet_center()


## True when the player can be noticed, targeted and hit: not fainted, HP > 0.
static func is_valid_target(player: PlayerState) -> bool:
	return player != null and not player.fainted and player.hp > 0


## True when `attack` reaches a player whose feet centre is `distance` px from the
## enemy's body centre (its body circle touches the attack's range).
static func in_attack_range(attack: Dictionary, distance: float) -> bool:
	return distance <= EnemyDef.attack_range(attack) + Combat.PLAYER_BODY_RADIUS_PX


## True when no sight-blocking tile (Collision.is_tile_blocked_flying: walls, closed
## doors, blocking nodes, footprints, the map edge; not water) lies between `from` and
## `to` (pixels). Walks every tile the segment crosses (grid traversal; through an exact
## corner it steps along x first); the two end tiles are not checked. Visits at most the
## tile distance along x plus along y (callers only ask within sight or attack range).
## Pure.
static func has_line_of_sight(state: GameState, from: Vector2, to: Vector2) -> bool:
	var tile: Vector2i = WorldMap.world_to_tile(from)
	var end: Vector2i = WorldMap.world_to_tile(to)
	if tile == end:
		return true
	var delta: Vector2 = to - from
	var step: Vector2i = Vector2i(signi(end.x - tile.x), signi(end.y - tile.y))
	# Parameter t (0..1 along the segment) of the next vertical / horizontal tile border.
	var t_max_x: float = INF
	var t_delta_x: float = INF
	if step.x != 0:
		var border_x: float = float((tile.x + (1 if step.x > 0 else 0)) * WorldMap.TILE_SIZE)
		t_max_x = (border_x - from.x) / delta.x
		t_delta_x = float(WorldMap.TILE_SIZE) / absf(delta.x)
	var t_max_y: float = INF
	var t_delta_y: float = INF
	if step.y != 0:
		var border_y: float = float((tile.y + (1 if step.y > 0 else 0)) * WorldMap.TILE_SIZE)
		t_max_y = (border_y - from.y) / delta.y
		t_delta_y = float(WorldMap.TILE_SIZE) / absf(delta.y)
	var budget: int = absi(end.x - tile.x) + absi(end.y - tile.y)
	for i: int in budget:
		if t_max_x <= t_max_y:
			tile.x += step.x
			t_max_x += t_delta_x
		else:
			tile.y += step.y
			t_max_y += t_delta_y
		if tile == end:
			return true
		if Collision.is_tile_blocked_flying(state, tile):
			return false
	return true


## The nearest valid player (ties: lowest id) whose feet centre is within `radius` px
## of `from`, with line of sight when `need_sight`; null when none.
## `looking`: the kind of enemy that looks; it does not see a player hidden from it (Stealth).
static func nearest_player(state: GameState, from: Vector2, radius: float, need_sight: bool,
		looking: EnemyDef = null) -> PlayerState:
	var best: PlayerState = null
	var best_dist: float = INF
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		var center: Vector2 = player.position - Vector2(0.0, Collision.PLAYER_BOX.y * 0.5) # player_center()
		var dist: float = from.distance_to(center)
		if dist > radius or dist > best_dist or (dist == best_dist and player_id > best.id):
			continue
		if not is_valid_target(player) or (looking != null and Stealth.is_hidden_from(player, looking)):
			continue
		if need_sight and not has_line_of_sight(state, from, center):
			continue
		best = player
		best_dist = dist
	return best


## Moves `entity` up to `distance` px along `direction` (normalized) with
## Collision.move_and_slide and its box (flying rules when `flying`), sliding along walls.
## When that moves less than STUCK_FRACTION of the step it tries the two perpendicular
## directions (the side that last worked first) and keeps the one that moves for
## DETOUR_TICKS ticks (not with `detour` false: then it only slides). A frozen enemy takes
## shorter steps (StatusEffects). Not for ghosts: EnemyPowers.drift(). Sets position,
## velocity (the displacement) and facing. Changes state.
static func steer(state: GameState, entity: EntityState, direction: Vector2, distance: float,
		flying: bool, detour: bool = true) -> void:
	var start: Vector2 = entity.position
	if not entity.effects.is_empty():
		distance *= StatusEffects.speed_factor(entity)
	if distance <= 0.0 or direction.length_squared() < 0.000001:
		entity.velocity = Vector2.ZERO
		return
	var box: Vector2 = Vector2(entity.radius * 2.0, entity.radius) if entity.radius > 0.0 else Collision.PLAYER_BOX
	var want: Vector2 = direction
	var detour_left: int = get_int(entity, KEY_DETOUR_LEFT) if detour else 0
	if detour_left > 0:
		want = get_vec(entity, KEY_DETOUR_DIR, direction)
		set_num(entity, KEY_DETOUR_LEFT, float(detour_left - 1))
	var moved_to: Vector2 = Collision.move_and_slide(state, start, want * distance, box, flying)
	if detour and moved_to.distance_to(start) < distance * STUCK_FRACTION:
		var side: float = 1.0 if SerialUtil.to_float(entity.ai.get(KEY_SIDE), 1.0) >= 0.0 else -1.0
		for s: float in [side, -side]:
			var perpendicular: Vector2 = direction.orthogonal() * s
			var tried: Vector2 = Collision.move_and_slide(state, start, perpendicular * distance, box, flying)
			if tried.distance_to(start) >= distance * STUCK_FRACTION:
				moved_to = tried
				set_vec(entity, KEY_DETOUR_DIR, perpendicular)
				set_num(entity, KEY_DETOUR_LEFT, float(DETOUR_TICKS))
				set_num(entity, KEY_SIDE, s)
				break
	entity.position = moved_to
	entity.velocity = moved_to - start
	if entity.velocity.length_squared() > 0.000001:
		entity.facing = Combat.cardinal(entity.velocity)


## Shortest way (breadth-first over body positions, 4 directions, at most PATH_MAX_NODES
## explored) for `entity` to a spot whose body centre is within `reach` px of
## `target_center` with line of sight to it; flying rules when `flying`. Body positions
## sit on the tile grid: the box (Enemies.box_of) centred in a block of
## ceil(w / 16) x ceil(h / 16) tiles, which must all be free (so a straight move between
## two neighbouring positions never touches a blocked tile). It starts from the free
## position nearest the body centre. Returns the feet positions to walk through, the
## start position first; empty when it found none. Pure.
static func plan_path(state: GameState, entity: EntityState, target_center: Vector2, reach: float,
		flying: bool) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var box: Vector2 = Enemies.box_of(entity)
	var cells: Vector2i = Vector2i(maxi(1, ceili(box.x / _TILE)), maxi(1, ceili(box.y / _TILE)))
	var center: Vector2 = Enemies.body_center(entity)
	var corner: Vector2 = (center - Vector2(cells) * _TILE * 0.5) / _TILE
	var base: Vector2i = Vector2i(floori(corner.x), floori(corner.y))
	var blocked: Dictionary[Vector2i, bool] = {}
	var start: Vector2i = base
	var start_found: bool = false
	var best: float = INF
	for offset: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
		var anchor: Vector2i = base + offset
		var d: float = _anchor_center(anchor, cells).distance_squared_to(center)
		if d < best and _anchor_free(state, anchor, cells, flying, blocked):
			best = d
			start = anchor
			start_found = true
	if not start_found:
		return out
	# Most bodies fit on one tile: every tile is then asked for once, and needs no cache.
	var one_tile: bool = cells == Vector2i.ONE
	var half: Vector2 = Vector2(cells) * 0.5
	# Where each position was reached from; _NO_WAY for one that is not free.
	var parents: Dictionary[Vector2i, Vector2i] = {start: start}
	var explored: int = 1
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	var goal: Vector2i = start
	var goal_found: bool = false
	while head < queue.size():
		var anchor: Vector2i = queue[head]
		head += 1
		var c: Vector2 = (Vector2(anchor) + half) * _TILE # _anchor_center()
		if c.distance_to(target_center) <= reach and has_line_of_sight(state, c, target_center):
			goal = anchor
			goal_found = true
			break
		if explored >= PATH_MAX_NODES:
			continue
		for dir: Vector2i in _PATH_DIRS:
			var next: Vector2i = anchor + dir
			if parents.has(next):
				continue
			if (Collision.is_tile_blocked_flying(state, next) if flying else Collision.is_tile_blocked(state, next)) \
					if one_tile else not _anchor_free(state, next, cells, flying, blocked):
				parents[next] = _NO_WAY
				continue
			parents[next] = anchor
			queue.append(next)
			explored += 1
			if explored >= PATH_MAX_NODES:
				break
	if not goal_found:
		return out
	var anchor: Vector2i = goal
	while true:
		out.append(_anchor_center(anchor, cells) + Vector2(0.0, box.y * 0.5))
		if anchor == start:
			break
		anchor = parents[anchor]
	out.reverse()
	return out


## Centre of the block of `cells` tiles whose top-left tile is `anchor` (pixels).
static func _anchor_center(anchor: Vector2i, cells: Vector2i) -> Vector2:
	return (Vector2(anchor) + Vector2(cells) * 0.5) * _TILE


## True when every tile of the block is free; `blocked` caches tile results for one plan.
static func _anchor_free(state: GameState, anchor: Vector2i, cells: Vector2i, flying: bool,
		blocked: Dictionary[Vector2i, bool]) -> bool:
	for y: int in cells.y:
		for x: int in cells.x:
			var tile: Vector2i = anchor + Vector2i(x, y)
			if not blocked.has(tile):
				blocked[tile] = Collision.is_tile_blocked_flying(state, tile) if flying \
						else Collision.is_tile_blocked(state, tile)
			if blocked[tile]:
				return false
	return true
