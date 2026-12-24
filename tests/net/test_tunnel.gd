extends TestCase
## The way to a friend code without the internet (FakeTunnel): reading cloudflared's output, the check
## of the program file, the states of the code, and that no program ever outlives the game.

var _folder: String = ProjectSettings.globalize_path("user://test_tunnel_%d" % OS.get_process_id())
var _tunnel: FakeTunnel = null
var _listener: SocketLink = null


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(_folder)


func after_each() -> void:
	if _tunnel != null:
		_tunnel.stop_and_wait()
		_tunnel = null
	if _listener != null:
		_listener.destroy()
		_listener = null
	CoopFixture.remove_folder(_folder)


func _make(way_in: int = 0) -> void:
	_tunnel = FakeTunnel.new(_folder, way_in)


func _wait(done: Callable, seconds: float = 5.0) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call() and Time.get_ticks_msec() < end:
		if _tunnel != null:
			_tunnel.poll()
		if _listener != null:
			_listener.poll(0.0)
		OS.delay_msec(2)
	return done.call()


func test_reading_the_output() -> void:
	var name: Dictionary[String, String] = {
		"2026-12-20T10:00:00Z INF |  https://green-apple-river-seven.trycloudflare.com      |": "green-apple-river-seven",
		"2026-12-20T10:00:00Z INF Requesting new quick Tunnel on trycloudflare.com...": "",
		"ERR failed to request quick Tunnel: Post \"https://api.trycloudflare.com/tunnel\": dial tcp: lookup": "",
		"INF https://green-apple.trycloudflare.com.example.org": "", "INF http://a-b-c.trycloudflare.com": "",
	}
	for line: String in name:
		assert_eq(TunnelProcess.name_in(line), name[line], line)
	var problems: Dictionary[String, StringName] = {
		"failed to request quick Tunnel: Post \"https://api.trycloudflare.com/tunnel\": dial tcp: lookup api.trycloudflare.com: no such host": TunnelProcess.OFFLINE,
		"failed to request quick Tunnel: Post \"https://api.trycloudflare.com/tunnel\": context deadline exceeded": TunnelProcess.OFFLINE,
		"quick tunnel provisioning failed with status 429 Too Many Requests": TunnelProcess.BUSY,
		"failed to unmarshal quick Tunnel: invalid character": TunnelProcess.FAILED,
		"INF Requesting new quick Tunnel on trycloudflare.com...": &"",
		"ERR Failed to dial a quic connection error=\"timeout\"": &"",
	}
	for line: String in problems:
		assert_eq(TunnelProcess.problem_in(line), problems[line], line)
	# Lines come in pieces, with things that are not text.
	var buffer: PackedByteArray = "one\ntw".to_ascii_buffer()
	assert_eq(TunnelProcess.take_lines(buffer), PackedStringArray(["one"]))
	buffer.append_array(PackedByteArray([0xff, 0, 0xc3, 0x6f, 0x0a, 0x33]))
	assert_eq(TunnelProcess.take_lines(buffer), PackedStringArray(["tw???o"]))
	assert_eq(TunnelProcess.take_lines(buffer), PackedStringArray())
	buffer.resize(20000)
	assert_eq([TunnelProcess.take_lines(buffer).size(), buffer.size()], [1, 0], "a line without end is not collected for ever")


func _program(content: String) -> TunnelProgram:
	var program: TunnelProgram = TunnelProgram.new()
	program.folder = _folder.path_join("bin")
	program.source = _folder.path_join("source.exe")
	var file: FileAccess = FileAccess.open(program.source, FileAccess.WRITE)
	file.store_string(content)
	file.close()
	program.size = content.length()
	program.sha256 = content.sha256_text()
	return program


