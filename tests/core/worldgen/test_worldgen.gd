extends TestCase
## WorldGen: determinism, the SPEC 4.2 / 4.11 / 10.2 placement rules over several seeds
## (the current version; the old ones are pinned by test_worldgen_unchanged.gd), and
## generation time.

## Seeds checked by the rule tests: small, large, negative and full 64-bit values.
const SEEDS: Array[int] = [1, 2, 3, 7, 42, 99, 2024, 31337, -5, 9007199254740993]

## Maps generated for SEEDS, shared by the rule tests (generation is pure, so sharing
## the result between tests is safe and keeps the suite fast).
static var _cache: Dictionary[int, WorldMap] = {}


func _map(world_seed: int) -> WorldMap:
	if not _cache.has(world_seed):
		_cache[world_seed] = WorldGen.generate(world_seed)
	return _cache[world_seed]


## 4-neighbour flood fill over `passable` (row-major, 1 = passable) from `start`.
func _reach(passable: PackedByteArray, w: int, h: int, start: Vector2i) -> PackedByteArray:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(w * h)
	if passable[start.y * w + start.x] == 0:
		return seen
	var stack: Array[Vector2i] = [start]
	seen[start.y * w + start.x] = 1
	while not stack.is_empty():
		var t: Vector2i = stack.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = t + d
			if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h:
				continue
			var i: int = n.y * w + n.x
			if seen[i] == 0 and passable[i] == 1:
				seen[i] = 1
				stack.append(n)
	return seen


func _center(rect: Rect2i) -> Vector2:
	return Vector2(rect.position) + Vector2(rect.size) * 0.5


func _spawn_center(map: WorldMap) -> Vector2:
	return Vector2(map.spawn_tile) + Vector2(0.5, 0.5)


func _assert_maps_equal(a: WorldMap, b: WorldMap, label: String) -> void:
	assert_eq(a.width, b.width, label + " width")
	assert_eq(a.height, b.height, label + " height")
	assert_true(a.terrain == b.terrain, label + " terrain bytes identical")
	assert_true(a.ring == b.ring, label + " rings identical")
	assert_eq(a.nodes.size(), b.nodes.size(), label + " node count")
	assert_true(a.nodes == b.nodes, label + " nodes identical")
	assert_true(a.dwellings == b.dwellings, label + " dwellings identical")
	assert_true(a.lairs == b.lairs, label + " lairs identical")
	assert_eq(a.spawn_tile, b.spawn_tile, label + " spawn")
	assert_eq(a.attempts, b.attempts, label + " attempts")


func test_same_seed_gives_identical_map() -> void:
	var a: WorldMap = WorldGen.generate(4242)
	var b: WorldMap = WorldGen.generate(4242)
	assert_ne(a, b, "two separate objects")
	_assert_maps_equal(a, b, "seed 4242")
	assert_eq(a.world_seed, 4242)


func test_different_seeds_differ() -> void:
	var a: WorldMap = _map(1)
	var b: WorldMap = _map(2)
	assert_false(a.terrain == b.terrain, "terrain differs")
	assert_false(a.nodes == b.nodes, "nodes differ")
	assert_false(a.dwellings == b.dwellings, "dwellings differ")


## Seed 3 on a 200x200 map misses a constraint on its first attempt (found by a sweep;
## if tuning changes that, pick another seed/size where attempts > 1). The retry must
## still be deterministic and give a valid map.
func test_retry_is_deterministic_and_valid() -> void:
	var a: WorldMap = WorldGen.generate(3, 200, 200)
	var b: WorldMap = WorldGen.generate(3, 200, 200)
	assert_true(a.attempts > 1, "the first attempt failed (got %d attempt(s))" % a.attempts)
	assert_true(a.problems.is_empty(), "retry met every constraint: %s" % [a.problems])
	assert_eq(a.dwellings.size(), 6, "six dwellings")
	assert_eq(a.lairs.keys(), WorldGen.LAIR_IDS, "every lair placed")
	_assert_maps_equal(a, b, "retried seed 3")


func test_generation_under_3_seconds() -> void:
	var start: int = Time.get_ticks_usec()
	var map: WorldMap = WorldGen.generate(777)
	var elapsed_ms: float = (Time.get_ticks_usec() - start) / 1000.0
	print("    256x256 generation: %.1f ms (%d attempt(s))" % [elapsed_ms, map.attempts])
	assert_eq(map.width, 256)
	assert_eq(map.height, 256)
	assert_true(elapsed_ms < 3000.0, "generation took %.1f ms" % elapsed_ms)


