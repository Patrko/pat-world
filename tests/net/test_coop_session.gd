extends TestCase
## Co-op over real sockets (127.0.0.1) in one process: joining, playing, coming back, every
## refusal, ending, misbehaving clients, a repaired difference. The network test with real
## processes, delay and loss is tests/net/run_coop.gd.

var _coop: CoopFixture
## [signal name, arguments...] of the friend watched last.
var _signals: Array[Array] = []


func after_each() -> void:
	if _coop != null:
		_coop.close()
		_coop = null


func _watch(server: Node) -> void:
	_signals.clear()
	server.connect("joined", func(id: int) -> void: _signals.append(["joined", id]))
	server.connect("join_failed", func(reason: StringName) -> void: _signals.append(["join_failed", reason]))
	server.connect("connection_lost", func(reason: StringName) -> void: _signals.append(["connection_lost", reason]))
	server.connect("world_loaded", func(slug: String) -> void: _signals.append(["world_loaded", slug]))
	server.connect("desync_recovered", func(_tick: int, part: StringName) -> void: _signals.append(["desync_recovered", part]))


func _has(signal_name: String) -> bool:
	return _signals.any(func(entry: Array) -> bool: return entry[0] == signal_name)


## Starts joining and waits for the answer; the reason, or &"" when it worked.
func _try(player_name: String, token_name: String = "") -> StringName:
	var friend: Node = _coop.make_server(player_name if token_name.is_empty() else token_name)
	_coop.friends.append(friend)
	_watch(friend)
	friend.call("join", "127.0.0.1", _coop.host.call("host_port"), player_name)
	_coop.pump_until(func() -> bool: return _has("joined") or _has("join_failed"))
	for entry: Array in _signals:
		if entry[0] == "join_failed":
			return entry[1]
	return &"" if _has("joined") else &"no answer"


func _submit_walk(server: Node, step: Vector2) -> void:
	var player: PlayerState = CoopFixture.me(server)
	var from: Vector2 = server.call("predicted_position")
	server.call("submit", MoveCommand.new(Collision.move_and_slide(CoopFixture.state_of(server), from, step, Collision.PLAYER_BOX),
			Vector2i.RIGHT if step.x >= 0.0 else Vector2i.LEFT, false))
	assert_true(player != null)


func test_play_together_leave_and_come_back() -> void:
	_coop = CoopFixture.new()
	_coop.pump(40)
	var ann: Node = _coop.start_join("Ann")
	_watch(ann)
	var stages: Array[StringName] = []
	ann.connect("joining", func(stage: StringName, _progress: float) -> void:
		if not stages.has(stage):
			stages.append(stage))
	assert_eq([ann.get("role"), ann.get("state")], [&"client", null])
	_coop.pump_until(func() -> bool: return _has("joined"))
	assert_eq(_signals, [["world_loaded", ""], ["joined", 2]] as Array[Array])
	assert_eq(stages.back(), &"loading", str(stages))
	assert_eq(ann.get("local_player_id"), 2)
	var ben: Node = _coop.join("Ben")
	assert_eq(ben.get("local_player_id"), 3)
	_coop.pump(20)
	assert_eq(_coop.host.call("player_list").map(func(e: Dictionary) -> Array: return [e["id"], e["name"], e["local"], e["stage"]]),
			[[1, "Host", true, &"playing"], [2, "Ann", false, &"playing"], [3, "Ben", false, &"playing"]])
	assert_eq(ann.call("player_list").map(func(e: Dictionary) -> Array: return [e["id"], e["name"], e["local"]]),
			[[1, "Host", false], [2, "Ann", true], [3, "Ben", false]])
	# Commands go through; whoever they say they are, they are Ann's.
	var select: SelectHotbarCommand = SelectHotbarCommand.new(5)
	select.player_id = 1
	ann.call("submit", select)
	ann.connect("pre_step", func() -> void: _submit_walk(ann, Vector2(3, 0)))
	var start: Vector2 = CoopFixture.me(ann).position
	_coop.pump(60)
	var on_host: GameState = CoopFixture.state_of(_coop.host)
	assert_eq([on_host.players[1].hotbar_index, on_host.players[2].hotbar_index], [0, 5])
	assert_true(on_host.players[2].position.distance_to(start) > 16.0, "Ann walks on the host's screen too")
	assert_eq(_coop.differences(), "")
	# Leaving and coming back.
	var level: PlayerState = on_host.players[3]
	level.xp += 0
	var was: Vector2 = level.position
	ben.call("leave")
	assert_eq([ben.get("role"), ben.get("state")], [&"offline", null])
	_coop.pump_until(func() -> bool: return not on_host.players.has(3))
	assert_true(on_host.away_players.has(3), "the character stays in the world's save")
	_coop.pump(10)
	assert_eq(_coop.differences(), "")
	ben.call("join", "127.0.0.1", _coop.host.call("host_port"), "Benny")
	_coop.pump_until(func() -> bool: return CoopFixture.state_of(ben) != null)
	assert_eq([ben.get("local_player_id"), CoopFixture.me(ben).name, CoopFixture.me(ben).position], [3, "Benny", was])
	_coop.pump(100)
	assert_eq(_coop.differences(), "")
	assert_eq((ann.call("client_world") as ClientWorld).corrections, 0, "no prediction errors")


