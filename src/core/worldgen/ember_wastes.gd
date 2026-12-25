class_name EmberWastes
extends RefCounted
## The Ember Wastes (SPEC 11.6): the generation steps WorldGen adds from version
## VERSION_EMBER_WASTES on, and the shape of the dragon's arena. Static. Everything random
## comes from the stream of the generation attempt.
##
## - make_terrain(): grass, forest and dirt south of a noisy border become ASH. One noise
##   field then makes BASALT and, in the middle of it, LAVA. Lava never touches anything but
##   the wastes, so it cannot cut the land in two; ground a lava ring closes in becomes lava.
##   Hills, beaches and water stay as they are.
## - place_nodes(): the resource nodes of the wastes, and cactus on the southern beaches.
## - place_dwellings(): all the dwellings of the version, the Alchemist's tower in the ash
##   near its border and the Fisher's hut on a beach among them.
## - place_dragon_nest(): the nest footprint on the far side of its arena. The arena
##   (arena_rect) becomes solid basalt: no lava, no nodes, no water but for the cut corners,
##   so it may stand out into the sea. The nest lies in difficulty ring 3; only on maps
##   smaller than the game's it may lie nearer.

## Border of the wastes in tiles south of the spawn tile, moved by up to BORDER_WOBBLE either
## way by noise, but never nearer than MIN_SPAWN_ROWS.
const BORDER_TILES: float = 45.0
const BORDER_WOBBLE: float = 14.0
const BORDER_FREQUENCY: float = 0.03
const BORDER_OCTAVES: int = 2
const MIN_SPAWN_ROWS: int = 40
## Least share of the land that must be walkable wastes.
const MIN_LAND_SHARE: float = 0.04

## The heat noise: above BASALT_ABOVE the ground is basalt, above LAVA_ABOVE lava.
const HEAT_FREQUENCY: float = 0.055
const HEAT_OCTAVES: int = 2
const BASALT_ABOVE: float = 0.12
const LAVA_ABOVE: float = 0.33
## Lava needs this many tiles of wastes all around it.
const LAVA_MARGIN: int = 2

## Like WorldGen.NODE_DENSITIES: terrain -> [[node id, chance per tile, minimum ring], ...].
const NODE_DENSITIES: Dictionary = {
	Terrain.ASH: [[NodeTypes.CHARRED_TREE, 0.055, 0], [NodeTypes.FIRE_FLOWER, 0.014, 0],
			[NodeTypes.SULFUR_VENT, 0.006, 0]],
	Terrain.BASALT: [[NodeTypes.OBSIDIAN_ROCK, 0.05, 0], [NodeTypes.SULFUR_VENT, 0.025, 0],
			[NodeTypes.FIRE_FLOWER, 0.01, 0]],
}
## Chance of a cactus on a free beach tile south of the spawn tile.
const CACTUS_CHANCE: float = 0.04

## The Alchemist's tower: whole footprint in the ash, green land or hills at most this many
## tiles straight north of it.
const TOWER_BORDER_TILES: int = 12
## The Fisher's hut: whole footprint on the beach, water at most this many tiles away.
const HUT_WATER_TILES: int = 4
## The other homes keep this far from the wastes where the island has room for it: everybody
## visits them in the first days, and scorpions and fire slimes are no company then.
const HOME_WASTES_TILES: int = 16
## Where it has not: who may live closer to them, one after the other. The Hermit, whom
## everybody meets first, comes last.
const HOMES_GIVE_WAY: Array[StringName] = [WorldGen.NPC_FISHER, WorldGen.NPC_RANGER, WorldGen.NPC_SMITH,
		WorldGen.NPC_FARMER, WorldGen.NPC_HERMIT]
## Sites tried per dwelling (a random choice of all of them), and steps of the search for a
## set that keeps every distance.
const SITES_PER_DWELLING: int = 160
const SEARCH_STEPS: int = 1500

