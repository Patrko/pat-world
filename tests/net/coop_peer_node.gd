class_name CoopPeerNode
extends Node
## One computer of the co-op network test (tests/net/run_coop.gd starts it as its own
## process): a host or a friend with a CoopBot. Writes what it saw to --out as lines:
## "H <tick> <hash>" = the whole state before that tick, "L <text>" = something happened,
## and at the end "R <json>" with counters and measurements.
##
## --role=host|client --port=N --out=FILE --folder=DIR --seconds=N --seed=N --name=TEXT
## --bot=play|walk|all|none --world=camp|walk|big, or a place of CoopLand (then the friends Ann, Ben
## and Cat are the players 2 to 4 of that world) --hour=N --checks=TICKS --plan=NAME,... (what the
## bots `all` do, else everything) --speed=N (game time runs N times as fast)
## Client: --feel (after a hook, a shadow step, getting on a horse or a teleporter the bot stands still
## for a moment, and how the character is drawn then is measured) --leave-every=S (stays about that long, leaves in whatever it does, comes back soon) --code (joins with a friend code: --port is the host's SocketLink), --leave-at=S --back-at=S (leaves and joins again), --corrupt-at=S (changes its own
## state behind the game's back), --delay=S (waits before joining), --token=NAME.
## --internet (run_internet.gd): the host makes a real friend code, tells it the friend through
## a file, and --seconds only count from the moment the friend is in (0 = end when the code works).
## A host ends after --seconds; a client when the host ends or its --seconds are over.

const FRAME_USEC: int = 16667
## The code for the other process; the friend deletes it.
const CODE_FILE: String = "code"
const FRIENDS: Array[String] = ["Ann", "Ben", "Cat"]

var args: Dictionary[String, String] = {}
var _server: Node
var _out: FileAccess
var _bot: CoopBot = null
var _seconds: float = 0.0
var _last_usec: int = 0
var _ending: bool = false
var _left: bool = false
var _next_leave: float = 20.0
var _belongings: Dictionary[int, Dictionary] = {}
var _broken: Dictionary[String, bool] = {}
var _feel: Dictionary[String, Array] = {}
## Corrections of more than 4 px that went back where the last one came from.
var _bounces: int = 0
var _last_jump: Vector2 = Vector2.ZERO
var _last_jump_at: float = -10.0
## Types of the own player's events of this tick.
var _own_events: PackedStringArray = PackedStringArray()
var _own_tick: int = 0
var _feel_type: String = ""
var _feel_left: float = 0.0
var _feel_path: Array[Vector2] = []
var _started_join: float = 0.0
var _check_every: int = 100
var _last_check: int = -1
var _corrupted: bool = false
var _check_usec: int = 0
var _bot_usec_before: int = 0
## Milliseconds of every GameServer frame without the bot and the checks.
var _frame_ms: PackedFloat32Array = PackedFloat32Array()
## The same for frames in which a snapshot was made.
var _snapshot_ms: PackedFloat32Array = PackedFloat32Array()
var _snapshots_before: int = 0
var _traffic: Vector2i = Vector2i.ZERO
var _traffic_seconds: float = 0.0
var _events: Dictionary[String, int] = {}
var _rejected: Dictionary[String, int] = {}
var _corrections: Array[float] = []
var _forced: int = 0
var _snaps: int = 0
var _drawn: Vector2 = Vector2.INF
var _worst_draw_step: float = 0.0
var _resyncs: int = 0
var _joins: int = 0
var _stalls: int = 0
var _tick_gap_usec: int = 0
var _last_tick_usec: int = 0
var _worst_gap_ms: float = 0.0
var _max_waiting: int = 0
## Moves of the friends inside now that came too many at once.
var _dropped_moves: int = 0
var _pings: PackedFloat32Array = PackedFloat32Array()
## Pauses of the world longer than 150 ms.
var _pauses: Array[int] = []


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	_out = FileAccess.open(args["out"], FileAccess.WRITE)
	Engine.max_fps = 0
	_server = GameServer
	_server.set_process(false)
	GameServer.autostart = false
	GameServer.store = SaveStore.new(args["folder"].path_join("worlds"))
	GameServer.token_path = args["folder"].path_join("token_%s.bin" % args.get("token", args.get("name", "x")))
	GameServer.host_address = "127.0.0.1"
	GameServer.make_friend_codes = args.has("internet")
	GameServer.friend_code_changed.connect(_on_code)
	if not args.has("internet"):
		GameServer.code_link = func(_code: String) -> NetLink:
			return SocketLink.to(func(_number: int) -> SocketClientWire:
				return SocketClientWire.new("localhost", "127.0.0.1", int(args["port"]), false))
	_check_every = int(args.get("checks", "100"))
	GameServer.event.connect(_on_event)
	GameServer.command_rejected.connect(_on_rejected)
	GameServer.joined.connect(_on_joined)
	GameServer.join_failed.connect(func(reason: StringName) -> void: _line("L join_failed %s" % reason); _finish())
	GameServer.connection_lost.connect(func(reason: StringName) -> void: _line("L connection_lost %s" % reason); _finish())
	GameServer.player_joined.connect(func(id: int, who: String) -> void: _line("L player_joined %d %s" % [id, who]))
	GameServer.player_left.connect(func(id: int, who: String) -> void: _line("L player_left %d %s" % [id, who]))
	GameServer.desync_recovered.connect(_on_recovered)
	GameServer.prediction_corrected.connect(_on_corrected)
	_last_usec = Time.get_ticks_usec()
	if args["role"] == "host":
		_open()
	elif not args.has("delay") and not args.has("internet"):
		_join()


