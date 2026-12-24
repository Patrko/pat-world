class_name WorldGen
extends RefCounted
## Seed -> WorldMap. Pure and deterministic: the same seed, size and version always give
## the same map. All randomness comes from a private RngService for the seed (stream
## `worldgen`, `worldgen/retry_N` for retries), never from the game's RNG, so regenerating
## a map after loading a save does not depend on what the game drew since.
##
## Versions (SPEC 10.2): saves store the seed and the version (WorldState.gen_version), not
## the map, so what a version generates must never change: every new rule belongs to a new
## version. tests/core/worldgen/test_worldgen_unchanged.gd pins them.
##   VERSION_ORIGINAL      the maps of the first release
##   VERSION_FROZEN_NORTH  adds snow in the north with its own nodes, the Ranger's dwelling
##                         and the ice cave lair
##   VERSION_EMBER_WASTES  adds the Ember Wastes in the south (rules in EmberWastes): ash,
##                         basalt and lava, their nodes, cactus, the Alchemist's and the
##                         Fisher's dwellings and the dragon's nest. Its dwellings are placed
##                         by another search (more of them must fit)
##
## Steps per attempt: terrain from noise (elevation with an island falloff, moisture,
## dirt patches) -> keep the largest land mass -> spawn -> snow (version 2) -> difficulty
## rings -> resource nodes -> safe spawn area -> NPC dwellings -> boss lairs ->
## reachability check.
## An attempt that misses a constraint is retried with the next derived stream; when
## every attempt fails, the attempt with the fewest problems is returned and an error
## is logged (WorldMap.problems lists what failed).

const STREAM: StringName = &"worldgen"
const MAX_ATTEMPTS: int = 20

const VERSION_ORIGINAL: int = 1
const VERSION_FROZEN_NORTH: int = 2
const VERSION_EMBER_WASTES: int = 3
## Version new worlds are generated with.
const CURRENT_VERSION: int = VERSION_EMBER_WASTES

## Tiles of forced deep water along every map edge.
const BORDER_OCEAN: int = 8

# Elevation: fractal noise + bias - island falloff. The falloff runs over a "squircle"
# distance from the map centre ((x^4 + y^4)^(1/4) on coordinates normalized to -1..1:
# 0 at the centre, 1 at the middle of an edge), so the island fills the square map
# better than a circle while the corners stay ocean.
const ELEVATION_FREQUENCY: float = 0.010
const ELEVATION_OCTAVES: int = 4
const ELEVATION_BIAS: float = 0.30
const FALLOFF_START: float = 0.66
const FALLOFF_END: float = 0.96
const FALLOFF_STRENGTH: float = 1.8
## Elevation thresholds, low to high.
const DEEP_WATER_BELOW: float = -0.12
const SEA_LEVEL: float = 0.0
const BEACH_BELOW: float = 0.06
const HILLS_ABOVE: float = 0.55

# Moisture decides forest vs grassland; a third noise makes dirt patches in grassland.
const MOISTURE_FREQUENCY: float = 0.009
const MOISTURE_OCTAVES: int = 3
const FOREST_MOISTURE_ABOVE: float = 0.04
const DIRT_FREQUENCY: float = 0.06
const DIRT_OCTAVES: int = 2
const DIRT_NOISE_ABOVE: float = 0.32

# Snow (version 2): grass, forest and dirt tiles this many tiles or more north of the spawn
# tile, with the border moved by up to SNOW_BORDER_WOBBLE tiles either way by noise.
const SNOW_BORDER_TILES: float = 45.0
const SNOW_BORDER_WOBBLE: float = 14.0
const SNOW_BORDER_FREQUENCY: float = 0.03
const SNOW_BORDER_OCTAVES: int = 2
## Least share of the land that must be snow.
const SNOW_MIN_LAND_SHARE: float = 0.04

## Spawn: grass tile nearest the land mass centroid with no water within this many tiles
## (square neighbourhood).
const SPAWN_DRY_RADIUS: int = 3
## Within this distance of spawn (tile centres) there are at least SPAWN_MIN_TREES trees
## and SPAWN_MIN_ROCKS rocks.
const SPAWN_RESOURCE_RADIUS: int = 10
const SPAWN_MIN_TREES: int = 4
const SPAWN_MIN_ROCKS: int = 3
## No movement-blocking node within this many tiles of spawn (square neighbourhood).
const SPAWN_CLEAR_RADIUS: int = 2

## Difficulty ring = number of these radii (tiles from spawn) the tile is at or beyond.
const RING_RADII: Array[int] = [40, 80, 120]

