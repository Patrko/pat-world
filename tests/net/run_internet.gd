extends SceneTree
## The real thing, by hand only (not a test of the suite, which never uses the internet): a host with
## a throwaway world makes a real friend code (cloudflared from extras/), and a friend in a second
## process on this computer joins through the public relay with it. Both play as CoopBots.
##
##   APPDATA=<an empty folder> tools/godot.sh --headless --path . -s tests/net/run_internet.gd -- --seconds=180
##
## --seconds= how long they play (0: only measure how long the code takes), --runs= how often,
## --world=big|camp or a place of CoopLand, --bot=play|all, --code-wait= seconds to wait for a code
## at most (1900). Set APPDATA, or the real user:// is used for the program and temporary files.
## Prints times, delays and traffic, never the code or an address, and checks that no tunnel
## program is left. Do not run it often: the relay only allows so many new names.

const PEER: String = "tests/net/coop_peer.gd"

var _args: Dictionary[String, String] = {}


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	var ok: bool = true
	for run: int in int(_args.get("runs", "1")):
		ok = _run(run) and ok
	quit(0 if ok else 1)


func _run(run: int) -> bool:
	var folder: String = OS.get_temp_dir().path_join("pat_internet_%d_%d" % [OS.get_process_id(), run])
	DirAccess.make_dir_recursive_absolute(folder)
	var seconds: String = _args.get("seconds", "180")
	var bot: String = "--bot=" + _args.get("bot", "play")
	var wait: String = "--code-wait=" + _args.get("code-wait", "1900")
	var pids: Array[int] = [_start(folder, "Host", ["--role=host", "--port=0", "--world=" + _args.get("world", "big"), "--seconds=" + seconds, bot, wait])]
	if float(seconds) > 0.0:
		pids.append(_start(folder, "Ann", ["--role=client", "--seconds=%d" % (int(seconds) + 60), bot, wait]))
	while pids.any(func(pid: int) -> bool: return OS.is_process_running(pid)):
		OS.delay_msec(500)
	var host: Dictionary = _read(folder, "Host")
	print("== run %d: seconds until name, tunnel, working code: %s" % [run + 1, host["timing"]])
	var ok: bool = not str(host["timing"]).is_empty()
	if float(seconds) > 0.0:
		var ann: Dictionary = _read(folder, "Ann")
		var same: int = 0
		var different: int = 0
		for tick: String in ann["hashes"]:
			if host["hashes"].has(tick):
				same += 1 if host["hashes"][tick] == ann["hashes"][tick] else 0
				different += 0 if host["hashes"][tick] == ann["hashes"][tick] else 1
		print("   %d checkpoints equal, %d different" % [same, different])
		ok = ok and same > 3 and different == 0
		for side: Array in [["Ann", ann], ["Host", host]]:
			print("   %s:" % side[0])
			for line: String in side[1]["lines"]:
				print("      " + line)
			for key: String in ["ping_ms", "stalls", "pauses_ms", "worst_tick_gap_ms", "resyncs", "max_waiting_frames", "corrections",
					"max_correction_px", "worst_draw_speed_px_s", "sent_bytes_s", "received_bytes_s", "bad_messages", "frame_ms"]:
				if side[1]["result"].has(key):
					print("      %s: %s" % [key, side[1]["result"][key]])
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".log"):
			for line: String in FileAccess.get_file_as_string(folder.path_join(file)).split("\n", false):
				if line.contains("ERROR") or line.contains("WARNING"):
					print("   %s logged: %s" % [file, line])
					ok = false
	CoopFixture.remove_folder(folder)
	var left: Array = []
	OS.execute(TunnelGuard.system_folder() + "tasklist.exe", ["/fo", "csv", "/nh", "/fi", "IMAGENAME eq %s" % TunnelProgram.new().path().get_file()], left)
	var is_left: bool = "".join(left).contains(TunnelProgram.FILE_PREFIX)
	print("   tunnel programs left: %s" % ("SOME" if is_left else "none"))
	return ok and not is_left


func _start(folder: String, player_name: String, options: Array) -> int:
	var arguments: Array[String] = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--log-file", folder.path_join(player_name + ".log"), "-s", PEER, "--", "--internet", "--name=" + player_name,
			"--out=" + folder.path_join(player_name + ".txt"), "--folder=" + folder]
	arguments.append_array(options)
	return OS.create_process(OS.get_executable_path(), arguments)


func _read(folder: String, player_name: String) -> Dictionary:
	var out: Dictionary = {"timing": "", "lines": [], "hashes": {}, "result": {}}
	for line: String in FileAccess.get_file_as_string(folder.path_join(player_name + ".txt")).split("\n", false):
		if line.begins_with("T "):
			out["timing"] = line.substr(2)
		elif line.begins_with("L "):
			out["lines"].append(line.substr(2))
		elif line.begins_with("H "):
			out["hashes"][line.get_slice(" ", 1)] = line.get_slice(" ", 2)
		elif line.begins_with("R "):
			out["result"] = JSON.parse_string(line.substr(2))
	return out