const NEST_SIZE: Vector2i = Vector2i(3, 3)
## The arena, and where the nest stands in it (columns and rows from its top-left tile): at
## the south end, so players coming from the north meet the dragon first. The part above the
## nest (arena_floor) is open ground, 19 x 15 tiles; water stays only on the corner tiles less
## than ARENA_CORNER steps from the corner itself.
const ARENA_SIZE: Vector2i = Vector2i(19, 21)
const ARENA_CORNER: int = 3
const NEST_OFFSET: Vector2i = Vector2i(8, 15)
const NEST_MIN_SPAWN_DISTANCE: float = 85.0
const NEST_MIN_DWELLING_DISTANCE: float = 24.0
const NEST_MIN_LAIR_DISTANCE: float = 40.0
## Ring 3 begins this far from spawn.
const NEST_WANTED_DISTANCE: float = 122.0


# --- Terrain ---------------------------------------------------------------------------

## Turns the south of the island into the wastes (class comment). Adds to map.problems when
## there is too little of it.
static func make_terrain(map: WorldMap, rng: RandomNumberGenerator) -> void:
	var border: FastNoiseLite = WorldGen._make_noise(rng, BORDER_FREQUENCY, BORDER_OCTAVES)
	var heat: FastNoiseLite = WorldGen._make_noise(rng, HEAT_FREQUENCY, HEAT_OCTAVES)
	var w: int = map.width
	var hot: Array[Vector2i] = [] # tiles hot enough for lava
	for y: int in range(map.spawn_tile.y + MIN_SPAWN_ROWS, map.height):
		var south: float = float(y - map.spawn_tile.y)
		for x: int in w:
			var i: int = y * w + x
			var t: int = map.terrain[i]
			if t != Terrain.GRASS and t != Terrain.FOREST and t != Terrain.DIRT:
				continue
			if south + clampf(border.get_noise_2d(x, y), -1.0, 1.0) * BORDER_WOBBLE < BORDER_TILES:
				continue
			var h: float = heat.get_noise_2d(x, y)
			map.terrain[i] = Terrain.BASALT if h > BASALT_ABOVE else Terrain.ASH
			if h > LAVA_ABOVE:
				hot.append(Vector2i(x, y))
	_make_lava(map, hot)
	var share: float = wastes_share(map)
	if share < MIN_LAND_SHARE:
		map.problems.append("only %.1f %% of the land is wastes" % (100.0 * share))


## Lava on every tile of `hot` with LAVA_MARGIN tiles of wastes around it, then on the
## ground it closes in.
static func _make_lava(map: WorldMap, hot: Array[Vector2i]) -> void:
	var pools: Array[Vector2i] = []
	for tile: Vector2i in hot:
		if _all_wastes(map, Rect2i(tile, Vector2i.ONE).grow(LAVA_MARGIN)):
			pools.append(tile)
	for tile: Vector2i in pools:
		map.terrain[map.index_of(tile)] = Terrain.LAVA
	var ground: PackedByteArray = PackedByteArray()
	ground.resize(map.terrain.size())
	var terrain: PackedByteArray = map.terrain
	for i: int in ground.size():
		if terrain[i] >= Terrain.SAND and terrain[i] != Terrain.LAVA: # Terrain.is_land()
			ground[i] = 1
	var reached: PackedByteArray = WorldGen._flood(ground, map.width, map.height, map.index_of(map.spawn_tile))
	for i: int in ground.size():
		if ground[i] == 1 and reached[i] == 0:
			map.terrain[i] = Terrain.LAVA


static func _all_wastes(map: WorldMap, rect: Rect2i) -> bool:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			if not Terrain.is_wastes(map.terrain_at(Vector2i(x, y))):
				return false
	return true


## Share (0..1) of the land tiles that are wastes a body can stand on.
static func wastes_share(map: WorldMap) -> float:
	var land: int = 0
	for t: int in map.terrain:
		if t >= Terrain.SAND and t != Terrain.LAVA: # Terrain.is_land()
			land += 1
	var wastes: int = map.terrain.count(Terrain.ASH) + map.terrain.count(Terrain.BASALT)
	return 0.0 if land == 0 else float(wastes) / float(land)


# --- Resource nodes --------------------------------------------------------------------

