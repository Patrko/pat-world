extends TestCase
## Messages of a co-op world (NetProtocol, NetReader, NetWriter), the snapshot
## (NetSnapshot), the token (NetIdentity) and random or broken input.

const FUZZ_MESSAGES: int = 60000


static func hello() -> NetProtocol.Hello:
	var out: NetProtocol.Hello = NetProtocol.Hello.new()
	out.game_version = NetProtocol.game_version()
	out.content_hash = ContentHash.of_game()
	out.name = "Jörg"
	out.token = "0123456789abcdef".to_utf8_buffer()
	return out


static func frame(commands: Array[Command]) -> NetProtocol.Frame:
	var out: NetProtocol.Frame = NetProtocol.Frame.new()
	out.tick = 123456
	out.hash_slot = 7
	out.slot_hash = -0x123456789abcdef
	out.acks = {2: 77, 3: 4000000000}
	out.commands = commands
	return out


## Every kind of message, valid.
static func samples() -> Array[PackedByteArray]:
	var start: NetProtocol.SnapshotStart = NetProtocol.SnapshotStart.new()
	start.id = 3
	start.tick = 99
	start.packed_size = 20000
	start.raw_size = 300000
	var commands: Array[Command] = []
	commands.assign(load("res://tests/net/test_command_codec.gd").call("examples"))
	var out: Array[PackedByteArray] = [NetProtocol.hello(hello()), NetProtocol.ready(),
			NetProtocol.move(12, Vector2(3.2, -1.5), Vector2i.RIGHT, true), NetProtocol.resync(5), NetProtocol.welcome(2),
			NetProtocol.snapshot_start(start), NetProtocol.chunk(3, 0, "some bytes".to_utf8_buffer()),
			NetProtocol.frame(frame(commands)), NetProtocol.frame(frame([])),
			NetProtocol.frames(NetProtocol.frame(frame([])), NetProtocol.frame(frame(commands.slice(0, 5)))),
			NetProtocol.frames(PackedByteArray(), NetProtocol.frame(frame([])))]
	for cmd: Command in commands:
		var bytes: PackedByteArray = NetProtocol.command(9, cmd)
		if not bytes.is_empty():
			out.append(bytes)
	return out


## Reads `bytes` as every kind of message; the results that are not null.
static func parse_as_anything(bytes: PackedByteArray) -> Array[RefCounted]:
	var out: Array[RefCounted] = []
	for parsed: RefCounted in [NetProtocol.parse_hello(bytes), NetProtocol.parse_move(bytes), NetProtocol.parse_command(bytes, 2),
			NetProtocol.parse_welcome(bytes), NetProtocol.parse_snapshot_start(bytes), NetProtocol.parse_chunk(bytes),
			NetProtocol.parse_frame(bytes), NetProtocol.parse_frames(bytes)] as Array[RefCounted]:
		if parsed != null:
			out.append(parsed)
	return out


func test_messages_survive_the_trip() -> void:
	var h: NetProtocol.Hello = NetProtocol.parse_hello(NetProtocol.hello(hello()))
	assert_eq([h.protocol, h.game_version, h.name], [NetProtocol.PROTOCOL_VERSION, NetProtocol.game_version(), "Jörg"])
	assert_eq([h.content_hash, h.token], [ContentHash.of_game(), "0123456789abcdef".to_utf8_buffer()])
	var m: NetProtocol.Move = NetProtocol.parse_move(NetProtocol.move(12, Vector2(3.2, -1.5), Vector2i.LEFT, true))
	assert_eq([m.seq, m.motion, m.facing, m.sprinting], [12, Vector2(3.2, -1.5), Vector2i.LEFT, true])
	assert_eq(NetProtocol.parse_welcome(NetProtocol.welcome(4)).player_id, 4)
	var commands: Array[Command] = [AttackCommand.new(Vector2.UP), SelectHotbarCommand.new(3)]
	commands[1].player_id = 3
	var f: NetProtocol.Frame = NetProtocol.parse_frame(NetProtocol.frame(frame(commands)))
	assert_eq([f.tick, f.hash_slot, f.slot_hash, f.acks], [123456, 7, -0x123456789abcdef, {2: 77, 3: 4000000000} as Dictionary[int, int]])
	assert_eq([f.commands.size(), f.commands[1].type_name(), f.commands[1].player_id], [2, &"select_hotbar", 3])


