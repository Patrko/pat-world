class_name BloodMoon
extends System
## The blood moon (SPEC 11.7). Randomness only from the RNG stream RNG_STREAM. State:
## WorldEvents.moon_day and what follows it.
##
## - When: planned ahead, so everybody can ask nights_until(). The first one is on night
##   FIRST_NIGHT (Difficulty decides how far the next ones are apart), in a world from before
##   there were blood moons at least MIN_NIGHTS_AHEAD nights after it is loaded. Night N is the
##   night of ClockState.day N. Never in a peaceful world.
## - The dusk before it: `blood_moon_coming` {night}. At 21:00 `blood_moon_started` {night}.
##   Beds don't help: Sleep.check() refuses from that dusk to the morning.
## - During it (WorldEvents.moon_active): SpawnSystem puts twice as many enemies around the
##   players, also near beds. Every WAVE_TICKS a wave comes from one side: `blood_moon_wave`
##   {wave (1 = first), count, direction (toward where it comes from)}. The enemies of a wave
##   are raiders (RaidSystem): they come for a player or its home and break what is in the
##   way. A wave grows with its number, the day and the players (wave_size()), and later waves
##   bring the kinds that live farther out.
## - There are never more than max_living() living enemies; a wave takes the place of those
##   that have not seen anybody.
## - In the morning every enemy but the lair bosses goes up in smoke (`enemy_despawned` reason
##   "smoke", nothing to pick up), `blood_moon_ended` {night}, and each player who did not
##   faint gets a chest next to its bed or spawn point: `blood_moon_survived` {night, tile}
##   for that player.

const RNG_STREAM: StringName = &"blood_moon"
const FIRST_NIGHT: int = 6
const MIN_NIGHTS_AHEAD: int = 2
## The first wave comes 5 s into the night, then one every 40 s.
const FIRST_WAVE_TICKS: int = 100
const WAVE_TICKS: int = 800
## Tries to find a place for an enemy of a wave are this far apart, at most TRIES_EACH per
## enemy.
const SPAWN_EVERY_TICKS: int = 4
const TRIES_EACH: int = 5
const SPAWN_ARC_DEGREES: float = 70.0
const SPAWN_MIN_TILES: float = 14.0
const SPAWN_MAX_TILES: float = 19.0
const CAP_FACTOR: int = 2
const MAX_LIVING: int = 24
const MAX_LIVING_PER_PLAYER: int = 8
const MAX_LIVING_EVER: int = 40
const CHEST: StringName = &"moon_chest"
const CHEST_RINGS: int = 5
const DESPAWN_SMOKE: String = "smoke"
## Why a bed does not help.
const NO_SLEEP: String = "nobody sleeps under a blood moon"

const _TILE: float = float(WorldMap.TILE_SIZE)


# --- Questions --------------------------------------------------------------------------

## Nights until the next blood moon: 0 = tonight or now, -1 = none is coming. Pure.
static func nights_until(state: GameState) -> int:
	var e: WorldEvents = state.world.events
	if not e.enabled or Difficulty.is_peaceful(state) or e.moon_day < state.clock.day:
		return -1
	return e.moon_day - state.clock.day


static func is_active(state: GameState) -> bool:
	return state.world.events.moon_active


## True from the dusk before a blood moon until it is over. Pure.
static func keeps_awake(state: GameState) -> bool:
	if is_active(state):
		return true
	var phase: StringName = state.clock.phase()
	return nights_until(state) == 0 and (phase == ClockState.PHASE_DUSK or phase == ClockState.PHASE_NIGHT)


## Most living enemies there may be during a blood moon. Pure.
static func max_living(state: GameState) -> int:
	return mini(MAX_LIVING + MAX_LIVING_PER_PLAYER * maxi(state.players.size() - 1, 0), MAX_LIVING_EVER)


## Enemies of wave `wave` (1 = first). Pure.
static func wave_size(state: GameState, wave: int) -> int:
	@warning_ignore("integer_division")
	var size: float = float(3 + wave / 2 + mini(maxi(state.clock.day - FIRST_NIGHT, 0) / 4, 6))
	size *= 1.0 + 0.6 * float(maxi(state.players.size() - 1, 0))
	return maxi(Difficulty.cap(state, roundi(size)), 1)


