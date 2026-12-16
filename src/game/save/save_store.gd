class_name SaveStore
extends RefCounted
## World save files on disk (SPEC 4.12: one save slot per world). File IO only; the
## format is SaveFormat's (core). Layout: `<root>/<slug>/save.json`, `root` =
## user://worlds by default (tests pass a temporary folder).
##
## write() is atomic: the text goes to save.json.tmp first; then the previous
## save.json becomes save.json.bak (one backup kept) and the temp file is renamed to
## save.json. read() falls back to the backup when save.json is missing (a crash
## between the two renames). Errors are returned as reasons, never raised.

const DEFAULT_ROOT: String = "user://worlds"
const SAVE_FILE: String = "save.json"
const TEMP_FILE: String = "save.json.tmp"
const BACKUP_FILE: String = "save.json.bak"
const MAX_SLUG_LENGTH: int = 32
const FALLBACK_SLUG: String = "world"

var root: String = DEFAULT_ROOT
## Reason of the last failed read() ("" after a successful one).
var last_error: String = ""


func _init(p_root: String = DEFAULT_ROOT) -> void:
	root = p_root


## Folder name for a world name: lowercase ASCII letters and digits, runs of anything
## else become one "-", trimmed, at most MAX_SLUG_LENGTH characters; FALLBACK_SLUG when
## nothing is left.
static func slugify(world_name: String) -> String:
	var out: String = ""
	for c: String in world_name.to_lower():
		var code: int = c.unicode_at(0)
		var keep: bool = (code >= 0x61 and code <= 0x7a) or (code >= 0x30 and code <= 0x39)
		if keep:
			out += c
		elif not out.is_empty() and not out.ends_with("-"):
			out += "-"
	out = out.left(MAX_SLUG_LENGTH).trim_suffix("-")
	return FALLBACK_SLUG if out.is_empty() else out


## True when `slug` is a folder name slugify() could produce (also guards delete_world
## against paths like "..").
static func is_valid_slug(slug: String) -> bool:
	return not slug.is_empty() and slugify(slug) == slug


func world_dir(slug: String) -> String:
	return root.path_join(slug)


## True when the world `slug` has a save (or its backup).
func exists(slug: String) -> bool:
	if not is_valid_slug(slug):
		return false
	var dir: String = world_dir(slug)
	return FileAccess.file_exists(dir.path_join(SAVE_FILE)) or FileAccess.file_exists(dir.path_join(BACKUP_FILE))


## A slug for `world_name` that no world folder uses yet: slugify(), then "-2", "-3"...
func unique_slug(world_name: String) -> String:
	var base: String = slugify(world_name)
	var slug: String = base
	var n: int = 2
	while DirAccess.dir_exists_absolute(world_dir(slug)):
		var suffix: String = "-%d" % n
		slug = base.left(MAX_SLUG_LENGTH - suffix.length()).trim_suffix("-") + suffix
		n += 1
	return slug


## Writes `text` as the save of world `slug` (atomically, see the class comment).
## Returns "" on success, else the reason.
func write(slug: String, text: String) -> String:
	if not is_valid_slug(slug):
		return "invalid world folder name \"%s\"" % slug
	var dir_path: String = world_dir(slug)
	var made: Error = DirAccess.make_dir_recursive_absolute(dir_path)
	if made != OK:
		return "cannot create the world folder (%s)" % error_string(made)
	var temp_path: String = dir_path.path_join(TEMP_FILE)
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return "cannot write the save file (%s)" % error_string(FileAccess.get_open_error())
	var stored: bool = file.store_string(text)
	var write_error: Error = file.get_error()
	file.close()
	if not stored or write_error != OK:
		DirAccess.remove_absolute(temp_path)
		return "cannot write the save file (%s)" % error_string(write_error if write_error != OK else ERR_FILE_CANT_WRITE)
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return "cannot open the world folder (%s)" % error_string(DirAccess.get_open_error())
	if dir.file_exists(SAVE_FILE):
		if dir.file_exists(BACKUP_FILE):
			var removed: Error = dir.remove(BACKUP_FILE)
			if removed != OK:
				return "cannot replace the backup save (%s)" % error_string(removed)
		var backed_up: Error = dir.rename(SAVE_FILE, BACKUP_FILE)
		if backed_up != OK:
			return "cannot keep the backup save (%s)" % error_string(backed_up)
	var renamed: Error = dir.rename(TEMP_FILE, SAVE_FILE)
	if renamed != OK:
		return "cannot finish the save (%s)" % error_string(renamed)
	return ""


## Text of world `slug`'s save (the backup when save.json is missing); "" and
## `last_error` set when there is none or it cannot be read.
func read(slug: String) -> String:
	last_error = ""
	if not exists(slug):
		last_error = "world \"%s\" not found" % slug
		return ""
	var dir_path: String = world_dir(slug)
	var path: String = dir_path.path_join(SAVE_FILE)
	if not FileAccess.file_exists(path):
		path = dir_path.path_join(BACKUP_FILE)
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "cannot read the save file (%s)" % error_string(FileAccess.get_open_error())
		return ""
	var text: String = file.get_as_text()
	file.close()
	return text


## Every world with a save, most recently saved first: SaveFormat.summary() plus
## "slug". A save that cannot be read or parsed is listed with its "error".
func list_worlds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(root):
		return out
	for slug: String in DirAccess.get_directories_at(root):
		if not exists(slug):
			continue
		var entry: Dictionary = {}
		var text: String = read(slug)
		if not last_error.is_empty():
			entry = {"error": last_error}
		else:
			var error: Array[String] = []
			var d: Dictionary = SaveFormat.parse(text, error)
			entry = SaveFormat.summary(d) if error.is_empty() else {"error": error[0]}
		entry["slug"] = slug
		out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = SerialUtil.to_int(a.get("saved"), 0)
		var sb: int = SerialUtil.to_int(b.get("saved"), 0)
		return sa > sb or (sa == sb and str(a["slug"]) < str(b["slug"])))
	last_error = ""
	return out


## Deletes world `slug`'s folder and every file in it (the menu asks the player first).
## Returns true when the folder is gone.
func delete_world(slug: String) -> bool:
	if not is_valid_slug(slug):
		return false
	var dir_path: String = world_dir(slug)
	if not DirAccess.dir_exists_absolute(dir_path):
		return false
	for file_name: String in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(file_name))
	DirAccess.remove_absolute(dir_path)
	return not DirAccess.dir_exists_absolute(dir_path)