func test_every_constraint_met() -> void:
	for s: int in SEEDS:
		var map: WorldMap = _map(s)
		assert_true(map.problems.is_empty(), "seed %d problems: %s" % [s, map.problems])
		assert_true(map.attempts >= 1 and map.attempts <= WorldGen.MAX_ATTEMPTS, "seed %d attempts" % s)
		assert_eq(map.terrain.size(), map.width * map.height, "seed %d terrain size" % s)
		assert_eq(map.ring.size(), map.width * map.height, "seed %d ring size" % s)


func test_border_is_deep_water() -> void:
	var b: int = WorldGen.BORDER_OCEAN
	assert_true(b >= 8)
	for s: int in SEEDS:
		var map: WorldMap = _map(s)
		var bad: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var on_border: bool = x < b or y < b or x >= map.width - b or y >= map.height - b
				if on_border and map.terrain_at(Vector2i(x, y)) != Terrain.WATER_DEEP:
					bad += 1
		assert_eq(bad, 0, "seed %d: border tiles that are not deep water" % s)


func test_single_land_mass() -> void:
	for s: int in SEEDS:
		var map: WorldMap = _map(s)
		var land: PackedByteArray = PackedByteArray()
		land.resize(map.width * map.height)
		var land_count: int = 0
		for i: int in land.size():
			if Terrain.is_land(map.terrain[i]):
				land[i] = 1
				land_count += 1
		var reached: PackedByteArray = _reach(land, map.width, map.height, map.spawn_tile)
		var reached_count: int = 0
		for i: int in reached.size():
			reached_count += reached[i]
		assert_true(land_count * 4 > map.width * map.height, "seed %d: a sizeable island (%d land tiles)" % [s, land_count])
		assert_eq(reached_count, land_count, "seed %d: all land connects to spawn" % s)


func test_spawn_rules() -> void:
	for s: int in SEEDS:
		var map: WorldMap = _map(s)
		var spawn: Vector2i = map.spawn_tile
		assert_eq(map.terrain_at(spawn), Terrain.GRASS, "seed %d: spawn on grass" % s)
		assert_true(map.is_walkable(spawn), "seed %d: spawn walkable" % s)
		assert_eq(map.ring_at(spawn), 0, "seed %d: spawn in ring 0" % s)
		var trees: int = 0
		var rocks: int = 0
		for dy: int in range(-10, 11):
			for dx: int in range(-10, 11):
				var t: Vector2i = spawn + Vector2i(dx, dy)
				var chebyshev: int = maxi(absi(dx), absi(dy))
				if chebyshev <= 3:
					assert_false(Terrain.is_water(map.terrain_at(t)), "seed %d: no water at %s" % [s, t])
				var id: StringName = map.node_at(t)
				if chebyshev <= 2 and not id.is_empty():
					assert_false(NodeTypes.blocks_movement(id), "seed %d: blocking %s at %s near spawn" % [s, id, t])
				if dx * dx + dy * dy <= 100:
					if NodeTypes.is_tree(id):
						trees += 1
					elif id == NodeTypes.ROCK:
						rocks += 1
		assert_true(trees >= 4, "seed %d: %d trees within 10 tiles of spawn" % [s, trees])
		assert_true(rocks >= 3, "seed %d: %d rocks within 10 tiles of spawn" % [s, rocks])


func test_rings_by_distance_from_spawn() -> void:
	for s: int in [1, 42]:
		var map: WorldMap = _map(s)
		for y: int in range(0, map.height, 5):
			for x: int in range(0, map.width, 5):
				var d: float = Vector2(x - map.spawn_tile.x, y - map.spawn_tile.y).length()
				var expected: int = 0
				for radius: int in WorldGen.RING_RADII:
					if d >= radius:
						expected += 1
				assert_eq(map.ring_at(Vector2i(x, y)), expected, "seed %d ring at %d,%d" % [s, x, y])


