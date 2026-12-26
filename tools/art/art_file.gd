extends RefCounted
## One generated output of the placeholder art generator: a PNG image or a text file
## (JSON sidecar, BMFont .fnt), plus its manifest entry.

## Path relative to res://assets/placeholder/.
var path: String
## Image to save as PNG; null for text outputs.
var image: Image
## Contents for text outputs.
var text: String
## Contents of any other kind of file (an icon); empty for images and texts.
var bytes: PackedByteArray = PackedByteArray()
## Manifest entry (purpose, cell/frame info...). "size" is added for images on save.
var meta: Dictionary
## Show this file on the contact sheet.
var preview: bool


func _init(p_path: String, p_image: Image, p_text: String, p_meta: Dictionary, p_preview: bool) -> void:
	path = p_path
	image = p_image
	text = p_text
	meta = p_meta
	preview = p_preview
