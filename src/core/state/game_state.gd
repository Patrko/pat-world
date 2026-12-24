class_name GameState
extends RefCounted
## Root of all simulation state. Pure data: no Node references. Changed only by
## Commands and Systems run by Simulation.

## Save format version written by to_dict(). Bump when the format changes and add a
## migration step in SaveMigrations (from_dict() runs it). The save file itself is
## SaveFormat's: this dict plus an envelope (world name, timestamps, play time).
const VERSION: int = 5
## The player the world belongs to: the one of a single-player game and the host of a
## co-op one.
const OWNER_ID: int = 1

var world: WorldState = WorldState.new()
## The players in the world now, by id. Every rule that goes over "the players" means these.
var players: Dictionary[int, PlayerState] = {}
## Friends who left (co-op): their characters wait here, out of the world, until they come
## back (Presence, JoinCommand / LeaveCommand).
var away_players: Dictionary[int, PlayerState] = {}
var entities: Dictionary[int, EntityState] = {}
var clock: ClockState = ClockState.new()
var rng: RngService = RngService.new()
## NPC id (NpcDef) -> its bookkeeping (Npcs.create_all() fills it for a new game).
var npcs: Dictionary[StringName, NpcState] = {}
## Id for the next entity created; ids are never reused.
var next_entity_id: int = 1
## Simulation ticks run so far.
var tick: int = 0

## `entities` sorted and by kind; a cache, never saved.
var _lists: EntityLists = EntityLists.new()


## Fresh state for a world seed: world and RNG seeded, world map generated, clock at the
## new-game time, no players or entities.
static func create(world_seed: int) -> GameState:
	var s: GameState = GameState.new()
	s.world = WorldState.new(world_seed)
	s.world.regenerate_map()
	s.rng = RngService.new(world_seed)
	return s


## Every entity in ascending id. Read-only; stays as it is when entities come and go later.
func sorted_entities() -> Array[EntityState]:
	if _lists.next_id != next_entity_id or _lists.count != entities.size():
		_lists.rebuild(self)
	return _lists.all


## The entities of `kind` (EntityState.KIND_*) in ascending id; read-only like above.
func entities_of(kind: StringName) -> Array[EntityState]:
	if _lists.next_id != next_entity_id or _lists.count != entities.size():
		_lists.rebuild(self)
	return _lists.by_kind.get(kind, EntityLists.NONE)


## The kinds of enemies on the map (EnemyDef ids), each once; read-only like above.
func enemy_kinds() -> Array[StringName]:
	if _lists.next_id != next_entity_id or _lists.count != entities.size():
		_lists.rebuild(self)
	return _lists.enemy_ids


## `world_dict`: the world part when the caller makes it another way (NetSnapshot), else it
## is world.to_dict().
func to_dict(world_dict: Dictionary = {}) -> Dictionary:
	var players_out: Dictionary = {}
	for player_id: int in players:
		players_out[str(player_id)] = players[player_id].to_dict()
	var away_out: Dictionary = {}
	for player_id: int in away_players:
		away_out[str(player_id)] = away_players[player_id].to_dict()
	var entities_out: Dictionary = {}
	for entity_id: int in entities:
		entities_out[str(entity_id)] = entities[entity_id].to_dict()
	var npcs_out: Dictionary = {}
	for npc_id: StringName in npcs:
		npcs_out[String(npc_id)] = npcs[npc_id].to_dict()
	return {
		"version": VERSION,
		"tick": tick,
		"next_entity_id": next_entity_id,
		"world": world.to_dict() if world_dict.is_empty() else world_dict,
		"clock": clock.to_dict(),
		"rng": rng.to_dict(),
		"players": players_out,
		"away_players": away_out,
		"entities": entities_out,
		"npcs": npcs_out,
	}


## Returns null when `d` comes from a newer, unsupported format version; older versions
## are migrated first (SaveMigrations.migrate). The world map is not in the save: it is
## regenerated from the saved seed, generation version and size, or taken from `map` when
## that is the same one (a map never changes, so states can share it).
static func from_dict(p_d: Dictionary, map: WorldMap = null) -> GameState:
	var version: int = SerialUtil.to_int(p_d.get("version"), VERSION)
	if version > VERSION:
		return null
	var d: Dictionary = SaveMigrations.migrate(p_d)
	var s: GameState = GameState.new()
	s.tick = SerialUtil.to_int(d.get("tick"), 0)
	s.next_entity_id = SerialUtil.to_int(d.get("next_entity_id"), 1)
	s.world = WorldState.from_dict(SerialUtil.to_dict(d.get("world")))
	s.clock = ClockState.from_dict(SerialUtil.to_dict(d.get("clock")))
	if d.has("rng"):
		s.rng = RngService.from_dict(SerialUtil.to_dict(d.get("rng")))
	else:
		s.rng = RngService.new(s.world.seed)
	_players_from_dict(SerialUtil.to_dict(d.get("players")), s.players)
	_players_from_dict(SerialUtil.to_dict(d.get("away_players")), s.away_players)
	for player_id: int in s.players:
		s.away_players.erase(player_id)
	var saved_entities: Dictionary = SerialUtil.to_dict(d.get("entities"))
	for key: Variant in saved_entities:
		var entity: EntityState = EntityState.from_dict(SerialUtil.to_dict(saved_entities[key]))
		entity.id = SerialUtil.to_int(key, entity.id)
		s.entities[entity.id] = entity
		s.next_entity_id = maxi(s.next_entity_id, entity.id + 1)
	var saved_npcs: Dictionary = SerialUtil.to_dict(d.get("npcs"))
	for key: Variant in saved_npcs:
		var npc: NpcState = NpcState.from_dict(SerialUtil.to_dict(saved_npcs[key]))
		npc.def_id = SerialUtil.to_string_name(key, npc.def_id)
		if not npc.def_id.is_empty():
			s.npcs[npc.def_id] = npc
	if map != null and s.world.is_map_of(map):
		s.world.map = map
	else:
		s.world.regenerate_map()
	return s


static func _players_from_dict(saved: Dictionary, out: Dictionary[int, PlayerState]) -> void:
	for key: Variant in saved:
		var player: PlayerState = PlayerState.from_dict(SerialUtil.to_dict(saved[key]))
		player.id = SerialUtil.to_int(key, player.id)
		out[player.id] = player