func test_nodes_on_allowed_land() -> void:
	for s: int in SEEDS:
		var map: WorldMap = _map(s)
		var counts: Dictionary[StringName, int] = {}
		for t: Vector2i in map.nodes:
			var id: StringName = map.nodes[t]
			var terrain: int = map.terrain_at(t)
			counts[id] = counts.get(id, 0) + 1
			if not assert_true(NodeTypes.is_known(id), "seed %d: unknown node %s" % [s, id]):
				continue
			assert_false(Terrain.is_water(terrain), "seed %d: %s on water at %s" % [s, id, t])
			assert_true(NodeTypes.biomes(id).has(terrain),
					"seed %d: %s on %s at %s" % [s, id, Terrain.name_of(terrain), t])
			if id == NodeTypes.COPPER_ROCK:
				assert_true(map.ring_at(t) >= 1, "seed %d: copper in ring 0 at %s" % [s, t])
			elif id == NodeTypes.IRON_ROCK:
				assert_true(map.ring_at(t) >= 2, "seed %d: iron below ring 2 at %s" % [s, t])
			elif id == NodeTypes.FROST_CRYSTAL_ROCK:
				assert_true(map.ring_at(t) >= 2, "seed %d: frost crystal below ring 2 at %s" % [s, t])
		for id: StringName in [NodeTypes.OAK_TREE, NodeTypes.PINE_TREE, NodeTypes.ROCK, NodeTypes.BERRY_BUSH,
				NodeTypes.FIBER_GRASS, NodeTypes.SNOWY_PINE, NodeTypes.SNOWBERRY_BUSH, NodeTypes.FROST_CRYSTAL_ROCK]:
			assert_true(counts.get(id, 0) > 0, "seed %d: some %s placed" % [s, id])


func test_walkability() -> void:
	var map: WorldMap = _map(1)
	var mask: PackedByteArray = map.walkable_mask()
	var mismatches: int = 0
	for y: int in map.height:
		for x: int in map.width:
			var t: Vector2i = Vector2i(x, y)
			if map.is_walkable(t) != (mask[y * map.width + x] == 1):
				mismatches += 1
	assert_eq(mismatches, 0, "walkable_mask matches is_walkable")
	assert_false(map.is_walkable(Vector2i(0, 0)), "deep water")
	assert_false(map.is_walkable(Vector2i(-1, 5)), "off the map")
	for t: Vector2i in map.nodes:
		assert_eq(map.is_walkable(t), not NodeTypes.blocks_movement(map.nodes[t]), "node %s at %s" % [map.nodes[t], t])
	for npc: StringName in map.dwellings:
		var rect: Rect2i = map.dwellings[npc]
		for x: int in range(rect.position.x, rect.end.x):
			assert_true(map.is_walkable(Vector2i(x, rect.position.y)), "%s roof row walkable" % npc)
			for y: int in range(rect.position.y + 1, rect.end.y):
				assert_false(map.is_walkable(Vector2i(x, y)), "%s bottom 3x2 blocks" % npc)
	for lair_id: StringName in map.lairs:
		assert_false(map.is_walkable(map.lairs[lair_id].end - Vector2i.ONE), "%s footprint blocks" % lair_id)


## Footprint + 1-tile margin: footprint tiles are land without nodes, margin tiles are
## walkable, and the entrance (south side) connects to spawn.
func _assert_site(map: WorldMap, rect: Rect2i, reached: PackedByteArray, label: String) -> void:
	var margin: Rect2i = rect.grow(1)
	for y: int in range(margin.position.y, margin.end.y):
		for x: int in range(margin.position.x, margin.end.x):
			var t: Vector2i = Vector2i(x, y)
			assert_true(Terrain.is_land(map.terrain_at(t)), "%s: land at %s" % [label, t])
			assert_eq(map.node_at(t), &"", "%s: no node at %s" % [label, t])
			if not rect.has_point(t):
				assert_true(map.is_walkable(t), "%s: margin walkable at %s" % [label, t])
	var entrance: Vector2i = WorldMap.entrance_tile(rect)
	assert_eq(entrance.y, rect.end.y, "%s: entrance just south of the footprint" % label)
	assert_true(entrance.x >= rect.position.x and entrance.x < rect.end.x, "%s: entrance below the footprint" % label)
	assert_eq(reached[entrance.y * map.width + entrance.x], 1, "%s: entrance %s reachable from spawn" % [label, entrance])