## Terrain -> [[node id, chance per tile, minimum ring], ...]. One roll per land tile
## against the cumulative chances; an entry below its minimum ring places nothing.
const NODE_DENSITIES: Dictionary = {
	Terrain.FOREST: [[NodeTypes.PINE_TREE, 0.15, 0], [NodeTypes.OAK_TREE, 0.07, 0]],
	Terrain.GRASS: [[NodeTypes.OAK_TREE, 0.02, 0], [NodeTypes.BERRY_BUSH, 0.012, 0],
			[NodeTypes.FIBER_GRASS, 0.035, 0]],
	Terrain.ROCKY: [[NodeTypes.ROCK, 0.08, 0], [NodeTypes.COPPER_ROCK, 0.03, 1],
			[NodeTypes.IRON_ROCK, 0.02, 2]],
	Terrain.SAND: [[NodeTypes.CLAY, 0.02, 0]],
	Terrain.SNOW: [[NodeTypes.SNOWY_PINE, 0.03, 0], [NodeTypes.SNOWBERRY_BUSH, 0.014, 0],
			[NodeTypes.FROST_CRYSTAL_ROCK, 0.012, 2]],
}
## Like the NODE_DENSITIES entries, for snow tiles that were forest before the snow: the
## northern woods stay woods.
const SNOWY_WOODS_DENSITIES: Array = [[NodeTypes.SNOWY_PINE, 0.16, 0], [NodeTypes.SNOWBERRY_BUSH, 0.014, 0],
		[NodeTypes.FROST_CRYSTAL_ROCK, 0.012, 2]]

const NPC_HERMIT: StringName = &"hermit"
const NPC_SMITH: StringName = &"smith"
const NPC_FARMER: StringName = &"farmer"
const NPC_RANGER: StringName = &"ranger"
const NPC_ALCHEMIST: StringName = &"alchemist"
const NPC_FISHER: StringName = &"fisher"
## Placement order and biome of each dwelling (dwelling_npcs() for the ones of a version).
const DWELLING_NPCS: Array[StringName] = [NPC_HERMIT, NPC_SMITH, NPC_FARMER, NPC_RANGER, NPC_ALCHEMIST, NPC_FISHER]
const BIOME_FOREST: int = 0
const BIOME_ROCKY: int = 1
const BIOME_GRASSLAND: int = 2
const BIOME_SNOW: int = 3
## Index of the all-land mask after the biome masks (see _biome_masks()).
const _MASK_LAND: int = 4
const DWELLING_BIOMES: Dictionary = {
	NPC_HERMIT: BIOME_FOREST, NPC_SMITH: BIOME_ROCKY, NPC_FARMER: BIOME_GRASSLAND, NPC_RANGER: BIOME_SNOW,
}
const DWELLING_SIZE: Vector2i = Vector2i(3, 3)
## Minimum distance (footprint centres / spawn tile centre) from spawn and between
## dwellings.
const DWELLING_MIN_SPAWN_DISTANCE: float = 60.0
const DWELLING_MIN_APART: float = 60.0
## Random draws of all the dwellings before the attempt counts as failed.
const DWELLING_TRIES: int = 30

# Boss lairs: the keys of WorldMap.lairs, the values of EnemyDef.lair and reach targets of
# quests (the troll's is just "lair", as in the quests written when there was only one).
const LAIR_TROLL: StringName = &"lair"
const LAIR_ICE_CAVE: StringName = &"ice_cave"
const LAIR_DRAGON_NEST: StringName = &"dragon_nest"
const LAIR_IDS: Array[StringName] = [LAIR_TROLL, LAIR_ICE_CAVE, LAIR_DRAGON_NEST]
const LAIR_SIZE: Vector2i = Vector2i(2, 2)
## The troll lair goes in ring 3 forest when there is any, else in the farthest forest
## site; closer than this counts as a failed constraint.
const LAIR_MIN_SPAWN_DISTANCE: float = 90.0
## The ice cave goes on any snow site at least this far from spawn (so its whole footprint
## is in ring 2+), from every dwelling and from the troll lair (distances of centres).
const ICE_CAVE_MIN_SPAWN_DISTANCE: float = 82.0
const ICE_CAVE_MIN_DWELLING_DISTANCE: float = 20.0
const ICE_CAVE_MIN_LAIR_DISTANCE: float = 40.0


## True for a version generate() knows.
static func is_known_version(version: int) -> bool:
	return version >= VERSION_ORIGINAL and version <= CURRENT_VERSION