func test_a_frame_leaves_out_what_cannot_be_sent() -> void:
	var message: NetProtocol.Frame = frame([AttackCommand.new(Vector2(NAN, 0)), SelectHotbarCommand.new(3)])
	var f: NetProtocol.Frame = NetProtocol.parse_frame(NetProtocol.frame(message))
	assert_eq([f.commands.size(), message.commands.size()], [1, 1], "the host applies the same list")


func test_cut_or_longer_messages_are_refused() -> void:
	for bytes: PackedByteArray in samples():
		if bytes[0] == NetProtocol.H_CHUNK or bytes[0] == NetProtocol.C_READY or bytes[0] == NetProtocol.C_RESYNC:
			continue
		assert_eq(parse_as_anything(bytes).size(), 1, "whole: type %d" % bytes[0])
		for size: int in bytes.size():
			assert_eq(parse_as_anything(bytes.slice(0, size)).size(), 0, "type %d cut to %d" % [bytes[0], size])
		var longer: PackedByteArray = bytes.duplicate()
		longer.append(0)
		assert_eq(parse_as_anything(longer).size(), 0, "type %d, a byte more" % bytes[0])


func test_another_protocol_version_is_recognized() -> void:
	var other: NetProtocol.Hello = hello()
	other.protocol = NetProtocol.PROTOCOL_VERSION + 1
	var bytes: PackedByteArray = NetProtocol.hello(other)
	bytes.append_array("whatever the next version adds".to_utf8_buffer())
	assert_eq(NetProtocol.parse_hello(bytes).protocol, NetProtocol.PROTOCOL_VERSION + 1)


## Version 1.0.0 (protocol 1) greets and reads refusals like this: other versions can only tell each
## other apart while these bytes and numbers stay (tested with the real 1.0.0, both ways).
func test_what_every_version_understands() -> void:
	var greeting: PackedByteArray = PackedByteArray([1, 0x50, 0x57, 0x43, 0x4f, 1, 0, 5]) + "1.0.0".to_ascii_buffer()
	greeting.resize(80)
	var old: NetProtocol.Hello = NetProtocol.parse_hello(greeting)
	assert_true(old != null and old.protocol == 1)
	assert_eq(NetProtocol.hello(hello()).slice(0, 5), greeting.slice(0, 5))
	assert_eq(NetProtocol.reason_code(NetProtocol.REASON_VERSION), 1)
	assert_eq(NetProtocol.REASONS.slice(0, 11), [&"lost", &"version_mismatch", &"content_mismatch", &"full", &"bad_name",
			&"already_connected", &"closed", &"timeout", &"kicked", &"left", &"bad_data"] as Array[StringName])


func test_utf8_check() -> void:
	for text: String in ["", "abc", "Jörg", "日本語", "\U01f600"]:
		assert_true(NetReader.is_utf8(text.to_utf8_buffer()), text)
	for bad: Array in [[0], [0x80], [0xc0, 0x80], [0xc3], [0xe0, 0x80, 0x80], [0xed, 0xa0, 0x80], [0xf4, 0x90, 0x80, 0x80],
			[0xff], [0x61, 0xe2, 0x82]]:
		assert_false(NetReader.is_utf8(PackedByteArray(bad)), str(bad))


## Random and mutated messages: nothing may crash, log an error (the runner fails the test
## then) or change the state, and whatever gets through is a sane command.
func test_fuzz() -> void:
	var c: CombatFixture = CombatFixture.new()
	MapFixture.add_player(c.state, Vector2(200, 200), 2)
	var before: String = StateHash.of_state(c.state)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 27
	var good: Array[PackedByteArray] = samples()
	var accepted: int = 0
	var commands: int = 0
	for i: int in FUZZ_MESSAGES:
		var bytes: PackedByteArray = PackedByteArray()
		if i % 4 == 0:
			bytes.resize(rng.randi_range(0, 80))
			for k: int in bytes.size():
				bytes[k] = rng.randi_range(0, 255)
			if i % 8 == 0 and bytes.size() > 0:
				bytes[0] = [1, 2, 3, 4, 5, 65, 66, 67, 68, 69][rng.randi_range(0, 9)]
		else:
			bytes = good[rng.randi_range(0, good.size() - 1)].duplicate()
			for k: int in rng.randi_range(1, 4):
				var at: int = rng.randi_range(0, bytes.size() - 1)
				match rng.randi_range(0, 4):
					0:
						bytes[at] = rng.randi_range(0, 255)
					1:
						bytes[at] = bytes[at] ^ (1 << rng.randi_range(0, 7))
					2:
						bytes.insert(at, rng.randi_range(0, 255))
					3:
						bytes = bytes.slice(0, at)
					4:
						bytes[at] = 0xff if rng.randf() < 0.5 else 0
				if bytes.is_empty():
					break
		var input: PeerInput = PeerInput.new(2)
		for parsed: RefCounted in parse_as_anything(bytes):
			accepted += 1
			if parsed is NetProtocol.SeqCommand:
				var seq_command: NetProtocol.SeqCommand = parsed
				commands += 1
				if not CommandCodec.CLIENT_TYPES.has(seq_command.command.type_name()) or seq_command.command.player_id != 2:
					fail("got through: %s" % str(seq_command.command.to_dict()))
				input.add_command(seq_command.seq, seq_command.command)
			elif parsed is NetProtocol.Move:
				var move: NetProtocol.Move = parsed
				input.add_move(move.seq, move.motion, move.facing, move.sprinting)
			elif parsed is NetProtocol.Frame:
				for cmd: Command in (parsed as NetProtocol.Frame).commands:
					cmd.validate(c.state)
		for cmd: Command in input.take(c.state):
			cmd.validate(c.state)
	assert_eq(StateHash.of_state(c.state), before, "reading and checking changes nothing")
	print("    %d messages: %d were still valid messages, %d of them commands" % [FUZZ_MESSAGES, accepted, commands])
	assert_true(accepted > 1000 and accepted < FUZZ_MESSAGES, "a useful mix")