# --- The night --------------------------------------------------------------------------

func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var e: WorldEvents = state.world.events
	if not e.enabled or state.world.map == null:
		return events
	if e.moon_active:
		if not state.clock.is_night() or state.clock.day != e.moon_day or Difficulty.is_peaceful(state):
			events.append_array(finish(state))
		else:
			_run(state, e, events)
		return events
	if e.moon_day < state.clock.day:
		plan_first(state)
	if nights_until(state) != 0:
		return events
	if state.clock.tick_in_day == ClockState.ticks_at(ClockState.DUSK_HOUR):
		events.append(GameEvent.new(&"blood_moon_coming", {"night": e.moon_day}))
	elif state.clock.is_night():
		events.append(start(state))
	return events


## Plans a blood moon when none is (class comment). Changes state.
static func plan_first(state: GameState) -> void:
	var first: int = mini(FIRST_NIGHT, Difficulty.moon_nights(state).x)
	state.world.events.moon_day = maxi(first, state.clock.day + MIN_NIGHTS_AHEAD)


## The difficulty changed: a blood moon that is farther away than it allows comes sooner.
## Changes state.
static func replan(state: GameState) -> void:
	var e: WorldEvents = state.world.events
	if not e.moon_active and e.moon_day >= 0:
		e.moon_day = mini(e.moon_day, state.clock.day + Difficulty.moon_nights(state).y)


## Starts it now. Changes state.
static func start(state: GameState) -> GameEvent:
	var e: WorldEvents = state.world.events
	e.moon_active = true
	e.moon_day = state.clock.day
	e.wave = 0
	e.wave_left = 0
	e.wave_tick = state.tick + FIRST_WAVE_TICKS
	e.fallen.clear()
	return GameEvent.new(&"blood_moon_started", {"night": e.moon_day})


func _run(state: GameState, e: WorldEvents, events: Array[GameEvent]) -> void:
	for player_id: int in state.players:
		if state.players[player_id].fainted and not e.fallen.has(player_id):
			e.fallen.append(player_id)
			e.fallen.sort()
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	if state.tick >= e.wave_tick:
		e.wave += 1
		e.wave_tick = state.tick + WAVE_TICKS
		e.wave_left = wave_size(state, e.wave)
		e.wave_tries = e.wave_left * TRIES_EACH
		e.wave_angle = rng.randf() * TAU
		events.append(GameEvent.new(&"blood_moon_wave",
				{"wave": e.wave, "count": e.wave_left, "direction": Vector2.from_angle(e.wave_angle)}))
	if e.wave_left > 0 and e.wave_tries > 0 and state.tick % SPAWN_EVERY_TICKS == 0:
		e.wave_tries -= 1
		_spawn_raider(state, e, rng, events)


## One try to put the next enemy of the wave on the map, on its side of a player's
## surroundings (the players take turns; with everybody fainted, of their homes).
func _spawn_raider(state: GameState, e: WorldEvents, rng: RandomNumberGenerator, events: Array[GameEvent]) -> void:
	var ids: Array[int] = []
	for player_id: int in state.players:
		if EnemyAI.is_valid_target(state.players[player_id]):
			ids.append(player_id)
	var around_home: bool = ids.is_empty()
	if around_home:
		ids.assign(state.players.keys())
	if ids.is_empty():
		return
	ids.sort()
	var player: PlayerState = state.players[ids[e.wave_left % ids.size()]]
	var center: Vector2 = player.spawn_point if around_home else player.position
	var spread: float = deg_to_rad(SPAWN_ARC_DEGREES) * 0.5
	var angle: float = e.wave_angle + rng.randf_range(-spread, spread)
	var distance: float = rng.randf_range(SPAWN_MIN_TILES, SPAWN_MAX_TILES) * _TILE
	var tile: Vector2i = WorldMap.world_to_tile(center + Vector2.from_angle(angle) * distance)
	if not state.world.map.in_bounds(tile):
		return
	@warning_ignore("integer_division")
	var def: EnemyDef = SpawnSystem.pick_def(state, tile, rng, mini(e.wave / 2, 2))
	var enclosed: Dictionary[Vector2i, bool] = {}
	if def == null or not SpawnSystem.is_spawn_tile(state, def, tile, enclosed) or not _make_room(state, events):
		return
	var position: Vector2 = LairBoss.feet_on_tile(tile, Enemies.box_for_radius(def.body_radius_px))
	var enemy: EntityState = Enemies.spawn(state, def.id, position)
	EnemyAI.init_ai(enemy, position, 0, rng, state.tick)
	Elites.roll(state, enemy)
	RaidSystem.enlist(enemy)
	e.wave_left -= 1
	events.append(SpawnSystem.spawned_event(enemy))