## The dwellings a map of `version` has, in placement order.
static func dwelling_npcs(version: int) -> Array[StringName]:
	var out: Array[StringName] = DWELLING_NPCS.duplicate()
	if version < VERSION_FROZEN_NORTH:
		out.erase(NPC_RANGER)
	if version < VERSION_EMBER_WASTES:
		out.erase(NPC_ALCHEMIST)
		out.erase(NPC_FISHER)
	return out


## Generates the map for `world_seed` as `version` of the rules does. Never returns null.
static func generate(world_seed: int, width: int = WorldState.DEFAULT_WIDTH,
		height: int = WorldState.DEFAULT_HEIGHT, version: int = CURRENT_VERSION) -> WorldMap:
	if not is_known_version(version):
		push_error("WorldGen: unknown version %d" % version)
		version = clampi(version, VERSION_ORIGINAL, CURRENT_VERSION)
	var rngs: RngService = RngService.new(world_seed)
	var best: WorldMap = null
	for attempt: int in MAX_ATTEMPTS:
		var stream_name: StringName = STREAM
		if attempt > 0:
			stream_name = StringName("%s/retry_%d" % [STREAM, attempt])
		var map: WorldMap = _generate_attempt(width, height, version, rngs.stream(stream_name))
		map.world_seed = world_seed
		map.gen_version = version
		map.attempts = attempt + 1
		if map.problems.is_empty():
			return map
		if best == null or map.problems.size() < best.problems.size():
			best = map
	best.attempts = MAX_ATTEMPTS
	push_error("WorldGen: seed %d (%dx%d, version %d) failed every constraint check after %d attempts: %s"
			% [world_seed, width, height, version, MAX_ATTEMPTS, "; ".join(best.problems)])
	return best


## Distance in tiles between the centre of `rect` and the centre of tile `t`.
static func distance_to_tile(rect: Rect2i, t: Vector2i) -> float:
	return rect_center(rect).distance_to(Vector2(t) + Vector2(0.5, 0.5))


## Centre of a footprint, in tile units.
static func rect_center(rect: Rect2i) -> Vector2:
	return Vector2(rect.position) + Vector2(rect.size) * 0.5


static func _generate_attempt(width: int, height: int, version: int, rng: RandomNumberGenerator) -> WorldMap:
	var map: WorldMap = WorldMap.new(width, height)
	_make_terrain(map, rng)
	_keep_largest_land_mass(map)
	if not _place_spawn(map):
		map.problems.append("no grass tile for spawn")
		return map
	var snowy_woods: PackedByteArray = PackedByteArray()
	if version >= VERSION_FROZEN_NORTH:
		snowy_woods = _make_snow(map, rng)
		if snow_share(map) < SNOW_MIN_LAND_SHARE:
			map.problems.append("only %.1f %% of the land is snow" % (100.0 * snow_share(map)))
			return map
	if version >= VERSION_EMBER_WASTES:
		EmberWastes.make_terrain(map, rng)
		if not map.problems.is_empty():
			return map
	_compute_rings(map)
	_place_nodes(map, rng, snowy_woods)
	if version >= VERSION_EMBER_WASTES:
		EmberWastes.place_nodes(map, rng)
	_secure_spawn(map, rng)
	var reachable: PackedByteArray = _flood(map.walkable_mask(), width, height, map.index_of(map.spawn_tile))
	var masks: Array[PackedByteArray] = _biome_masks(map)
	var sats: Array[PackedInt32Array] = []
	for mask: PackedByteArray in masks:
		sats.append(_summed_area(mask, width, height))
	if version >= VERSION_EMBER_WASTES:
		EmberWastes.place_dwellings(map, rng, reachable, masks, sats)
	else:
		_place_dwellings(map, version, rng, reachable, masks, sats)
	_place_troll_lair(map, rng, reachable, masks, sats)
	if version >= VERSION_FROZEN_NORTH:
		_place_ice_cave(map, rng, reachable, masks, sats)
	if version >= VERSION_EMBER_WASTES:
		EmberWastes.place_dragon_nest(map, rng, reachable)
	_check_reachable(map)
	return map


# --- Terrain ---------------------------------------------------------------------------

static func _make_noise(rng: RandomNumberGenerator, frequency: float, octaves: int) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	# FastNoiseLite takes a 32-bit seed: derive a non-negative one from the stream.
	noise.seed = rng.randi() & 0x7FFFFFFF
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	return noise