func test_friends_who_come_together_do_not_cost_one_tick_everything() -> void:
	_coop = CoopFixture.new()
	var side: NetHost = _coop.host.call("net_host")
	for player_name: String in ["Ann", "Ben", "Cat"]:
		_coop.start_join(player_name)
	var most: Array[int] = [0]
	_coop.pump_until(func() -> bool:
		var before: int = side.snapshots
		_coop.host.call("_process", CoopFixture.STEP)
		most[0] = maxi(most[0], side.snapshots - before)
		return CoopFixture.state_of(_coop.host).players.size() == 4)
	assert_eq([side.snapshots, most[0]], [3, 1], "one copy at a time")
	_coop.pump(20)
	assert_eq(_coop.differences(), "")
	# One that keeps coming and going waits for its turn.
	var ann: Node = _coop.friends[0]
	for i: int in 12:
		ann.call("leave")
		_coop.pump_until(func() -> bool: return CoopFixture.state_of(_coop.host).players.size() == 3)
		ann.call("join", "127.0.0.1", _coop.host.call("host_port"), "Ann")
		_coop.pump(4)
	print("    15 joins, %d copies started so far" % side.snapshots)
	assert_true(side.snapshots < 15, "%d copies for 15 joins" % side.snapshots)
	_coop.pump_until(func() -> bool: return CoopFixture.state_of(ann) != null)
	_coop.pump(20)
	assert_eq(_coop.differences(), "", "and gets in at last")


func test_refusals() -> void:
	_coop = CoopFixture.new()
	assert_eq(_try("Ann"), &"")
	assert_eq(_try("Again", "Ann"), &"already_connected", "one computer, two games")
	assert_eq(_try("  "), &"bad_name")
	assert_eq(_try("A name that is too long"), &"bad_name")
	assert_eq(_try("Ben"), &"")
	assert_eq(_try("Cat"), &"")
	assert_eq(_try("Dan"), &"full")
	assert_eq(CoopFixture.state_of(_coop.host).players.size(), 4)
	assert_eq(_coop.host.call("player_list").size(), 4)


## A hello by hand, sent through NetClient; the reason of the end.
func _greet(change: Callable) -> StringName:
	var hello: NetProtocol.Hello = NetProtocol.Hello.new()
	hello.game_version = NetProtocol.game_version()
	hello.content_hash = ContentHash.of_game()
	hello.name = "Eve"
	hello.token = Crypto.new().generate_random_bytes(16)
	change.call(hello)
	var client: NetClient = NetClient.new()
	client.start("127.0.0.1", _coop.host.call("host_port"), hello)
	_coop.pump_until(func() -> bool:
		client.poll(0.01, null)
		return client.stage == NetClient.Stage.ENDED or client.stage >= NetClient.Stage.DOWNLOADING, 8.0)
	var reason: StringName = client.reason
	client.destroy()
	return reason


func test_versions_content_and_names_are_checked_by_the_host() -> void:
	_coop = CoopFixture.new()
	assert_eq(_greet(func(h: NetProtocol.Hello) -> void: h.protocol += 1), &"version_mismatch")
	assert_eq(_greet(func(h: NetProtocol.Hello) -> void: h.game_version = "other"), &"version_mismatch")
	assert_eq(_greet(func(h: NetProtocol.Hello) -> void: h.content_hash[3] ^= 1), &"content_mismatch")
	assert_eq(_greet(func(h: NetProtocol.Hello) -> void: h.name = "\n\t "), &"bad_name")
	assert_eq(_greet(func(h: NetProtocol.Hello) -> void: h.name = "x".repeat(40)), &"bad_name")
	assert_eq(_greet(func(h: NetProtocol.Hello) -> void: h.token.fill(0)), &"bad_data", "no token")
	assert_eq(CoopFixture.state_of(_coop.host).players.size(), 1)