## True when there may be one more enemy. When all places are taken, the one that is farthest
## from the players and minds its own business goes. Changes state.
static func _make_room(state: GameState, events: Array[GameEvent]) -> bool:
	var living: Array[EntityState] = Enemies.living(state)
	if living.size() < max_living(state):
		return true
	var farthest: EntityState = null
	var farthest_distance: float = SPAWN_MIN_TILES * _TILE * 0.5
	for enemy: EntityState in living:
		if RaidSystem.is_raider(enemy) or LairBoss.is_boss(enemy) or Enemies.is_minor(enemy) \
				or (enemy.ai_state != EnemyAI.STATE_IDLE and enemy.ai_state != EnemyAI.STATE_WANDER):
			continue
		var nearest: float = INF
		for player_id: int in state.players:
			nearest = minf(nearest, state.players[player_id].position.distance_to(enemy.position))
		if nearest > farthest_distance:
			farthest = enemy
			farthest_distance = nearest
	if farthest == null:
		return false
	events.append(Enemies.despawn(state, farthest, Enemies.DESPAWN_FAR))
	return true


## Ends it: the enemies are gone, the chests are there, the next one is planned. In a world
## that became peaceful there is no chest. Changes state.
static func finish(state: GameState) -> Array[GameEvent]:
	var e: WorldEvents = state.world.events
	var night: int = e.moon_day
	e.moon_active = false
	e.wave_left = 0
	var events: Array[GameEvent] = clear_enemies(state)
	events.append(GameEvent.new(&"blood_moon_ended", {"night": night}))
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	var nights: Vector2i = Difficulty.moon_nights(state)
	e.moon_day = night + rng.randi_range(nights.x, nights.y)
	if Difficulty.is_peaceful(state):
		return events
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		if not e.fallen.has(player_id) and not state.players[player_id].fainted:
			events.append_array(_reward(state, state.players[player_id], night, rng))
	return events


## Every enemy but the lair bosses and their helpers goes up in smoke. Changes state.
static func clear_enemies(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for enemy: EntityState in Enemies.living(state):
		var def: EnemyDef = Enemies.def_of(enemy)
		if not LairBoss.is_boss(enemy) and not (def != null and not def.brain.is_empty()):
			events.append(Enemies.despawn(state, enemy, DESPAWN_SMOKE))
	return events


## A full chest next to `player`'s bed or spawn point; without any room the things lie there.
static func _reward(state: GameState, player: PlayerState, night: int, rng: RandomNumberGenerator) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var table: LootTableDef = ContentDB.loot_table(CHEST)
	var def: StructureDef = ContentDB.structure(CHEST)
	if table == null or def == null:
		return events
	var home: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(player.spawn_point))
	var tile: Vector2i = _chest_tile(state, def, home)
	var contents: Inventory = null
	if state.world.map.in_bounds(tile):
		events.append(Structures.place(state, def, tile, 0))
		contents = state.world.container_at(tile)
	for drop: Array in table.roll(rng, Buffs.is_lucky(player)):
		var item_id: StringName = drop[0]
		var count: int = drop[1]
		var left: int = count if contents == null else contents.add(item_id, count)
		if left > 0:
			GroundItems.spawn(state, item_id, left, WorldMap.tile_to_world(home))
	events.append(GameEvent.new(&"blood_moon_survived", {"night": night, "tile": tile}, player.id))
	return events


## The free tile nearest to `home` (not `home` itself: the player wakes up there), or
## Structures.NOWHERE.
static func _chest_tile(state: GameState, def: StructureDef, home: Vector2i) -> Vector2i:
	for ring: int in range(1, CHEST_RINGS + 1):
		for dy: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				var tile: Vector2i = home + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == ring and Building.tile_check(state, def, tile).is_empty():
					return tile
	return Structures.NOWHERE