static func _make_terrain(map: WorldMap, rng: RandomNumberGenerator) -> void:
	var elevation: FastNoiseLite = _make_noise(rng, ELEVATION_FREQUENCY, ELEVATION_OCTAVES)
	var moisture: FastNoiseLite = _make_noise(rng, MOISTURE_FREQUENCY, MOISTURE_OCTAVES)
	var dirt: FastNoiseLite = _make_noise(rng, DIRT_FREQUENCY, DIRT_OCTAVES)
	var w: int = map.width
	var h: int = map.height
	# Terrain starts as WATER_DEEP everywhere; the border band is simply never touched.
	for y: int in range(BORDER_OCEAN, h - BORDER_OCEAN):
		var ny: float = (float(y) + 0.5) / float(h) * 2.0 - 1.0
		for x: int in range(BORDER_OCEAN, w - BORDER_OCEAN):
			var nx: float = (float(x) + 0.5) / float(w) * 2.0 - 1.0
			var edge_distance: float = sqrt(sqrt(nx * nx * nx * nx + ny * ny * ny * ny))
			var falloff: float = smoothstep(FALLOFF_START, FALLOFF_END, edge_distance)
			var e: float = elevation.get_noise_2d(x, y) + ELEVATION_BIAS - falloff * FALLOFF_STRENGTH
			var t: int = Terrain.WATER_DEEP
			if e < DEEP_WATER_BELOW:
				t = Terrain.WATER_DEEP
			elif e < SEA_LEVEL:
				t = Terrain.WATER_SHALLOW
			elif e < BEACH_BELOW:
				t = Terrain.SAND
			elif e > HILLS_ABOVE:
				t = Terrain.ROCKY
			elif moisture.get_noise_2d(x, y) > FOREST_MOISTURE_ABOVE:
				t = Terrain.FOREST
			elif dirt.get_noise_2d(x, y) > DIRT_NOISE_ABOVE:
				t = Terrain.DIRT
			else:
				t = Terrain.GRASS
			map.terrain[y * w + x] = t


## Labels 4-connected land masses and turns every one but the largest into shallow
## water. Ties go to the mass found first in row-major order.
static func _keep_largest_land_mass(map: WorldMap) -> void:
	var w: int = map.width
	var n: int = map.width * map.height
	var terrain: PackedByteArray = map.terrain # read-only copy for the fill
	var label: PackedInt32Array = PackedInt32Array()
	label.resize(n)
	var queue: PackedInt32Array = PackedInt32Array()
	queue.resize(n)
	var next_label: int = 1
	var best_label: int = 0
	var best_size: int = 0
	for start: int in n:
		if label[start] != 0 or terrain[start] < Terrain.SAND:
			continue
		label[start] = next_label
		queue[0] = start
		var head: int = 0
		var tail: int = 1
		while head < tail:
			var i: int = queue[head]
			head += 1
			var x: int = i % w
			if x > 0 and label[i - 1] == 0 and terrain[i - 1] >= Terrain.SAND:
				label[i - 1] = next_label
				queue[tail] = i - 1
				tail += 1
			if x < w - 1 and label[i + 1] == 0 and terrain[i + 1] >= Terrain.SAND:
				label[i + 1] = next_label
				queue[tail] = i + 1
				tail += 1
			if i >= w and label[i - w] == 0 and terrain[i - w] >= Terrain.SAND:
				label[i - w] = next_label
				queue[tail] = i - w
				tail += 1
			if i < n - w and label[i + w] == 0 and terrain[i + w] >= Terrain.SAND:
				label[i + w] = next_label
				queue[tail] = i + w
				tail += 1
		if tail > best_size:
			best_size = tail
			best_label = next_label
		next_label += 1
	for i: int in n:
		if label[i] != 0 and label[i] != best_label:
			map.terrain[i] = Terrain.WATER_SHALLOW


# --- Spawn and rings -------------------------------------------------------------------

## Picks the grass tile closest to the land mass centroid with no water within
## SPAWN_DRY_RADIUS. Returns false when there is none.
static func _place_spawn(map: WorldMap) -> bool:
	var w: int = map.width
	var sum_x: float = 0.0
	var sum_y: float = 0.0
	var count: int = 0
	for i: int in map.terrain.size():
		if map.terrain[i] >= Terrain.SAND:
			sum_x += float(i % w) + 0.5
			@warning_ignore("integer_division")
			sum_y += float(i / w) + 0.5
			count += 1
	if count == 0:
		return false
	var centroid: Vector2 = Vector2(sum_x / count, sum_y / count)
	var best_d2: float = INF
	var found: bool = false
	for i: int in map.terrain.size():
		if map.terrain[i] != Terrain.GRASS:
			continue
		@warning_ignore("integer_division")
		var t: Vector2i = Vector2i(i % w, i / w)
		var d2: float = centroid.distance_squared_to(Vector2(t) + Vector2(0.5, 0.5))
		if d2 < best_d2 and not _water_near(map, t, SPAWN_DRY_RADIUS):
			best_d2 = d2
			map.spawn_tile = t
			found = true
	return found


