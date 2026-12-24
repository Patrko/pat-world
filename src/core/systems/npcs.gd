class_name Npcs
extends RefCounted
## NPC bodies on the map (SPEC 4.11): EntityState kind npc, def_id = NpcDef id, with
## their NpcState in GameState.npcs. Static; functions that change state say so.
##
## - A new game (create_all) gets an NpcState for every NpcDef; a dwelling NPC stands
##   centred on the tile in front of its dwelling's door (WorldMap.entrance_tile; its
##   home tile). Visitors (the trader) start away (TraderSystem brings them).
## - A world saved before one of its dwelling NPCs existed gets that NPC on loading, the
##   same way (place_missing; SaveFormat.from_dict).
## - NPCs never fight and cannot be hurt: combat, projectiles and enemy AI only look at
##   enemies and players (Enemies.living, EnemyAI.nearest_player), and no spawn happens
##   near dwellings (SpawnSystem.DWELLING_CLEARANCE_TILES).
## - Distances to an NPC are between feet centres (Interaction.feet_center); an NPC's
##   body is Collision.PLAYER_BOX.
## - Talking (TalkCommand) needs TALK_REACH_PX; an open dialogue stays open while the
##   player is within DIALOGUE_RANGE_PX (NpcSystem closes it beyond); trading needs
##   DIALOGUE_RANGE_PX too.
## - Found: a player is within FOUND_RADIUS_TILES of an NPC (NpcSystem) or talks to it;
##   PlayerState.found_npcs gets the NPC id and `npc_found` {npc_id, entity_id,
##   position, home_tile} is emitted for that player, once. An NPC inside its house is
##   found at its door (entity_id 0).
## - Busy: while a player talks to an NPC or has its shop open (PlayerState.dialogue_npc,
##   trading_npc) it stands still and faces that player (engaged_with).
## - A dwelling NPC inside its house (NpcState.inside, NpcLife) has no body; one whose
##   dwelling is not on this world's map does not exist.

const TALK_REACH_PX: float = 24.0
const DIALOGUE_RANGE_PX: float = 48.0
const FOUND_RADIUS_TILES: float = 6.0
## NpcDef id of the wandering trader.
const TRADER: StringName = &"trader"
## Emotes an NPC can show (`npc_emote`): wave (sees a player it knows), alarm (runs from
## an enemy), sleepy (woken by a knock), heart / happy / unsure (a gift).
const EMOTES: Array[StringName] = [&"wave", &"alarm", &"sleepy", &"heart", &"happy", &"unsure"]


## Fills GameState.npcs for a new game and puts every dwelling NPC whose dwelling exists
## on the map. The trader's first visit can come from the next day on. Changes state.
static func create_all(state: GameState) -> void:
	for npc_id: StringName in ContentDB.npc_ids():
		if not ContentDB.npc(npc_id).is_visitor():
			continue
		var npc: NpcState = NpcState.new(npc_id)
		state.npcs[npc_id] = npc
		npc.schedule_day = state.clock.day
	place_missing(state)


## Puts every dwelling NPC that has a home on this world's map but no body at its door, in
## NPC id order. Does nothing when nobody is missing (who is inside is not missing).
## Changes state.
static func place_missing(state: GameState) -> void:
	var map: WorldMap = state.world.map
	if map == null:
		return
	for npc_id: StringName in ContentDB.npc_ids():
		var def: NpcDef = ContentDB.npc(npc_id)
		if def.is_visitor() or not map.dwellings.has(def.home_dwelling) or entity_of(state, npc_id) != null:
			continue
		if state.npcs.has(npc_id) and state.npcs[npc_id].inside:
			continue
		spawn(state, npc_id, door_tile(map.dwellings[def.home_dwelling]))


## The walkable tile in front of a dwelling's door: its entrance tile.
static func door_tile(footprint: Rect2i) -> Vector2i:
	return WorldMap.entrance_tile(footprint)


## Puts NPC `npc_id` on the map centred on `tile` (its new home tile) and returns its
## entity. Creates its NpcState when missing. Changes state.
static func spawn(state: GameState, npc_id: StringName, tile: Vector2i) -> EntityState:
	var entity: EntityState = EntityState.new(state.next_entity_id, EntityState.KIND_NPC, npc_id)
	state.next_entity_id += 1
	entity.position = LairBoss.feet_on_tile(tile, Collision.PLAYER_BOX)
	entity.hp = 1
	state.entities[entity.id] = entity
	if not state.npcs.has(npc_id):
		state.npcs[npc_id] = NpcState.new(npc_id)
	var npc: NpcState = state.npcs[npc_id]
	npc.entity_id = entity.id
	npc.home_tile = tile
	return entity


## Removes NPC `npc_id`'s body from the map (its NpcState stays) and ends every
## dialogue and trade with it. Returns the `dialogue_closed` and `shop_closed` events.
## Changes state.
static func despawn(state: GameState, npc_id: StringName) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not state.npcs.has(npc_id):
		return events
	var npc: NpcState = state.npcs[npc_id]
	for player_id: int in talking_to(state, npc.entity_id):
		events.append(close_dialogue(state.players[player_id]))
	for player_id: int in Trading.trading_with(state, npc.entity_id):
		events.append(Trading.close(state.players[player_id]))
	state.entities.erase(npc.entity_id)
	npc.entity_id = 0
	return events


## The body of NPC `npc_id`, or null when it is not on the map.
static func entity_of(state: GameState, npc_id: StringName) -> EntityState:
	if not state.npcs.has(npc_id):
		return null
	return npc_entity(state, state.npcs[npc_id].entity_id)


