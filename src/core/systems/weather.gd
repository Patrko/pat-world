class_name Weather
extends RefCounted
## The weather (SPEC 11.7). Static and pure; WeatherSystem changes it and does what it does.
##
## The world has one weather, WorldEvents.weather: clear, rain, storm or fog. What falls at a
## place depends on the land there, at(): rain and storm are snow on snow and ash in the Ember
## Wastes. Views ask at() for the player's place, never the world's weather.

const CLEAR: StringName = &"clear"
const RAIN: StringName = &"rain"
const STORM: StringName = &"storm"
const FOG: StringName = &"fog"
const SNOW: StringName = &"snow"
const ASH: StringName = &"ash"
## What the weather of the world can be, with how often it comes (drawn by weight, never the
## same twice in a row).
const GLOBAL: Array[StringName] = [CLEAR, RAIN, STORM, FOG]
const WEIGHTS: Dictionary[StringName, float] = {CLEAR: 50.0, RAIN: 25.0, STORM: 10.0, FOG: 15.0}
## Everything at() can give.
const IDS: Array[StringName] = [CLEAR, RAIN, STORM, FOG, SNOW, ASH]

## Enemies notice players from this part of the distance in fog.
const FOG_SIGHT_FACTOR: float = 0.6

## Rings around a tile of water in which at() looks for land.
const _SHORE_RINGS: Array[int] = [2, 5, 10]
const _DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
## is_outside_fast() looks this far for a wall.
const _RAY_TILES: int = 20


static func clean(id: StringName) -> StringName:
	return id if GLOBAL.has(id) else CLEAR


## What the weather is at `position` (pixels): one of IDS.
static func at(state: GameState, position: Vector2) -> StringName:
	return at_tile(state, WorldMap.world_to_tile(position))


static func at_tile(state: GameState, tile: Vector2i) -> StringName:
	var now: StringName = state.world.events.weather
	if now != RAIN and now != STORM:
		return now
	var land: int = _land_near(state.world.map, tile)
	if land == Terrain.SNOW:
		return SNOW
	if Terrain.is_wastes(land) or land == Terrain.LAVA:
		return ASH
	return now


## True while it rains anywhere (rain or storm).
static func is_rainy(state: GameState) -> bool:
	return state.world.events.weather == RAIN or state.world.events.weather == STORM


## True when rain (not snow, not ash) falls on `tile` or would without the roof over it.
static func is_rain_at(state: GameState, tile: Vector2i) -> bool:
	if not is_rainy(state):
		return false
	var here: StringName = at_tile(state, tile)
	return here == RAIN or here == STORM


## True when `tile` gets wet now: rain and no shelter (Shelter).
static func is_rained_on(state: GameState, tile: Vector2i) -> bool:
	return is_rain_at(state, tile) and not is_sheltered(state, tile)


## Shelter.is_sheltered(), much cheaper in the open: a tile without a roof from which one
## straight line of _RAY_TILES tiles meets no wall counts as outside.
static func is_sheltered(state: GameState, tile: Vector2i) -> bool:
	if state.world.roofs.has(tile):
		return true
	if state.world.structures.is_empty():
		return false
	for direction: Vector2i in _DIRECTIONS:
		var open: bool = true
		for i: int in range(1, _RAY_TILES + 1):
			var there: Vector2i = tile + direction * i
			if Building.is_wall_at(state.world, there) or state.world.map.is_solid_footprint(there):
				open = false
				break
		if open:
			return false
	return Shelter.is_in_room(state, tile)


## The distance from which an enemy at `position` notices a player is multiplied with this.
static func sight_factor(state: GameState, position: Vector2) -> float:
	return FOG_SIGHT_FACTOR if state.world.events.weather == FOG and at(state, position) == FOG else 1.0


## The generated ground of `tile`; over water that of the nearest shore.
static func _land_near(map: WorldMap, tile: Vector2i) -> int:
	if map == null:
		return Terrain.GRASS
	var here: int = map.terrain_at(tile)
	if not Terrain.is_water(here):
		return here
	for ring: int in _SHORE_RINGS:
		for direction: Vector2i in _DIRECTIONS:
			var there: int = map.terrain_at(tile + direction * ring)
			if not Terrain.is_water(there):
				return there
	return here
