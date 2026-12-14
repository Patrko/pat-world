extends TestCase
## RngService: deterministic, independent named streams that survive save/load.


func _draw(rng: RandomNumberGenerator, count: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in count:
		out.append(rng.randi())
	return out


func _json_round_trip(d: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(JSON.stringify(d, "", true, true))
	if not parsed is Dictionary:
		fail("JSON round trip did not give a Dictionary")
		return {}
	return parsed


func test_fnv1a64_known_vectors() -> void:
	# Reference values from the FNV specification's 64-bit FNV-1a test suite.
	assert_eq(SerialUtil.int64_to_hex(RngService.fnv1a64_string("")), "cbf29ce484222325")
	assert_eq(SerialUtil.int64_to_hex(RngService.fnv1a64_string("a")), "af63dc4c8601ec8c")
	assert_eq(SerialUtil.int64_to_hex(RngService.fnv1a64_string("foobar")), "85944171f73967e8")


func test_same_seed_and_name_give_same_sequence() -> void:
	var a: RngService = RngService.new(12345)
	var b: RngService = RngService.new(12345)
	assert_eq(_draw(a.stream(&"spawning"), 50), _draw(b.stream(&"spawning"), 50))


func test_different_names_differ() -> void:
	var rng: RngService = RngService.new(12345)
	assert_ne(_draw(rng.stream(&"spawning"), 10), _draw(rng.stream(&"loot"), 10))


func test_different_world_seeds_differ() -> void:
	assert_ne(_draw(RngService.new(1).stream(&"loot"), 10), _draw(RngService.new(2).stream(&"loot"), 10))
	assert_ne(RngService.stream_seed(1, &"loot"), RngService.stream_seed(2, &"loot"))


func test_streams_are_independent() -> void:
	var busy: RngService = RngService.new(777)
	var quiet: RngService = RngService.new(777)
	_draw(busy.stream(&"a"), 1000)
	busy.stream(&"a").randf_range(-5.0, 5.0)
	assert_eq(_draw(busy.stream(&"b"), 20), _draw(quiet.stream(&"b"), 20),
			"drawing from stream a does not change stream b")


func test_stream_returns_same_object() -> void:
	var rng: RngService = RngService.new(5)
	assert_true(rng.stream(&"x") == rng.stream(&"x"))
	assert_eq(rng.stream_names(), [&"x"] as Array[StringName])


func test_stream_seed_is_stable() -> void:
	# Pinned so a change to the seeding scheme (which would change every world) is noticed.
	assert_eq(RngService.stream_seed(12345, &"spawning"), RngService.fnv1a64_string("12345:spawning"))
	assert_eq(RngService.new(12345).stream(&"spawning").seed, RngService.fnv1a64_string("12345:spawning"))


func test_restored_stream_continues_identically() -> void:
	var original: RngService = RngService.new(-424242)
	_draw(original.stream(&"a"), 13)
	_draw(original.stream(&"b"), 2)
	var restored: RngService = RngService.from_dict(_json_round_trip(original.to_dict()))
	assert_eq(_draw(restored.stream(&"a"), 30), _draw(original.stream(&"a"), 30), "stream a continues")
	assert_eq(_draw(restored.stream(&"b"), 30), _draw(original.stream(&"b"), 30), "stream b continues")
	assert_eq(_draw(restored.stream(&"c"), 10), _draw(original.stream(&"c"), 10),
			"a stream first used after loading matches")