func _write(path: String, content: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func test_only_the_right_file_is_ever_run() -> void:
	var program: TunnelProgram = _program("the real program")
	assert_eq(program.prepare(), &"")
	assert_eq(FileAccess.get_file_as_string(program.path()), "the real program")
	assert_eq(FileAccess.get_file_as_string(program.config_path()), "no-autoupdate: true\n")
	# Somebody changed it (same length), cut it, or took it away: put right before the next start.
	for content: String in ["the evil program", "the real", ""]:
		_write(program.path(), content)
		assert_false(program.is_right(program.path()))
		assert_eq(program.prepare(), &"")
		assert_eq(FileAccess.get_file_as_string(program.path()), "the real program")
	DirAccess.remove_absolute(program.path())
	assert_eq(program.prepare(), &"")
	# An older version makes room, other files stay.
	_write(program.folder.path_join(TunnelProgram.FILE_PREFIX + "1.0.0.exe"), "old")
	_write(program.folder.path_join("other.txt"), "x")
	DirAccess.remove_absolute(program.path())
	assert_eq(program.prepare(), &"")
	assert_false(FileAccess.file_exists(program.folder.path_join(TunnelProgram.FILE_PREFIX + "1.0.0.exe")))
	assert_true(FileAccess.file_exists(program.folder.path_join("other.txt")))
	# What the game brings along is wrong itself: nothing is written, nothing runs.
	DirAccess.remove_absolute(program.path())
	_write(program.source, "the evil program")
	assert_eq(program.prepare(), TunnelProgram.DAMAGED)
	assert_false(FileAccess.file_exists(program.path()))
	DirAccess.remove_absolute(program.source)
	assert_eq([program.is_available(), program.prepare()], [false, TunnelProgram.MISSING])


func test_the_packed_program() -> void:
	var content: String = "the real program ".repeat(500)
	var program: TunnelProgram = _program(content)
	var packed: FileAccess = FileAccess.open(program.source + ".zst", FileAccess.WRITE)
	packed.store_buffer(content.to_ascii_buffer().compress(FileAccess.COMPRESSION_ZSTD))
	packed.close()
	DirAccess.remove_absolute(program.source)
	assert_eq([program.is_available(), program.prepare()], [true, &""])
	assert_true(program.is_right(program.path()))


func test_the_pinned_program_is_the_one_in_extras() -> void:
	var program: TunnelProgram = TunnelProgram.new()
	if FileAccess.file_exists(program.source):
		assert_true(program.is_right(program.source), "extras/ holds another file than TunnelProgram wants")
	assert_true(FileAccess.get_file_as_string(TunnelProgram.LICENSE).contains("Apache License"))


func test_without_the_program() -> void:
	_tunnel = FakeTunnel.new(_folder)
	_tunnel.program = TunnelProgram.new()
	_tunnel.program.source = _folder.path_join("nothing.exe")
	_tunnel.start(1)
	assert_eq([_tunnel.state, _tunnel.problem, _tunnel.is_stopped()], [TunnelProcess.State.FAILED, TunnelProgram.MISSING, true])
	_tunnel.retry()
	assert_eq(_tunnel.problem, TunnelProgram.MISSING)
	# A wrong file: never started.
	_make()
	(_tunnel.program as FakeTunnel.FakeProgram).trouble = TunnelProgram.DAMAGED
	_tunnel.start(1)
	assert_true(_wait(func() -> bool: return _tunnel.state == TunnelProcess.State.FAILED))
	assert_eq([_tunnel.problem, _tunnel.starts, _tunnel.pid()], [TunnelProgram.DAMAGED, 0, 0])


func test_the_code_is_only_shown_when_it_works() -> void:
	_make()
	var changes: Array[TunnelProcess.State] = []
	_tunnel.changed.connect(func() -> void: changes.append(_tunnel.state))
	_tunnel.start(1)
	assert_true(_wait(func() -> bool: return _tunnel.timing[1] > 0), "registered")
	_wait(func() -> bool: return false, 0.5)
	assert_eq([_tunnel.state, _tunnel.code], [TunnelProcess.State.MAKING, ""], "nobody answers there yet")
	_listener = SocketLink.new()
	assert_eq(_listener.listen("127.0.0.1", 0, 4), OK)
	_tunnel.way_in = _listener.port()
	assert_true(_wait(func() -> bool: return _tunnel.state == TunnelProcess.State.READY, 12.0))
	assert_eq([_tunnel.code, _tunnel.starts], ["one-two-three-four", 1])
	assert_eq(changes, [TunnelProcess.State.MAKING, TunnelProcess.State.READY] as Array[TunnelProcess.State])
	# The program dies: another one, another code.
	var first: int = _tunnel.pid()
	OS.kill(first)
	assert_true(_wait(func() -> bool: return _tunnel.state == TunnelProcess.State.FAILED))
	assert_eq([_tunnel.code, _tunnel.problem], ["", TunnelProcess.FAILED])
	assert_true(_wait(func() -> bool: return _tunnel.state == TunnelProcess.State.READY))
	assert_eq(_tunnel.code, "five-six-seven-eight")
	var second: int = _tunnel.pid()
	assert_true(OS.is_process_running(second) and first != second)
	# It is the way in that is gone for good.
	_tunnel.way_in = 0
	_tunnel.in_use = true
	for i: int in TunnelProcess.MAX_DOUBTS + 1:
		_tunnel._next_check = 0
		_tunnel.poll()
		_tunnel.poll()
	assert_eq([_tunnel.state, _tunnel.starts], [TunnelProcess.State.READY, 2], "nobody is thrown out")
	_tunnel.in_use = false
	for i: int in TunnelProcess.MAX_DOUBTS:
		assert_eq([_tunnel.state, _tunnel.starts], [TunnelProcess.State.READY, 2])
		_tunnel._next_check = 0
		_tunnel.poll()
		_tunnel.poll()
	assert_true(_wait(func() -> bool: return _tunnel.starts == 3 and _tunnel.timing[1] > 0 and _tunnel.state == TunnelProcess.State.MAKING))
	assert_false(OS.is_process_running(second))
	var third: int = _tunnel.pid()
	_tunnel.stop()
	assert_true(_wait(_tunnel.is_stopped))
	assert_false(OS.is_process_running(third))
	assert_eq(DirAccess.get_files_at(_folder.path_join(TunnelGuard.NOTES)).size(), 0)


func test_trouble_and_trying_again() -> void:
	_make()
	_tunnel.lines = ["ERR quick tunnel provisioning failed with status 429"]
	_tunnel.dies = true
	_tunnel.start(1)
	assert_true(_wait(func() -> bool: return _tunnel.state == TunnelProcess.State.FAILED))
	assert_eq([_tunnel.problem, _tunnel.starts], [TunnelProcess.BUSY, 1])
	_tunnel.lines = ["ERR failed to request quick Tunnel: dial tcp"]
	_tunnel.retry()
	assert_eq(_tunnel.state, TunnelProcess.State.MAKING)
	assert_true(_wait(func() -> bool: return _tunnel.state == TunnelProcess.State.FAILED, 1.5), "without the pause")
	assert_eq([_tunnel.problem, _tunnel.starts], [TunnelProcess.OFFLINE, 2])
	# And alone after a while.
	assert_true(_wait(func() -> bool: return _tunnel.starts == 3, 4.0))


func test_the_game_is_killed_and_the_program_ends_at_once() -> void:
	var game: int = OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"-s", "tests/net/tunnel_parent.gd", "--", _folder])
	var pid_file: String = _folder.path_join("pid")
	assert_true(_wait(func() -> bool: return FileAccess.file_exists(pid_file) and FileAccess.get_file_as_string(pid_file).is_valid_int(), 20.0))
	var pid: int = int(FileAccess.get_file_as_string(pid_file))
	assert_true(pid > 0 and TunnelGuard.running([pid] as Array[int]).has(pid), "it runs")
	OS.kill(game)
	var since: int = Time.get_ticks_msec()
	assert_true(_wait(func() -> bool: return not TunnelGuard.running([pid] as Array[int]).has(pid), 10.0))
	print("    gone %d ms after the game was killed" % (Time.get_ticks_msec() - since))
	# Its note is still there; the next start finds nothing to end and throws it away.
	assert_eq(DirAccess.get_files_at(_folder.path_join(TunnelGuard.NOTES)).size(), 1)
	var guard: TunnelGuard = TunnelGuard.new()
	guard.folder = _folder
	assert_eq(guard.clean_up(), 0)
	assert_eq(DirAccess.get_files_at(_folder.path_join(TunnelGuard.NOTES)).size(), 0)