func _process(_delta: float) -> void:
	# An even 60 frames per second, whatever the headless main loop does.
	var now: int = Time.get_ticks_usec()
	while now - _last_usec < FRAME_USEC:
		OS.delay_usec(500)
		now = Time.get_ticks_usec()
	var delta: float = float(now - _last_usec) / 1000000.0
	_last_usec = now
	_seconds += delta
	_schedule()
	_check_usec = 0
	_bot_usec_before = 0 if _bot == null else _bot.spent_usec
	var started: int = Time.get_ticks_usec()
	# A goodbye takes its real time: the packets it waits for do not come faster.
	_server.call("_process", delta * (1.0 if _left or _ending else float(args.get("speed", "1"))))
	var spent: int = Time.get_ticks_usec() - started - _check_usec
	if _bot != null:
		spent -= _bot.spent_usec - _bot_usec_before
	_measure(float(spent) / 1000.0, delta)
	if _ending and GameServer.role == GameServer.ROLE_OFFLINE and _server.get("_closing_host") == null \
			and _server.get("_closing_client") == null:
		get_tree().quit()


func _schedule() -> void:
	if _ending:
		return
	if args["role"] == "client":
		var delay: float = float(args.get("delay", "0"))
		if args.has("internet"):
			_join_by_file()
		elif _started_join == 0.0 and _seconds > delay:
			_join()
		if args.has("leave-at") and not _left and _seconds > float(args["leave-at"]):
			_left = true
			_line("L leaving at tick %d with %s" % [GameServer.state.tick, _me_line()])
			_drop_bot()
			GameServer.leave()
		if args.has("back-at") and _left and _joins == 1 and _started_join < float(args["back-at"]) \
				and _seconds > float(args["back-at"]):
			_join()
		if args.has("leave-every"):
			_come_and_go(float(args["leave-every"]))
		if args.has("corrupt-at") and not _corrupted and _seconds > float(args["corrupt-at"]):
			_corrupted = true
			GameServer.state.players[1].inventory.set_slot(20, ItemStack.new(&"coin", 7))
			_line("L corrupted at tick %d" % GameServer.state.tick)
	if args.has("internet") and _joins == 0:
		if _seconds > float(args.get("code-wait", "1900")):
			_line("L no code")
			_finish()
		return
	if _seconds > float(args.get("seconds", "60")):
		_line("L time is over")
		_finish()


## Leaves when it is time and something is going on, comes back 1 to 8 seconds later.
func _come_and_go(every: float) -> void:
	if _joins == 0:
		return
	if not _left:
		if GameServer.state == null or _seconds < _next_leave:
			return
		var player: PlayerState = GameServer.state.players[GameServer.local_player_id]
		var doing: String = CoopRules.doing(GameServer.state, player)
		var around: String = CoopRules.around(GameServer.state, player)
		var special: bool = doing not in ["nothing", "a dash"] or around.contains(" in the air") \
				or around.contains(" falling") or around.contains("dragon")
		if not special and _seconds < _next_leave + 20.0:
			return
		_line("L leaving at tick %d during %s (%s) with %s" % [GameServer.state.tick, doing, around, _me_line()])
		_left = true
		_next_leave = _seconds + randf_range(1.0, 8.0)
		_drop_bot()
		GameServer.leave()
	elif _seconds >= _next_leave:
		_left = false
		_next_leave = _seconds + every * randf_range(0.5, 1.5)
		_join()


