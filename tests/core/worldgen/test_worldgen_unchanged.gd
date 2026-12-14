extends TestCase
## Moving the node rules from the NodeTypes table to data/nodes/ (task 9) must not
## change worldgen: terrain bytes and node placement for seeds 1 and 42 hash to the
## values recorded from the code before the migration (commit 6d2b655).

const EXPECTED: Dictionary = {
	1: {
		"terrain": "c3058d5d07ba90aa229fef20a162667163a986619791cc83aecd47e71440f2b6",
		"nodes": "e4781caecb0343de025a18f4ed0ef27b320803288dad9ac451769554441e90e7",
		"node_count": 4002,
		"spawn": Vector2i(126, 125),
	},
	42: {
		"terrain": "d3424024148ca08a7815616f4db7d9af1dfe8194abbd381da7922b286bf96adc",
		"nodes": "cf4c8ab681729c4cd98f810ced007974dea0940786eedb19922cf747bbb0b902",
		"node_count": 3482,
		"spawn": Vector2i(128, 127),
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


func test_seeds_hash_as_before_the_migration() -> void:
	for world_seed: int in EXPECTED:
		var expected: Dictionary = EXPECTED[world_seed]
		var map: WorldMap = WorldGen.generate(world_seed)
		assert_eq(_sha256(map.terrain), expected["terrain"], "seed %d terrain bytes" % world_seed)
		assert_eq(node_hash(map), expected["nodes"], "seed %d nodes" % world_seed)
		assert_eq(map.nodes.size(), expected["node_count"], "seed %d node count" % world_seed)
		assert_eq(map.spawn_tile, expected["spawn"], "seed %d spawn" % world_seed)