## One roll per tile of the wastes against NODE_DENSITIES and per free southern beach tile
## for a cactus. Runs after WorldGen._place_nodes, which leaves the wastes empty.
static func place_nodes(map: WorldMap, rng: RandomNumberGenerator) -> void:
	for y: int in range(map.spawn_tile.y, map.height):
		for x: int in map.width:
			var tile: Vector2i = Vector2i(x, y)
			var i: int = y * map.width + x
			var terrain: int = map.terrain[i]
			if terrain == Terrain.SAND:
				if rng.randf() < CACTUS_CHANCE and not map.nodes.has(tile):
					map.nodes[tile] = NodeTypes.CACTUS
				continue
			if not NODE_DENSITIES.has(terrain):
				continue
			var roll: float = rng.randf()
			var cumulative: float = 0.0
			for entry: Array in NODE_DENSITIES[terrain]:
				var chance: float = entry[1]
				cumulative += chance
				if roll < cumulative:
					var min_ring: int = entry[2]
					if map.ring[i] >= min_ring:
						map.nodes[tile] = entry[0]
					break


# --- Dwellings -------------------------------------------------------------------------

## Puts every dwelling of the version: at least WorldGen.DWELLING_MIN_SPAWN_DISTANCE from
## spawn and WorldGen.DWELLING_MIN_APART from each other. A search with backtracking over
## random sites of each one, the dwelling with the fewest sites first. Adds to map.problems
## when it finds no set.
static func place_dwellings(map: WorldMap, rng: RandomNumberGenerator, reachable: PackedByteArray,
		masks: Array[PackedByteArray], sats: Array[PackedInt32Array]) -> void:
	var sites: Dictionary[StringName, Array] = {}
	for npc: StringName in WorldGen.dwelling_npcs(WorldGen.VERSION_EMBER_WASTES):
		sites[npc] = _dwelling_sites(map, npc, reachable, masks, sats)
		if sites[npc].is_empty():
			map.problems.append("no site for the %s dwelling" % npc)
			return
	var wastes_sat: PackedInt32Array = _wastes_sums(map)
	var quiet: Dictionary[StringName, Array] = {}
	for npc: StringName in sites:
		quiet[npc] = sites[npc] if npc == WorldGen.NPC_ALCHEMIST else _away_from_wastes(map, sites[npc], wastes_sat)
	map.dwellings = _choose_sites(quiet, rng)
	for npc: StringName in HOMES_GIVE_WAY: # a small island: better beside the wastes than nowhere
		if not map.dwellings.is_empty():
			break
		quiet[npc] = sites[npc]
		map.dwellings = _choose_sites(quiet, rng)
	if map.dwellings.is_empty():
		map.problems.append("no room for every dwelling")
		return
	for npc: StringName in map.dwellings:
		WorldGen._clear_nodes(map, map.dwellings[npc].grow(1))


## One of `found` for each dwelling, far enough from each other; empty when there is no such set.
static func _choose_sites(found: Dictionary[StringName, Array], rng: RandomNumberGenerator) -> Dictionary[StringName, Rect2i]:
	var sites: Dictionary[StringName, Array] = {}
	var order: Array[StringName] = []
	for npc: StringName in found:
		var all: Array[Rect2i] = []
		all.assign(found[npc])
		sites[npc] = _some_of(all, SITES_PER_DWELLING, rng)
		order.append(npc)
	var rank: Dictionary[StringName, int] = {}
	for i: int in order.size():
		rank[order[i]] = sites[order[i]].size() * 100 + i
	order.sort_custom(func(a: StringName, b: StringName) -> bool: return rank[a] < rank[b])
	var chosen: Array[Rect2i] = _search(sites, order)
	var out: Dictionary[StringName, Rect2i] = {}
	for npc: StringName in sites:
		if not chosen.is_empty():
			out[npc] = chosen[order.find(npc)]
	return out