func _open() -> void:
	GameServer.new_game("Test world", int(args.get("seed", "7")))
	var state: GameState = GameServer.state
	var world: String = args.get("world", "camp")
	var place: bool = CoopLand.PLACES.has(StringName(world))
	if place:
		CoopLand.prepare(state, StringName(world))
	else:
		CoopCamp.prepare(state, world != "walk")
	if world == "big":
		CoopCamp.develop(state)
	if args.has("hour"):
		state.clock.tick_in_day = ClockState.ticks_at(int(args["hour"].get_slice(":", 0)), int(args["hour"].get_slice(":", 1)))
	var reason: StringName = GameServer.host_open(int(args["port"]), "Host")
	_line("L host_open %s" % reason)
	for i: int in FRIENDS.size() if place else 0:
		var token: PackedByteArray = NetIdentity.load_token(args["folder"].path_join("token_%s.bin" % FRIENDS[i]))
		GameServer.net_host().player_keys[NetIdentity.key_of(token)] = 2 + i
	_line("P %d" % GameServer.net_host().socket_port())
	GameServer.pre_step.connect(_check_host)
	if place:
		GameServer.player_left.connect(_remember)
		GameServer.player_joined.connect(_compare)
	_start_bot()


## Host: what a friend owns is the same when it comes back.
func _remember(player_id: int, _who: String) -> void:
	if GameServer.state != null and GameServer.state.away_players.has(player_id):
		_belongings[player_id] = CoopRules.belongings(GameServer.state.away_players[player_id])


func _compare(player_id: int, _who: String) -> void:
	if not _belongings.has(player_id):
		return
	var now: Dictionary = CoopRules.belongings(GameServer.state.players[player_id])
	for key: String in now:
		if now[key] != _belongings[player_id][key]:
			_line("L broken: %s of player %d changed while it was away" % [key, player_id])


func _join() -> void:
	_started_join = _seconds
	GameServer.join(CoopFixture.CODE if args.has("code") else "127.0.0.1", int(args["port"]), args.get("name", "Bot"))


## Host: the state of the friend code. Never writes it to the output.
func _on_code() -> void:
	var status: Dictionary = GameServer.friend_code_status()
	_line("L code %s %s after %.1f s" % [status["state"], status["problem"], _seconds])
	if status["state"] != GameServer.CODE_READY or _joins > 0:
		return
	var timing: Array[int] = GameServer.net_host().tunnel.timing
	_line("T %.1f %.1f %.1f" % [timing[0] / 1000.0, timing[1] / 1000.0, timing[2] / 1000.0])
	if float(args["seconds"]) <= 0.0:
		_finish.call_deferred()
		return
	var file: FileAccess = FileAccess.open(args["folder"].path_join(CODE_FILE), FileAccess.WRITE)
	file.store_string(status["code"])
	file.close()
	GameServer.player_joined.connect(func(_id: int, _who: String) -> void:
		_joins += 1
		_seconds = 0.0)


func _join_by_file() -> void:
	var path: String = args["folder"].path_join(CODE_FILE)
	if _started_join > 0.0 or not FileAccess.file_exists(path):
		return
	var code: String = FileAccess.get_file_as_string(path)
	if code.is_empty():
		return
	DirAccess.remove_absolute(path)
	_seconds = maxf(_seconds, 0.001)
	_started_join = _seconds
	GameServer.join(code, 0, args.get("name", "Bot"))


func _on_joined(player_id: int) -> void:
	_joins += 1
	var size: Vector2i = GameServer.client_world().net.last_snapshot_bytes
	_line("L joined as %d after %.2f s, snapshot %d bytes (%d raw), %s" % [player_id, _seconds - _started_join, size.x,
			size.y, _me_line()])
	GameServer.client_world().stepped.connect(_check_client)
	_start_bot()


## What identifies the own character: where it is and what it carries.
func _me_line() -> String:
	var player: PlayerState = GameServer.state.players[GameServer.local_player_id]
	return "xp %d level %d items %s at %s" % [player.xp, player.level,
			str(player.inventory.to_dict()).sha256_text().left(12), player.position]


func _start_bot() -> void:
	if args.get("bot", "play") == "none":
		return
	_bot = CoopBot.new()
	if args.get("bot", "play") == "all":
		var actor: CoopActor = CoopActor.new()
		for plan: String in args.get("plan", "").split(",", false):
			actor.brain.only.append(StringName(plan))
		_bot.free()
		_bot = actor
	_bot.only_walk = args.get("bot", "play") == "walk"
	_bot.rng.seed = hash(args.get("name", "Host") + args.get("seed", "7") + str(_joins))
	add_child(_bot)
	_drawn = Vector2.INF