func test_the_next_start_ends_what_is_left_but_only_that() -> void:
	var program: String = FakeTunnel.FakeProgram.system_cmd()
	var now: int = int(Time.get_unix_time_from_system() * 1000.0)
	var process: Dictionary = OS.execute_with_pipe(program, ["/d", "/c", "set /p x="], false)
	var pid: int = process["pid"]
	var guard: TunnelGuard = TunnelGuard.new()
	guard.folder = _folder
	var good: Dictionary = {"pid": pid, "program": program, "from": now, "to": now + 500, "game": 999999}
	DirAccess.make_dir_recursive_absolute(_folder.path_join(TunnelGuard.NOTES))
	var note: String = _folder.path_join(TunnelGuard.NOTES).path_join("%d.json" % pid)
	# The number now belongs to something else, the game is another one that is still open, no sense.
	for change: Dictionary in [{"program": "C:\\other.exe"}, {"from": now - 100000, "to": now - 90000}, {"from": now + 90000, "to": now + 90001},
			{"game": OS.get_process_id()}, {"pid": "x"}, {"pid": -1}, {"program": 5}] as Array[Dictionary]:
		_write(note, JSON.stringify(good.merged(change, true)))
		assert_eq(guard.clean_up(), 0, str(change))
		assert_true(OS.is_process_running(pid), str(change))
		assert_eq(FileAccess.file_exists(note), change.has("game"), "a note without use goes")
	_write(note, JSON.stringify(good))
	assert_eq(guard.clean_up(), 1)
	assert_true(_wait(func() -> bool: return not OS.is_process_running(pid)))
	assert_false(FileAccess.file_exists(note))


