class_name TunnelProcess
extends RefCounted
## The way in from the internet for an open world (SPEC 11.1): runs Cloudflare's cloudflared
## (TunnelProgram) while the world is open. It connects out to the relay, gets a public
## name ("words-like-these.trycloudflare.com": the friend code is the words) and passes what comes
## there on to SocketLink on 127.0.0.1. No account, no settings of the player's.
##
## The work is done on a thread (unpacking, checking, starting, reading the program's output all the
## time so it never has to wait); poll() on the main thread takes over what is new.
##
## The code is shown (READY) only when it works: when a connection through the relay arrives at
## this game (SocketClientWire). Since December 2026 the relay often needs minutes to make a new
## name known (measured here: 107 s and more; Cloudflare issue 1835: up to 22 minutes at busy hours). Starting
## anew only begins the wait again, so the tunnel is kept for as long as MAX_WAIT_SECONDS.
##
## When the program ends, it is started again after a pause that gets longer (PAUSES). While READY
## the way is tried again now and then; when it is gone for good (the relay drops tunnels of
## computers that slept) a new one is made too. The code is a different one then: `changed`.
##
## The output of the program holds the code and addresses of this computer: it is never logged.

enum State { STOPPED, MAKING, READY, FAILED }

## `problem`, besides TunnelProgram's: no way out to the internet, the relay wants no more new
## worlds for now, anything else.
const OFFLINE: StringName = &"offline"
const BUSY: StringName = &"busy"
const FAILED: StringName = &"failed"

const PAUSES: Array[float] = [2.0, 5.0, 15.0, 30.0, 60.0]
## Seconds between two looks whether the code works yet, whether it still works, and whether it does after
## all when it did not; so many failures in a row make a new one.
const CHECK_SECONDS: float = 4.0
const RECHECK_SECONDS: float = 60.0
const DOUBT_SECONDS: float = 10.0
const MAX_DOUBTS: int = 4
const MAX_WAIT_SECONDS: float = 1800.0
## Variables of cloudflared that would change what it does or write its output somewhere.
const FOREIGN_SETTINGS: Array[String] = ["TUNNEL_NAME", "TUNNEL_HOSTNAME", "TUNNEL_URL", "TUNNEL_TOKEN", "TUNNEL_TOKEN_FILE",
		"TUNNEL_ID", "TUNNEL_CRED_FILE", "TUNNEL_CRED_CONTENTS", "TUNNEL_ORIGIN_CERT", "TUNNEL_LOGFILE", "TUNNEL_LOGDIRECTORY",
		"TUNNEL_LOGLEVEL", "TUNNEL_LOG_OUTPUT", "TUNNEL_MANAGEMENT_OUTPUT", "TUNNEL_TRACE_OUTPUT", "TUNNEL_TRANSPORT_LOGLEVEL",
		"TUNNEL_PROTO_LOGLEVEL", "TUNNEL_PIDFILE", "TUNNEL_METRICS", "TUNNEL_EDGE", "TUNNEL_HELLO_WORLD",
		"TUNNEL_UNIX_SOCKET", "TUNNEL_SOCKS", "TUNNEL_LB_POOL", "TUNNEL_HTTP_HOST_HEADER", "TUNNEL_TRANSPORT_PROTOCOL",
		"TUNNEL_FORCE_PROVISIONING_DNS", "TUNNEL_CACERT", "TUNNEL_REGION", "TUNNEL_SERVICE_URL"]

## `state`, `code` or `problem` is a new one.
signal changed

var state: State = State.STOPPED
## The friend code while READY, else "".
var code: String = ""
## Why there is none while FAILED.
var problem: StringName = &""
var program: TunnelProgram = TunnelProgram.new()
## Asks whether the world `host_name` answers; tests stay on this computer.
var checker: Callable = func(host_name: String) -> SocketClientWire: return SocketClientWire.new(host_name)
## Friends are here through this code: it stays, also when it does not seem to work for new ones.
var in_use: bool = false
## (port: int) -> PackedStringArray: what the program is started with (tests run something else).
var arguments: Callable = _arguments
## For measurements: ms from the start until there was a name, a tunnel, a code that works.
var timing: Array[int] = [0, 0, 0]

var _port: int = 0
var _thread: Thread = null
var _guard: TunnelGuard = TunnelGuard.new()
## Everything below is shared with the thread.
var _mutex: Mutex = Mutex.new()
var _quit: bool = false
## Go on now: end the program that runs, or the pause.
var _again: bool = false
var _pid: int = 0
var _name: String = ""
var _registered: bool = false
var _failure: StringName = &""
## Main thread only.
var _making_since: int = 0
var _check: SocketClientWire = null
var _next_check: int = 0
var _doubts: int = 0


