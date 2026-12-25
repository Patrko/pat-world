extends SceneTree
## Co-op network test with real processes (task 27a): starts a host and friends, each its own
## Godot, on 127.0.0.1, with a bad network between them (UdpRelay), lets CoopBots play, and
## checks that every computer had the same state at every checkpoint.
##
##   tools/godot.sh --headless --path . -s tests/net/run_coop.gd
##   tools/godot.sh --headless --path . -s tests/net/run_coop.gd -- --case=ping --seconds=300
##
## Cases (--case=, default "quick", about a minute):
##   quick    ping 150 +- 30 ms, 2 % loss, one stall; a friend leaves and comes back
##   lan      no delay          ping   150 +- 30 ms, 2 % loss      stall  a second of silence, thrice
##   walk     prediction: only walking at 150 +- 30 ms, no enemies
##   desync   a friend's state is changed by force: one resync, then equal again
##   life     big world: late join, a killed friend, rejoin, a fifth player, the host quits
##   four     big world, four players playing: host time per tick and traffic
##   code     big world, a friend code: Ann 60 +- 10 ms with stalls of 300 ms, Ben 200 +- 40 ms with
##            stalls, both over SocketLink (TcpRelay), Cat on the same network over EnetLink
##   all      everything of version 2.0 (CoopActor) in a world of CoopLand: --world=village|beach|moon|
##            wastes|snow|dawn --seed= --friends=1..3 --net=lan|ping|far|code --plan= --speed= --hour= --feel
##   codewalk prediction over SocketLink: only walking, the same delays
## --seconds= how long the host plays, --copies=TICKS the host checks a snapshot that often
## (tests that any state can be sent), --keep keeps the output files, --port= first port.
## Exit code 0 when everything was as expected.

const PEER: String = "tests/net/coop_peer.gd"

var _folder: String = ""
var _pids: Dictionary[String, int] = {}
var _relays: Array[UdpRelay] = []
var _tcp_relays: Array[TcpRelay] = []
var _failures: Array[String] = []
var _args: Dictionary[String, String] = {}
var _host_port: int = 24700
var _seconds: float = 60.0
## Pids that were killed on purpose.
var _killed: Array[String] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1) if arg.contains("=") else "1"
	_host_port = int(_args.get("port", str(24700 + OS.get_process_id() % 200)))
	var failed: int = 0
	for case_name: String in _args.get("case", "quick").split(","):
		_failures.clear()
		_run(case_name)
		failed += _failures.size()
		_host_port += 10
	quit(1 if failed > 0 else 0)


