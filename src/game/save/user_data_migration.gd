class_name UserDataMigration
extends RefCounted
## One-time copy of the player's data from the working-title user folder (task 23d,
## rename to Pat World). Godot keeps user:// in a folder named after the project
## (application/config/name), so the rename from "Survival RPG (working title)" gives
## a new, empty user:// with the old folder next to it. run_at_startup() (first thing
## in the GameSettings autoload, before the settings or any world are read): when the
## new folder has no world (worlds/<slug>/ with save.json or save.json.bak) and no
## settings.cfg, and the legacy folder exists, its worlds/ tree and settings.cfg are
## copied in. Copied, never moved: the legacy folder is never changed or deleted, and a
## file already in the new folder is never overwritten. Logs one line when it copied
## something. Static and pure over the paths passed in (tests use temporary folders).

const LEGACY_FOLDER_NAME: String = "Survival RPG (working title)"
const WORLDS_DIR: String = "worlds"
const SETTINGS_FILE: String = "settings.cfg"


## The legacy user folder: LEGACY_FOLDER_NAME next to the user folder `user_dir` (an
## absolute path such as OS.get_user_data_dir()).
static func legacy_dir(user_dir: String) -> String:
	return user_dir.simplify_path().get_base_dir().path_join(LEGACY_FOLDER_NAME)


## True when `source` (the legacy folder) exists, is not `dest`, and `dest` has neither
## a world nor settings.cfg.
static func needs_migration(source: String, dest: String) -> bool:
	if source.simplify_path() == dest.simplify_path() or not DirAccess.dir_exists_absolute(source):
		return false
	return not has_world(dest.path_join(WORLDS_DIR)) and not FileAccess.file_exists(dest.path_join(SETTINGS_FILE))


## True when `worlds_dir` holds a world folder (a save or its backup inside).
static func has_world(worlds_dir: String) -> bool:
	if not DirAccess.dir_exists_absolute(worlds_dir):
		return false
	for slug: String in DirAccess.get_directories_at(worlds_dir):
		var dir: String = worlds_dir.path_join(slug)
		if FileAccess.file_exists(dir.path_join(SaveStore.SAVE_FILE)) \
				or FileAccess.file_exists(dir.path_join(SaveStore.BACKUP_FILE)):
			return true
	return false


## Copies `source`/worlds (the whole tree) and `source`/settings.cfg into `dest`,
## skipping every file `dest` already has; never touches `source`. Returns the copied
## files' paths relative to `dest`, in copy order.
static func migrate(source: String, dest: String) -> Array[String]:
	var copied: Array[String] = []
	var worlds: String = source.path_join(WORLDS_DIR)
	if DirAccess.dir_exists_absolute(worlds):
		_copy_tree(worlds, dest.path_join(WORLDS_DIR), WORLDS_DIR, copied)
	_copy_file(source.path_join(SETTINGS_FILE), dest.path_join(SETTINGS_FILE), SETTINGS_FILE, copied)
	return copied


## The startup run over the real folders (class comment); returns what it copied.
static func run_at_startup() -> Array[String]:
	var dest: String = OS.get_user_data_dir()
	var source: String = legacy_dir(dest)
	if not needs_migration(source, dest):
		return []
	var copied: Array[String] = migrate(source, dest)
	if not copied.is_empty():
		print("UserDataMigration: copied %d files (worlds, settings) from \"%s\" (left in place)"
				% [copied.size(), source])
	return copied


static func _copy_tree(from: String, to: String, relative: String, copied: Array[String]) -> void:
	if DirAccess.make_dir_recursive_absolute(to) != OK:
		push_warning("UserDataMigration: cannot create %s" % to)
		return
	for file_name: String in DirAccess.get_files_at(from):
		_copy_file(from.path_join(file_name), to.path_join(file_name), relative.path_join(file_name), copied)
	for dir_name: String in DirAccess.get_directories_at(from):
		_copy_tree(from.path_join(dir_name), to.path_join(dir_name), relative.path_join(dir_name), copied)


static func _copy_file(from: String, to: String, relative: String, copied: Array[String]) -> void:
	if not FileAccess.file_exists(from) or FileAccess.file_exists(to):
		return
	var err: Error = DirAccess.copy_absolute(from, to)
	if err == OK:
		copied.append(relative)
	else:
		push_warning("UserDataMigration: cannot copy %s (%s)" % [from, error_string(err)])
