class_name TraderSystem
extends System
## The wandering trader's visits (SPEC 4.11). Randomness only from the RNG stream
## RNG_STREAM (`trader`). Does nothing in a world without a trader NpcState (hand-made
## test maps).
##
## Every tick:
## 1. Leaving: while the trader is on the map and the clock is at or past dusk
##    (ClockState.DUSK_HOUR), it leaves: its body is removed (dialogues with it close:
##    `dialogue_closed`) and `trader_left` {entity_id} is emitted.
## 2. Arriving: once per day (NpcState.schedule_day != ClockState.day; a new game marks
##    its first day as decided), before dusk: one randf() against VISIT_CHANCE. On a
##    hit it looks for a tile (pick_tile) around the anchor player's spawn point (its
##    bed, else the world spawn; anchor = the lowest player id) and, when one is found,
##    stands there: `trader_arrived` {entity_id, position, tile} (global). No tile = no
##    visit that day.
##
## pick_tile: up to PLACE_TRIES random tiles (randi_range per axis) within
## RADIUS_TILES of the anchor tile (circle) and at least MIN_DISTANCE_TILES from it,
## first that: is in the map and not in a dwelling or lair footprint, has the trader's
## box free (Collision.is_box_blocked: land, so never water; no blocking node or
## structure), has no body on it, and is not inside a closed room
## (Enclosure.is_enclosed).

const RNG_STREAM: StringName = &"trader"
const VISIT_CHANCE: float = 0.2
const RADIUS_TILES: int = 20
const MIN_DISTANCE_TILES: int = 3
const PLACE_TRIES: int = 60
## pick_tile() found nothing.
const NO_TILE: Vector2i = Vector2i(-1000000, -1000000)


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.npcs.has(Npcs.TRADER):
		return events
	var npc: NpcState = state.npcs[Npcs.TRADER]
	var before_dusk: bool = state.clock.tick_in_day < ClockState.ticks_at(ClockState.DUSK_HOUR)
	if npc.entity_id != 0 and not before_dusk:
		var entity_id: int = npc.entity_id
		events.append_array(Npcs.despawn(state, Npcs.TRADER))
		events.append(GameEvent.new(&"trader_left", {"entity_id": entity_id}))
	if npc.schedule_day == state.clock.day:
		return events
	npc.schedule_day = state.clock.day
	if npc.entity_id != 0 or not before_dusk:
		return events
	var rng: RandomNumberGenerator = state.rng.stream(RNG_STREAM)
	if rng.randf() >= VISIT_CHANCE:
		return events
	var anchor: Vector2i = anchor_tile(state)
	var tile: Vector2i = pick_tile(state, anchor, rng)
	if tile == NO_TILE:
		return events
	var entity: EntityState = Npcs.spawn(state, Npcs.TRADER, tile)
	events.append(GameEvent.new(&"trader_arrived", {"entity_id": entity.id, "position": entity.position, "tile": tile}))
	return events


## Tile of the spawn point of the lowest-id player: the owner of the world, who is always
## in it (Presence), so the trader comes to the owner's base however many friends are
## there. The map's spawn tile without players.
static func anchor_tile(state: GameState) -> Vector2i:
	var ids: Array[int] = []
	ids.assign(state.players.keys())
	ids.sort()
	if ids.is_empty():
		return state.world.map.spawn_tile if state.world.map != null else Vector2i.ZERO
	return WorldMap.world_to_tile(Interaction.feet_center(state.players[ids[0]].spawn_point))


## A tile for the trader near `anchor` (class comment), or NO_TILE.
static func pick_tile(state: GameState, anchor: Vector2i, rng: RandomNumberGenerator) -> Vector2i:
	for i: int in PLACE_TRIES:
		var offset: Vector2i = Vector2i(rng.randi_range(-RADIUS_TILES, RADIUS_TILES),
				rng.randi_range(-RADIUS_TILES, RADIUS_TILES))
		var d2: int = offset.length_squared()
		if d2 > RADIUS_TILES * RADIUS_TILES or d2 < MIN_DISTANCE_TILES * MIN_DISTANCE_TILES:
			continue
		var tile: Vector2i = anchor + offset
		if is_free_tile(state, tile):
			return tile
	return NO_TILE


## True when the trader may stand on `tile` (pick_tile's rules but the distance).
static func is_free_tile(state: GameState, tile: Vector2i) -> bool:
	var map: WorldMap = state.world.map
	if map == null or not map.in_bounds(tile) or map.is_footprint(tile):
		return false
	if Collision.is_box_blocked(state, LairBoss.feet_on_tile(tile, Collision.PLAYER_BOX), Collision.PLAYER_BOX):
		return false
	if Collision.is_tile_under_body(state, tile):
		return false
	return not Enclosure.is_enclosed(state, tile)
