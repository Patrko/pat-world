class_name AnimalSystem
extends System
## What animals do by themselves (SPEC 11.3; rules in Animals, companions in Pets, horses
## in Riding). Runs after SpawnSystem, so after every movement. Randomness only from the
## stream Animals.RNG_STREAM.
##
## Every tick: day starts since the last one (WorldState.animal_day; Animals.process_day),
## ridden animals to their riders (Riding.sync), every SLOW_TICKS eggs (Pets.hatch) and
## babies (Animals.breed), then each animal that is not ridden, in ascending id:
## - farther than SIM_RADIUS_TILES from every player: nothing (a following companion still
##   comes along);
## - a companion: Pets.act;
## - a tamed one walks to a player within CALL_RADIUS_TILES who holds its food, and lives
##   where it stops; else it wanders within HOME_RADIUS_TILES of its home;
## - a wild one runs from whoever hit it or its herd, shy kinds also from players who sprint
##   or ride within SHY_RADIUS_TILES; else it wanders around.
## Fences, walls and closed doors stop them like everybody (Collision).
##
## Spawning (when WorldState.enemy_spawning is on), every SPAWN_TICKS: wild ones farther than
## DESPAWN_TILES from every player leave; by day each player with fewer than CAP wild ones
## within CAP_RADIUS_TILES gets up to TRIES tries for a group, MIN..MAX_DISTANCE_TILES away
## from the player and not in anybody's view, on the kind's ground, not in an enclosed place.
## A new game starts with some groups (place_start_groups).
##
## `EntityState.ai_state` for views: STATE_* below. `ai` keys (numbers as floats): "until",
## "wander_to", "flee_until", "flee_from", "calm_until", "hit_tick", the EnemyAI detour keys
## and Pets' own.

const STATE_IDLE: StringName = &"idle"
const STATE_WANDER: StringName = &"wander"
const STATE_EAT: StringName = &"eat"
const STATE_FLEE: StringName = &"flee"
const STATE_FOLLOW: StringName = &"follow"
const STATE_FIGHT: StringName = &"fight"
## A companion that has no health left lies down for a while.
const STATE_DOWN: StringName = &"down"

const KEY_UNTIL: String = "until"
const KEY_WANDER_TO: String = "wander_to"
const KEY_FLEE_UNTIL: String = "flee_until"
const KEY_FLEE_FROM: String = "flee_from"
const KEY_CALM_UNTIL: String = "calm_until"
const KEY_HIT_TICK: String = "hit_tick"

const SIM_RADIUS_TILES: float = 34.0
const HOME_RADIUS_TILES: float = 5.0
const WILD_RADIUS_TILES: float = 4.0
const CALL_RADIUS_TILES: float = 8.0
## Stops this close to the player it follows (feet).
const CALL_STOP_PX: float = 22.0
const SHY_RADIUS_TILES: float = 5.0
const SHY_FLEE_TICKS: int = 50
const HIT_FLEE_TICKS: int = 90
const IDLE_MIN_TICKS: int = 40
const IDLE_MAX_TICKS: int = 160
const WANDER_MAX_TICKS: int = 120
const EAT_TICKS: int = 50
const EAT_CHANCE: float = 0.35
## A fed wild one does not mind players for this long (10 s).
const CALM_TICKS: int = 200
const SLOW_TICKS: int = 20
## Day starts processed at most after a long time.
const MAX_DAYS: int = 10

const SPAWN_TICKS: int = 60
const CAP: int = 8
const CAP_RADIUS_TILES: float = 32.0
## Outside the 30 x 17 tiles a player sees.
const MIN_DISTANCE_TILES: float = 17.0
const MAX_DISTANCE_TILES: float = 26.0
const TRIES: int = 4
const DESPAWN_TILES: float = 42.0
const RECENT_HIT_TICKS: int = 600
## Groups of a new game and how far from the start they stand.
const START_GROUPS: int = 5
const START_MIN_TILES: float = 12.0
const START_MAX_TILES: float = 30.0
const START_TRIES: int = 400