func _drop_bot() -> void:
	if _bot != null:
		_bot.free()
		_bot = null


func _check_host() -> void:
	_check(GameServer.state)
	if CoopLand.PLACES.has(StringName(args.get("world", "camp"))) and GameServer.state.tick % 200 == 0:
		for problem: String in CoopRules.broken(GameServer.state):
			if not _broken.has(problem):
				_broken[problem] = true
				_line("L broken: %s (tick %d)" % [problem, GameServer.state.tick])
	if args.has("copies") and GameServer.state.tick % int(args["copies"]) == 0:
		_check_copy(GameServer.state)


## --copies=TICKS: takes a snapshot, reads it and compares, without sending it.
func _check_copy(state: GameState) -> void:
	var started: int = Time.get_ticks_usec()
	var job: SnapshotPackJob = SnapshotPackJob.new(state)
	job.finish()
	var out: Array[GameState] = []
	var problem: String = NetSnapshot.unpack(job.packed, job.raw_size, state.world.map, out)
	if problem.is_empty() and StateHash.of_state(out[0]) != StateHash.of_state(state):
		problem = "not equal"
	if not problem.is_empty():
		_line("L bad copy at tick %d: %s" % [state.tick, problem])
	_check_usec += Time.get_ticks_usec() - started


func _check_client(_new_events: Array[GameEvent]) -> void:
	if GameServer.state != null:
		_check(GameServer.state)


func _check(state: GameState) -> void:
	var now: int = Time.get_ticks_usec()
	if _last_tick_usec > 0:
		_worst_gap_ms = maxf(_worst_gap_ms, float(now - _last_tick_usec) / 1000.0)
		if now - _last_tick_usec > 150000:
			_pauses.append((now - _last_tick_usec) / 1000)
	_last_tick_usec = now
	if state.tick % _check_every == 0 and state.tick != _last_check:
		_last_check = state.tick
		_line("H %d %s" % [state.tick, StateHash.of_state(state).left(24)])
		_check_usec += Time.get_ticks_usec() - now


func _measure(ms: float, delta: float) -> void:
	if _bot != null and GameServer.state != null:
		var at: Vector2 = InterpolatedBody.interpolate(_bot.previous, _bot.predicted, GameServer.input_fraction()) + _bot.correction
		if _drawn != Vector2.INF:
			_worst_draw_step = maxf(_worst_draw_step, _drawn.distance_to(at) / maxf(delta, 0.001))
		_drawn = at
		_feel_step(at, delta)
	var side: Object = GameServer.net_host() if args["role"] == "host" else null
	if side != null:
		var host: NetHost = GameServer.net_host()
		if host.snapshots != _snapshots_before:
			_snapshots_before = host.snapshots
			_snapshot_ms.append(ms)
			_line("L snapshot started: frame took %.1f ms" % ms)
		_dropped_moves = 0
		for peer: NetHost.Peer in host._peers.values():
			_dropped_moves += peer.input.dropped_moves
		_traffic += host.pop_traffic()
		_traffic_seconds += delta
		_frame_ms.append(ms)
	elif GameServer.client_world() != null:
		var client: ClientWorld = GameServer.client_world()
		_stalls = client.clock.stalls
		_traffic += client.net.pop_traffic()
		_traffic_seconds += delta
		if client.is_in:
			_frame_ms.append(ms)
			_max_waiting = maxi(_max_waiting, client.net.frames.size())
			_pings.append(float(client.net.ping_ms()))


## --feel: the way the own character is drawn from the moment the host's answer is here.
func _feel_step(at: Vector2, delta: float) -> void:
	if _feel_type.is_empty():
		return
	_feel_path.append(at)
	_feel_left -= delta
	if _feel_left > 0.0:
		return
	var way: Vector2 = _feel_path[-1] - _feel_path[0]
	var back: float = 0.0
	var step: float = 0.0
	for i: int in range(1, _feel_path.size()):
		var move: Vector2 = _feel_path[i] - _feel_path[i - 1]
		back += maxf(-move.dot(way.normalized()), 0.0)
		step = maxf(step, move.length())
	if not _feel.has(_feel_type):
		_feel[_feel_type] = []
	# Pixels from start to end, pixels drawn in the wrong direction, the longest way in one picture.
	_feel[_feel_type].append([roundi(way.length()), snappedf(back, 0.1), roundi(step)])
	_feel_type = ""


