extends TestCase
## The Ember Wastes of world generation version 3 (SPEC 11.6, EmberWastes): ash, basalt and
## lava in the south, their nodes, cactus, the Alchemist's tower, the Fisher's hut and the
## dragon's nest with its arena, over MANY seeds. (General rules: test_worldgen.gd.)

const SEED_COUNT: int = 24
const FIRST_SEED: int = 101

static var _maps: Array[WorldMap] = []


func _many() -> Array[WorldMap]:
	if _maps.is_empty():
		for i: int in SEED_COUNT:
			var start: int = Time.get_ticks_usec()
			_maps.append(WorldGen.generate(FIRST_SEED + i))
			var elapsed_ms: float = (Time.get_ticks_usec() - start) / 1000.0
			assert_true(elapsed_ms < 3000.0, "seed %d: generated in %.0f ms" % [FIRST_SEED + i, elapsed_ms])
	return _maps


func _label(map: WorldMap) -> String:
	return "seed %d" % map.world_seed


func test_everything_is_placed_on_every_seed() -> void:
	for map: WorldMap in _many():
		assert_eq(map.problems.size(), 0, "%s: %s" % [_label(map), map.problems])
		assert_eq(map.dwellings.keys(), WorldGen.DWELLING_NPCS, _label(map))
		assert_eq(map.lairs.keys(), WorldGen.LAIR_IDS, _label(map))


## At least 4 % of the land, never within 40 tiles of the spawn.
func test_wastes_lie_in_the_south() -> void:
	for map: WorldMap in _many():
		assert_true(EmberWastes.wastes_share(map) >= 0.04, "%s: %.3f" % [_label(map), EmberWastes.wastes_share(map)])
		var too_close: int = 0
		for i: int in map.terrain.size():
			if map.terrain[i] >= Terrain.ASH and floori(float(i) / float(map.width)) - map.spawn_tile.y < 40:
				too_close += 1
		assert_eq(too_close, 0, "%s: wastes near the spawn" % _label(map))


## Lava has only wastes around it, and every other land tile can still be reached by land.
func test_lava_blocks_but_never_cuts_the_land() -> void:
	for map: WorldMap in _many():
		var lava: int = 0
		var bad: int = 0
		for y: int in range(1, map.height - 1):
			for x: int in range(1, map.width - 1):
				if map.terrain_at(Vector2i(x, y)) != Terrain.LAVA:
					continue
				lava += 1
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					if map.terrain_at(Vector2i(x, y) + d) < Terrain.ASH:
						bad += 1
		assert_true(lava > 0, "%s: some lava" % _label(map))
		assert_eq(bad, 0, "%s: lava next to other terrain" % _label(map))
		var land: PackedByteArray = PackedByteArray()
		for t: int in map.terrain:
			land.append(1 if Terrain.is_land(t) else 0)
		var reached: PackedByteArray = WorldGen._flood(land, map.width, map.height, map.index_of(map.spawn_tile))
		assert_eq(reached.count(1), land.count(1), "%s: all land connects" % _label(map))


func test_lava_rules() -> void:
	assert_false(Terrain.is_land(Terrain.LAVA))
	assert_false(Terrain.is_water(Terrain.LAVA))
	assert_false(Terrain.is_habitat(Terrain.LAVA))
	assert_true(Terrain.is_land(Terrain.ASH) and Terrain.is_land(Terrain.BASALT))
	var state: GameState = MapFixture.grass_state(12, 12)
	var tile: Vector2i = Vector2i(5, 5)
	state.world.map.terrain[state.world.map.index_of(tile)] = Terrain.LAVA
	assert_true(Collision.is_tile_blocked(state, tile), "nobody walks on lava")
	assert_false(Collision.is_tile_blocked_flying(state, tile), "flyers pass")
	assert_false(ProjectileSystem.blocks_projectile(state, tile), "arrows pass")
	assert_false(state.world.map.is_walkable(tile))
	var player: PlayerState = MapFixture.add_player(state, Vector2(88, 72))
	player.inventory.set_slot(0, ItemStack.new(&"floor", 1))
	assert_ne(Building.place_check(state, 1, tile), "", "nothing can be built on it")