static func _dwelling_sites(map: WorldMap, npc: StringName, reachable: PackedByteArray,
		masks: Array[PackedByteArray], sats: Array[PackedInt32Array]) -> Array[Rect2i]:
	var min_distance: float = WorldGen.DWELLING_MIN_SPAWN_DISTANCE
	var land_sat: PackedInt32Array = sats[WorldGen._MASK_LAND]
	if WorldGen.DWELLING_BIOMES.has(npc):
		var biome: int = WorldGen.DWELLING_BIOMES[npc]
		return WorldGen._footprint_candidates(map, masks[biome], sats[biome], land_sat, reachable,
				WorldGen.DWELLING_SIZE, min_distance)
	var terrain: int = Terrain.ASH if npc == WorldGen.NPC_ALCHEMIST else Terrain.SAND
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(map.terrain.size())
	var ground: PackedByteArray = map.terrain
	for i: int in mask.size():
		if ground[i] == terrain:
			mask[i] = 1
	var out: Array[Rect2i] = []
	for rect: Rect2i in WorldGen._footprint_candidates(map, mask, WorldGen._summed_area(mask, map.width, map.height),
			land_sat, reachable, WorldGen.DWELLING_SIZE, min_distance):
		if npc == WorldGen.NPC_ALCHEMIST and _near_border(map, rect) \
				or npc == WorldGen.NPC_FISHER and WorldGen._water_near(map, rect.position + Vector2i.ONE, HUT_WATER_TILES):
			out.append(rect)
	return out


## The sites of `found` with no wastes within HOME_WASTES_TILES; all of them when there is none.
static func _away_from_wastes(map: WorldMap, found: Array, wastes_sat: PackedInt32Array) -> Array:
	var bounds: Rect2i = Rect2i(0, 0, map.width, map.height)
	var out: Array[Rect2i] = []
	for rect: Rect2i in found:
		if WorldGen._rect_sum(wastes_sat, map.width, rect.grow(HOME_WASTES_TILES).intersection(bounds)) == 0:
			out.append(rect)
	return found if out.is_empty() else out


## Summed areas of the tiles that belong to the wastes.
static func _wastes_sums(map: WorldMap) -> PackedInt32Array:
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(map.terrain.size())
	for i: int in mask.size():
		mask[i] = 1 if Terrain.is_wastes(map.terrain[i]) else 0
	return WorldGen._summed_area(mask, map.width, map.height)


## True when land that is not part of the wastes lies within TOWER_BORDER_TILES tiles
## straight north of `rect`.
static func _near_border(map: WorldMap, rect: Rect2i) -> bool:
	for step: int in range(1, TOWER_BORDER_TILES + 1):
		var t: int = map.terrain_at(rect.position + Vector2i(1, -step))
		if Terrain.is_land(t) and not Terrain.is_wastes(t):
			return true
	return false


## `count` of `rects` in random order (all of them, shuffled, when there are fewer).
static func _some_of(rects: Array[Rect2i], count: int, rng: RandomNumberGenerator) -> Array[Rect2i]:
	var n: int = mini(count, rects.size())
	for i: int in n:
		var j: int = rng.randi_range(i, rects.size() - 1)
		var tmp: Rect2i = rects[i]
		rects[i] = rects[j]
		rects[j] = tmp
	return rects.slice(0, n)


## One site for each dwelling of `order`, DWELLING_MIN_APART apart (depth first, at most
## SEARCH_STEPS sites tried); empty when there is no such set or the steps ran out.
static func _search(sites: Dictionary[StringName, Array], order: Array[StringName]) -> Array[Rect2i]:
	var chosen: Array[Rect2i] = []
	var next: PackedInt32Array = PackedInt32Array([0]) # per depth: index of the next site to try
	for step: int in SEARCH_STEPS:
		var depth: int = chosen.size()
		var options: Array = sites[order[depth]]
		var index: int = next[depth]
		while index < options.size() and not _keeps_apart(options[index], chosen):
			index += 1
		if index < options.size():
			next[depth] = index + 1
			chosen.append(options[index])
			if chosen.size() == order.size():
				return chosen
			next.append(0)
			continue
		if depth == 0:
			break
		next.remove_at(depth)
		chosen.pop_back()
	return [] as Array[Rect2i]


## Every dwelling has the same size, so the distance of the corners is that of the centres.
static func _keeps_apart(rect: Rect2i, others: Array[Rect2i]) -> bool:
	var at: Vector2i = rect.position
	for other: Rect2i in others:
		if (at - other.position).length() < WorldGen.DWELLING_MIN_APART:
			return false
	return true


# --- The dragon's nest -----------------------------------------------------------------