func _run(case_name: String) -> void:
	_folder = OS.get_temp_dir().path_join("pat_coop_%d_%s" % [OS.get_process_id(), case_name])
	DirAccess.make_dir_recursive_absolute(_folder)
	_pids.clear()
	_killed.clear()
	_relays.clear()
	for relay: TcpRelay in _tcp_relays:
		relay.close()
	_tcp_relays.clear()
	_seconds = float(_args.get("seconds", "50" if case_name == "quick" else "60"))
	print("== %s, %d s" % [case_name, int(_seconds)])
	var started: int = Time.get_ticks_msec()
	match case_name:
		"quick":
			_start_host(["--world=camp", "--hour=19:20"])
			_start_friend("Ann", 75.0, 15.0, 0.02, [])
			_start_friend("Ben", 75.0, 15.0, 0.02, ["--leave-at=20", "--back-at=24"])
			_play([[32.0, func() -> void: _stall(1.0)]])
		"lan":
			_start_host(["--world=camp", "--hour=18:30"])
			_start_friend("Ann", 0.0, 0.0, 0.0, [])
			_start_friend("Ben", 0.0, 0.0, 0.0, ["--leave-at=100", "--back-at=105"])
			_play([])
		"ping":
			_start_host(["--world=camp", "--hour=18:30"])
			_start_friend("Ann", 75.0, 15.0, 0.02, [])
			_start_friend("Ben", 75.0, 15.0, 0.02, ["--leave-at=100", "--back-at=105"])
			_play([])
		"stall":
			_start_host(["--world=camp", "--hour=18:30"])
			_start_friend("Ann", 20.0, 5.0, 0.01, [])
			_start_friend("Ben", 20.0, 5.0, 0.01, ["--leave-at=100", "--back-at=105"])
			var stall: Callable = func() -> void: _stall(1.0)
			_play([[_seconds * 0.25, stall], [_seconds * 0.5, stall], [_seconds * 0.75, stall]])
		"walk":
			_start_host(["--world=walk", "--bot=walk"])
			_start_friend("Ann", 75.0, 15.0, 0.0, ["--bot=walk"])
			_start_friend("Ben", 75.0, 15.0, 0.02, ["--bot=walk"])
			_play([])
		"desync":
			_start_host(["--world=camp"])
			_start_friend("Ann", 75.0, 15.0, 0.02, ["--corrupt-at=20"])
			_start_friend("Ben", 75.0, 15.0, 0.02, [])
			_play([])
		"life":
			_start_host(["--world=big"])
			_start_friend("Ann", 40.0, 10.0, 0.01, ["--leave-at=30", "--back-at=34"])
			_start_friend("Ben", 40.0, 10.0, 0.01, ["--delay=8"])
			_start_friend("Cat", 40.0, 10.0, 0.01, ["--delay=10"])
			_play([[25.0, func() -> void: _start_friend("Dan", 40.0, 10.0, 0.01, ["--bot=none"])],
					[40.0, func() -> void: _kill("Ben")]])
		"four":
			_start_host(["--world=big"])
			for friend: String in ["Ann", "Ben", "Cat"]:
				_start_friend(friend, 40.0, 10.0, 0.01, [])
			_play([])
		"code":
			_start_host(["--world=big"])
			_start_code_friend("Ann", 30.0, 5.0, 7.0, ["--leave-at=30", "--back-at=34"])
			_start_code_friend("Ben", 100.0, 20.0, 7.0, [])
			_start_friend("Cat", 0.0, 0.0, 0.0, [])
			_play([])
		"all":
			_run_all()
		"codewalk":
			_start_host(["--world=walk", "--bot=walk"])
			_start_code_friend("Ann", 30.0, 5.0, 0.0, ["--bot=walk"])
			_start_code_friend("Ben", 100.0, 20.0, 0.0, ["--bot=walk"])
			_start_code_friend("Cat", 100.0, 20.0, 7.0, ["--bot=walk"])
			_play([])
		_:
			_fail("unknown case")
	_check(case_name)
	print("   %s after %.0f s" % ["ok" if _failures.is_empty() else "FAILED", float(Time.get_ticks_msec() - started) / 1000.0])
	if _args.has("keep"):
		print("   output in %s" % _folder)
	else:
		_remove(_folder)


## Case `all`. The friends leave and come back at different times, one of them often.
func _run_all() -> void:
	var options: Array = ["--bot=all", "--world=" + _args.get("world", "village"), "--seed=" + _args.get("seed", "7"),
			"--speed=" + _args.get("speed", "1"), "--plan=" + _args.get("plan", "")]
	for option: String in ["hour", "feel"]:
		if _args.has(option):
			options.append("--%s=%s" % [option, _args[option]])
	_start_host(options.duplicate())
	for i: int in int(_args.get("friends", "2")):
		var player_name: String = ["Ann", "Ben", "Cat"][i]
		var own: Array = options.duplicate()
		if i > 0:
			own.append_array(["--leave-every=%d" % [90, 47][i - 1], "--delay=%d" % (3 * i)])
		match _args.get("net", "ping"):
			"lan":
				_start_friend(player_name, 0.0, 0.0, 0.0, own)
			"far":
				_start_friend(player_name, 100.0, 25.0, 0.03, own)
			"code":
				_start_code_friend(player_name, [30.0, 100.0, 60.0][i], 15.0, 11.0, own)
			_:
				_start_friend(player_name, 40.0 + 20.0 * i, 12.0, 0.02, own)
	_play([])


func _start_host(options: Array) -> void:
	if _args.has("copies"):
		options.append("--copies=" + _args["copies"])
	_start("Host", ["--role=host", "--port=%d" % _host_port, "--seconds=%d" % int(_seconds)] + options)
	OS.delay_msec(3500)