func test_wrong_addresses() -> void:
	_coop = CoopFixture.new()
	var lonely: Node = _coop.make_server("x")
	_coop.friends.append(lonely)
	for address: String in ["", "two words", "1.2.3.4:99999", "1.2.3.4:", "a/b"]:
		_watch(lonely)
		lonely.call("join", address, 24565, "Ann")
		_coop.pump_until(func() -> bool: return _has("join_failed"), 3.0)
		assert_true(_signals.has(["join_failed", &"bad_address"]), "\"%s\": %s" % [address, str(_signals)])
	assert_eq(NetClient.split_address(" 10.0.0.2 "), ["10.0.0.2", 24565])
	assert_eq(NetClient.split_address("example.org:4000"), ["example.org", 4000])
	assert_eq(NetClient.split_address("[fe80::1]:4000"), ["fe80::1", 4000])
	assert_eq(NetClient.split_address("fe80::1"), ["fe80::1", 24565])
	assert_eq(lonely.get("role"), &"offline")


func test_nothing_listens_until_the_world_is_open() -> void:
	_coop = CoopFixture.new()
	var port: int = _coop.host.call("host_port")
	_coop.host.call("host_close")
	assert_eq([_coop.host.get("role"), _coop.host.call("host_port")], [&"offline", 0])
	_coop.pump(5)
	var probe: PacketPeerUDP = PacketPeerUDP.new()
	assert_eq(probe.bind(port, "127.0.0.1"), OK, "the port is free again")
	assert_eq(_coop.host.call("host_open", port, "Host"), &"port_in_use", "and a used one is reported")
	probe.close()
	assert_eq(_coop.host.call("host_open", port, "Host"), &"")
	assert_eq(_coop.host.call("host_open", port, "Host"), &"already_open")
	var empty: Node = _coop.make_server("y")
	_coop.friends.append(empty)
	assert_eq(empty.call("host_open", 0, "Host"), &"no_game")
	empty.call("new_game", "", 1)
	assert_eq(empty.call("host_open", 0, ""), &"bad_name", "the owner has no name yet")


func test_closing_tells_everybody() -> void:
	_coop = CoopFixture.new()
	var ann: Node = _coop.join("Ann")
	var ben: Node = _coop.start_join("Ben")
	_coop.pump(3)
	_watch(ann)
	_coop.host.call("host_close")
	_coop.pump_until(func() -> bool: return _has("connection_lost") and ben.get("role") == &"offline")
	assert_true(_signals.has(["connection_lost", &"closed"]), str(_signals))
	assert_eq([ann.get("state"), ann.get("role")], [null, &"offline"])
	var state: GameState = CoopFixture.state_of(_coop.host)
	assert_eq([state.players.keys(), state.away_players.keys()], [[1], [2]], "the game goes on alone")


