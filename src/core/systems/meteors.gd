class_name Meteors
extends System
## Meteor showers (SPEC 11.7). Randomness only from the RNG stream RNG_STREAM.
##
## At every dusk (from day 2 on) there is a CHANCE of one for the night, not during a storm and
## not before a blood moon: `meteor_shower_coming` {count}. During the night the COUNT_MIN..MAX
## meteors fall one after the other, each within RANGE_TILES of a random player in a circle
## marked WARN_TICKS before (Strikes): only on free land, never near something built, an NPC's
## house or a lair. A night skipped in bed skips them.
##
## Where one lands stays a `meteor_rock` (a resource node in WorldState.planted that is mined
## once, NodeDef.single_use): `meteor_rock_left` {tile} and `node_regrown` for the map view.

const RNG_STREAM: StringName = &"meteors"
const ROCK: StringName = &"meteor_rock"
const CHANCE: float = 0.2
const FIRST_DAY: int = 2
const COUNT_MIN: int = 3
const COUNT_MAX: int = 6
const RANGE_TILES: float = 30.0
const MIN_RANGE_TILES: float = 4.0
## 2 s.
const WARN_TICKS: int = 40
const RADIUS_PX: float = 36.0
const POWER: int = 32
## Ticks into the night of the first one, and between two.
const FIRST_MIN_TICKS: int = 200
const FIRST_MAX_TICKS: int = 800
const GAP_MIN_TICKS: int = 250
const GAP_MAX_TICKS: int = 700
const TRIES: int = 20
## Nothing built within this many tiles.
const CLEAR_TILES: int = 3
const HOUSE_TILES: int = 5


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var e: WorldEvents = state.world.events
	if not e.enabled or state.world.map == null:
		return events
	var phase: StringName = state.clock.phase()
	if phase != ClockState.PHASE_DUSK and phase != ClockState.PHASE_NIGHT:
		e.meteors_left = 0
		return events
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	if phase == ClockState.PHASE_DUSK:
		if e.meteor_rolled_day != state.clock.day:
			e.meteor_rolled_day = state.clock.day
			if rng.randf() < CHANCE and can_come(state):
				events.append(announce(state, rng))
		return events
	if e.meteors_left <= 0 or state.tick < e.meteor_tick:
		return events
	e.meteors_left -= 1
	e.meteor_tick = state.tick + rng.randi_range(GAP_MIN_TICKS, GAP_MAX_TICKS)
	var tile: Vector2i = _aim(state, rng)
	if state.world.map.in_bounds(tile):
		events.append(Strikes.mark(state, Strikes.METEOR, WorldState.tile_center(tile), RADIUS_PX, WARN_TICKS, POWER))
	return events


## True when there may be meteors this night (class comment).
static func can_come(state: GameState) -> bool:
	return state.clock.day >= FIRST_DAY and state.world.events.weather != Weather.STORM \
			and BloodMoon.nights_until(state) != 0


## Plans the meteors of this night. Changes state.
static func announce(state: GameState, rng: RandomNumberGenerator) -> GameEvent:
	var e: WorldEvents = state.world.events
	e.meteors_left = rng.randi_range(COUNT_MIN, COUNT_MAX)
	var until_night: int = maxi(ClockState.ticks_at(ClockState.NIGHT_HOUR) - state.clock.tick_in_day, 0)
	e.meteor_tick = state.tick + until_night + rng.randi_range(FIRST_MIN_TICKS, FIRST_MAX_TICKS)
	return GameEvent.new(&"meteor_shower_coming", {"count": e.meteors_left})


func _aim(state: GameState, rng: RandomNumberGenerator) -> Vector2i:
	var ids: Array[int] = []
	for player_id: int in state.players:
		if EnemyAI.is_valid_target(state.players[player_id]):
			ids.append(player_id)
	if ids.is_empty():
		return Structures.NOWHERE
	ids.sort()
	var center: Vector2 = state.players[ids[rng.randi_range(0, ids.size() - 1)]].position
	for i: int in TRIES:
		var distance: float = lerpf(MIN_RANGE_TILES, RANGE_TILES - 1.0, sqrt(rng.randf())) * float(WorldMap.TILE_SIZE)
		var tile: Vector2i = WorldMap.world_to_tile(center + Vector2.from_angle(rng.randf() * TAU) * distance)
		if can_fall_on(state, tile):
			return tile
	return Structures.NOWHERE


## True when a meteor may fall on `tile` (class comment).
static func can_fall_on(state: GameState, tile: Vector2i) -> bool:
	if not can_hold_rock(state, tile) or Strikes.is_near_building(state, tile, HOUSE_TILES, true):
		return false
	if state.world.map.lairs.has(WorldGen.LAIR_DRAGON_NEST) \
			and EmberWastes.arena_rect(state.world.map.lairs[WorldGen.LAIR_DRAGON_NEST]).has_point(tile):
		return false
	for y: int in range(tile.y - CLEAR_TILES, tile.y + CLEAR_TILES + 1):
		for x: int in range(tile.x - CLEAR_TILES, tile.x + CLEAR_TILES + 1):
			if state.world.has_anything_built(Vector2i(x, y)):
				return false
	return true


## True when `tile` is free land without a field, a node or anything built.
static func can_hold_rock(state: GameState, tile: Vector2i) -> bool:
	var world: WorldState = state.world
	return world.map.in_bounds(tile) and Terrain.is_land(world.terrain_at(tile)) and not world.is_tilled(tile) \
			and world.node_id_at(tile).is_empty() and not world.map.is_footprint(tile) \
			and not world.has_anything_built(tile) and not world.crops.has(tile)


## Leaves a meteor rock on `tile`, or on the first free one around it. Nobody ends up inside
## it. Changes state.
static func leave_rock(state: GameState, tile: Vector2i) -> Array[GameEvent]:
	for offset: Vector2i in [Vector2i.ZERO] + Sleep.NEIGHBOURS:
		var at: Vector2i = tile + offset
		if can_hold_rock(state, at) and not RegrowSystem.is_tile_occupied(state, at):
			state.world.planted[at] = WorldState.make_planted_entry(ROCK, state.clock.total_ticks(), true)
			state.world.node_state.erase(at)
			return [GameEvent.new(&"meteor_rock_left", {"tile": at}),
					GameEvent.new(&"node_regrown", {"tile": at, "node_id": ROCK})]
	return []