## The other way in: Command.from_dict with anything in it (also used by saves and tools).
func test_from_dict_survives_nonsense() -> void:
	var c: CombatFixture = CombatFixture.new()
	var before: String = StateHash.of_state(c.state)
	var deep: Array = []
	for i: int in 200:
		deep = [deep]
	var nonsense: Array = [null, true, -1, 1 << 62, -(1 << 63), NAN, INF, -INF, 1e300, "", "x".repeat(100000), "1,2", "nan,nan",
			"99999999999999999999,1", [], [NAN, INF], [1e300, 2], ["a", "b"], [1], [1, 2, 3], {}, {"x": 1}, deep, Vector2(NAN, 1),
			Vector2i(1 << 30, -5), PackedByteArray([1, 2]), &"name", [null, null], [[1], [2]]]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	var checked: int = 0
	for type: StringName in CommandRegistry.type_names():
		var fields: Array = CommandCodec.SCHEMAS[type]
		for i: int in 400:
			var args: Dictionary = {}
			for field: Array in fields:
				if rng.randf() < 0.9:
					args[field[0]] = nonsense[rng.randi_range(0, nonsense.size() - 1)]
			var cmd: Command = CommandRegistry.from_dict({"type": type, "player_id": 1, "args": args})
			if assert_true(cmd != null, type):
				cmd.validate(c.state)
				var out: NetWriter = NetWriter.new()
				CommandCodec.encode(out, cmd, true)
				checked += 1
	for d: Dictionary in [{}, {"type": 5}, {"type": "nothing"}, {"type": &"attack", "args": 5}, {"type": &"attack", "player_id": "x"}] as Array[Dictionary]:
		var cmd: Command = CommandRegistry.from_dict(d)
		if cmd != null:
			cmd.validate(c.state)
	assert_true(checked > 10000)
	assert_eq(StateHash.of_state(c.state), before)


# --- snapshot --------------------------------------------------------------------------

func _packed(state: GameState) -> SnapshotPackJob:
	var job: SnapshotPackJob = SnapshotPackJob.new(state)
	job.finish()
	return job


func test_snapshot_gives_the_same_state() -> void:
	var fixture: SaveFixture = SaveFixture.new()
	Presence.enter(fixture.state, 2, "Ann")
	Presence.enter(fixture.state, 3, "Ben")
	Presence.leave(fixture.state, 3)
	var expected: String = StateHash.of_state(fixture.state)
	var job: SnapshotPackJob = SnapshotPackJob.new(fixture.state)
	# The game goes on while the thread works; the copy must not notice.
	fixture.state.world.container_at(fixture.chest_tile).set_slot(1, ItemStack.new(&"stone", 1))
	fixture.state.world.structures[Vector2i(1, 1)] = WorldState.make_structure_entry(&"wall")
	fixture.steps(3)
	job.finish()
	var out: Array[GameState] = []
	assert_eq(NetSnapshot.unpack(job.packed, job.raw_size, null, out), "")
	if out.is_empty():
		return
	assert_eq(StateHash.of_state(out[0]), expected)
	assert_eq(job.tick, out[0].tick)
	assert_true(out[0].world.map.terrain == fixture.state.world.map.terrain, "with its map")
	var again: Array[GameState] = []
	NetSnapshot.unpack(job.packed, job.raw_size, out[0].world.map, again)
	assert_true(again[0].world.map == out[0].world.map, "a map that is there already is used again")