func test_the_host_removes_a_friend() -> void:
	_coop = CoopFixture.new()
	_coop.host.call("new_game", "Our world", 7)
	assert_false(_coop.host.call("host_remove", 2), "not open")
	_coop.host.call("host_open", 0, "Host")
	var ann: Node = _coop.join("Ann")
	var ben: Node = _coop.join("Ben")
	var on_host: GameState = CoopFixture.state_of(_coop.host)
	assert_eq([_coop.host.call("host_remove", 1), _coop.host.call("host_remove", 0), _coop.host.call("host_remove", 4)],
			[false, false, false], "not the owner, not nobody")
	assert_eq([ann.call("host_remove", 1), ann.call("host_remove", 2), ann.call("host_remove", 3)],
			[false, false, false], "only the host")
	_coop.pump(5)
	assert_eq(on_host.players.keys(), [1, 2, 3])
	var left: Array[Array] = []
	_coop.host.connect("player_left", func(id: int, player_name: String) -> void: left.append([id, player_name]))
	ann.call("submit", SelectHotbarCommand.new(5))
	_coop.pump_until(func() -> bool: return on_host.players[2].hotbar_index == 5)
	_watch(ann)
	assert_true(_coop.host.call("host_remove", 2))
	assert_false(_coop.host.call("host_remove", 2), "she is on her way out already")
	assert_eq(on_host.players.keys(), [1, 2, 3], "only a step changes the world")
	_coop.pump(1)
	assert_eq([on_host.players.keys(), on_host.away_players.keys()], [[1, 3], [2]])
	assert_eq(left, [[2, "Ann"]] as Array[Array])
	_coop.pump_until(func() -> bool: return _has("connection_lost"))
	assert_eq(_signals, [["connection_lost", &"kicked"]] as Array[Array])
	assert_eq([ann.get("role"), ann.get("state")], [&"offline", null])
	# Coming back is refused, under any name, also when there is no room anyway.
	assert_eq(_try("Ann"), &"kicked")
	assert_eq(_try("Somebody", "Ann"), &"kicked")
	assert_eq(_try("Cat"), &"", "others may come")
	assert_eq(_try("Dan"), &"")
	assert_eq(_try("Ann"), &"kicked")
	assert_eq([on_host.players.keys(), on_host.away_players.keys()], [[1, 3, 4, 5], [2]], "her place is kept")
	_coop.pump(20)
	assert_eq(_coop.differences(), "", "the others play on")
	assert_eq((ben.call("client_world") as ClientWorld).resyncs, 0)
	# Opened again, she may come: the same character.
	_coop.host.call("host_close")
	assert_eq(_coop.host.call("host_open", 0, "Host"), &"")
	assert_eq(_try("Ann"), &"")
	var again: Node = _coop.friends.back()
	assert_eq([again.get("local_player_id"), CoopFixture.me(again).hotbar_index], [2, 5])
	# Nor is it in the save.
	assert_true(_coop.host.call("host_remove", 2))
	assert_eq(_try("Ann"), &"kicked")
	var slug: String = DirAccess.get_directories_at(_coop.folder.path_join("worlds"))[0]
	_coop.host.call("close_game")
	assert_true(_coop.host.call("load_world", slug))
	assert_eq(_coop.host.call("host_open", 0), &"")
	assert_eq(_try("Ann"), &"")
	again = _coop.friends.back()
	assert_eq([again.get("local_player_id"), CoopFixture.me(again).hotbar_index], [2, 5])


func test_the_host_removes_somebody_who_is_still_joining() -> void:
	# At every stage of joining, the last one between "ready" and the step that lets it in.
	for stage: NetHost.Stage in [NetHost.Stage.SNAPSHOT, NetHost.Stage.LOADING, NetHost.Stage.JOINING] as Array[NetHost.Stage]:
		_coop = CoopFixture.new()
		var side: NetHost = _coop.host.call("net_host")
		var on_host: GameState = CoopFixture.state_of(_coop.host)
		var ann: Node = _coop.start_join("Ann")
		_watch(ann)
		var is_there: Callable = func() -> bool:
			return side._peers.values().any(func(peer: NetHost.Peer) -> bool: return peer.stage == stage)
		var end: int = Time.get_ticks_msec() + 15000
		while not is_there.call() and Time.get_ticks_msec() < end:
			ann.call("_process", CoopFixture.STEP)
			side.poll(0.0, on_host)
			if not is_there.call() and stage != NetHost.Stage.SNAPSHOT:
				_coop.host.call("_process", CoopFixture.STEP)
			OS.delay_msec(1)
		assert_true(is_there.call(), "stage %d" % stage)
		assert_eq(_coop.host.call("player_list").size(), 2, "a friend who is coming is in the list")
		assert_true(_coop.host.call("host_remove", 2), "stage %d" % stage)
		assert_eq(_coop.host.call("player_list").size(), 1)
		_coop.pump_until(func() -> bool: return _has("join_failed"))
		assert_eq(_signals, [["join_failed", &"kicked"]] as Array[Array], "stage %d" % stage)
		assert_eq(_try("Ann"), &"kicked")
		assert_eq([on_host.players.keys(), on_host.away_players.keys()], [[1], []], "never was in the world")
		assert_eq(_try("Ben"), &"")
		assert_eq(on_host.players.keys(), [1, 2])
		_coop.pump(5)
		assert_eq(_coop.differences(), "")
		_coop.close()
	_coop = null


