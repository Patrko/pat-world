class_name TunnelProgram
extends RefCounted
## The one program the game brings along: Cloudflare's `cloudflared` (Apache-2.0,
## docs/CLOUDFLARED_LICENSE.txt), which gives an open world a public name (TunnelProcess).
## It lies in res://extras/ (docs/BUILD.md; compressed in an exported game). A program cannot
## run from in there, so prepare() puts it into user://bin/.
##
## Only this exact file ever runs: prepare() is called before every start and checks the size and
## the SHA-256 of what is about to run; anything else is replaced, or not run at all.

const VERSION: String = "2026.12.2"
const SIZE: int = 56006800
const SHA256: String = "6957105acaf646bd45a85f651057bde93738a7124dc41d6324f8abfe530a7264"
const SOURCE: String = "res://extras/cloudflared-windows-amd64.exe"
## What an exported game holds instead (addons/extras_export).
const PACKED_SOURCE: String = SOURCE + ".zst"
const LICENSE: String = "res://docs/CLOUDFLARED_LICENSE.txt"
const FOLDER: String = "user://bin"
## Its own name, so it is never taken for a cloudflared that the player runs for something else.
const FILE_PREFIX: String = "patworld-cloudflared-"
const CONFIG: String = "tunnel.yml"

## prepare(): the game came without it; what lies there is not it; it cannot be written, or
## something (an antivirus program) took it away again.
const MISSING: StringName = &"missing"
const DAMAGED: StringName = &"damaged"
const BLOCKED: StringName = &"blocked"

var folder: String = FOLDER
var source: String = SOURCE
var size: int = SIZE
var sha256: String = SHA256


## True when this game can make friend codes at all.
func is_available() -> bool:
	return OS.get_name() == "Windows" and (FileAccess.file_exists(source) or FileAccess.file_exists(source + ".zst"))


## Full path of the program that runs.
func path() -> String:
	return ProjectSettings.globalize_path(folder.path_join(FILE_PREFIX + VERSION + ".exe"))


## Full path of an own settings file for it, so it never reads one of the player's.
func config_path() -> String:
	return ProjectSettings.globalize_path(folder.path_join(CONFIG))


## Puts the program and its settings file in place and checks them. &"" when it may run now. Takes
## up to a few seconds (hashing, a virus scan): for a thread.
func prepare() -> StringName:
	if not is_available():
		return MISSING
	DirAccess.make_dir_recursive_absolute(folder)
	_write(folder.path_join(CONFIG), "no-autoupdate: true\n".to_utf8_buffer())
	if is_right(path()):
		return &""
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(source) if FileAccess.file_exists(source) \
			else FileAccess.get_file_as_bytes(source + ".zst").decompress(size, FileAccess.COMPRESSION_ZSTD)
	if bytes.size() != size or _hash(bytes) != sha256:
		return DAMAGED
	for old: String in DirAccess.get_files_at(folder):
		if old.begins_with(FILE_PREFIX):
			DirAccess.remove_absolute(folder.path_join(old))
	if FileAccess.file_exists(LICENSE):
		_write(folder.path_join("cloudflared-LICENSE.txt"), FileAccess.get_file_as_bytes(LICENSE))
	if not _write(path(), bytes) or not is_right(path()):
		return BLOCKED
	return &""


## True when the file at `file_path` is the pinned program.
func is_right(file_path: String) -> bool:
	var file: FileAccess = FileAccess.open(file_path, FileAccess.READ) if FileAccess.file_exists(file_path) else null
	if file == null or file.get_length() != size:
		return false
	file.close()
	return FileAccess.get_sha256(file_path) == sha256


static func _hash(bytes: PackedByteArray) -> String:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


static func _write(file_path: String, bytes: PackedByteArray) -> bool:
	var file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return false
	var ok: bool = file.store_buffer(bytes)
	file.close()
	return ok