func test_snapshot_has_no_keys() -> void:
	var state: GameState = Simulation.new_game(1).state
	var raw: PackedByteArray = _packed(state).packed.decompress(NetSnapshot.MAX_RAW_BYTES, NetSnapshot.COMPRESSION)
	assert_false((bytes_to_var(raw) as Dictionary).has("player_keys"), "the envelope stays at home")


func test_bad_snapshots_are_refused() -> void:
	var state: GameState = Simulation.new_game(1).state
	var job: SnapshotPackJob = _packed(state)
	var out: Array[GameState] = []
	assert_ne(NetSnapshot.unpack(job.packed, job.raw_size + 1, null, out), "", "another size than announced")
	assert_ne(NetSnapshot.unpack(job.packed, 100, null, out), "", "bigger than announced")
	assert_ne(NetSnapshot.unpack(job.packed.slice(0, 500), job.raw_size, null, out), "", "cut")
	assert_ne(NetSnapshot.unpack("nonsense".to_utf8_buffer(), 100, null, out), "")
	assert_false(NetSnapshot.are_sizes_ok(NetSnapshot.MAX_PACKED_BYTES + 1, 10), "too big, packed")
	assert_false(NetSnapshot.are_sizes_ok(10, NetSnapshot.MAX_RAW_BYTES + 1), "too big, unpacked")
	var good: Dictionary = state.to_dict()
	assert_eq(NetSnapshot.check(good), "")
	var changes: Dictionary[String, Callable] = {
		"an old version": func(d: Dictionary) -> void: d["version"] = 3,
		"an unknown map": func(d: Dictionary) -> void: d["world"]["gen_version"] = 99,
		"a huge map": func(d: Dictionary) -> void: d["world"]["width"] = 1000000,
		"no map": func(d: Dictionary) -> void: d["world"]["height"] = 0,
		"no world": func(d: Dictionary) -> void: d.erase("world"),
		"no players": func(d: Dictionary) -> void: d["players"] = [],
		"a vector": func(d: Dictionary) -> void: d["x"] = Vector2.ONE,
		"an object": func(d: Dictionary) -> void: d["x"] = RefCounted.new(),
		"a number as key": func(d: Dictionary) -> void: d["x"] = {1: 2},
		"unknown content": func(d: Dictionary) -> void: d["players"]["1"]["equipment"] = {"weapon": "laser", "shield": "", "armor": ""},
	}
	for what: String in changes:
		var d: Dictionary = good.duplicate(true)
		changes[what].call(d)
		var raw: PackedByteArray = var_to_bytes(d)
		assert_ne(NetSnapshot.unpack(raw.compress(NetSnapshot.COMPRESSION), raw.size(), null, out), "", what)
	var deep: Array = []
	for i: int in 40:
		deep = [deep]
	assert_false(NetSnapshot.is_plain_bytes(var_to_bytes({"x": deep})), "nested too deep")
	assert_true(out.is_empty())


func test_only_plain_bytes_are_decoded() -> void:
	var typed: Array[int] = [1, 2]
	var good: Dictionary = {"a": [1, 1 << 40, -5, 0.5, 0.1, NAN, true, null, "", "abc", "Jörg", &"name"], "b": {"c": {}, "d": []}}
	assert_true(NetSnapshot.is_plain_bytes(var_to_bytes(good)))
	for bad: Variant in [null, 5, [1], {1: 2}, {"a": Vector2.ONE}, {"a": typed}, {"a": PackedByteArray([1])}, {"a": RefCounted.new()},
			{"a": ^"x"}, {"a": {Vector2i.ONE: 1}}] as Array[Variant]:
		assert_false(NetSnapshot.is_plain_bytes(var_to_bytes(bad)), str(bad))
	assert_false(NetSnapshot.is_plain_bytes(var_to_bytes_with_objects({"a": Resource.new()})), "a whole object")
	var bytes: PackedByteArray = var_to_bytes(good)
	for size: int in bytes.size():
		assert_false(NetSnapshot.is_plain_bytes(bytes.slice(0, size)), "cut to %d" % size)
	bytes.append_array([0, 0, 0, 0])
	assert_false(NetSnapshot.is_plain_bytes(bytes), "something after it")