const _TILE: float = float(WorldMap.TILE_SIZE)
const _TPS: float = float(ClockState.TICKS_PER_SECOND)


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var world: WorldState = state.world
	if world.map == null:
		return events
	events.append_array(_new_days(state))
	events.append_array(Riding.sync(state))
	if (state.tick + 1) % SLOW_TICKS == 0:
		events.append_array(Pets.hatch(state))
		events.append_array(Animals.breed(state))
	# Looked up once: every animal asks for them.
	var holding: Dictionary[StringName, Array] = _players_holding(state)
	var runners: Array[PlayerState] = _runners(state)
	for animal: EntityState in Animals.all(state):
		if animal.forced_ticks_left > 0:
			continue
		if _is_resting(animal, state.tick, holding, runners):
			animal.velocity = Vector2.ZERO
		elif Animals.rider_of(animal) == 0:
			_act(state, animal, holding, runners, events)
	if world.enemy_spawning and (state.tick + 1) % SPAWN_TICKS == 0:
		events.append_array(despawn_far(state))
		if not state.clock.is_night():
			var enclosed: Dictionary[Vector2i, bool] = {}
			for player_id: int in _player_ids(state):
				var player: PlayerState = state.players[player_id]
				if EnemyAI.is_valid_target(player):
					events.append_array(spawn_around(state, player, enclosed))
	return events


