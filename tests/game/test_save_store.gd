extends TestCase
## SaveStore (task 20): world folders, atomic writes with one backup, listing and
## deleting, on a temporary folder under user://.

var _root: String = ""
var _store: SaveStore


func before_each() -> void:
	_root = "user://_test_saves/store_%d" % Time.get_ticks_usec()
	_store = SaveStore.new(_root)


func after_each() -> void:
	remove_tree(_root)
	DirAccess.remove_absolute(_root.get_base_dir()) # only when empty


static func remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for dir_name: String in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(dir_name))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


static func _read_file(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	return "" if file == null else file.get_as_text()


func _save_text(world_name: String, day: int, saved_unix: int) -> String:
	var state: GameState = GameState.new()
	state.world = WorldState.new(day * 100)
	state.clock.day = day
	state.tick = day * 1000
	var info: SaveInfo = SaveInfo.new()
	info.world_name = world_name
	info.saved_unix = saved_unix
	return SaveFormat.encode(state, info)


func test_slugify() -> void:
	assert_eq(SaveStore.slugify("My World"), "my-world")
	assert_eq(SaveStore.slugify("  Hello,   World!! 2 "), "hello-world-2")
	assert_eq(SaveStore.slugify("Ünïcode ☃"), "n-code", "non-ASCII letters become separators")
	assert_eq(SaveStore.slugify("!!!"), SaveStore.FALLBACK_SLUG)
	assert_eq(SaveStore.slugify(""), SaveStore.FALLBACK_SLUG)
	assert_eq(SaveStore.slugify("x".repeat(50)).length(), SaveStore.MAX_SLUG_LENGTH)
	assert_true(SaveStore.is_valid_slug("my-world-2"))
	for bad: String in ["", "..", "a/b", "My World", "-x", "x-", "a\\b"]:
		assert_false(SaveStore.is_valid_slug(bad), "invalid: %s" % bad)


func test_unique_slug_skips_used_folders() -> void:
	assert_eq(_store.unique_slug("Island"), "island")
	assert_eq(_store.write("island", "{}"), "")
	assert_eq(_store.unique_slug("Island"), "island-2")
	assert_eq(_store.write("island-2", "{}"), "")
	assert_eq(_store.unique_slug("ISLAND!"), "island-3")
	var long_name: String = "y".repeat(40)
	_store.write(SaveStore.slugify(long_name), "{}")
	var second: String = _store.unique_slug(long_name)
	assert_true(second.ends_with("-2") and second.length() <= SaveStore.MAX_SLUG_LENGTH, second)


func test_write_read_and_backup() -> void:
	assert_false(_store.exists("w"))
	assert_eq(_store.write("w", "first"), "")
	var dir: String = _store.world_dir("w")
	assert_eq(_read_file(dir.path_join(SaveStore.SAVE_FILE)), "first")
	assert_false(FileAccess.file_exists(dir.path_join(SaveStore.BACKUP_FILE)), "no backup after the first save")
	assert_eq(_store.write("w", "second"), "")
	assert_eq(_store.write("w", "third"), "")
	assert_eq(_store.read("w"), "third")
	assert_eq(_store.last_error, "")
	assert_eq(_read_file(dir.path_join(SaveStore.BACKUP_FILE)), "second", "one backup: the previous save")
	assert_false(FileAccess.file_exists(dir.path_join(SaveStore.TEMP_FILE)), "no temp file left")
	assert_eq(DirAccess.get_files_at(dir).size(), 2, "save and backup only")
	# A crash between the renames leaves only the backup: it is read instead.
	DirAccess.remove_absolute(dir.path_join(SaveStore.SAVE_FILE))
	assert_true(_store.exists("w"))
	assert_eq(_store.read("w"), "second")


func test_read_missing_world() -> void:
	assert_eq(_store.read("nope"), "")
	assert_true(_store.last_error.contains("not found"), _store.last_error)
	assert_eq(_store.read(".."), "")
	assert_false(_store.last_error.is_empty())
	assert_false(_store.write("../escape", "x").is_empty(), "invalid slug refused")


func test_list_worlds() -> void:
	assert_eq(_store.list_worlds(), [] as Array[Dictionary], "no folder yet: no worlds")
	_store.write("old", _save_text("Old World", 3, 1000))
	_store.write("new", _save_text("New World", 9, 2000))
	_store.write("broken", "{not json")
	DirAccess.make_dir_recursive_absolute(_store.world_dir("empty"))
	var worlds: Array[Dictionary] = _store.list_worlds()
	var slugs: Array = []
	for w: Dictionary in worlds:
		slugs.append(w["slug"])
	assert_eq(slugs, ["new", "old", "broken"], "newest first, folders without a save skipped")
	assert_eq([worlds[0]["world_name"], worlds[0]["seed"], worlds[0]["day"], worlds[0]["played_ticks"],
			worlds[0]["saved"], worlds[0]["error"]], ["New World", 900, 9, 9000, 2000, ""])
	assert_true(str(worlds[2]["error"]).contains("corrupt"), "a broken save is listed with the reason")


func test_delete_world() -> void:
	_store.write("doomed", "a")
	_store.write("doomed", "b")
	_store.write("kept", "c")
	assert_false(_store.delete_world(".."), "invalid slug")
	assert_false(_store.delete_world("missing"))
	assert_true(_store.delete_world("doomed"))
	assert_false(DirAccess.dir_exists_absolute(_store.world_dir("doomed")), "folder gone")
	assert_false(_store.exists("doomed"))
	assert_eq(_store.read("kept"), "c", "other worlds untouched")
