class_name BurningGround
extends System
## Ground on fire (SPEC 11.6: the dragon's breath, its fireballs): tiles in
## WorldState.burning_ground -> Vector2i(state.tick at which the fire goes out, id of the
## player who lit it; 0 = nobody). Every tick the system puts fires out whose time is up and
## sets everybody who stands in one on fire (StatusEffects.BURNING for STAND_BURN_TICKS):
## players, and enemies and animals that do not fly. Who is immune to burning, or wet, walks
## through. Runs before StatusEffects.
##
## Fire never burns buildings: ignite() leaves out tiles with a structure or a floor, water,
## lava and blocking nodes. Views draw the tiles of the dictionary.
## Event: `ground_ignited` {tiles: Array[Vector2i], ticks} (global).

const STAND_BURN_TICKS: int = 40
## Longest a fire can last.
const MAX_TICKS: int = 1200


## Sets `tiles` on fire for `ticks` ticks, lit by player `by` (0 = nobody). A tile that
## burns already keeps the longer time. Changes state.
static func ignite(state: GameState, tiles: Array[Vector2i], ticks: int, by: int = 0) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var lit: Array[Vector2i] = []
	var end: int = state.tick + clampi(ticks, 0, MAX_TICKS)
	for tile: Vector2i in tiles:
		if not can_burn(state, tile):
			continue
		var old: Vector2i = state.world.burning_ground.get(tile, Vector2i(-1, 0))
		if end > old.x:
			state.world.burning_ground[tile] = Vector2i(end, by)
			lit.append(tile)
	if not lit.is_empty():
		events.append(GameEvent.new(&"ground_ignited", {"tiles": lit, "ticks": end - state.tick}))
	return events


static func can_burn(state: GameState, tile: Vector2i) -> bool:
	return not Collision.is_tile_blocked(state, tile) and not state.world.has_structure_or_floor(tile)


static func is_burning(state: GameState, tile: Vector2i) -> bool:
	return state.world.burning_ground.has(tile)


## Tiles whose centre lies within `radius` pixels of `center`, row by row.
static func tiles_within(center: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var first: Vector2i = WorldMap.world_to_tile(center - Vector2(radius, radius))
	var last: Vector2i = WorldMap.world_to_tile(center + Vector2(radius, radius))
	for y: int in range(first.y, last.y + 1):
		for x: int in range(first.x, last.x + 1):
			if WorldState.tile_center(Vector2i(x, y)).distance_to(center) <= radius:
				out.append(Vector2i(x, y))
	return out


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var fires: Dictionary[Vector2i, Vector2i] = state.world.burning_ground
	if fires.is_empty():
		return events
	for tile: Vector2i in fires.keys():
		if state.tick >= fires[tile].x:
			fires.erase(tile)
	var player_ids: Array[int] = []
	player_ids.assign(state.players.keys())
	player_ids.sort()
	for player_id: int in player_ids:
		var player: PlayerState = state.players[player_id]
		var tile: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(player.position))
		if fires.has(tile):
			events.append_array(StatusEffects.apply(player, StatusEffects.BURNING, STAND_BURN_TICKS, fires[tile].y))
	var entity_ids: Array[int] = []
	entity_ids.assign(state.entities.keys())
	entity_ids.sort()
	for entity_id: int in entity_ids:
		var entity: EntityState = state.entities[entity_id]
		if not StatusEffects.BODY_KINDS.has(entity.kind):
			continue
		var tile: Vector2i = WorldMap.world_to_tile(Enemies.body_center(entity))
		if fires.has(tile) and not (entity.kind == EntityState.KIND_ENEMY and Enemies.is_flying(entity)):
			events.append_array(StatusEffects.apply(entity, StatusEffects.BURNING, STAND_BURN_TICKS, fires[tile].y))
	return events