func _new_days(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var world: WorldState = state.world
	var today: int = state.clock.day
	if world.animal_day < 0 or world.animal_day > today:
		world.animal_day = today
	for i: int in mini(today - world.animal_day, MAX_DAYS):
		events.append_array(Animals.process_day(state))
	world.animal_day = today
	return events


# --- Behaviour --------------------------------------------------------------------------

## True for an animal that stands or eats until later: _act() would do nothing. (Only a runner
## could startle a wild one, only its food call a tamed one; companions always have something to
## do.) Most animals of a world, most of the time.
static func _is_resting(animal: EntityState, tick_now: int, holding: Dictionary[StringName, Array],
		runners: Array[PlayerState]) -> bool:
	if animal.ai_state != STATE_IDLE and animal.ai_state != STATE_EAT:
		return false
	var until: Variant = animal.ai.get(KEY_UNTIL)
	if not until is float or tick_now >= int(until):
		return false
	if not Animals.is_tamed(animal):
		return not animal.ai.has(KEY_FLEE_UNTIL) \
				and (runners.is_empty() or (tick_now + animal.id) % EnemyAI.SIGHT_CHECK_TICKS != 0)
	var def: AnimalDef = ContentDB.animal(animal.def_id)
	return def != null and not def.companion and not holding.has(def.food) and Animals.rider_of(animal) == 0


func _act(state: GameState, animal: EntityState, holding: Dictionary[StringName, Array],
		runners: Array[PlayerState], events: Array[GameEvent]) -> void:
	var def: AnimalDef = ContentDB.animal(animal.def_id)
	if def == null:
		return
	var tamed: bool = Animals.is_tamed(animal)
	if tamed and def.companion and Pets.act(state, animal, def, events):
		return
	if not is_near_player(state, animal.position, SIM_RADIUS_TILES):
		animal.velocity = Vector2.ZERO
		return
	if tamed:
		var caller: PlayerState = _caller(holding, animal, def)
		if caller != null:
			walk_to(state, animal, caller.position, CALL_STOP_PX, maxf(def.flee_speed, def.speed) / _TPS, def.flying)
			animal.ai_state = STATE_FOLLOW
			Animals.set_home(animal, animal.position)
			return
		wander(state, animal, def, 1.0 if def.companion else HOME_RADIUS_TILES)
		return
	if EnemyAI.get_int(animal, KEY_FLEE_UNTIL) > state.tick:
		var away: Vector2 = animal.position - EnemyAI.get_vec(animal, KEY_FLEE_FROM, animal.position)
		if away.length_squared() < 0.0001:
			away = Vector2(animal.facing)
		EnemyAI.steer(state, animal, away.normalized(), def.flee_speed / _TPS, def.flying)
		animal.ai_state = STATE_FLEE
		Animals.set_home(animal, animal.position)
		return
	if def.shy and not runners.is_empty() and (state.tick + animal.id) % EnemyAI.SIGHT_CHECK_TICKS == 0 \
			and EnemyAI.get_int(animal, KEY_CALM_UNTIL) <= state.tick:
		var runner: PlayerState = _runner_near(runners, animal)
		if runner != null:
			start_flee(state, animal, runner.position, SHY_FLEE_TICKS)
	wander(state, animal, def, WILD_RADIUS_TILES)


## Stands, eats and walks around within `radius_tiles` of its home. Changes state.
static func wander(state: GameState, animal: EntityState, def: AnimalDef, radius_tiles: float) -> void:
	var until: int = EnemyAI.get_int(animal, KEY_UNTIL)
	if animal.ai_state == STATE_WANDER:
		var to: Vector2 = EnemyAI.get_vec(animal, KEY_WANDER_TO, animal.position) - animal.position
		var step: float = def.speed / _TPS
		if to.length() > step and state.tick < until:
			EnemyAI.steer(state, animal, to.normalized(), step, def.flying, false)
			if animal.velocity.length() >= step * EnemyAI.STUCK_FRACTION:
				return
		_rest(state, animal)
		return
	animal.velocity = Vector2.ZERO
	if animal.ai_state != STATE_IDLE and animal.ai_state != STATE_EAT:
		_rest(state, animal)
		return
	if state.tick < until:
		return
	var rng: RandomNumberGenerator = state.rng.stream(Animals.RNG_STREAM)
	if animal.ai_state == STATE_IDLE and rng.randf() < EAT_CHANCE:
		start_eating(state, animal)
		return
	var home: Vector2 = Animals.home_of(animal)
	var radius: float = radius_tiles * _TILE
	var target: Vector2 = home
	var ticks: int = WANDER_MAX_TICKS
	if animal.position.distance_to(home) <= radius:
		target = home + Vector2.from_angle(rng.randf() * TAU) * (sqrt(rng.randf()) * radius)
	else:
		ticks = ceili(animal.position.distance_to(home) / (def.speed / _TPS)) + WANDER_MAX_TICKS
	EnemyAI.set_vec(animal, KEY_WANDER_TO, target)
	EnemyAI.set_num(animal, KEY_UNTIL, float(state.tick + ticks))
	animal.ai_state = STATE_WANDER


static func _rest(state: GameState, animal: EntityState) -> void:
	animal.velocity = Vector2.ZERO
	animal.ai_state = STATE_IDLE
	EnemyAI.set_num(animal, KEY_UNTIL, float(state.tick
			+ state.rng.stream(Animals.RNG_STREAM).randi_range(IDLE_MIN_TICKS, IDLE_MAX_TICKS)))


## It stands and eats for a moment. Changes state.
static func start_eating(state: GameState, animal: EntityState) -> void:
	if animal.ai_state == STATE_DOWN:
		return
	animal.velocity = Vector2.ZERO
	animal.ai_state = STATE_EAT
	EnemyAI.set_num(animal, KEY_UNTIL, float(state.tick + EAT_TICKS))


## Makes `animal` run away from `from` for `ticks` ticks (not tamed ones). Changes state.
static func start_flee(state: GameState, animal: EntityState, from: Vector2, ticks: int) -> void:
	if Animals.is_tamed(animal):
		return
	EnemyAI.set_num(animal, KEY_FLEE_UNTIL, float(state.tick + ticks))
	EnemyAI.set_vec(animal, KEY_FLEE_FROM, from)


static func calm_down(animal: EntityState) -> void:
	animal.ai.erase(KEY_FLEE_UNTIL)
	animal.ai.erase(KEY_FLEE_FROM)


## One step towards `goal` (feet), standing still within `stop_px` of it. Around things in
## the way it plans a path (EnemyAI.plan_path, at most one per PLAN_INTERVAL_TICKS).
## Changes state.
static func walk_to(state: GameState, animal: EntityState, goal: Vector2, stop_px: float, step: float,
		flying: bool) -> void:
	var to: Vector2 = goal - animal.position
	if to.length() <= stop_px:
		animal.velocity = Vector2.ZERO
		animal.facing = Combat.cardinal(to) if to.length_squared() > 1.0 else animal.facing
		animal.ai.erase(EnemyAI.KEY_PATH)
		return
	step = minf(step, to.length() - stop_px * 0.5)
	var center: Vector2 = Enemies.body_center(animal)
	var goal_center: Vector2 = Interaction.feet_center(goal)
	if EnemyAI.has_line_of_sight(state, center, goal_center):
		animal.ai.erase(EnemyAI.KEY_PATH)
		EnemyAI.steer(state, animal, to.normalized(), step, flying)
		return
	var path: Array = SerialUtil.to_array(animal.ai.get(EnemyAI.KEY_PATH))
	if path.is_empty() and state.tick >= EnemyAI.get_int(animal, EnemyAI.KEY_PLAN_TICK) + EnemyAI.PLAN_INTERVAL_TICKS:
		EnemyAI.set_num(animal, EnemyAI.KEY_PLAN_TICK, float(state.tick))
		for point: Vector2 in EnemyAI.plan_path(state, animal, goal_center, stop_px, flying):
			path.append(SerialUtil.vec2_to(point))
	while not path.is_empty():
		var next: Vector2 = SerialUtil.vec2_from(path[0], animal.position) - animal.position
		if next.length() > EnemyAI.PATH_ARRIVE_PX:
			EnemyAI.steer(state, animal, next.normalized(), minf(step, next.length()), flying, false)
			if animal.velocity.length_squared() < 0.0001:
				path.clear()
			animal.ai[EnemyAI.KEY_PATH] = path
			return
		path.pop_front()
	animal.ai.erase(EnemyAI.KEY_PATH)
	EnemyAI.steer(state, animal, to.normalized(), step, flying)


## The nearest player within CALL_RADIUS_TILES who holds the food of tamed `animal`.
static func _caller(holding: Dictionary[StringName, Array], animal: EntityState, def: AnimalDef) -> PlayerState:
	if not holding.has(def.food) or not def.is_tameable():
		return null
	var best: PlayerState = null
	var best_distance: float = CALL_RADIUS_TILES * _TILE
	for player: PlayerState in holding[def.food]:
		var distance: float = player.position.distance_to(animal.position)
		if distance < best_distance:
			best = player
			best_distance = distance
	return best


## The players (not fainted) by the item in their hand, in ascending id.
static func _players_holding(state: GameState) -> Dictionary[StringName, Array]:
	var out: Dictionary[StringName, Array] = {}
	for player_id: int in _player_ids(state):
		var player: PlayerState = state.players[player_id]
		var stack: ItemStack = player.inventory.get_slot(player.hotbar_index)
		if stack == null or not EnemyAI.is_valid_target(player):
			continue
		if not out.has(stack.item_id):
			out[stack.item_id] = []
		out[stack.item_id].append(player)
	return out


## The players who sprint or ride, in ascending id.
static func _runners(state: GameState) -> Array[PlayerState]:
	var out: Array[PlayerState] = []
	for player_id: int in _player_ids(state):
		var player: PlayerState = state.players[player_id]
		if (player.is_sprinting or player.mount != 0) and player.last_move_tick >= state.tick - 1:
			out.append(player)
	return out


## One of `runners` within SHY_RADIUS_TILES.
static func _runner_near(runners: Array[PlayerState], animal: EntityState) -> PlayerState:
	for player: PlayerState in runners:
		if player.position.distance_to(animal.position) <= SHY_RADIUS_TILES * _TILE:
			return player
	return null


static func is_near_player(state: GameState, pos: Vector2, radius_tiles: float) -> bool:
	var radius: float = radius_tiles * _TILE
	for player_id: int in state.players:
		if state.players[player_id].position.distance_to(pos) <= radius:
			return true
	return false


static func _player_ids(state: GameState) -> Array[int]:
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	return ids


# --- Coming and going -------------------------------------------------------------------

## Wild animals far from every player leave, unless they were hit lately. Changes state.
static func despawn_far(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for animal: EntityState in Animals.all(state):
		if Animals.is_tamed(animal) or is_near_player(state, animal.position, DESPAWN_TILES):
			continue
		var hit_tick: int = EnemyAI.get_int(animal, KEY_HIT_TICK, -1)
		if hit_tick < 0 or state.tick - hit_tick >= RECENT_HIT_TICKS:
			events.append(Animals.despawn(state, animal, "far"))
	return events


## Wild animals within CAP_RADIUS_TILES of `pos`.
static func count_near(state: GameState, pos: Vector2) -> int:
	var count: int = 0
	for animal: EntityState in Animals.all(state):
		if not Animals.is_tamed(animal) and animal.position.distance_to(pos) <= CAP_RADIUS_TILES * _TILE:
			count += 1
	return count


## Tries to bring one group near `player` (class comment); `enclosed`: the Enclosure results of
## this tick so far. Changes state.
static func spawn_around(state: GameState, player: PlayerState,
		enclosed: Dictionary[Vector2i, bool] = {}) -> Array[GameEvent]:
	var room: int = CAP - count_near(state, player.position)
	if room <= 0:
		return []
	var rng: RandomNumberGenerator = state.rng.stream(Animals.RNG_STREAM)
	for i: int in TRIES:
		var distance: float = rng.randf_range(MIN_DISTANCE_TILES, MAX_DISTANCE_TILES) * _TILE
		var tile: Vector2i = WorldMap.world_to_tile(player.position + Vector2.from_angle(rng.randf() * TAU) * distance)
		var def: AnimalDef = pick_def(state, tile, rng)
		if def == null or is_near_player(state, WorldMap.tile_to_world(tile), MIN_DISTANCE_TILES) \
				or not is_spawn_tile(state, def, tile, enclosed):
			continue
		return _spawn_group(state, def, tile, room, rng, enclosed)
	return []


## START_GROUPS groups of different kinds on free ground around the start of a new game (the
## first two always something good to eat that does not outrun anybody). Changes state.
static func place_start_groups(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var map: WorldMap = state.world.map
	var rng: RandomNumberGenerator = state.rng.stream(Animals.RNG_STREAM)
	var start: Vector2 = WorldMap.tile_to_world(map.spawn_tile)
	var reachable: PackedByteArray = Treasure.reachable_tiles(map)
	var seen: Dictionary[StringName, bool] = {}
	var enclosed: Dictionary[Vector2i, bool] = {}
	var groups: int = 0
	for i: int in START_TRIES:
		if groups >= START_GROUPS:
			break
		# The first groups close by, the later ones farther out.
		var farthest: float = lerpf(START_MIN_TILES + 6.0, START_MAX_TILES, float(groups) / float(START_GROUPS - 1))
		var distance: float = rng.randf_range(START_MIN_TILES, farthest) * _TILE
		var tile: Vector2i = WorldMap.world_to_tile(start + Vector2.from_angle(rng.randf() * TAU) * distance)
		if not map.in_bounds(tile) or reachable[map.index_of(tile)] == 0:
			continue
		var def: AnimalDef = pick_def(state, tile, rng)
		if def == null or (seen.has(def.id) and i < START_TRIES / 2.0) or (groups < 2 and def.shy):
			continue
		if not is_spawn_tile(state, def, tile, enclosed):
			continue
		seen[def.id] = true
		groups += 1
		events.append_array(_spawn_group(state, def, tile, CAP, rng, enclosed))
	return events


static func _spawn_group(state: GameState, def: AnimalDef, tile: Vector2i, room: int,
		rng: RandomNumberGenerator, enclosed: Dictionary[Vector2i, bool]) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var tiles: Array[Vector2i] = [tile]
	var size: int = mini(rng.randi_range(def.group_min, def.group_max), room)
	var first: int = rng.randi_range(0, SpawnSystem.PACK_OFFSETS.size() - 1)
	for k: int in SpawnSystem.PACK_OFFSETS.size():
		if tiles.size() >= size:
			break
		var other: Vector2i = tile + SpawnSystem.PACK_OFFSETS[(first + k) % SpawnSystem.PACK_OFFSETS.size()]
		if is_spawn_tile(state, def, other, enclosed):
			tiles.append(other)
	for t: Vector2i in tiles:
		var animal: EntityState = Animals.spawn(state, def.id,
				LairBoss.feet_on_tile(t, Enemies.box_for_radius(def.body_radius_px)))
		Animals.set_home(animal, WorldMap.tile_to_world(tile))
		_rest(state, animal)
		events.append(Animals.spawned_event(animal))
	return events


## A kind that lives on the ground of `tile`, by weight; null when none does.
static func pick_def(state: GameState, tile: Vector2i, rng: RandomNumberGenerator) -> AnimalDef:
	if not state.world.map.in_bounds(tile):
		return null
	var terrain: int = state.world.terrain_at(tile)
	var candidates: Array[AnimalDef] = []
	var total: float = 0.0
	for id: StringName in ContentDB.animal_ids():
		var def: AnimalDef = ContentDB.animal(id)
		if def.spawn_weight > 0.0 and def.biome_ids.has(terrain):
			candidates.append(def)
			total += def.spawn_weight
	if candidates.is_empty():
		return null
	var roll: float = rng.randf() * total
	for def: AnimalDef in candidates:
		roll -= def.spawn_weight
		if roll < 0.0:
			return def
	return candidates[candidates.size() - 1]


## True when a wild animal of `def` can appear on `tile`: its ground, room for its body,
## no floor, not walled in. Pure.
static func is_spawn_tile(state: GameState, def: AnimalDef, tile: Vector2i,
		enclosed: Dictionary[Vector2i, bool] = {}) -> bool:
	var world: WorldState = state.world
	if not world.map.in_bounds(tile) or not def.biome_ids.has(world.terrain_at(tile)) \
			or world.has_structure_or_floor(tile) or world.map.is_footprint(tile):
		return false
	var box: Vector2 = Enemies.box_for_radius(def.body_radius_px)
	if Collision.is_box_blocked(state, LairBoss.feet_on_tile(tile, box), box):
		return false
	return not Enclosure.is_enclosed(state, tile, enclosed)