func _notification(what: int) -> void:
	# The thread works on this object.
	if what == NOTIFICATION_PREDELETE and _thread != null:
		_ask_to_quit()
		_thread.wait_to_finish()


## Starts making a code for the listener on 127.0.0.1:`port`.
func start(port: int) -> void:
	if _thread != null:
		return
	_port = port
	_making_since = Time.get_ticks_msec()
	_guard.folder = program.folder
	if not program.is_available():
		_set_state(State.FAILED, "", TunnelProgram.MISSING)
		return
	_set_state(State.MAKING)
	_thread = Thread.new()
	_thread.start(_work)


## Seconds since the code is being made.
func seconds() -> float:
	return float(Time.get_ticks_msec() - _making_since) / 1000.0


## Takes over what the thread found out; call it every frame.
func poll() -> void:
	if _thread == null or state == State.STOPPED:
		return
	_mutex.lock()
	var name: String = _name
	var registered: bool = _registered
	var failure: StringName = _failure
	_mutex.unlock()
	var now: int = Time.get_ticks_msec()
	if not failure.is_empty() or name.is_empty() or not registered:
		_check = null
		_next_check = 0
		_doubts = 0
	if not failure.is_empty():
		_set_state(State.FAILED, "", failure)
	elif name.is_empty() or not registered:
		if state != State.MAKING:
			_making_since = now
		_set_state(State.MAKING)
	elif _check != null:
		_poll_check(now, name)
	elif now >= _next_check:
		_check = checker.call(FriendCode.host_name(name))


## Tries again at once, for a player who does not want to wait for the pause.
func retry() -> void:
	if state != State.FAILED:
		return
	_making_since = Time.get_ticks_msec()
	if _thread == null:
		start(_port)
	else:
		_restart()
		_set_state(State.MAKING)


## Ends the program; is_stopped() says when it is done.
func stop() -> void:
	_ask_to_quit()
	_check = null
	_set_state(State.STOPPED)


## True when nothing runs any more (or never did).
func is_stopped() -> bool:
	if _thread != null and not _thread.is_alive():
		_thread.wait_to_finish()
		_thread = null
	return _thread == null


func stop_and_wait() -> void:
	stop()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null


func _ask_to_quit() -> void:
	_mutex.lock()
	_quit = true
	if _pid > 0:
		OS.kill(_pid)
	_mutex.unlock()


func _set_state(new_state: State, new_code: String = "", new_problem: StringName = &"") -> void:
	if state == new_state and code == new_code and problem == new_problem:
		return
	state = new_state
	code = new_code
	problem = new_problem
	changed.emit()


## Lets the thread begin again with a new tunnel.
func _restart() -> void:
	_mutex.lock()
	_again = true
	_name = ""
	_registered = false
	_failure = &""
	_mutex.unlock()


## A look whether the code works is under way.
func _poll_check(now: int, name: String) -> void:
	_check.poll()
	if _check.state == SocketWire.State.CONNECTING:
		return
	var works: bool = _check.state == SocketWire.State.OPEN
	var offline: bool = _check.failure == SocketClientWire.Failure.NO_INTERNET
	_check.drop()
	_check = null
	if works:
		_doubts = 0
		_next_check = now + int(RECHECK_SECONDS * 1000.0)
		if state != State.READY or code != name:
			timing[2] = now - _making_since
			_set_state(State.READY, name)
	elif state == State.READY:
		_next_check = now + int(DOUBT_SECONDS * 1000.0)
		# Without internet the program connects again by itself, with the same name.
		_doubts += 0 if offline or in_use else 1
		if _doubts >= MAX_DOUBTS:
			_doubts = 0
			_restart()
	else:
		_next_check = now + int(CHECK_SECONDS * 1000.0)
		if seconds() > MAX_WAIT_SECONDS:
			_making_since = now
			_restart()


# --- the thread ------------------------------------------------------------------------

func _work() -> void:
	_guard.clean_up()
	var failures: int = 0
	while not _has_to_quit():
		var started: int = Time.get_ticks_msec()
		var trouble: StringName = program.prepare()
		if trouble.is_empty():
			trouble = _run()
		if _take_again() or _has_to_quit():
			failures = 0
			continue
		# One that worked for a while is not a series of failures.
		failures = 1 if Time.get_ticks_msec() - started > 120000 else failures + 1
		_mutex.lock()
		_failure = trouble
		_name = ""
		_registered = false
		_mutex.unlock()
		var hopeless: bool = trouble == TunnelProgram.MISSING or trouble == TunnelProgram.DAMAGED or trouble == TunnelProgram.BLOCKED
		var pause: float = INF if hopeless else PAUSES[mini(failures, PAUSES.size()) - 1]
		var paused: int = Time.get_ticks_msec()
		while not _has_to_quit() and float(Time.get_ticks_msec() - paused) / 1000.0 < pause:
			if _take_again():
				failures = 0
				break
			OS.delay_msec(20)
		_mutex.lock()
		_failure = &""
		_mutex.unlock()