## A friend behind its own bad network: one way `delay` +- `jitter` ms, `loss` 0..1.
func _start_friend(player_name: String, delay: float, jitter: float, loss: float, options: Array) -> void:
	var relay: UdpRelay = UdpRelay.new()
	relay.delay_ms = delay
	relay.jitter_ms = jitter
	relay.loss = loss
	var port: int = _host_port + 1 + _relays.size()
	if relay.open(port, _host_port) != OK:
		_fail("port %d is in use" % port)
	_relays.append(relay)
	_start(player_name, ["--role=client", "--port=%d" % port, "--seconds=%d" % int(_seconds + 60.0)] + options)


## The same with a friend code: TCP to the host's SocketLink; every `stall_every` seconds nothing comes
## for 300 ms (0 = never).
func _start_code_friend(player_name: String, delay: float, jitter: float, stall_every: float, options: Array) -> void:
	var host_port: int = 0
	var end: int = Time.get_ticks_msec() + 10000
	while host_port == 0 and Time.get_ticks_msec() < end:
		OS.delay_msec(50)
		for line: String in FileAccess.get_file_as_string(_file("Host", "txt")).split("\n", false):
			host_port = int(line.substr(2)) if line.begins_with("P ") else host_port
	var relay: TcpRelay = TcpRelay.new()
	relay.delay_ms = delay
	relay.jitter_ms = jitter
	relay.stall_every = stall_every
	if host_port == 0 or relay.open(0, host_port) != OK:
		_fail("no way to the host's SocketLink")
	_tcp_relays.append(relay)
	_start(player_name, ["--role=client", "--code", "--port=%d" % relay.port(), "--seconds=%d" % int(_seconds + 60.0)] + options)


func _start(player_name: String, options: Array) -> void:
	var arguments: Array[String] = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", _file(player_name, "log"), "-s", PEER, "--", "--name=" + player_name,
			"--out=" + _file(player_name, "txt"), "--folder=" + _folder]
	arguments.append_array(options)
	_pids[player_name] = OS.create_process(OS.get_executable_path(), arguments)


func _file(player_name: String, extension: String) -> String:
	return _folder.path_join("%s.%s" % [player_name, extension])


## Runs the network until every process has ended. `plan`: [seconds, Callable] in order.
func _play(plan: Array[Array]) -> void:
	var started: int = Time.get_ticks_usec()
	var at: int = 0
	var last_look: int = 0
	while true:
		for relay: UdpRelay in _relays:
			relay.poll()
		for relay: TcpRelay in _tcp_relays:
			relay.poll()
		OS.delay_usec(500)
		var now: int = Time.get_ticks_usec()
		var seconds: float = float(now - started) / 1000000.0
		if at < plan.size() and seconds >= plan[at][0]:
			var action: Callable = plan[at][1]
			at += 1
			action.call()
		if now - last_look > 500000:
			last_look = now
			var running: bool = false
			for pid: int in _pids.values():
				running = running or OS.is_process_running(pid)
			if not running:
				return
			if seconds > _seconds + 40.0:
				_fail("some process did not end")
				for player_name: String in _pids:
					if OS.is_process_running(_pids[player_name]):
						_kill(player_name)
				return


func _stall(seconds: float) -> void:
	for relay: UdpRelay in _relays:
		relay.stalled_until = Time.get_ticks_usec() + int(seconds * 1000000.0)


func _kill(player_name: String) -> void:
	_killed.append(player_name)
	OS.kill(_pids[player_name])


# --- what came out ---------------------------------------------------------------------

