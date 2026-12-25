extends TestCase
## The maps of each world generation version never change: a save stores only the seed and
## the version, so a different map would break real worlds. If this test fails, undo the
## change or put it into a new version; never edit a released version's values.
## Version 1: recorded from the first release (terrain, nodes and spawn: commit 6d2b655;
## dwellings and lair: commit d493647). Version 2: recorded when it was added (task 26a).
## Version 3 (the Ember Wastes): recorded for release 2.0, once more just before it, when the
## homes moved away from the wastes (no released game had this version yet).

const EXPECTED: Dictionary = {
	WorldGen.VERSION_ORIGINAL: {
		1: {
			"terrain": "c3058d5d07ba90aa229fef20a162667163a986619791cc83aecd47e71440f2b6",
			"nodes": "e4781caecb0343de025a18f4ed0ef27b320803288dad9ac451769554441e90e7",
			"node_count": 4002,
			"spawn": Vector2i(126, 125),
			"dwellings": {&"hermit": Vector2i(166, 45), &"smith": Vector2i(124, 207), &"farmer": Vector2i(40, 196)},
			"lairs": {&"lair": Vector2i(216, 189)},
		},
		42: {
			"terrain": "d3424024148ca08a7815616f4db7d9af1dfe8194abbd381da7922b286bf96adc",
			"nodes": "cf4c8ab681729c4cd98f810ced007974dea0940786eedb19922cf747bbb0b902",
			"node_count": 3482,
			"spawn": Vector2i(128, 127),
			"dwellings": {&"hermit": Vector2i(158, 45), &"smith": Vector2i(61, 199), &"farmer": Vector2i(54, 124)},
			"lairs": {&"lair": Vector2i(192, 30)},
		},
	},
	WorldGen.VERSION_FROZEN_NORTH: {
		1: {
			"terrain": "04285e98c0f5dc8519877150b51972669d4bc5c69e7c7b1cd60c9302562b1317",
			"nodes": "50a79539adf769b1e522b474db82c3a2b0247e3c8896672a8c25956be7ed5950",
			"node_count": 3859,
			"spawn": Vector2i(126, 125),
			"dwellings": {&"hermit": Vector2i(122, 221), &"smith": Vector2i(207, 129), &"farmer": Vector2i(42, 149), &"ranger": Vector2i(196, 43)},
			"lairs": {&"lair": Vector2i(216, 189), &"ice_cave": Vector2i(72, 49)},
		},
		42: {
			"terrain": "eccbb8e86841b28d66c8f2627fb20f418ff04ff7cc3829df85190089285e16f2",
			"nodes": "f381803a394b19da7a36edd44fd15575dfc5ff6a47058c14a2831b5d20f5b1d9",
			"node_count": 3505,
			"spawn": Vector2i(128, 127),
			"dwellings": {&"hermit": Vector2i(164, 175), &"smith": Vector2i(50, 195), &"farmer": Vector2i(34, 121), &"ranger": Vector2i(190, 77)},
			"lairs": {&"lair": Vector2i(68, 224), &"ice_cave": Vector2i(203, 48)},
		},
	},
	WorldGen.VERSION_EMBER_WASTES: {
		1: {
			"terrain": "d3f9d7db8ea0552bf030f0cd5f83932a85759585d35528582f006fc9ac6cce63",
			"nodes": "15a7d4c7cc6c9744457d5ea661858189d17716b3c7dd7c7f2db3edd2492fa8a2",
			"node_count": 3524,
			"spawn": Vector2i(126, 125),
			"dwellings": {&"hermit": Vector2i(34, 81), &"smith": Vector2i(218, 138), &"farmer": Vector2i(37, 144),
					&"ranger": Vector2i(101, 37), &"alchemist": Vector2i(124, 196), &"fisher": Vector2i(179, 80)},
			"lairs": {&"lair": Vector2i(228, 129), &"ice_cave": Vector2i(200, 62), &"dragon_nest": Vector2i(36, 208)},
		},
		42: {
			"terrain": "b008f9d9b2faead1d83bf34e038758f1d40c8a17eeb287dd5165b8b3ce6c4ecd",
			"nodes": "8c9c2a99be5f2ca7f1f58c55c02a6e5e1f6ff3a6192999ef94b0b272e583b181",
			"node_count": 3123,
			"spawn": Vector2i(128, 127),
			"dwellings": {&"hermit": Vector2i(51, 87), &"smith": Vector2i(195, 153), &"farmer": Vector2i(59, 148),
					&"ranger": Vector2i(119, 42), &"alchemist": Vector2i(77, 217), &"fisher": Vector2i(196, 85)},
			"lairs": {&"lair": Vector2i(224, 165), &"ice_cave": Vector2i(181, 56), &"dragon_nest": Vector2i(199, 225)},
		},
	},
}


static func _sha256(bytes: PackedByteArray) -> String:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


## "x,y:id" for every node, row by row, joined by ";".
static func node_hash(map: WorldMap) -> String:
	var tiles: Array[Vector2i] = []
	tiles.assign(map.nodes.keys())
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var parts: PackedStringArray = PackedStringArray()
	for t: Vector2i in tiles:
		parts.append("%d,%d:%s" % [t.x, t.y, map.nodes[t]])
	return _sha256(";".join(parts).to_utf8_buffer())


## Site id -> top-left tile.
static func _positions(sites: Dictionary[StringName, Rect2i]) -> Dictionary:
	var out: Dictionary = {}
	for id: StringName in sites:
		out[id] = sites[id].position
	return out


func test_every_version_generates_its_recorded_maps() -> void:
	assert_true(EXPECTED.has(WorldGen.CURRENT_VERSION), "the current version is pinned")
	for version: int in EXPECTED:
		for world_seed: int in EXPECTED[version]:
			var expected: Dictionary = EXPECTED[version][world_seed]
			var label: String = "version %d seed %d" % [version, world_seed]
			var map: WorldMap = WorldGen.generate(world_seed, 256, 256, version)
			assert_eq(map.gen_version, version, label)
			assert_eq(_sha256(map.terrain), expected["terrain"], label + " terrain bytes")
			assert_eq(node_hash(map), expected["nodes"], label + " nodes")
			assert_eq(map.nodes.size(), expected["node_count"], label + " node count")
			assert_eq(map.spawn_tile, expected["spawn"], label + " spawn")
			assert_eq(_positions(map.dwellings), expected["dwellings"], label + " dwellings")
			assert_eq(_positions(map.lairs), expected["lairs"], label + " lairs")