## True when a tile within `radius` (square neighbourhood) of `t` is water or off-map.
static func _water_near(map: WorldMap, t: Vector2i, radius: int) -> bool:
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			if Terrain.is_water(map.terrain_at(t + Vector2i(dx, dy))):
				return true
	return false


static func _compute_rings(map: WorldMap) -> void:
	var w: int = map.width
	var sx: int = map.spawn_tile.x
	var sy: int = map.spawn_tile.y
	var r0: int = RING_RADII[0] * RING_RADII[0]
	var r1: int = RING_RADII[1] * RING_RADII[1]
	var r2: int = RING_RADII[2] * RING_RADII[2]
	for y: int in map.height:
		var dy2: int = (y - sy) * (y - sy)
		for x: int in w:
			var d2: int = (x - sx) * (x - sx) + dy2
			var ring: int = 0
			if d2 >= r2:
				ring = 3
			elif d2 >= r1:
				ring = 2
			elif d2 >= r0:
				ring = 1
			map.ring[y * w + x] = ring


# --- Snow ------------------------------------------------------------------------------

## Turns the grass, forest and dirt north of the noisy border into snow. Returns a
## row-major mask of the snow tiles that were forest.
static func _make_snow(map: WorldMap, rng: RandomNumberGenerator) -> PackedByteArray:
	var border: FastNoiseLite = _make_noise(rng, SNOW_BORDER_FREQUENCY, SNOW_BORDER_OCTAVES)
	var woods: PackedByteArray = PackedByteArray()
	woods.resize(map.terrain.size())
	var w: int = map.width
	for y: int in mini(map.spawn_tile.y, map.height):
		var north: float = float(map.spawn_tile.y - y)
		if north < SNOW_BORDER_TILES - SNOW_BORDER_WOBBLE:
			break
		for x: int in w:
			var i: int = y * w + x
			var t: int = map.terrain[i]
			if t != Terrain.GRASS and t != Terrain.FOREST and t != Terrain.DIRT:
				continue
			var wobble: float = clampf(border.get_noise_2d(x, y), -1.0, 1.0) * SNOW_BORDER_WOBBLE
			if north + wobble < SNOW_BORDER_TILES:
				continue
			if t == Terrain.FOREST:
				woods[i] = 1
			map.terrain[i] = Terrain.SNOW
	return woods


## Share (0..1) of the land tiles that are snow.
static func snow_share(map: WorldMap) -> float:
	var land: int = 0
	for t: int in map.terrain:
		if t >= Terrain.SAND:
			land += 1
	return 0.0 if land == 0 else float(map.terrain.count(Terrain.SNOW)) / float(land)


# --- Resource nodes --------------------------------------------------------------------

## One roll per land tile against its densities; snow tiles set in `snowy_woods` (row-major,
## only read for snow) use SNOWY_WOODS_DENSITIES.
static func _place_nodes(map: WorldMap, rng: RandomNumberGenerator, snowy_woods: PackedByteArray) -> void:
	var w: int = map.width
	for i: int in map.terrain.size():
		var terrain: int = map.terrain[i]
		if not NODE_DENSITIES.has(terrain):
			continue
		var roll: float = rng.randf()
		var entries: Array = NODE_DENSITIES[terrain]
		if terrain == Terrain.SNOW and snowy_woods[i] == 1:
			entries = SNOWY_WOODS_DENSITIES
		var cumulative: float = 0.0
		for entry: Array in entries:
			var chance: float = entry[1]
			cumulative += chance
			if roll < cumulative:
				var min_ring: int = entry[2]
				if map.ring[i] >= min_ring:
					var id: StringName = entry[0]
					@warning_ignore("integer_division")
					map.nodes[Vector2i(i % w, i / w)] = id
				break