func test_dwellings() -> void:
	var biomes: Dictionary[StringName, Array] = {
		&"hermit": [Terrain.FOREST], &"smith": [Terrain.ROCKY], &"farmer": [Terrain.GRASS, Terrain.DIRT],
		&"ranger": [Terrain.SNOW], &"alchemist": [Terrain.ASH], &"fisher": [Terrain.SAND],
	}
	for s: int in SEEDS:
		var map: WorldMap = _map(s)
		var reached: PackedByteArray = _reach(map.walkable_mask(), map.width, map.height, map.spawn_tile)
		assert_eq(map.dwellings.size(), 6, "seed %d: six dwellings" % s)
		for npc: StringName in biomes:
			if not assert_true(map.dwellings.has(npc), "seed %d: %s dwelling" % [s, npc]):
				continue
			var rect: Rect2i = map.dwellings[npc]
			var label: String = "seed %d %s" % [s, npc]
			assert_eq(rect.size, Vector2i(3, 3), label + " size")
			var allowed: Array = biomes[npc]
			for y: int in range(rect.position.y, rect.end.y):
				for x: int in range(rect.position.x, rect.end.x):
					assert_true(allowed.has(map.terrain_at(Vector2i(x, y))), "%s: biome at %d,%d" % [label, x, y])
			var d: float = _center(rect).distance_to(_spawn_center(map))
			assert_true(d >= 60.0, "%s: %.1f tiles from spawn" % [label, d])
			for other: StringName in map.dwellings:
				if other != npc:
					var apart: float = _center(rect).distance_to(_center(map.dwellings[other]))
					assert_true(apart >= 60.0, "%s: %.1f tiles from %s" % [label, apart, other])
			_assert_site(map, rect, reached, label)


func test_troll_lair() -> void:
	for s: int in SEEDS:
		var map: WorldMap = _map(s)
		var label: String = "seed %d lair" % s
		var rect: Rect2i = map.lair_rect(WorldGen.LAIR_TROLL)
		if not assert_eq(rect.size, Vector2i(2, 2), label + " size"):
			continue
		var reached: PackedByteArray = _reach(map.walkable_mask(), map.width, map.height, map.spawn_tile)
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				assert_eq(map.terrain_at(Vector2i(x, y)), Terrain.FOREST, "%s: forest at %d,%d" % [label, x, y])
		var d: float = _center(rect).distance_to(_spawn_center(map))
		assert_true(d >= 90.0, "%s: %.1f tiles from spawn" % [label, d])
		for npc: StringName in map.dwellings:
			assert_false(rect.grow(1).intersects(map.dwellings[npc].grow(1)), "%s: clear of the %s dwelling" % [label, npc])
		_assert_site(map, rect, reached, label)


func test_ice_cave() -> void:
	for s: int in SEEDS:
		var map: WorldMap = _map(s)
		var label: String = "seed %d ice cave" % s
		var rect: Rect2i = map.lair_rect(WorldGen.LAIR_ICE_CAVE)
		if not assert_eq(rect.size, Vector2i(2, 2), label + " size"):
			continue
		var reached: PackedByteArray = _reach(map.walkable_mask(), map.width, map.height, map.spawn_tile)
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				assert_eq(map.terrain_at(Vector2i(x, y)), Terrain.SNOW, "%s: snow at %d,%d" % [label, x, y])
				assert_true(map.ring_at(Vector2i(x, y)) >= 2, "%s: ring 2+ at %d,%d" % [label, x, y])
		for npc: StringName in map.dwellings:
			assert_true(_center(rect).distance_to(_center(map.dwellings[npc])) >= 20.0, "%s: clear of %s" % [label, npc])
		_assert_site(map, rect, reached, label)


## Snow lies in the north only, never near the spawn, and is at least 4 % of the land; hills
## and beaches are left as they are.
func test_snow() -> void:
	for s: int in SEEDS:
		var map: WorldMap = _map(s)
		var snow: int = 0
		var land: int = 0
		var too_close: int = 0
		var not_snowed: int = 0
		for y: int in map.height:
			var north: int = map.spawn_tile.y - y
			for x: int in map.width:
				var t: int = map.terrain[y * map.width + x]
				land += 1 if Terrain.is_land(t) else 0
				if t == Terrain.SNOW:
					snow += 1
					too_close += 1 if north < 31 else 0
				elif north >= 59 and (t == Terrain.GRASS or t == Terrain.FOREST or t == Terrain.DIRT):
					not_snowed += 1
		assert_true(snow * 25 >= land, "seed %d: %d snow of %d land tiles" % [s, snow, land])
		assert_eq(too_close, 0, "seed %d: snow within 31 rows of spawn" % s)
		assert_eq(not_snowed, 0, "seed %d: green tiles far north" % s)