func test_an_open_world_has_a_code_until_it_closes() -> void:
	var coop: CoopFixture = CoopFixture.new()
	var made: Array[FakeTunnel] = []
	coop.host.call("host_close")
	assert_eq(coop.host.call("friend_code_status")["state"], &"off")
	coop.pump_until(func() -> bool: return coop.host.get("_closing_host") == null)
	coop.host.set("make_friend_codes", true)
	coop.host.set("new_tunnel", func() -> TunnelProcess:
		made.append(FakeTunnel.new(_folder))
		return made.back())
	var changes: Array[StringName] = []
	coop.host.connect("friend_code_changed", func() -> void: changes.append(coop.host.call("friend_code_status")["state"]))
	assert_eq(coop.host.call("host_open", 0, "Host"), &"")
	made[0].way_in = (coop.host.call("net_host") as NetHost).socket_port()
	assert_eq(coop.host.call("friend_code_status")["state"], &"making")
	assert_true(coop.pump_until(func() -> bool: return coop.host.call("friend_code_status")["state"] == &"ready"))
	assert_eq(coop.host.call("friend_code_status")["code"], "one-two-three-four")
	assert_eq(changes.back(), &"ready")
	var pid: int = made[0].pid()
	var ann: Node = coop.join("Ann", "", true)
	var reasons: Array[StringName] = []
	# When she hears it, the way she hears it through is still open.
	ann.connect("connection_lost", func(reason: StringName) -> void: reasons.append(&"%s %s" % [reason, OS.is_process_running(pid)]))
	coop.host.call("host_close")
	assert_eq(coop.host.call("friend_code_status")["code"], "")
	coop.pump_until(func() -> bool: return coop.host.get("_closing_host") == null)
	assert_eq(reasons, [&"closed true"] as Array[StringName])
	assert_false(OS.is_process_running(pid))
	coop.close()