## Clears blocking nodes next to spawn and adds trees and rocks until the spawn area has
## SPAWN_MIN_TREES trees and SPAWN_MIN_ROCKS rocks.
static func _secure_spawn(map: WorldMap, rng: RandomNumberGenerator) -> void:
	var spawn: Vector2i = map.spawn_tile
	for dy: int in range(-SPAWN_CLEAR_RADIUS, SPAWN_CLEAR_RADIUS + 1):
		for dx: int in range(-SPAWN_CLEAR_RADIUS, SPAWN_CLEAR_RADIUS + 1):
			var t: Vector2i = spawn + Vector2i(dx, dy)
			if map.nodes.has(t) and NodeTypes.blocks_movement(map.nodes[t]):
				map.nodes.erase(t)
	var trees: int = 0
	var rocks: int = 0
	var free_tiles: Array[Vector2i] = []
	var r: int = SPAWN_RESOURCE_RADIUS
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			if dx * dx + dy * dy > r * r:
				continue
			var t: Vector2i = spawn + Vector2i(dx, dy)
			if not map.in_bounds(t):
				continue
			if map.nodes.has(t):
				var id: StringName = map.nodes[t]
				if NodeTypes.is_tree(id):
					trees += 1
				elif id == NodeTypes.ROCK:
					rocks += 1
			elif maxi(absi(dx), absi(dy)) > SPAWN_CLEAR_RADIUS:
				free_tiles.append(t)
	_shuffle(free_tiles, rng)
	for t: Vector2i in free_tiles:
		if trees >= SPAWN_MIN_TREES and rocks >= SPAWN_MIN_ROCKS:
			break
		var terrain: int = map.terrain_at(t)
		var tree: StringName = NodeTypes.PINE_TREE if terrain == Terrain.FOREST else NodeTypes.OAK_TREE
		if trees < SPAWN_MIN_TREES and NodeTypes.biomes(tree).has(terrain):
			map.nodes[t] = tree
			trees += 1
		elif rocks < SPAWN_MIN_ROCKS and NodeTypes.biomes(NodeTypes.ROCK).has(terrain):
			map.nodes[t] = NodeTypes.ROCK
			rocks += 1
	if trees < SPAWN_MIN_TREES or rocks < SPAWN_MIN_ROCKS:
		map.problems.append("no room for %d trees and %d rocks near spawn" % [SPAWN_MIN_TREES, SPAWN_MIN_ROCKS])


# --- Dwellings and lairs ---------------------------------------------------------------

static func _place_dwellings(map: WorldMap, version: int, rng: RandomNumberGenerator, reachable: PackedByteArray,
		masks: Array[PackedByteArray], sats: Array[PackedInt32Array]) -> void:
	var npcs: Array[StringName] = dwelling_npcs(version)
	var candidates: Dictionary[StringName, Array] = {}
	for npc: StringName in npcs:
		var biome: int = DWELLING_BIOMES[npc]
		candidates[npc] = _footprint_candidates(map, masks[biome], sats[biome], sats[_MASK_LAND],
				reachable, DWELLING_SIZE, DWELLING_MIN_SPAWN_DISTANCE)
	var placed: Dictionary[StringName, Rect2i] = {}
	var missing: StringName = &""
	for attempt: int in DWELLING_TRIES:
		placed = {}
		missing = &""
		for npc: StringName in npcs:
			var options: Array[Rect2i] = []
			for rect: Rect2i in candidates[npc]:
				var far_enough: bool = true
				for other: StringName in placed:
					if rect_center(rect).distance_to(rect_center(placed[other])) < DWELLING_MIN_APART:
						far_enough = false
						break
				if far_enough:
					options.append(rect)
			if options.is_empty():
				missing = npc
				break
			placed[npc] = options[rng.randi_range(0, options.size() - 1)]
		if missing.is_empty():
			break
	if not missing.is_empty():
		map.problems.append("no site for the %s dwelling" % missing)
	map.dwellings = placed
	for npc: StringName in placed:
		_clear_nodes(map, placed[npc].grow(1))


static func _place_troll_lair(map: WorldMap, rng: RandomNumberGenerator, reachable: PackedByteArray,
		masks: Array[PackedByteArray], sats: Array[PackedInt32Array]) -> void:
	var sites: Array[Rect2i] = []
	for rect: Rect2i in _footprint_candidates(map, masks[BIOME_FOREST], sats[BIOME_FOREST], sats[_MASK_LAND],
			reachable, LAIR_SIZE, 0.0):
		var clear_of_dwellings: bool = true
		for npc: StringName in map.dwellings:
			if rect.grow(1).intersects(map.dwellings[npc].grow(1)):
				clear_of_dwellings = false
				break
		if clear_of_dwellings:
			sites.append(rect)
	if sites.is_empty():
		map.problems.append("no forest site for the troll lair")
		return
	var outer: Array[Rect2i] = []
	var farthest: Rect2i = sites[0]
	var farthest_distance: float = -1.0
	for rect: Rect2i in sites:
		var d: float = distance_to_tile(rect, map.spawn_tile)
		if d >= RING_RADII[2]:
			outer.append(rect)
		if d > farthest_distance:
			farthest_distance = d
			farthest = rect
	if not outer.is_empty():
		map.lairs[LAIR_TROLL] = outer[rng.randi_range(0, outer.size() - 1)]
	else:
		map.lairs[LAIR_TROLL] = farthest
		if farthest_distance < LAIR_MIN_SPAWN_DISTANCE:
			map.problems.append("troll lair only %.0f tiles from spawn" % farthest_distance)
	_clear_nodes(map, map.lairs[LAIR_TROLL].grow(1))