## Between the snow and the wastes every version draws the same terrain.
func test_versions_share_the_terrain_between_snow_and_wastes() -> void:
	var old: WorldMap = WorldGen.generate(42, 256, 256, WorldGen.VERSION_ORIGINAL)
	var now: WorldMap = _map(42)
	assert_eq([old.gen_version, now.gen_version], [1, 3])
	assert_eq(old.spawn_tile, now.spawn_tile)
	assert_false(old.terrain.has(Terrain.SNOW), "no snow in version 1")
	assert_false(old.terrain.has(Terrain.ASH), "no ash in version 1")
	var north: WorldMap = WorldGen.generate(42, 256, 256, WorldGen.VERSION_FROZEN_NORTH)
	for terrain: int in [Terrain.ASH, Terrain.BASALT, Terrain.LAVA]:
		assert_false(north.terrain.has(terrain), "no wastes in version 2")
	assert_eq(north.dwellings.size(), 4, "no alchemist or fisher in version 2")
	assert_false(north.lairs.has(WorldGen.LAIR_DRAGON_NEST), "no dragon nest in version 2")
	assert_eq(old.dwellings.keys(), [&"hermit", &"smith", &"farmer"], "no ranger in version 1")
	assert_eq(old.lairs.keys(), [WorldGen.LAIR_TROLL], "no ice cave in version 1")
	var changed: int = 0
	for i: int in now.terrain.size():
		if now.terrain[i] < Terrain.SNOW and now.terrain[i] != old.terrain[i]:
			changed += 1
	assert_eq(changed, 0, "only snow and wastes replace terrain")


func test_world_map_helpers() -> void:
	assert_eq(WorldMap.tile_to_world(Vector2i(0, 0)), Vector2(8, 8))
	assert_eq(WorldMap.tile_to_world(Vector2i(3, -2)), Vector2(56, -24))
	assert_eq(WorldMap.world_to_tile(Vector2(8, 8)), Vector2i(0, 0))
	assert_eq(WorldMap.world_to_tile(Vector2(15.99, 16.0)), Vector2i(0, 1))
	assert_eq(WorldMap.world_to_tile(Vector2(-0.5, 47.0)), Vector2i(-1, 2))
	assert_eq(WorldMap.world_to_tile(WorldMap.tile_to_world(Vector2i(200, 31))), Vector2i(200, 31))
	assert_eq(WorldMap.entrance_tile(Rect2i(10, 20, 3, 3)), Vector2i(11, 23))
	assert_eq(WorldMap.entrance_tile(Rect2i(10, 20, 2, 2)), Vector2i(11, 22))
	var map: WorldMap = WorldMap.new(4, 3)
	assert_eq(map.terrain.size(), 12)
	assert_true(map.in_bounds(Vector2i(3, 2)))
	assert_false(map.in_bounds(Vector2i(4, 0)))
	assert_false(map.in_bounds(Vector2i(0, -1)))
	assert_eq(map.terrain_at(Vector2i(9, 9)), Terrain.WATER_DEEP, "off-map terrain")
	assert_eq(map.ring_at(Vector2i(9, 9)), -1, "off-map ring")
	assert_eq(map.node_at(Vector2i(1, 1)), &"", "no node")
	map.terrain[map.index_of(Vector2i(1, 1))] = Terrain.GRASS
	assert_true(map.is_walkable(Vector2i(1, 1)), "grass walkable")
	map.nodes[Vector2i(1, 1)] = NodeTypes.FIBER_GRASS
	assert_true(map.is_walkable(Vector2i(1, 1)), "fiber grass does not block")
	map.nodes[Vector2i(1, 1)] = NodeTypes.OAK_TREE
	assert_false(map.is_walkable(Vector2i(1, 1)), "tree blocks")
	map.nodes.erase(Vector2i(1, 1))
	map.lairs[WorldGen.LAIR_ICE_CAVE] = Rect2i(1, 1, 1, 1)
	assert_false(map.is_walkable(Vector2i(1, 1)), "lair footprint blocks")
	map.terrain[map.index_of(Vector2i(2, 1))] = Terrain.WATER_SHALLOW
	assert_false(map.is_walkable(Vector2i(2, 1)), "shallow water blocks")