func test_nodes_of_the_wastes() -> void:
	var wanted: Array[StringName] = [NodeTypes.CHARRED_TREE, NodeTypes.OBSIDIAN_ROCK, NodeTypes.SULFUR_VENT,
			NodeTypes.FIRE_FLOWER, NodeTypes.CACTUS]
	for map: WorldMap in _many():
		var counts: Dictionary[StringName, int] = {}
		for tile: Vector2i in map.nodes:
			var id: StringName = map.nodes[tile]
			counts[id] = counts.get(id, 0) + 1
			if wanted.has(id):
				assert_true(NodeTypes.biomes(id).has(map.terrain_at(tile)), "%s: %s at %s" % [_label(map), id, tile])
		for id: StringName in wanted:
			assert_true(counts.get(id, 0) >= 10, "%s: %d x %s" % [_label(map), counts.get(id, 0), id])


## The tower stands at the edge of the wastes, the hut near water.
func test_the_new_dwellings_stand_where_they_belong() -> void:
	for map: WorldMap in _many():
		var tower: Rect2i = map.dwellings[WorldGen.NPC_ALCHEMIST]
		var edge: bool = false
		for step: int in range(1, EmberWastes.TOWER_BORDER_TILES + 1):
			var t: int = map.terrain_at(tower.position + Vector2i(1, -step))
			edge = edge or (Terrain.is_land(t) and not Terrain.is_wastes(t))
		assert_true(edge, "%s: the tower is near the border" % _label(map))
		var water: bool = false
		var near: Rect2i = map.dwellings[WorldGen.NPC_FISHER].grow(EmberWastes.HUT_WATER_TILES)
		for y: int in range(near.position.y, near.end.y):
			for x: int in range(near.position.x, near.end.x):
				water = water or Terrain.is_water(map.terrain_at(Vector2i(x, y)))
		assert_true(water, "%s: the hut is near water" % _label(map))


## Nobody a player visits in the first days lives beside scorpions and lava. (The Fisher does
## on the few islands whose only good beach is there.)
func test_the_first_homes_keep_away_from_the_wastes() -> void:
	for map: WorldMap in _many():
		for npc: StringName in [WorldGen.NPC_HERMIT, WorldGen.NPC_FARMER, WorldGen.NPC_SMITH, WorldGen.NPC_RANGER]:
			var near: Rect2i = map.dwellings[npc].grow(EmberWastes.HOME_WASTES_TILES)
			var wastes: int = 0
			for y: int in range(maxi(near.position.y, 0), mini(near.end.y, map.height)):
				for x: int in range(maxi(near.position.x, 0), mini(near.end.x, map.width)):
					wastes += 1 if Terrain.is_wastes(map.terrain_at(Vector2i(x, y))) else 0
			assert_eq(wastes, 0, "%s: wastes around the %s" % [_label(map), npc])


## Ring 3, and at least 14 x 14 clear basalt tiles one can walk to.
func test_dragon_nest_and_its_arena() -> void:
	for map: WorldMap in _many():
		var nest: Rect2i = map.lair_rect(WorldGen.LAIR_DRAGON_NEST)
		assert_eq(nest.size, EmberWastes.NEST_SIZE, _label(map))
		assert_eq(map.ring_at(nest.get_center()), 3, "%s: ring 3" % _label(map))
		var ground: Rect2i = EmberWastes.arena_floor(nest)
		assert_true(ground.size.x >= 14 + 2 * EmberWastes.ARENA_CORNER - 1 and ground.size.y >= 14, "size of the floor")
		var clear: Rect2i = Rect2i(ground.position + Vector2i(2, 1), ground.size - Vector2i(4, 1))
		assert_true(clear.size.x >= 14 and clear.size.y >= 14, "the clear part is 14 x 14")
		var bad: int = 0
		for y: int in range(clear.position.y, clear.end.y):
			for x: int in range(clear.position.x, clear.end.x):
				var tile: Vector2i = Vector2i(x, y)
				if map.terrain_at(tile) != Terrain.BASALT or not map.is_walkable(tile):
					bad += 1
		assert_eq(bad, 0, "%s: the arena is clear" % _label(map))
		var reached: PackedByteArray = WorldGen._flood(map.walkable_mask(), map.width, map.height,
				map.index_of(map.spawn_tile))
		assert_eq(reached[map.index_of(clear.get_center())], 1, "%s: the arena can be reached" % _label(map))
		assert_eq(reached[map.index_of(WorldMap.entrance_tile(nest))], 1, "%s: so can the nest" % _label(map))
		for npc: StringName in map.dwellings:
			assert_false(EmberWastes.arena_rect(nest).intersects(map.dwellings[npc].grow(2)), "%s: %s" % [_label(map), npc])
