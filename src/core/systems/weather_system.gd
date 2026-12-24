class_name WeatherSystem
extends System
## Changes the weather and does what it does (SPEC 11.7; Weather has the rules for what falls
## where). Randomness only from the RNG stream RNG_STREAM.
##
## - A weather lasts a quarter to a whole day (clear sky at least half a day, anything else at
##   most half a day: more than half of the time is fine), then another one is drawn
##   (Weather.WEIGHTS, never the same twice in a row): `weather_changed` {weather}. A new world starts clear. No storm on day 1, in a
##   night with a blood moon or while meteors are on their way.
## - Rain and storm, where it rains and not under shelter: players, enemies and animals get
##   wet (StatusEffects.WET, which ends burning), dry fields are watered bit by bit
##   (`rain_watered` {tiles}), campfires go out (Campfires).
## - Storm: every LIGHTNING_MIN..MAX_TICKS lightning strikes near a random player who is in it
##   (Strikes), sometimes into a tree; never into a shelter and never within
##   LIGHTNING_HOUSE_TILES of an NPC's house.
## Fog, snow and ash fall change nothing here: see Weather.sight_factor, Heat.

const RNG_STREAM: StringName = &"weather"
@warning_ignore("integer_division")
const MIN_TICKS: int = ClockState.TICKS_PER_DAY / 4
const MAX_TICKS: int = ClockState.TICKS_PER_DAY
@warning_ignore("integer_division")
const HALF_DAY_TICKS: int = ClockState.TICKS_PER_DAY / 2

## Bodies in the rain are looked at this often (staggered) and stay wet for WET_TICKS after.
const WET_EVERY_TICKS: int = 40
const WET_TICKS: int = 100
## Every WATER_EVERY_TICKS the next WATER_TILES dry fields are looked at.
const WATER_EVERY_TICKS: int = 20
const WATER_TILES: int = 4
const FIRE_EVERY_TICKS: int = 20

## 8 to 20 s.
const LIGHTNING_MIN_TICKS: int = 160
const LIGHTNING_MAX_TICKS: int = 400
const LIGHTNING_RANGE_TILES: float = 6.0
const LIGHTNING_TREE_TILES: int = 7
const LIGHTNING_TREE_CHANCE: float = 0.4
const LIGHTNING_HOUSE_TILES: int = 3
const LIGHTNING_TRIES: int = 6


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var e: WorldEvents = state.world.events
	if not e.enabled or state.world.map == null:
		return events
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	var now: int = state.clock.total_ticks()
	if e.weather_until < 0:
		e.weather_until = now + ticks_of(e.weather, rng)
	elif now >= e.weather_until:
		var next: StringName = draw(state, rng)
		events.append(change(state, next, now + ticks_of(next, rng)))
	if not Weather.is_rainy(state):
		return events
	_wet_bodies(state, events)
	if state.tick % WATER_EVERY_TICKS == 0:
		_water_fields(state, events)
	if state.tick % FIRE_EVERY_TICKS == 0:
		events.append_array(Campfires.put_out_in_rain(state))
	if e.weather == Weather.STORM and state.tick >= e.lightning_tick:
		e.lightning_tick = state.tick + rng.randi_range(LIGHTNING_MIN_TICKS, LIGHTNING_MAX_TICKS)
		var at: Vector2 = _aim_lightning(state, rng)
		if at.is_finite():
			events.append(Strikes.mark(state, Strikes.LIGHTNING, at, Strikes.LIGHTNING_RADIUS_PX,
					Strikes.LIGHTNING_TICKS, Strikes.LIGHTNING_POWER))
	return events


## Makes the weather `weather` until `until` (total ticks). Changes state.
static func change(state: GameState, weather: StringName, until: int) -> GameEvent:
	var e: WorldEvents = state.world.events
	e.weather = Weather.clean(weather)
	e.weather_until = until
	e.lightning_tick = state.tick + LIGHTNING_MIN_TICKS
	return GameEvent.new(&"weather_changed", {"weather": e.weather})