func test_the_host_saves_and_a_client_never_does() -> void:
	_coop = CoopFixture.new()
	_coop.host.call("new_game", "Our world", 7)
	assert_eq(_coop.host.get("role"), &"offline", "a new game ends co-op")
	assert_eq(_coop.host.call("host_open", 0, "Host"), &"")
	var ann: Node = _coop.join("Ann")
	CoopFixture.state_of(_coop.host).tick += 0
	_coop.pump(5)
	assert_false(ann.call("save_now"), "a client has nothing to save")
	assert_false(ann.call("needs_save_on_quit"))
	var token: PackedByteArray = FileAccess.get_file_as_bytes(_coop.folder.path_join("token_Ann.bin"))
	assert_eq(token.size(), 16)
	_coop.host.call("close_game")
	_coop.pump_until(func() -> bool: return ann.get("role") == &"offline")
	var worlds: PackedStringArray = DirAccess.get_directories_at(_coop.folder.path_join("worlds"))
	assert_eq(worlds.size(), 1, "only the host's: %s" % str(worlds))
	var text: String = FileAccess.get_file_as_string(_coop.folder.path_join("worlds").path_join(worlds[0]).path_join("save.json"))
	assert_true(text.contains(NetIdentity.key_of(token)), "the save knows Ann's computer")
	assert_false(text.contains(token.hex_encode()) or text.contains(Marshalls.raw_to_base64(token)), "but not the token")
	# Loaded again, Ann is away and gets her character back.
	assert_true(_coop.host.call("load_world", worlds[0]))
	var state: GameState = CoopFixture.state_of(_coop.host)
	assert_eq([state.players.keys(), state.away_players.keys()], [[1], [2]])
	state.away_players[2].inventory.set_slot(0, ItemStack.new(&"wood", 5))
	assert_eq(_coop.host.call("host_open", 0), &"", "the owner's name is saved too")
	ann.call("join", "127.0.0.1:%d" % _coop.host.call("host_port"), 1, "Ann")
	_coop.pump_until(func() -> bool: return CoopFixture.state_of(ann) != null)
	assert_eq([ann.get("local_player_id"), CoopFixture.me(ann).inventory.count_of(&"wood")], [2, 5])


func test_pause_and_host_only_commands_do_nothing() -> void:
	_coop = CoopFixture.new()
	var ann: Node = _coop.join("Ann")
	var state: GameState = CoopFixture.state_of(_coop.host)
	var tick: int = state.tick
	_coop.host.set("paused", true)
	ann.set("paused", true)
	_coop.host.call("submit", LeaveCommand.new())
	var kick: LeaveCommand = LeaveCommand.new()
	kick.player_id = 1
	ann.call("submit", kick)
	_coop.pump(10)
	assert_eq(state.tick, tick + 10, "an open world does not stop")
	assert_eq(state.players.keys(), [1, 2])
	assert_eq(_coop.differences(), "")


func test_a_difference_is_noticed_and_repaired() -> void:
	_coop = CoopFixture.new()
	var ann: Node = _coop.join("Ann")
	_coop.pump(20)
	_watch(ann)
	var before: GameState = CoopFixture.state_of(ann)
	before.players[1].inventory.set_slot(9, ItemStack.new(&"coin", 3))
	_coop.pump_until(func() -> bool: return _has("desync_recovered"))
	assert_eq(_signals, [["world_loaded", ""], ["desync_recovered", &"players"]] as Array[Array])
	assert_true(CoopFixture.state_of(ann) != before, "a new state object")
	_coop.pump(120)
	assert_eq(_coop.differences(), "")
	assert_eq((ann.call("client_world") as ClientWorld).resyncs, 1, "once")


# --- clients that misbehave ------------------------------------------------------------

func _raw_connection(greet: bool) -> Array:
	var enet: ENetConnection = ENetConnection.new()
	enet.create_host_bound("127.0.0.1", 0, 1, NetProtocol.CHANNELS)
	var peer: ENetPacketPeer = enet.connect_to_host("127.0.0.1", _coop.host.call("host_port"), NetProtocol.CHANNELS)
	_coop.pump_until(func() -> bool:
		enet.service()
		return peer.get_state() == ENetPacketPeer.STATE_CONNECTED, 5.0)
	if greet:
		var hello: NetProtocol.Hello = NetProtocol.Hello.new()
		hello.game_version = NetProtocol.game_version()
		hello.content_hash = ContentHash.of_game()
		hello.name = "Eve"
		hello.token = Crypto.new().generate_random_bytes(16)
		peer.send(0, NetProtocol.hello(hello), ENetPacketPeer.FLAG_RELIABLE)
		var enough: Array[int] = [0]
		_coop.pump_until(func() -> bool:
			enet.service()
			while peer.get_available_packet_count() > 0:
				peer.get_packet()
			enough[0] += 1
			return enough[0] > 60)
		peer.send(0, NetProtocol.ready(), ENetPacketPeer.FLAG_RELIABLE)
		_coop.pump_until(func() -> bool:
			enet.service()
			return CoopFixture.state_of(_coop.host).players.size() == 2, 5.0)
	return [enet, peer]


