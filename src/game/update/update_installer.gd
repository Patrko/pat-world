class_name UpdateInstaller
extends RefCounted
## Puts a downloaded and checked new game in the place of the running one (SPEC 11.2), and
## tidies up at the next start. For the exe "PatWorld.exe" (or whatever the player named it):
##
##   PatWorld.exe.new     being downloaded
##   PatWorld-update.exe  the finished, checked new game, for the moment of the swap
##   PatWorld.exe.old     the game that was running, until the next start deletes it
##
## Windows lets a running exe be renamed, not overwritten, so the swap is:
##   1. .new -> -update.exe    the old game is still in place
##   2. PatWorld.exe -> .old   from here to 3 the name is free
##   3. -update.exe -> PatWorld.exe
##   4. start it, and quit
## A crash or a power cut leaves something to double-click after every step: up to 1 the old
## game, between 2 and 3 "PatWorld-update.exe" (a complete game, which takes the right name
## by itself when it starts: heal()), after 3 the new game. When 3 or 4 fails, everything is
## put back and the old game goes on.
##
## Godot reads the game's data from the path the exe had at its start, so after step 2 the
## running game must not load anything any more: 2 to 4 happen in one call of step(), and the
## caller quits right after STARTED.
##
## While a game runs it keeps its own exe open (hold_exe()), which stops another copy of the
## game from renaming the exe under it: step 2 fails there with IN_USE.

## Something is still using a file: call step() again in a moment.
const AGAIN: StringName = &"again"
## The new game is running: quit now, without loading anything.
const STARTED: StringName = &"started"
## The old game is back in place:
const START_FAILED: StringName = &"start_failed"
const SWAP_FAILED: StringName = &"swap_failed"
## The old game could not be put back. The new one has the right name, or only its
## "-update" name: say so (UpdateTexts) and quit.
const RESTART_BY_HAND: StringName = &"restart_by_hand"
const RESTART_STAGED: StringName = &"restart_staged"

const NEW_ENDING: String = ".new"
const OLD_ENDING: String = ".old"
const STAGED_ENDING: String = "-update.exe"
const EXE_ENDING: String = ".exe"
## Tries and pause for a rename inside the swap (a virus scanner may hold a new file).
const SWAP_TRIES: int = 20
const SWAP_PAUSE_MSEC: int = 50

var exe_path: String = ""
var files: UpdateFiles = null

static var _held: FileAccess = null


func _init(p_exe_path: String, p_files: UpdateFiles = null) -> void:
	exe_path = p_exe_path
	files = p_files if p_files != null else UpdateFiles.new()


func new_path() -> String:
	return exe_path + NEW_ENDING


func old_path() -> String:
	return exe_path + OLD_ENDING


func staged_path() -> String:
	return exe_path.left(exe_path.length() - EXE_ENDING.length()) + STAGED_ENDING


## Keeps the exe at `path` open for as long as the game runs (class comment).
static func hold_exe(path: String) -> void:
	_held = FileAccess.open(path, FileAccess.READ)


static func release_exe() -> void:
	_held = null


## One try at the whole swap: AGAIN, STARTED, or why it failed (class comment). Until the
## last try every file it could not move is left as it was.
func step() -> StringName:
	if not files.remove(old_path()):
		return AGAIN
	if files.exists(new_path()):
		if not files.remove(staged_path()) or not files.move(new_path(), staged_path()):
			return AGAIN
	if not files.exists(staged_path()):
		return SWAP_FAILED
	if not files.move(exe_path, old_path()):
		return AGAIN
	if not _move_soon(staged_path(), exe_path):
		if not _move_soon(old_path(), exe_path):
			return RESTART_STAGED
		files.remove(staged_path())
		return SWAP_FAILED
	if files.start(exe_path):
		return STARTED
	return _undo_after_start()


## Gives up before the swap: the new game goes, the old one was never touched.
func abandon() -> void:
	files.remove(new_path())
	files.remove(staged_path())


## Tidies up after an update or a crash: true when nothing is left. The old game may still
## be closing, so call it again for a while. `staged_too`: an update of this exe was started
## (UpdateStore.pending_for()), so a "-update" exe is its leftover and not somebody's file.
func clean_up(staged_too: bool) -> bool:
	var old_gone: bool = files.remove(old_path())
	var new_gone: bool = files.remove(new_path())
	var staged_gone: bool = not staged_too or files.remove(staged_path())
	return old_gone and new_gone and staged_gone


## For a start as "PatWorld-update.exe" after a crash in the middle of the swap: takes the
## free name "PatWorld.exe" and starts again under it. True = started: quit now, without
## loading anything. Does nothing for any other exe.
func heal() -> bool:
	if not needs_heal():
		return false
	var target: String = _healed_path()
	if not files.move(exe_path, target):
		return false
	if files.start(target):
		return true
	return not _move_soon(target, exe_path)


## True when heal() has something to do.
func needs_heal() -> bool:
	return exe_path.ends_with(STAGED_ENDING) and not files.exists(_healed_path()) \
			and files.exists(_healed_path() + OLD_ENDING)


func _healed_path() -> String:
	return exe_path.left(exe_path.length() - STAGED_ENDING.length()) + EXE_ENDING


func _undo_after_start() -> StringName:
	if not _move_soon(exe_path, staged_path()):
		return RESTART_BY_HAND
	if _move_soon(old_path(), exe_path):
		files.remove(staged_path())
		return START_FAILED
	return RESTART_BY_HAND if _move_soon(staged_path(), exe_path) else RESTART_STAGED


func _move_soon(from: String, to: String) -> bool:
	for i: int in SWAP_TRIES:
		if files.move(from, to):
			return true
		files.wait(SWAP_PAUSE_MSEC)
	return false