func _on_event(e: GameEvent) -> void:
	if _own_tick != GameServer.state.tick:
		_own_tick = GameServer.state.tick
		_own_events.clear()
	if e.player_id == GameServer.local_player_id:
		_own_events.append(String(e.type))
	if args.has("feel") and _bot != null and e.player_id == GameServer.local_player_id and _feel_type.is_empty() \
			and [&"grapple_used", &"shadow_stepped", &"mounted", &"dismounted", &"player_teleported", &"dodged"].has(e.type):
		_feel_type = String(e.type)
		_feel_left = 0.8
		_feel_path = [_drawn] as Array[Vector2]
		(_bot as CoopActor).still_ticks = 16
	_events[String(e.type)] = _events.get(String(e.type), 0) + 1


func _on_rejected(player_id: int, command: StringName, reason: String) -> void:
	if player_id == GameServer.local_player_id:
		_rejected["%s: %s" % [command, reason]] = _rejected.get("%s: %s" % [command, reason], 0) + 1


func _on_corrected(offset: Vector2, snap: bool) -> void:
	if GameServer.client_world().prediction.last_was_forced:
		_forced += 1
		return
	_corrections.append(offset.length())
	if offset.length() > 4.0:
		var player: PlayerState = GameServer.state.players[GameServer.local_player_id]
		_line("L correction of %.1f px (%s) at tick %d: mount %d, effects %s, blocking %s, stamina %.0f, %d moves waiting; %s" % [offset.length(),
				offset.round(), GameServer.state.tick, player.mount, player.effects.keys(), player.blocking, player.stamina,
				GameServer.client_world().prediction.waiting(), ", ".join(_own_events)])
		# There and back again: what a player would see as jumping.
		if _seconds - _last_jump_at < 0.6 and _last_jump.dot(offset) < -0.5 * _last_jump.length() * offset.length():
			_bounces += 1
			_line("L bounce: %s after %s" % [offset.round(), _last_jump.round()])
		_last_jump = offset
		_last_jump_at = _seconds
	if snap:
		_snaps += 1


func _on_recovered(tick: int, part: StringName) -> void:
	_resyncs += 1
	_line("L desync_recovered found at tick %d in %s, now tick %d" % [tick, part, GameServer.state.tick])


func _finish() -> void:
	if _ending:
		return
	_ending = true
	var result: Dictionary = {"role": args["role"], "name": args.get("name", "Host"), "joins": _joins, "resyncs": _resyncs,
			"stalls": _stalls, "events": _events, "rejected": _rejected, "activities": {} if _bot == null else _bot.done,
			"corrections": _corrections.size(), "forced_corrections": _forced, "snaps": _snaps,
			"max_correction_px": _max(_corrections), "mean_correction_px": _mean(_corrections),
			"corrections_over_1px": _corrections.filter(func(v: float) -> bool: return v > 1.0).size(),
			"worst_draw_speed_px_s": _worst_draw_step, "worst_tick_gap_ms": _worst_gap_ms, "max_waiting_frames": _max_waiting,
			"sent_bytes_s": float(_traffic.x) / maxf(_traffic_seconds, 0.01),
			"received_bytes_s": float(_traffic.y) / maxf(_traffic_seconds, 0.01),
			"frame_ms": _spread(_frame_ms), "snapshot_frame_ms": _snapshot_ms, "seconds": _seconds}
	if GameServer.net_host() != null:
		result["bad_messages"] = GameServer.net_host().bad_messages
		result["dropped_moves"] = _dropped_moves
		result["snapshot_bytes"] = GameServer.net_host().last_snapshot_bytes.x
	if not _pings.is_empty():
		result["ping_ms"] = _spread(_pings)
	result["pauses_ms"] = _pauses
	result["feel"] = _feel
	result["bounces"] = _bounces
	if GameServer.state != null:
		result["tick"] = GameServer.state.tick
	_line("R " + JSON.stringify(result))
	_drop_bot()
	if GameServer.role != GameServer.ROLE_OFFLINE:
		GameServer.close_game()


static func _max(values: Array[float]) -> float:
	return 0.0 if values.is_empty() else float(values.max())


static func _mean(values: Array[float]) -> float:
	var sum: float = 0.0
	for value: float in values:
		sum += value
	return sum / maxf(float(values.size()), 1.0)


## [median, 99th percentile, maximum]
static func _spread(values: PackedFloat32Array) -> Array:
	if values.is_empty():
		return [0.0, 0.0, 0.0]
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return [snappedf(sorted[sorted.size() / 2], 0.01), snappedf(sorted[int(float(sorted.size() - 1) * 0.99)], 0.01),
			snappedf(sorted[sorted.size() - 1], 0.01)]


func _line(text: String) -> void:
	_out.store_line(text)
	_out.flush()