## The arena of a nest with footprint `nest`.
static func arena_rect(nest: Rect2i) -> Rect2i:
	return Rect2i(nest.position - NEST_OFFSET, ARENA_SIZE)


## The open part of the arena, above the nest.
static func arena_floor(nest: Rect2i) -> Rect2i:
	return Rect2i(nest.position - NEST_OFFSET, Vector2i(ARENA_SIZE.x, NEST_OFFSET.y))


## True when `tile` is in the arena of the dragon's nest of `map` (false without one).
static func in_arena(map: WorldMap, tile: Vector2i) -> bool:
	var nest: Rect2i = map.lair_rect(WorldGen.LAIR_DRAGON_NEST)
	return nest.has_area() and arena_rect(nest).has_point(tile)


static func place_dragon_nest(map: WorldMap, rng: RandomNumberGenerator, reachable: PackedByteArray) -> void:
	var inside: Rect2i = Rect2i(Vector2i.ZERO, Vector2i(map.width, map.height)).grow(-WorldGen.BORDER_OCEAN - 1)
	@warning_ignore("integer_division")
	var middle: Vector2i = Vector2i(ARENA_SIZE.x, NEST_OFFSET.y) / 2
	# Sites in ring 3: with the way in (a tile one can walk to) in the middle of the floor, or
	# at the corner of it that faces the spawn.
	var wanted: Array[Array] = [[], []]
	var farthest: Rect2i = Rect2i()
	var farthest_distance: float = 0.0
	for y: int in range(map.spawn_tile.y + MIN_SPAWN_ROWS, map.height):
		for x: int in map.width:
			var i: int = y * map.width + x
			if reachable[i] == 0 or not Terrain.is_wastes(map.terrain[i]):
				continue
			var side: Vector2i = Vector2i(2 if x > map.spawn_tile.x else ARENA_SIZE.x - 3, 2)
			var ways_in: Array[Vector2i] = [middle, side]
			for k: int in ways_in.size():
				var nest: Rect2i = Rect2i(Vector2i(x, y) - ways_in[k] + NEST_OFFSET, NEST_SIZE)
				var d: float = WorldGen.distance_to_tile(nest, map.spawn_tile)
				if (d < NEST_WANTED_DISTANCE and d <= farthest_distance) or not inside.encloses(arena_rect(nest)) \
						or not _nest_site_free(map, nest):
					continue
				if d >= NEST_WANTED_DISTANCE:
					wanted[k].append(nest)
				if d > farthest_distance:
					farthest_distance = d
					farthest = nest
	var sites: Array = wanted[0] if not wanted[0].is_empty() else wanted[1]
	if not sites.is_empty():
		farthest = sites[rng.randi_range(0, sites.size() - 1)]
	elif farthest_distance < NEST_MIN_SPAWN_DISTANCE or map.height >= WorldState.DEFAULT_HEIGHT:
		map.problems.append("no site for the dragon's nest (%.0f tiles)" % farthest_distance)
		return
	map.lairs[WorldGen.LAIR_DRAGON_NEST] = farthest
	var arena: Rect2i = arena_rect(farthest)
	WorldGen._clear_nodes(map, arena)
	for y: int in range(arena.position.y, arena.end.y):
		for x: int in range(arena.position.x, arena.end.x):
			var i: int = y * map.width + x
			var steps: int = mini(x - arena.position.x, arena.end.x - 1 - x) + mini(y - arena.position.y, arena.end.y - 1 - y)
			if steps >= ARENA_CORNER or Terrain.is_land(map.terrain[i]) or map.terrain[i] == Terrain.LAVA:
				map.terrain[i] = Terrain.BASALT


## True when a nest at `nest` keeps its distances from the dwellings and the other lairs.
static func _nest_site_free(map: WorldMap, nest: Rect2i) -> bool:
	var center: Vector2 = WorldGen.rect_center(arena_rect(nest))
	for npc: StringName in map.dwellings:
		if center.distance_to(WorldGen.rect_center(map.dwellings[npc])) < NEST_MIN_DWELLING_DISTANCE:
			return false
	for id: StringName in map.lairs:
		if center.distance_to(WorldGen.rect_center(map.lairs[id])) < NEST_MIN_LAIR_DISTANCE:
			return false
	return true
