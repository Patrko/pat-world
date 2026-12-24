extends TestCase
## The swap of the exe (SPEC 11.2) on small files in a temporary folder: that it works under
## any name, that it is undone when a step fails, and that a crash after any single step
## leaves a whole game to double-click, which then puts everything right by itself.

const OLD: String = "old game"
const NEW: String = "new game"


## Real files; `fail_at` makes the n-th call of move/start fail, `crash_at` lets nothing
## happen from the n-th change on (the computer went off).
class TestFiles extends UpdateFiles:
	var crash_at: int = -1
	var changes: int = 0
	var refuse: Array[String] = []
	var started: Array[String] = []
	var start_works: bool = true

	func _dead() -> bool:
		return crash_at >= 0 and changes >= crash_at

	func remove(path: String) -> bool:
		if not exists(path):
			return true
		if _dead() or refuse.has("remove " + path.get_file()):
			return false
		changes += 1
		return super.remove(path)

	func move(from: String, to: String) -> bool:
		if _dead() or refuse.has("%s > %s" % [from.get_file(), to.get_file()]):
			return false
		var done: bool = super.move(from, to)
		if done:
			changes += 1
		return done

	func start(path: String) -> bool:
		if _dead() or not start_works or not exists(path):
			return false
		changes += 1
		started.append(path.get_file())
		return true

	func wait(_milliseconds: int) -> void:
		pass


var _dir: String = ""
var _exe: String = ""


func before_each() -> void:
	_dir = OS.get_temp_dir().replace("\\", "/").path_join("pat update t\u00ebst %d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_dir)
	_exe = _dir.path_join("PatWorld.exe")


func after_each() -> void:
	_empty()
	DirAccess.remove_absolute(_dir)


func _empty() -> void:
	for file: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(file))


func _write(file: String, text: String) -> void:
	var out: FileAccess = FileAccess.open(_dir.path_join(file), FileAccess.WRITE)
	out.store_string(text)
	out.close()


## name -> contents of everything in the folder.
func _folder() -> Dictionary:
	var out: Dictionary = {}
	for file: String in DirAccess.get_files_at(_dir):
		out[file] = FileAccess.get_file_as_string(_dir.path_join(file))
	return out


func _ready_to_install(leftovers: bool = false) -> TestFiles:
	_empty()
	_write(_exe.get_file(), OLD)
	_write(_exe.get_file() + ".new", NEW)
	if leftovers:
		_write(_exe.get_file() + ".old", "older game")
		_write(_exe.get_file().get_basename() + "-update.exe", "half")
	return TestFiles.new()


func test_the_swap() -> void:
	for exe_name: String in ["PatWorld.exe", "PatWorld (1).exe", "J\u00f6rg's game.EXE"]:
		_exe = _dir.path_join(exe_name)
		var files: TestFiles = _ready_to_install(exe_name == "PatWorld.exe")
		var installer: UpdateInstaller = UpdateInstaller.new(_exe, files)
		assert_eq(installer.step(), UpdateInstaller.STARTED, exe_name)
		assert_eq(files.started, [exe_name])
		assert_eq(_folder(), {exe_name: NEW, exe_name + ".old": OLD})
		assert_true(installer.clean_up(false))
		assert_eq(_folder(), {exe_name: NEW}, "the next start tidies up")


func test_something_in_use_is_tried_again() -> void:
	for busy: String in ["remove PatWorld.exe.old", "PatWorld.exe.new > PatWorld-update.exe", "PatWorld.exe > PatWorld.exe.old"]:
		var files: TestFiles = _ready_to_install(true)
		files.refuse.append(busy)
		var installer: UpdateInstaller = UpdateInstaller.new(_exe, files)
		assert_eq(installer.step(), UpdateInstaller.AGAIN, busy)
		assert_eq(installer.step(), UpdateInstaller.AGAIN, busy)
		assert_eq(_folder()["PatWorld.exe"], OLD, "the old game stays in place")
		files.refuse.clear()
		assert_eq(installer.step(), UpdateInstaller.STARTED, busy)
		assert_eq(_folder(), {"PatWorld.exe": NEW, "PatWorld.exe.old": OLD}, busy)


func test_giving_up_leaves_only_the_old_game() -> void:
	var files: TestFiles = _ready_to_install()
	files.refuse.append("PatWorld.exe > PatWorld.exe.old")
	var installer: UpdateInstaller = UpdateInstaller.new(_exe, files)
	assert_eq(installer.step(), UpdateInstaller.AGAIN)
	installer.abandon()
	assert_eq(_folder(), {"PatWorld.exe": OLD})


func test_the_second_rename_fails() -> void:
	var files: TestFiles = _ready_to_install()
	files.refuse.append("PatWorld-update.exe > PatWorld.exe")
	assert_eq(UpdateInstaller.new(_exe, files).step(), UpdateInstaller.SWAP_FAILED)
	assert_eq(_folder(), {"PatWorld.exe": OLD}, "put back")
	assert_eq(files.started, [])


func test_the_new_game_does_not_start() -> void:
	var files: TestFiles = _ready_to_install()
	files.start_works = false
	assert_eq(UpdateInstaller.new(_exe, files).step(), UpdateInstaller.START_FAILED)
	assert_eq(_folder(), {"PatWorld.exe": OLD}, "put back")


