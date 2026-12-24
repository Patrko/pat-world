class_name UpdatePlatform
extends RefCounted
## Whether this copy of the game can update itself (SPEC 11.2): only the exported 64-bit
## Windows game with its data inside the exe. Never the editor, a Godot or console program,
## a debug build or another system; there `reason` says why and the menu shows nothing.

const NOT_WINDOWS: StringName = &"not_windows"
const EDITOR: StringName = &"editor"
const NOT_RELEASE: StringName = &"not_release"
const WRONG_PROCESSOR: StringName = &"wrong_processor"
const GODOT_PROGRAM: StringName = &"godot_program"
const NO_GAME_INSIDE: StringName = &"no_game_inside"
## The last bytes of an exe with the game's data in it.
const PACK_END: String = "GDPC"

## Why this copy cannot update itself; &"" when it can.
var reason: StringName = NOT_RELEASE
## Full path of the running exe, with "/".
var exe_path: String = ""


func is_supported() -> bool:
	return reason.is_empty()


## This computer and this copy of the game.
static func current() -> UpdatePlatform:
	var out: UpdatePlatform = UpdatePlatform.new()
	out.exe_path = OS.get_executable_path().replace("\\", "/")
	out.reason = reason_for(OS.get_name(), OS.has_feature("editor"), OS.has_feature("template_release"),
			OS.has_feature("x86_64"), out.exe_path)
	if out.reason.is_empty() and not has_pack(out.exe_path):
		out.reason = NO_GAME_INSIDE
	return out


## The rules, without looking at this computer.
static func reason_for(system: String, editor: bool, release: bool, x86_64: bool, path: String) -> StringName:
	if system != "Windows":
		return NOT_WINDOWS
	if editor:
		return EDITOR
	if not release:
		return NOT_RELEASE
	if not x86_64:
		return WRONG_PROCESSOR
	var file: String = path.get_file().to_lower()
	if file.get_extension() != "exe" or file.begins_with("godot") or file.ends_with("console.exe"):
		return GODOT_PROGRAM
	return &""


## True when the exe at `path` has the game's data inside.
static func has_pack(path: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < PACK_END.length():
		return false
	file.seek_end(-PACK_END.length())
	return file.get_buffer(PACK_END.length()) == PACK_END.to_ascii_buffer()
