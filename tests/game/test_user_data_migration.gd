extends TestCase
## UserDataMigration (task 23d, rename to Pat World): the one-time copy of the legacy
## user folder's worlds and settings into the new user folder. Every test works in a
## temporary folder under user://_test_migration (old = the legacy folder, new = the
## new user folder); the real user folders are never touched.

const TEST_ROOT: String = "user://_test_migration"

var _root: String = ""
var _old: String = ""
var _new: String = ""


func before_each() -> void:
	_root = "%s/run_%d" % [TEST_ROOT, Time.get_ticks_usec()]
	_old = _root.path_join("old")
	_new = _root.path_join("new")
	DirAccess.make_dir_recursive_absolute(_new)


func after_each() -> void:
	_remove_tree(_root)
	DirAccess.remove_absolute(TEST_ROOT) # only when empty


static func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for dir_name: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(dir_name))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


static func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


static func _read(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	return "" if file == null else file.get_as_text()


## A legacy folder like the real one: two worlds, settings, and folders that stay.
func _make_legacy() -> void:
	_write(_old.path_join("worlds/pat-world/save.json"), "pat save")
	_write(_old.path_join("worlds/pat-world/save.json.bak"), "pat backup")
	_write(_old.path_join("worlds/second/save.json"), "second save")
	_write(_old.path_join("settings.cfg"), "[display]\nscale=2\n")
	_write(_old.path_join("logs/godot.log"), "log")
	_write(_old.path_join("shader_cache/x.bin"), "cache")


func test_legacy_folder_sits_next_to_the_user_folder() -> void:
	assert_eq(UserDataMigration.legacy_dir("C:/Users/p/AppData/Roaming/Godot/app_userdata/Pat World"),
			"C:/Users/p/AppData/Roaming/Godot/app_userdata/Survival RPG (working title)")


func test_copies_worlds_and_settings_into_an_empty_folder() -> void:
	_make_legacy()
	assert_true(UserDataMigration.needs_migration(_old, _new), "new folder empty, legacy folder there")
	var copied: Array[String] = UserDataMigration.migrate(_old, _new)
	copied.sort()
	assert_eq(copied, ["settings.cfg", "worlds/pat-world/save.json", "worlds/pat-world/save.json.bak",
			"worlds/second/save.json"] as Array[String])
	assert_eq(_read(_new.path_join("worlds/pat-world/save.json")), "pat save")
	assert_eq(_read(_new.path_join("worlds/pat-world/save.json.bak")), "pat backup")
	assert_eq(_read(_new.path_join("worlds/second/save.json")), "second save")
	assert_eq(_read(_new.path_join("settings.cfg")), "[display]\nscale=2\n")
	assert_false(DirAccess.dir_exists_absolute(_new.path_join("logs")), "only worlds and settings")
	assert_false(DirAccess.dir_exists_absolute(_new.path_join("shader_cache")), "only worlds and settings")
	assert_eq(_read(_old.path_join("worlds/pat-world/save.json")), "pat save", "copied, not moved")
	assert_true(FileAccess.file_exists(_old.path_join("settings.cfg")), "legacy settings left in place")
	assert_true(FileAccess.file_exists(_old.path_join("logs/godot.log")), "legacy folder untouched")
	assert_false(UserDataMigration.needs_migration(_old, _new), "once: the new folder has worlds now")


func test_skips_when_the_new_folder_has_a_world() -> void:
	_make_legacy()
	_write(_new.path_join("worlds/mine/save.json"), "mine")
	assert_false(UserDataMigration.needs_migration(_old, _new))
	_remove_tree(_new.path_join("worlds/mine"))
	_write(_new.path_join("worlds/mine/save.json.bak"), "mine")
	assert_false(UserDataMigration.needs_migration(_old, _new), "a backup alone is a world too")


func test_an_empty_world_folder_is_not_a_world() -> void:
	_make_legacy()
	DirAccess.make_dir_recursive_absolute(_new.path_join("worlds/empty"))
	assert_true(UserDataMigration.needs_migration(_old, _new))


func test_skips_when_the_new_folder_has_settings() -> void:
	_make_legacy()
	_write(_new.path_join("settings.cfg"), "[display]\n")
	assert_false(UserDataMigration.needs_migration(_old, _new))


func test_skips_without_a_legacy_folder_or_onto_itself() -> void:
	assert_false(UserDataMigration.needs_migration(_old, _new), "no legacy folder")
	_make_legacy()
	assert_false(UserDataMigration.needs_migration(_old, _old), "never onto itself")


func test_never_overwrites_what_is_already_there() -> void:
	_make_legacy()
	_write(_new.path_join("worlds/pat-world/save.json"), "newer save")
	var copied: Array[String] = UserDataMigration.migrate(_old, _new)
	assert_false(copied.has("worlds/pat-world/save.json"))
	assert_eq(_read(_new.path_join("worlds/pat-world/save.json")), "newer save", "kept")
	assert_eq(_read(_new.path_join("worlds/pat-world/save.json.bak")), "pat backup", "the rest copied")
	assert_eq(UserDataMigration.migrate(_old, _new).size(), 0, "a second run copies nothing")


func test_legacy_folder_without_worlds_copies_only_settings() -> void:
	_write(_old.path_join("settings.cfg"), "[audio]\n")
	assert_true(UserDataMigration.needs_migration(_old, _new))
	assert_eq(UserDataMigration.migrate(_old, _new), ["settings.cfg"] as Array[String])
	assert_false(DirAccess.dir_exists_absolute(_new.path_join("worlds")))
