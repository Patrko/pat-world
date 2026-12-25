class_name StateHash
extends RefCounted
## A fingerprint of the game state, to check that every computer of a co-op world has the
## same one (SPEC 10.3). Pure.
##
## The state is cut into slots() small slots (PARTS, the big parts in several slices), so
## hashing it can be spread over many ticks: the host hashes one slot per tick, every slot
## once in PERIOD_TICKS ticks, and a different hash also tells which part differs. Two
## states have the same slot hashes exactly when to_dict() gives the same values in the same
## order (the order of a Dictionary matters: rules go over some of them).
##
## Floats are compared bit by bit.

## Every slot is hashed once in this many ticks (5 s).
const PERIOD_TICKS: int = 100
## Part -> number of slices. "rules" is the small rest: tick, ids, clock, random numbers,
## NPCs and the single values of the world.
const PARTS: Dictionary[StringName, int] = {
	&"rules": 1, &"players": 1, &"entities": 4, &"structures": 24, &"nodes": 8, &"crops": 8, &"ground": 4,
}


static func slots() -> int:
	var count: int = 0
	for part: StringName in PARTS:
		count += PARTS[part]
	return count


## The slot to check at `tick`, or -1 for none.
static func slot_at(tick: int) -> int:
	var slot: int = posmod(tick, PERIOD_TICKS)
	return slot if slot < slots() else -1


## Name of the part slot `slot` belongs to (&"" for a slot that does not exist).
static func part_of(slot: int) -> StringName:
	var left: int = slot
	for part: StringName in PARTS:
		if left >= 0 and left < PARTS[part]:
			return part
		left -= PARTS[part]
	return &""


## 64-bit hash of slot `slot` of `state`.
static func of_slot(state: GameState, slot: int) -> int:
	var part: StringName = part_of(slot)
	var slice: int = slot
	for name: StringName in PARTS:
		if name == part:
			break
		slice -= PARTS[name]
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_MD5)
	context.update(var_to_bytes(_content(state, part, slice)))
	return context.finish().decode_s64(0)


## Hash of the whole state, as text. Slow on a big world: for tests and tools.
static func of_state(state: GameState) -> String:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(slots() * 8)
	for slot: int in slots():
		bytes.encode_s64(slot * 8, of_slot(state, slot))
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


static func _content(state: GameState, part: StringName, slice: int) -> Array:
	var world: WorldState = state.world
	var out: Array = []
	match part:
		&"rules":
			var npcs: Array = []
			for npc_id: StringName in state.npcs:
				npcs.append(state.npcs[npc_id].to_dict())
			var bosses: Array = world.defeated_bosses.keys()
			bosses.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
			var returns: Array = bosses.map(func(id: StringName) -> int: return world.boss_returns.get(id, -1))
			out = [state.tick, state.next_entity_id, state.clock.to_dict(), state.rng.to_dict(), npcs, world.seed,
					world.gen_version, world.width, world.height, world.farm_day, world.enemy_spawning, bosses, returns,
					world.structure_day, world.animal_day, world.burning_ground, world.events.to_dict()]
		&"players":
			for player_id: int in state.players:
				out.append(state.players[player_id].to_dict())
			for player_id: int in state.away_players:
				out.append(state.away_players[player_id].to_dict())
		&"entities":
			for entity_id: int in _slice(state.entities.keys(), slice, PARTS[part]):
				out.append(state.entities[entity_id].to_dict())
		&"structures":
			for tile: Vector2i in _slice(world.structures.keys(), slice, PARTS[part]):
				var entry: Dictionary = world.structures[tile]
				var contents: Inventory = world.container_at(tile)
				out.append([tile, String(world.structure_id_at(tile)), entry.get(WorldState.KEY_OPEN),
						null if contents == null else contents.to_dict()])
				for key: String in WorldState.INT_KEYS:
					if entry.has(key):
						out.append([key, entry[key]])
		&"nodes":
			for tile: Vector2i in _slice(world.node_state.keys(), slice, PARTS[part]):
				var node: Dictionary = world.node_state[tile]
				out.append([tile, node.get("hits_taken"), node.get("depleted"), node.get("regrow_tick"),
						node.get(WorldState.KEY_STUMP_HITS)])
		&"crops":
			for tile: Vector2i in _slice(world.crops.keys(), slice, PARTS[part]):
				var crop: Dictionary = world.crops[tile]
				out.append([tile, String(SerialUtil.to_string_name(crop.get("crop_id"))), crop.get("stage"),
						crop.get("progress_days"), crop.get("watered")])
		&"ground":
			# One kind of tile data per slice.
			match slice:
				0:
					out = [world.tile_overrides]
				1:
					out = [world.floors.keys(), world.floors.values(), world.roofs.keys(), world.roofs.values()]
				2:
					var removed: Array = world.removed_nodes.keys()
					removed.sort()
					out = [removed, _planted(world), world.eggs]
				3:
					out = [world.tilled_idle_days]
	return out


## The planted trees in their order, StringNames as text.
static func _planted(world: WorldState) -> Array:
	var out: Array = []
	for tile: Vector2i in world.planted:
		var entry: Dictionary = world.planted[tile]
		out.append([tile, String(SerialUtil.to_string_name(entry.get("node_id"))), entry.get("planted_tick"),
				entry.get("grown")])
	return out


## Every `count`-th of `keys` from the `slice`-th on, so neighbours that cost more than
## others (a row of full chests) end up in different slices.
static func _slice(keys: Array, slice: int, count: int) -> Array:
	var out: Array = []
	for i: int in range(slice, keys.size(), count):
		out.append(keys[i])
	return out