static func _place_ice_cave(map: WorldMap, rng: RandomNumberGenerator, reachable: PackedByteArray,
		masks: Array[PackedByteArray], sats: Array[PackedInt32Array]) -> void:
	var sites: Array[Rect2i] = []
	for rect: Rect2i in _footprint_candidates(map, masks[BIOME_SNOW], sats[BIOME_SNOW], sats[_MASK_LAND],
			reachable, LAIR_SIZE, ICE_CAVE_MIN_SPAWN_DISTANCE):
		var center: Vector2 = rect_center(rect)
		var free: bool = not map.lairs.has(LAIR_TROLL) \
				or center.distance_to(rect_center(map.lairs[LAIR_TROLL])) >= ICE_CAVE_MIN_LAIR_DISTANCE
		for npc: StringName in map.dwellings:
			if center.distance_to(rect_center(map.dwellings[npc])) < ICE_CAVE_MIN_DWELLING_DISTANCE:
				free = false
				break
		if free:
			sites.append(rect)
	if sites.is_empty():
		map.problems.append("no snow site for the ice cave")
		return
	map.lairs[LAIR_ICE_CAVE] = sites[rng.randi_range(0, sites.size() - 1)]
	_clear_nodes(map, map.lairs[LAIR_ICE_CAVE].grow(1))


## Footprints of `size` whose tiles are all in the biome (`biome_mask` and its summed-area
## table `biome_sat`), whose 1-tile margin is all land, whose entrance tile is reachable
## from spawn, and whose centre is at least `min_spawn_distance` from spawn. Row-major.
static func _footprint_candidates(map: WorldMap, biome_mask: PackedByteArray, biome_sat: PackedInt32Array,
		land_sat: PackedInt32Array, reachable: PackedByteArray, size: Vector2i,
		min_spawn_distance: float) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var w: int = map.width
	var area: int = size.x * size.y
	var margin_area: int = (size.x + 2) * (size.y + 2)
	var spawn_center: Vector2 = Vector2(map.spawn_tile) + Vector2(0.5, 0.5)
	var min_d2: float = min_spawn_distance * min_spawn_distance
	var half: Vector2 = Vector2(size) * 0.5
	# The margin (one tile around the footprint) must stay inside the map.
	var last: int = (size.y - 1) * w + size.x - 1 # from the top-left tile to the bottom-right one
	var down: int = size.y * (w + 1) # the same in the table: from the top to the bottom of the footprint
	for y: int in range(1, map.height - size.y):
		var row: int = y * w
		for x: int in range(1, w - size.x):
			if biome_mask[row + x] == 0 or biome_mask[row + x + last] == 0: # cheap early-out
				continue
			var at: int = row + y + x
			# _rect_sum() of the footprint, written out.
			if biome_sat[at + down + size.x] - biome_sat[at + size.x] - biome_sat[at + down] + biome_sat[at] != area:
				continue
			var rect: Rect2i = Rect2i(Vector2i(x, y), size)
			if (Vector2(x, y) + half).distance_squared_to(spawn_center) < min_d2:
				continue
			if _rect_sum(land_sat, w, rect.grow(1)) != margin_area:
				continue
			var entrance: Vector2i = WorldMap.entrance_tile(rect)
			if reachable[entrance.y * w + entrance.x] == 0:
				continue
			out.append(rect)
	return out