## Even when putting back fails, there is a whole game, and the player is told its name.
func test_putting_back_fails_too() -> void:
	var files: TestFiles = _ready_to_install()
	files.refuse.assign(["PatWorld-update.exe > PatWorld.exe", "PatWorld.exe.old > PatWorld.exe"])
	assert_eq(UpdateInstaller.new(_exe, files).step(), UpdateInstaller.RESTART_STAGED)
	assert_eq(_folder()["PatWorld-update.exe"], NEW)
	files = _ready_to_install()
	files.start_works = false
	files.refuse.append("PatWorld.exe > PatWorld-update.exe")
	assert_eq(UpdateInstaller.new(_exe, files).step(), UpdateInstaller.RESTART_BY_HAND)
	assert_eq(_folder()["PatWorld.exe"], NEW)
	files = _ready_to_install()
	files.start_works = false
	files.refuse.append("PatWorld.exe.old > PatWorld.exe")
	assert_eq(UpdateInstaller.new(_exe, files).step(), UpdateInstaller.RESTART_BY_HAND)
	assert_eq(_folder()["PatWorld.exe"], NEW)


func test_without_a_download_nothing_happens() -> void:
	_write("PatWorld.exe", OLD)
	assert_eq(UpdateInstaller.new(_exe, TestFiles.new()).step(), UpdateInstaller.SWAP_FAILED)
	assert_eq(_folder(), {"PatWorld.exe": OLD})


## The power goes off after each change in turn, with and without leftovers, also while a
## failed swap is being put back: something ending in .exe is a whole game, and starting it
## ends with one whole game under the right name.
func test_a_crash_at_any_point_leaves_a_game() -> void:
	for leftovers: bool in [false, true]:
		for start_works: bool in [true, false]:
			for crash_at: int in 12:
				var files: TestFiles = _ready_to_install(leftovers)
				files.crash_at = crash_at
				files.start_works = start_works
				UpdateInstaller.new(_exe, files).step()
				_check_recovery("%s leftovers, start %s, crash after %d" % [leftovers, start_works, crash_at])


func _check_recovery(situation: String) -> void:
	var left: Dictionary = _folder()
	var clicked: String = "PatWorld.exe" if left.has("PatWorld.exe") else "PatWorld-update.exe"
	if not assert_true(left.get(clicked) == OLD or left.get(clicked) == NEW, "%s: %s" % [situation, left]):
		return
	# The player starts it: the game on the disk has the code under test.
	var files: TestFiles = TestFiles.new()
	var installer: UpdateInstaller = UpdateInstaller.new(_dir.path_join(clicked), files)
	if clicked == "PatWorld.exe":
		assert_false(installer.heal(), situation)
	else:
		assert_true(installer.heal(), situation)
		assert_eq(files.started, ["PatWorld.exe"], situation)
	assert_true(UpdateInstaller.new(_exe, TestFiles.new()).clean_up(true), situation)
	var after: Dictionary = _folder()
	assert_eq(after.keys(), ["PatWorld.exe"], situation)
	assert_eq(after.get("PatWorld.exe"), left[clicked], situation)


func test_heal_leaves_other_files_alone() -> void:
	# Somebody's own copy, called "-update": no .old, or the game is there.
	_write("PatWorld-update.exe", NEW)
	var staged: UpdateInstaller = UpdateInstaller.new(_dir.path_join("PatWorld-update.exe"), TestFiles.new())
	assert_false(staged.heal())
	_write("PatWorld.exe", OLD)
	_write("PatWorld.exe.old", "older game")
	assert_false(staged.heal())
	assert_eq(_folder().size(), 3)
	assert_true(UpdateInstaller.new(_exe, TestFiles.new()).clean_up(false))
	assert_eq(_folder(), {"PatWorld.exe": OLD, "PatWorld-update.exe": NEW}, "no update was started: not a leftover")


func test_heal_when_the_start_fails() -> void:
	_write("PatWorld-update.exe", NEW)
	_write("PatWorld.exe.old", OLD)
	var files: TestFiles = TestFiles.new()
	files.start_works = false
	assert_false(UpdateInstaller.new(_dir.path_join("PatWorld-update.exe"), files).heal(), "goes on under its name")
	assert_eq(_folder(), {"PatWorld-update.exe": NEW, "PatWorld.exe.old": OLD})


## On Windows an open exe cannot be renamed by another copy of the game (hold_exe()).
func test_a_held_exe_cannot_be_swapped() -> void:
	if OS.get_name() != "Windows":
		return
	_ready_to_install()
	UpdateInstaller.hold_exe(_exe)
	var installer: UpdateInstaller = UpdateInstaller.new(_exe, TestFiles.new())
	assert_eq(installer.step(), UpdateInstaller.AGAIN)
	assert_eq(_folder()["PatWorld.exe"], OLD)
	UpdateInstaller.release_exe()
	assert_eq(installer.step(), UpdateInstaller.STARTED)


func test_real_moves_never_replace_a_file() -> void:
	_write("a", "1")
	_write("b", "2")
	var files: UpdateFiles = UpdateFiles.new()
	assert_false(files.move(_dir.path_join("a"), _dir.path_join("b")))
	assert_false(files.move(_dir.path_join("none"), _dir.path_join("c")))
	assert_eq(_folder(), {"a": "1", "b": "2"})
	assert_true(files.remove(_dir.path_join("none")), "gone is gone")