func _check(case_name: String) -> void:
	var host: Dictionary = _read("Host")
	var expected_resyncs: int = 1 if case_name == "desync" else 0
	var resyncs: int = 0
	for player_name: String in _pids:
		if player_name == "Host":
			continue
		var friend: Dictionary = _read(player_name)
		var same: int = 0
		var different: Array[int] = []
		for tick: int in friend["hashes"]:
			if not host["hashes"].has(tick):
				continue
			if host["hashes"][tick] == friend["hashes"][tick]:
				same += 1
			else:
				different.append(tick)
		var result: Dictionary = friend["result"]
		resyncs += int(result.get("resyncs", 0))
		print("   %s: %d checkpoints equal, %d different %s" % [player_name, same, different.size(), different.slice(0, 5)])
		for line: String in friend["lines"]:
			print("      " + line)
		if not result.is_empty():
			_print_result(result)
		if case_name == "life" and player_name == "Dan":
			if not friend["lines"].has("join_failed full"):
				_fail("the fifth player was not refused with \"full\"")
			continue
		if same < 3:
			_fail("%s was hardly there" % player_name)
		if different.size() > (1 if case_name == "desync" and player_name == "Ann" else 0):
			_fail("%s had a different state" % player_name)
		if not _killed.has(player_name) and not friend["lines"].has("connection_lost closed"):
			_fail("%s was not told that the host quit" % player_name)
		if case_name == "life" and player_name == "Ann":
			_check_return(friend["lines"])
	print("   Host:")
	for line: String in host["lines"]:
		print("      " + line)
		if line.begins_with("broken"):
			_fail(line)
	_print_result(host["result"])
	if resyncs != expected_resyncs:
		_fail("%d resyncs, expected %d" % [resyncs, expected_resyncs])
	for player_name: String in _pids:
		for problem: String in _errors(player_name):
			_fail("%s logged: %s" % [player_name, problem])
	if case_name == "life" and not host["lines"].has("player_left 3 Ben"):
		_fail("the killed friend did not leave the world")
	var worlds: PackedStringArray = DirAccess.get_directories_at(_folder.path_join("worlds"))
	if worlds.size() != 1:
		_fail("expected only the host's saved world, found %s" % str(worlds))
	for relay: UdpRelay in _relays:
		print("   network: %d packets, %d lost" % [relay.passed, relay.lost])


## The character that came back is the one that left.
func _check_return(lines: Array[String]) -> void:
	var before: String = ""
	var after: String = ""
	for line: String in lines:
		if line.begins_with("leaving"):
			before = line.get_slice(" with ", 1).get_slice(" at ", 0)
		elif line.begins_with("joined") and not before.is_empty():
			after = line.get_slice("raw), ", 1).get_slice(" at ", 0)
	if before.is_empty() or before != after:
		_fail("the returning character is different: %s / %s" % [before, after])


func _read(player_name: String) -> Dictionary:
	var hashes: Dictionary[int, String] = {}
	var lines: Array[String] = []
	var result: Dictionary = {}
	for line: String in FileAccess.get_file_as_string(_file(player_name, "txt")).split("\n", false):
		if line.begins_with("H "):
			hashes[int(line.get_slice(" ", 1))] = line.get_slice(" ", 2)
		elif line.begins_with("L "):
			lines.append(line.substr(2))
		elif line.begins_with("R "):
			result = JSON.parse_string(line.substr(2))
	if result.is_empty() and not _killed.has(player_name):
		_fail("%s ended without a result" % player_name)
	return {"hashes": hashes, "lines": lines, "result": result}


func _print_result(result: Dictionary) -> void:
	for key: String in ["frame_ms", "snapshot_frame_ms", "sent_bytes_s", "received_bytes_s", "stalls", "worst_tick_gap_ms",
			"max_waiting_frames", "corrections", "corrections_over_1px", "mean_correction_px", "max_correction_px", "snaps",
			"forced_corrections", "worst_draw_speed_px_s", "activities", "events", "rejected", "bad_messages", "dropped_moves", "ping_ms", "feel", "bounces"]:
		if result.has(key) and (_args.has("verbose") or not ["events", "rejected", "activities"].has(key)):
			var value: Variant = result[key]
			print("      %s: %s" % [key, str(snappedf(value, 0.01)) if value is float else str(value)])


## Errors and warnings in the log of `player_name`, except the ones the case is about.
func _errors(player_name: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in FileAccess.get_file_as_string(_file(player_name, "log")).split("\n", false):
		if (line.contains("ERROR") or line.contains("WARNING")) and not out.has(line):
			if not (line.contains("differs from the host's") and _args.get("case", "").contains("desync")):
				out.append(line)
	return out


func _fail(text: String) -> void:
	_failures.append(text)
	print("   FAIL: " + text)


func _remove(path: String) -> void:
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for dir: String in DirAccess.get_directories_at(path):
		_remove(path.path_join(dir))
	DirAccess.remove_absolute(path)
