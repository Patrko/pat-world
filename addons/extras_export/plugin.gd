@tool
extends EditorPlugin
## Adds ExtrasExport to every export of this project.

const ExtrasExport: GDScript = preload("extras_export.gd")

var _export: EditorExportPlugin = null


func _enter_tree() -> void:
	_export = ExtrasExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null