## Broken copies of a real state: nothing may crash or log an error (the runner sees it), and
## what is accepted can be used.
func test_fuzz_snapshots() -> void:
	var fixture: SaveFixture = SaveFixture.new()
	var state: GameState = fixture.state
	var good: Dictionary = state.to_dict()
	var raw: PackedByteArray = var_to_bytes(good)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var accepted: int = 0
	var decoded: int = 0
	for i: int in 3000:
		var bytes: PackedByteArray = raw.duplicate()
		for k: int in rng.randi_range(1, 4):
			bytes[rng.randi_range(0, bytes.size() - 1)] = [0, 1, 255, 127, rng.randi_range(0, 255)][rng.randi_range(0, 4)]
		if not NetSnapshot.is_plain_bytes(bytes):
			continue
		decoded += 1
		var d: Dictionary = bytes_to_var(bytes)
		# Another map would have to be generated: allowed, but slow.
		if not NetSnapshot.check(d).is_empty() or ["seed", "gen_version", "width", "height"].any(func(key: String) -> bool:
				return str(d["world"].get(key)) != str(good["world"][key])):
			continue
		var out: Array[GameState] = []
		if NetSnapshot.unpack(bytes.compress(NetSnapshot.COMPRESSION), bytes.size(), state.world.map, out).is_empty():
			accepted += 1
			StateHash.of_state(out[0])
	print("    3000 broken copies: %d still plain, %d usable" % [decoded, accepted])
	assert_true(accepted > 100 and accepted < 3000, "a useful mix")


# --- token -----------------------------------------------------------------------------

func test_token() -> void:
	var path: String = "user://test_token_%d.bin" % OS.get_process_id()
	var token: PackedByteArray = NetIdentity.load_token(path)
	assert_eq(token.size(), 16)
	assert_true(NetIdentity.is_valid(token))
	assert_eq(NetIdentity.load_token(path), token, "the same one the next time")
	var key: String = NetIdentity.key_of(token)
	assert_eq(key.length(), SaveInfo.KEY_LENGTH)
	assert_false(key.contains(token.hex_encode()))
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("broken")
	file.close()
	assert_eq(NetIdentity.load_token(path).size(), 16, "a damaged file gets a new one")
	DirAccess.remove_absolute(path)


func test_content_hash() -> void:
	assert_eq(ContentHash.of_game().size(), 32)
	assert_eq(ContentHash.of_db(ContentDB.get_default()), ContentHash.of_game(), "stable")
	var def: ItemDef = ContentDB.get_default().items[&"wood"]
	var before: int = def.max_stack
	def.max_stack = before + 1
	var changed: PackedByteArray = ContentHash.of_db(ContentDB.get_default())
	def.max_stack = before
	assert_ne(changed, ContentHash.of_game(), "a changed number changes it")


# --- order of arrival ------------------------------------------------------------------

## The snapshot has its own channel, so when the packet with the welcome is lost it arrives
## before it (once ended a join with bad_data).
func test_a_snapshot_may_arrive_before_the_welcome() -> void:
	var state: GameState = Simulation.new_game(1).state
	var job: SnapshotPackJob = _packed(state)
	var start: NetProtocol.SnapshotStart = NetProtocol.SnapshotStart.new()
	start.id = 1
	start.tick = job.tick
	start.packed_size = job.packed.size()
	start.raw_size = job.raw_size
	var client: NetClient = NetClient.new()
	client.stage = NetClient.Stage.GREETING
	var messages: Array[PackedByteArray] = [NetProtocol.snapshot_start(start)]
	for offset: int in range(0, job.packed.size(), NetProtocol.CHUNK_BYTES):
		messages.append(NetProtocol.chunk(1, offset, job.packed))
	for bytes: PackedByteArray in messages:
		assert_true(client._on_message(bytes), "type %d before the welcome" % bytes[0])
	client._poll_snapshot(state.world.map)
	assert_eq(client.stage, NetClient.Stage.GREETING, "waits for the welcome")
	assert_true(client._on_message(NetProtocol.welcome(3)))
	var until: int = Time.get_ticks_msec() + 5000
	while client.stage != NetClient.Stage.CATCHING_UP and Time.get_ticks_msec() < until:
		client._poll_snapshot(state.world.map)
		OS.delay_msec(1)
	assert_eq([client.stage, client.player_id], [NetClient.Stage.CATCHING_UP, 3])
	assert_eq(StateHash.of_state(client.take_state()), StateHash.of_state(state))
	assert_false(client._on_message(NetProtocol.welcome(3)), "only one welcome")
	client.destroy()