## Row-major masks, 1 where the tile is in the biome: [forest, rocky, grassland, snow,
## land] (indices BIOME_FOREST, BIOME_ROCKY, BIOME_GRASSLAND, BIOME_SNOW, _MASK_LAND).
static func _biome_masks(map: WorldMap) -> Array[PackedByteArray]:
	var n: int = map.width * map.height
	var forest: PackedByteArray = PackedByteArray()
	var rocky: PackedByteArray = PackedByteArray()
	var grassland: PackedByteArray = PackedByteArray()
	var snow: PackedByteArray = PackedByteArray()
	var land: PackedByteArray = PackedByteArray()
	forest.resize(n)
	rocky.resize(n)
	grassland.resize(n)
	snow.resize(n)
	land.resize(n)
	var terrain: PackedByteArray = map.terrain
	for i: int in n:
		var t: int = terrain[i]
		if t < Terrain.SAND or t == Terrain.LAVA: # Terrain.is_land()
			continue
		land[i] = 1
		if t == Terrain.GRASS or t == Terrain.DIRT: # Terrain.is_grassland()
			grassland[i] = 1
		elif t == Terrain.FOREST:
			forest[i] = 1
		elif t == Terrain.ROCKY:
			rocky[i] = 1
		elif t == Terrain.SNOW:
			snow[i] = 1
	return [forest, rocky, grassland, snow, land]


static func _clear_nodes(map: WorldMap, rect: Rect2i) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			map.nodes.erase(Vector2i(x, y))


## Final check: every dwelling entrance and every lair entrance connect to spawn by
## walkable tiles.
static func _check_reachable(map: WorldMap) -> void:
	var reachable: PackedByteArray = _flood(map.walkable_mask(), map.width, map.height,
			map.index_of(map.spawn_tile))
	var sites: Dictionary[String, Rect2i] = {}
	for npc: StringName in map.dwellings:
		sites["%s dwelling" % npc] = map.dwellings[npc]
	for id: StringName in map.lairs:
		sites["%s lair" % ("troll" if id == LAIR_TROLL else String(id))] = map.lairs[id]
	for site: String in sites:
		var entrance: Vector2i = WorldMap.entrance_tile(sites[site])
		if not map.in_bounds(entrance) or reachable[map.index_of(entrance)] == 0:
			map.problems.append("%s is not reachable from spawn" % site)


# --- Helpers ---------------------------------------------------------------------------

## 4-neighbour flood fill over `mask` (1 = passable) from index `start`. Returns 1 for
## every reached tile. Nothing is reached when `start` itself is not passable.
static func _flood(mask: PackedByteArray, w: int, h: int, start: int) -> PackedByteArray:
	var n: int = w * h
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(n)
	if start < 0 or start >= n or mask[start] == 0:
		return seen
	var queue: PackedInt32Array = PackedInt32Array()
	queue.resize(n)
	queue[0] = start
	seen[start] = 1
	var head: int = 0
	var tail: int = 1
	while head < tail:
		var i: int = queue[head]
		head += 1
		var x: int = i % w
		if x > 0 and seen[i - 1] == 0 and mask[i - 1] == 1:
			seen[i - 1] = 1
			queue[tail] = i - 1
			tail += 1
		if x < w - 1 and seen[i + 1] == 0 and mask[i + 1] == 1:
			seen[i + 1] = 1
			queue[tail] = i + 1
			tail += 1
		if i >= w and seen[i - w] == 0 and mask[i - w] == 1:
			seen[i - w] = 1
			queue[tail] = i - w
			tail += 1
		if i < n - w and seen[i + w] == 0 and mask[i + w] == 1:
			seen[i + w] = 1
			queue[tail] = i + w
			tail += 1
	return seen


## Summed-area table of a row-major byte mask: (w + 1) x (h + 1), first row/column zero.
static func _summed_area(mask: PackedByteArray, w: int, h: int) -> PackedInt32Array:
	var sw: int = w + 1
	var sat: PackedInt32Array = PackedInt32Array()
	sat.resize(sw * (h + 1))
	var i: int = 0
	var to: int = sw + 1
	for y: int in h:
		var row: int = 0
		for x: int in w:
			row += mask[i]
			sat[to] = sat[to - sw] + row
			i += 1
			to += 1
		to += 1
	return sat


## Sum of the mask over `rect`, which must lie inside the map.
static func _rect_sum(sat: PackedInt32Array, w: int, rect: Rect2i) -> int:
	var sw: int = w + 1
	var x0: int = rect.position.x
	var y0: int = rect.position.y
	var x1: int = rect.end.x
	var y1: int = rect.end.y
	return sat[y1 * sw + x1] - sat[y0 * sw + x1] - sat[y1 * sw + x0] + sat[y0 * sw + x0]


## Fisher-Yates shuffle driven by `rng` (Array.shuffle() would use the global RNG).
static func _shuffle(items: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = items[i]
		items[i] = items[j]
		items[j] = tmp