## Sends messages made by `make` (gets the number), `most` at most, until the host ends the
## connection; how many were sent and the reason. ENet needs real time to deliver them, so after the
## last one it waits for the answer.
func _misbehave(connection: Array, make: Callable, most: int, per_tick: int) -> Array:
	var enet: ENetConnection = connection[0]
	var peer: ENetPacketPeer = connection[1]
	var sent: int = 0
	var last_sent: int = 0
	while sent < most or Time.get_ticks_msec() - last_sent < 15000:
		for i: int in mini(per_tick, most - sent):
			peer.send(0, make.call(sent), ENetPacketPeer.FLAG_RELIABLE)
			sent += 1
			last_sent = Time.get_ticks_msec()
		_coop.pump()
		while true:
			var event: Array = enet.service()
			if event[0] == ENetConnection.EVENT_DISCONNECT:
				return [sent, NetProtocol.reason_of(event[2])]
			if event[0] == ENetConnection.EVENT_NONE:
				break
	return [sent, &""]


func test_a_stranger_gets_nothing() -> void:
	_coop = CoopFixture.new()
	var connection: Array = _raw_connection(false)
	var enet: ENetConnection = connection[0]
	var peer: ENetPacketPeer = connection[1]
	peer.send(0, NetProtocol.move(1, Vector2.ONE, Vector2i.UP, false), ENetPacketPeer.FLAG_RELIABLE)
	var got: Array[int] = [0, -1]
	_coop.pump_until(func() -> bool:
		var event: Array = enet.service()
		got[0] += int(event[0] == ENetConnection.EVENT_RECEIVE)
		if event[0] == ENetConnection.EVENT_DISCONNECT:
			got[1] = event[2]
		return got[1] >= 0, 5.0)
	assert_eq(got, [0, NetProtocol.reason_code(NetProtocol.REASON_BAD_DATA)] as Array[int], "no message, only the reason")
	# One that says nothing.
	connection = _raw_connection(false)
	enet = connection[0]
	got = [0, -1]
	_coop.pump_until(func() -> bool:
		var event: Array = enet.service()
		got[0] += int(event[0] == ENetConnection.EVENT_RECEIVE)
		if event[0] == ENetConnection.EVENT_DISCONNECT:
			got[1] = event[2]
		return got[1] >= 0, 15.0)
	assert_eq(got, [0, NetProtocol.reason_code(NetProtocol.REASON_TIMEOUT)] as Array[int])


func test_nonsense_ends_the_connection() -> void:
	_coop = CoopFixture.new()
	var state: GameState = CoopFixture.state_of(_coop.host)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	var result: Array = _misbehave(_raw_connection(true), func(_i: int) -> PackedByteArray:
		var bytes: PackedByteArray = PackedByteArray()
		bytes.resize(rng.randi_range(1, 200))
		for k: int in bytes.size():
			bytes[k] = rng.randi_range(0, 255)
		return bytes, 500, 2)
	assert_eq(result[1], &"kicked", "after %d messages" % result[0])
	assert_true(result[0] < 60)
	_coop.pump(5)
	assert_eq([state.players.keys(), state.away_players.keys()], [[1], [2]], "the player left the world")


func test_a_flood_ends_the_connection() -> void:
	_coop = CoopFixture.new()
	var result: Array = _misbehave(_raw_connection(true), func(i: int) -> PackedByteArray:
		return NetProtocol.command(i + 1, SelectHotbarCommand.new(i % 8)), 20000, 100)
	assert_eq(result[1], &"kicked", "after %d messages" % result[0])


func test_big_messages_end_the_connection() -> void:
	_coop = CoopFixture.new()
	var result: Array = _misbehave(_raw_connection(true), func(_i: int) -> PackedByteArray:
		var bytes: PackedByteArray = PackedByteArray()
		bytes.resize(100000)
		return bytes, 39, 1)
	assert_eq(result[1], &"kicked", "39 messages are more than enough")
