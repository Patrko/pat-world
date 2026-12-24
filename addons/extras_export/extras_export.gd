@tool
extends EditorExportPlugin
## Puts cloudflared (TunnelProgram; compressed, 56 MB become 21) and its license into a Windows
## export. Without the right file it reports an error and deletes the exported game again (nothing
## else stops an export from here; Godot then ends with exit code 1): a game without friend codes must not
## be released by accident.

const TunnelProgramScript: GDScript = preload("res://src/game/net/tunnel_program.gd")


## The exported file, when it must not stay.
var _bad_path: String = ""


func _get_name() -> String:
	return "ExtrasExport"


func _export_begin(features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
	_bad_path = ""
	if not features.has("windows"):
		return
	var program: TunnelProgram = TunnelProgramScript.new()
	if not program.is_right(program.source):
		var text: String = "%s is missing or is not cloudflared %s (SHA-256 %s). Without it the game cannot make friend codes. See docs/BUILD.md." \
				% [program.source, TunnelProgram.VERSION, program.sha256]
		push_error(text)
		get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR, "Friend codes", text)
		_bad_path = path
		return
	add_file(TunnelProgram.PACKED_SOURCE, FileAccess.get_file_as_bytes(program.source).compress(FileAccess.COMPRESSION_ZSTD), false)
	add_file(TunnelProgram.LICENSE, FileAccess.get_file_as_bytes(TunnelProgram.LICENSE), false)


func _export_end() -> void:
	if not _bad_path.is_empty():
		DirAccess.remove_absolute(_bad_path)