func _has_to_quit() -> bool:
	_mutex.lock()
	var quit: bool = _quit
	_mutex.unlock()
	return quit


func _take_again() -> bool:
	_mutex.lock()
	var again: bool = _again
	_again = false
	_mutex.unlock()
	return again


func _arguments(port: int) -> PackedStringArray:
	return PackedStringArray(["tunnel", "--config", program.config_path(), "--no-autoupdate", "--loglevel", "info",
			"--metrics", "127.0.0.1:0", "--url", "http://127.0.0.1:%d" % port])


## Runs the program until it ends or has to; why it ended.
func _run() -> StringName:
	for setting: String in FOREIGN_SETTINGS:
		if OS.has_environment(setting):
			OS.unset_environment(setting)
	var from: int = int(Time.get_unix_time_from_system() * 1000.0)
	var started_at: int = Time.get_ticks_msec()
	var process: Dictionary = OS.execute_with_pipe(program.path(), arguments.call(_port), false)
	if process.is_empty():
		return TunnelProgram.BLOCKED
	var pid: int = process["pid"]
	_mutex.lock()
	_pid = pid
	_mutex.unlock()
	_guard.watch(pid, program.path(), from, int(Time.get_unix_time_from_system() * 1000.0))
	var trouble: StringName = FAILED
	var pipes: Array[FileAccess] = [process["stdio"], process["stderr"]]
	var rests: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
	while true:
		var alive: bool = OS.is_process_running(pid)
		var got: bool = false
		for i: int in pipes.size():
			var bytes: PackedByteArray = pipes[i].get_buffer(8192)
			got = got or not bytes.is_empty()
			rests[i].append_array(bytes)
			for line: String in take_lines(rests[i]):
				var found: StringName = _on_line(line, started_at)
				trouble = trouble if found.is_empty() else found
		if not alive and not got:
			break
		_mutex.lock()
		var end: bool = _quit or _again
		_mutex.unlock()
		if end and alive:
			OS.kill(pid)
			break
		if not got:
			OS.delay_msec(20)
	_mutex.lock()
	_pid = 0
	_mutex.unlock()
	_guard.release()
	for pipe: FileAccess in pipes:
		pipe.close()
	return trouble


## One line of the program's output; the problem it tells about, &"" for none.
func _on_line(line: String, started_at: int) -> StringName:
	var name: String = name_in(line)
	if not name.is_empty() or line.contains("Registered tunnel connection"):
		_mutex.lock()
		if not name.is_empty() and _name.is_empty() and not _again:
			_name = name
			timing[0] = Time.get_ticks_msec() - started_at
		elif name.is_empty() and not _registered and not _name.is_empty():
			_registered = true
			timing[1] = Time.get_ticks_msec() - started_at
		_mutex.unlock()
	return problem_in(line)


# --- reading the output ----------------------------------------------------------------

## Takes the complete lines out of `buffer`; what is no line yet stays (a very long one is cut).
static func take_lines(buffer: PackedByteArray) -> PackedStringArray:
	var last: int = buffer.rfind(10)
	if last < 0 and buffer.size() < 16384:
		return PackedStringArray()
	var whole: PackedByteArray = buffer.slice(0, last + 1 if last >= 0 else buffer.size())
	var rest: PackedByteArray = buffer.slice(whole.size())
	buffer.clear()
	buffer.append_array(rest)
	for i: int in whole.size():
		# Everything that counts is ASCII; Godot logs what it cannot decode.
		if whole[i] >= 0x7f or whole[i] == 0:
			whole[i] = 0x3f
	return whole.get_string_from_ascii().split("\n", false)


## The words of the public name in `line`, "" for none.
static func name_in(line: String) -> String:
	# Errors name the relay's own address: "https://api.trycloudflare.com/tunnel".
	for found: RegExMatch in RegEx.create_from_string("https://([a-z0-9-]+)\\.trycloudflare\\.com(?![a-z0-9.-])").search_all(line):
		if FriendCode.is_code(found.get_string(1)):
			return found.get_string(1)
	return ""


## Why no tunnel could be asked for, as far as `line` tells; else &"".
static func problem_in(line: String) -> StringName:
	var text: String = line.to_lower()
	if not text.contains("quick tunnel"):
		return &""
	if text.contains("429") or text.contains("too many requests") or text.contains("rate limit"):
		return BUSY
	for sign: String in ["dial tcp", "no such host", "i/o timeout", "connectex", "deadline exceeded", "tls", "certificate"]:
		if text.contains(sign):
			return OFFLINE
	return FAILED if text.contains("failed") else &""