## Entity `entity_id` when it is an NPC, else null.
static func npc_entity(state: GameState, entity_id: int) -> EntityState:
	var entity: EntityState = state.entities.get(entity_id, null)
	if entity == null or entity.kind != EntityState.KIND_NPC:
		return null
	return entity


static func def_of(entity: EntityState) -> NpcDef:
	return null if entity == null else ContentDB.npc(entity.def_id)


## Home tile of NPC entity `entity` (its NpcState), or the tile under its feet.
static func home_tile_of(state: GameState, entity: EntityState) -> Vector2i:
	if state.npcs.has(entity.def_id):
		return state.npcs[entity.def_id].home_tile
	return WorldMap.world_to_tile(Interaction.feet_center(entity.position))


## Distance between the feet centres of a player at `player_position` and `entity`.
static func distance(player_position: Vector2, entity: EntityState) -> float:
	return Interaction.feet_center(player_position).distance_to(Interaction.feet_center(entity.position))


static func in_talk_reach(player: PlayerState, entity: EntityState) -> bool:
	return distance(player.position, entity) <= TALK_REACH_PX


static func in_dialogue_range(player: PlayerState, entity: EntityState) -> bool:
	return distance(player.position, entity) <= DIALOGUE_RANGE_PX


## NPCs on the map, in ascending entity id.
static func all(state: GameState) -> Array[EntityState]:
	var out: Array[EntityState] = []
	var ids: Array[int] = []
	ids.assign(state.entities.keys())
	ids.sort()
	for entity_id: int in ids:
		var entity: EntityState = state.entities[entity_id]
		if entity.kind == EntityState.KIND_NPC:
			out.append(entity)
	return out


## The NPC whose feet centre is on `tile` (lowest id), or null.
static func at_tile(state: GameState, tile: Vector2i) -> EntityState:
	for entity: EntityState in all(state):
		if WorldMap.world_to_tile(Interaction.feet_center(entity.position)) == tile:
			return entity
	return null


## The nearest NPC within TALK_REACH_PX of `player` (ties: lowest id), or null.
static func nearest_in_reach(state: GameState, player: PlayerState) -> EntityState:
	var best: EntityState = null
	var best_distance: float = INF
	for entity: EntityState in all(state):
		var d: float = distance(player.position, entity)
		if d <= TALK_REACH_PX and d < best_distance:
			best = entity
			best_distance = d
	return best


## Ids of the players in a dialogue with entity `entity_id`, ascending.
static func talking_to(state: GameState, entity_id: int) -> Array[int]:
	var out: Array[int] = []
	if entity_id == 0:
		return out
	for player_id: int in state.players:
		if state.players[player_id].dialogue_npc == entity_id:
			out.append(player_id)
	out.sort()
	return out


## Ids of the players talking to entity `entity_id` or trading with it, ascending.
static func engaged_with(state: GameState, entity_id: int) -> Array[int]:
	var out: Array[int] = talking_to(state, entity_id)
	for player_id: int in Trading.trading_with(state, entity_id):
		if not out.has(player_id):
			out.append(player_id)
	out.sort()
	return out


## Ends `player`'s dialogue: `dialogue_closed` {npc} for the player. Changes state.
static func close_dialogue(player: PlayerState) -> GameEvent:
	var npc_entity_id: int = player.dialogue_npc
	player.dialogue_npc = 0
	player.dialogue_node = &""
	return GameEvent.new(&"dialogue_closed", {"npc": npc_entity_id}, player.id)


## Marks NPC `entity` found by `player` (first time only: `npc_found`). Changes state.
static func mark_found(state: GameState, player: PlayerState, entity: EntityState) -> Array[GameEvent]:
	return _mark_found(player, entity.def_id, entity.id, entity.position, home_tile_of(state, entity))


## Marks the NPC of `npc`, inside its house, found by `player` (like mark_found). Changes
## state.
static func mark_found_inside(player: PlayerState, npc: NpcState) -> Array[GameEvent]:
	return _mark_found(player, npc.def_id, 0, LairBoss.feet_on_tile(npc.home_tile, Collision.PLAYER_BOX), npc.home_tile)


static func _mark_found(player: PlayerState, npc_id: StringName, entity_id: int, position: Vector2,
		home_tile: Vector2i) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if player.found_npcs.has(npc_id):
		return events
	player.found_npcs[npc_id] = true
	events.append(GameEvent.new(&"npc_found", {"npc_id": npc_id, "entity_id": entity_id,
			"position": position, "home_tile": home_tile}, player.id))
	return events


## `npc_emote` {entity_id, npc_id, emote} (EMOTES): a small picture over the NPC's head.
## For `player_id` alone when it is not 0.
static func emote_event(entity: EntityState, emote: StringName, player_id: int = 0) -> GameEvent:
	return GameEvent.new(&"npc_emote", {"entity_id": entity.id, "npc_id": entity.def_id, "emote": emote}, player_id)


# What the NPCs know about things that other systems own, for NpcLife and the conditions of
# dialogue and remarks.

## True while people stay under their roof (rain and storm, whatever falls where they live).
static func is_bad_weather(state: GameState) -> bool:
	return Weather.is_rainy(state)


## Weather id (rain, storm, fog, snow, ash) where `player` is, null = of the whole world;
## &"" = clear.
static func sky_of(state: GameState, player: PlayerState = null) -> StringName:
	var now: StringName = state.world.events.weather if player == null else Weather.at(state, player.position)
	return &"" if now == Weather.CLEAR else now


## Nights until the next blood moon (0 = tonight); -1 = not known.
static func blood_moon_in(state: GameState) -> int:
	return BloodMoon.nights_until(state)


## True when `player` has a pet with it.
static func has_pet(state: GameState, player: PlayerState) -> bool:
	return Pets.following(state, player.id) != null
