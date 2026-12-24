class_name TunnelGuard
extends RefCounted
## Makes sure the tunnel program never outlives the game (Windows). Quitting the normal way ends it
## (TunnelProcess); this is for a game that crashes or is killed, where no code of the game
## runs any more and Windows lets child processes live on.
##
## At once: watch() starts Windows' own `findstr`, which waits for the end of what the game writes
## to it, and `taskkill` after it. The game never writes anything. When it is gone, however that
## happened, Windows closes its end, findstr ends, and taskkill ends the tunnel, a fraction of a second
## later. taskkill asks for the number of the process and for its name, which only the game's
## copy has (TunnelProgram.FILE_PREFIX). A job object would do the same, but needs native code.
##
## At the next start: watch() also leaves a note with the process numbers and the time. When a
## note is still there without its game, clean_up() ends the process, but only one with that
## number, that program name and that starting time: Windows gives numbers out again.

const NOTES: String = "running"
## How far the clock of the note and Windows' starting time may be apart (ms).
const TIME_SLACK_MS: int = 3000

var folder: String = TunnelProgram.FOLDER

var _pipe: FileAccess = null
var _watcher: int = 0
var _note: String = ""


## Guards process `pid` with the program file `program`, started between `from` and `to` (unix ms).
func watch(pid: int, program: String, from: int, to: int) -> void:
	release()
	var notes: String = folder.path_join(NOTES)
	DirAccess.make_dir_recursive_absolute(notes)
	_note = notes.path_join("%d.json" % pid)
	var file: FileAccess = FileAccess.open(_note, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"pid": pid, "program": program, "from": from, "to": to,
				"game": OS.get_process_id()}))
		file.close()
	var tools: String = system_folder()
	var started: Dictionary = OS.execute_with_pipe(tools + "cmd.exe", ["/d", "/s", "/c",
			"%sfindstr.exe x >nul & %staskkill.exe /f /fi \"PID eq %d\" /fi \"IMAGENAME eq %s\" >nul"
			% [tools, tools, pid, program.replace("\\", "/").get_file()]], false)
	if not started.is_empty():
		_pipe = started["stdio"]
		_watcher = started["pid"]


## The process ended the normal way.
func release() -> void:
	# findstr ends, and taskkill finds nothing.
	if _pipe != null:
		_pipe.close()
	_pipe = null
	_watcher = 0
	if not _note.is_empty():
		DirAccess.remove_absolute(_note)
	_note = ""


## Ends what earlier games left running (class comment). Does nothing without old notes; with one
## it takes about a second: for a thread. Returns how many it ended.
func clean_up() -> int:
	var notes: String = folder.path_join(NOTES)
	var found: Array[Dictionary] = []
	for name: String in DirAccess.get_files_at(notes) if DirAccess.dir_exists_absolute(notes) else PackedStringArray():
		var json: JSON = JSON.new()
		var note: Variant = json.data if json.parse(FileAccess.get_file_as_string(notes.path_join(name))) == OK else null
		if note is Dictionary and _is_note(note):
			found.append(note)
			note["file"] = notes.path_join(name)
		else:
			DirAccess.remove_absolute(notes.path_join(name))
	if found.is_empty():
		return 0
	var ids: Array[int] = []
	for note: Dictionary in found:
		ids.append_array([int(note["pid"]), int(note["game"])])
	var processes: Dictionary[int, Array] = running(ids)
	var ended: int = 0
	for note: Dictionary in found:
		# Another game that is still open and has its own world open.
		var game: Array = processes.get(int(note["game"]), [])
		if not game.is_empty() and game[0] <= int(note["to"]) + TIME_SLACK_MS:
			continue
		if is_about(note, processes.get(int(note["pid"]), [])):
			OS.kill(int(note["pid"]))
			ended += 1
		DirAccess.remove_absolute(str(note["file"]))
	return ended


static func _is_note(note: Dictionary) -> bool:
	for key: String in ["pid", "from", "to", "game"]:
		if not note.get(key) is float or note[key] <= 0.0:
			return false
	return note.get("program") is String and not str(note["program"]).is_empty()


## True when `process` ([start in unix ms, program file]) is the one the note is about.
static func is_about(note: Dictionary, process: Array) -> bool:
	return process.size() == 2 and process[0] >= int(note["from"]) - TIME_SLACK_MS \
			and process[0] <= int(note["to"]) + TIME_SLACK_MS \
			and _file_name(str(process[1])) == _file_name(str(note["program"]))


## Only the name: letters outside ASCII in the folder do not survive PowerShell's output.
static func _file_name(path: String) -> String:
	return path.replace("\\", "/").get_file().to_lower()


## Process number -> [start in unix ms, program file] of those in `ids` that run.
static func running(ids: Array[int]) -> Dictionary[int, Array]:
	var out: Dictionary[int, Array] = {}
	var output: Array = []
	var command: String = "Get-Process -Id %s -ErrorAction SilentlyContinue | ForEach-Object { '{0}|{1}|{2}' -f $_.Id," % ",".join(ids) \
			+ " [int64]($_.StartTime.ToUniversalTime() - [datetime]'1970-01-01').TotalMilliseconds, $_.Path }"
	OS.execute(system_folder() + "WindowsPowerShell\\v1.0\\powershell.exe",
			["-NoProfile", "-NonInteractive", "-Command", command], output)
	for line: String in "".join(output).split("\n", false):
		var parts: PackedStringArray = line.strip_edges().split("|")
		if parts.size() == 3 and parts[0].is_valid_int() and parts[1].is_valid_int():
			out[parts[0].to_int()] = [parts[1].to_int(), parts[2]]
	return out


## Windows' own programs by their full path: a file with the same name next to the game is never
## started instead.
static func system_folder() -> String:
	var root: String = OS.get_environment("SystemRoot")
	if root.is_empty() or root.contains(" ") or root.contains("\"") or root.contains("%") or root.contains("&"):
		root = "C:\\Windows"
	return root + "\\System32\\"