## How long weather `id` lasts (class comment).
static func ticks_of(id: StringName, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(HALF_DAY_TICKS, MAX_TICKS) if id == Weather.CLEAR else rng.randi_range(MIN_TICKS, HALF_DAY_TICKS)


## The next weather (class comment).
static func draw(state: GameState, rng: RandomNumberGenerator) -> StringName:
	var total: float = 0.0
	for id: StringName in Weather.GLOBAL:
		total += _weight(state, id)
	var roll: float = rng.randf() * total
	for id: StringName in Weather.GLOBAL:
		roll -= _weight(state, id)
		if roll < 0.0:
			return id
	return Weather.CLEAR


static func _weight(state: GameState, id: StringName) -> float:
	if id == state.world.events.weather:
		return 0.0
	if id == Weather.STORM and (state.clock.day <= ClockState.START_DAY or state.world.events.meteors_left > 0
			or BloodMoon.nights_until(state) == 0):
		return 0.0
	return Weather.WEIGHTS[id]


func _wet_bodies(state: GameState, events: Array[GameEvent]) -> void:
	for player_id: int in state.players:
		if (state.tick + player_id) % WET_EVERY_TICKS == 0:
			var player: PlayerState = state.players[player_id]
			if Weather.is_rained_on(state, WorldMap.world_to_tile(Interaction.feet_center(player.position))):
				events.append_array(StatusEffects.apply(player, StatusEffects.WET, WET_TICKS))
	for entity_id: int in state.entities:
		if (state.tick + entity_id) % WET_EVERY_TICKS != 0:
			continue
		var entity: EntityState = state.entities[entity_id]
		if StatusEffects.BODY_KINDS.has(entity.kind) \
				and Weather.is_rained_on(state, WorldMap.world_to_tile(Enemies.body_center(entity))):
			events.append_array(StatusEffects.apply(entity, StatusEffects.WET, WET_TICKS))


## The fields take turns, so a big farm costs no more than a small one.
func _water_fields(state: GameState, events: Array[GameEvent]) -> void:
	var world: WorldState = state.world
	var dry: Array[Vector2i] = []
	for tile: Vector2i in world.tile_overrides:
		if world.tile_overrides[tile] == Terrain.TILLED_DRY:
			dry.append(tile)
	if dry.is_empty():
		return
	@warning_ignore("integer_division")
	var first: int = state.tick / WATER_EVERY_TICKS * WATER_TILES
	var watered: Array[Vector2i] = []
	for i: int in mini(WATER_TILES, dry.size()):
		var tile: Vector2i = dry[(first + i) % dry.size()]
		if Weather.is_rained_on(state, tile):
			world.tile_overrides[tile] = Terrain.TILLED_WET
			if world.crops.has(tile):
				world.crops[tile]["watered"] = true
			watered.append(tile)
	if not watered.is_empty():
		events.append(GameEvent.new(&"rain_watered", {"tiles": watered}))


## Where the next lightning strikes, Vector2.INF when it finds no place.
func _aim_lightning(state: GameState, rng: RandomNumberGenerator) -> Vector2:
	var near: Array[PlayerState] = []
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	for player_id: int in ids:
		var player: PlayerState = state.players[player_id]
		if EnemyAI.is_valid_target(player) and Weather.at(state, player.position) == Weather.STORM:
			near.append(player)
	if near.is_empty():
		return Vector2.INF
	var center: Vector2 = EnemyAI.player_center(near[rng.randi_range(0, near.size() - 1)])
	if rng.randf() < LIGHTNING_TREE_CHANCE:
		var trees: Array[Vector2i] = _trees_near(state, WorldMap.world_to_tile(center))
		if not trees.is_empty():
			return WorldState.tile_center(trees[rng.randi_range(0, trees.size() - 1)])
	for i: int in LIGHTNING_TRIES:
		var offset: Vector2 = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * LIGHTNING_RANGE_TILES
		var at: Vector2 = center + offset * float(WorldMap.TILE_SIZE)
		if can_strike(state, WorldMap.world_to_tile(at)):
			return at
	return Vector2.INF


## True when lightning may strike `tile`.
static func can_strike(state: GameState, tile: Vector2i) -> bool:
	return state.world.map.in_bounds(tile) and Weather.at_tile(state, tile) == Weather.STORM \
			and not Strikes.is_near_building(state, tile, LIGHTNING_HOUSE_TILES) and not Weather.is_sheltered(state, tile)


func _trees_near(state: GameState, center: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(center.y - LIGHTNING_TREE_TILES, center.y + LIGHTNING_TREE_TILES + 1):
		for x: int in range(center.x - LIGHTNING_TREE_TILES, center.x + LIGHTNING_TREE_TILES + 1):
			var tile: Vector2i = Vector2i(x, y)
			if Strikes.is_tree(state.world.live_node_at(tile)) and can_strike(state, tile):
				out.append(tile)
	return out
