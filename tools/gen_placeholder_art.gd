extends SceneTree
## Placeholder art generator: draws every MVP sprite, tile, icon, UI piece and the
## bitmap font with the Image API and writes them under res://assets/placeholder/,
## together with JSON sidecars, manifest.json and _contact_sheet.png.
##
## Usage (from the project root):
##   tools/godot.sh --headless --path . -s tools/gen_placeholder_art.gd
##
## Deterministic: no RNG; all texture noise comes from Canvas.hash01() with fixed salts,
## so two runs give byte-identical files. Prints a checklist of every file written and
## exits 0, or exits 1 if any file fails to save or a palette name is unknown. The art
## modules are loaded at run time (MODULE_PATHS), so one that does not compile fails the
## run at once with exit 1 (nothing written) instead of leaving Godot hanging.
## Art direction: light from the top-left, 3-tone shading per material, 1 px INK outline
## on characters, items, nodes and structures, none on terrain. Every pixel color comes
## from PALETTE below (alpha aside).

## The palette. UI colors from docs/SPEC.md section 8 are marked "UI".
const PALETTE: Dictionary[String, Color] = {
	"INK": Color("1e140d"), # outlines; UI bar track
	"UMBER": Color("3b2a1e"), # deepest brown, wet soil; UI panel fill
	"WOOD_LO": Color("6b4a2b"),
	"WOOD": Color("a07a4e"),
	"WOOD_HI": Color("c99a62"),
	"TAN": Color("c9b894"), # UI muted text
	"PARCHMENT": Color("e8d5b0"), # bone, light sand; UI panel border
	"CREAM": Color("f3e6c8"), # brightest highlight; UI text
	"GOLD": Color("f5c542"), # flame core, wheat; UI highlight/selection
	"AMBER": Color("e0a030"), # flame, carrot; UI hunger bar
	"RED": Color("d9473f"), # berries, blankets; UI health bar
	"RED_LO": Color("8e2f2f"),
	"GRASS_HI": Color("5fb84a"), # leaf highlight; UI stamina bar
	"GRASS": Color("5a9a42"),
	"GRASS_LO": Color("4f8a3a"),
	"FOREST": Color("2f5e2a"), # forest floor
	"FOREST_LO": Color("1f4224"),
	"OLIVE": Color("a5ae48"), # dry grass, stalks, goblin skin
	"WATER_DEEP": Color("2b5487"),
	"WATER": Color("3a6ea5"),
	"WATER_HI": Color("6fa3cc"),
	"SAND": Color("d8c27a"),
	"SAND_LO": Color("b39c5c"),
	"STONE_LO": Color("4e4a48"),
	"STONE": Color("7d7873"),
	"STONE_HI": Color("ada69c"),
	"STEEL": Color("9db0c4"), # iron
	"COPPER": Color("c4683a"),
	"SKIN": Color("eab68e"),
	"SKIN_LO": Color("b97a58"), # skin shade, clay
	"PURPLE_LO": Color("45304f"),
	"PURPLE": Color("7a5893"),
}

const OUT_DIR: String = "res://assets/placeholder"
const CONTACT_SHEET: String = "_contact_sheet.png"
const MANIFEST: String = "manifest.json"

const Canvas := preload("res://tools/art/canvas.gd")
const ArtFile := preload("res://tools/art/art_file.gd")
const ArtModule := preload("res://tools/art/art_module.gd")
const Font5x7 := preload("res://tools/art/font_5x7.gd")
## The art modules (ArtModule subclasses), in drawing order.
const MODULE_PATHS: Array[String] = [
	"res://tools/art/terrain.gd",
	"res://tools/art/nodes.gd",
	"res://tools/art/structures.gd",
	"res://tools/art/items.gd",
	"res://tools/art/characters.gd",
	"res://tools/art/creatures.gd",
	"res://tools/art/fx.gd",
	"res://tools/art/ui.gd",
]

## Contact sheet layout.
const SHEET_WIDTH: int = 1280
const SHEET_SCALE: int = 2
const SHEET_MARGIN: int = 12
const SHEET_GAP: int = 10
const SHEET_BG: Color = Color("6e6e6e")
const SHEET_PANEL: Color = Color("5e5e5e")

var _ok: bool = true
var _written: Array[ArtFile] = []
var _capture: ErrorCapture = ErrorCapture.new()


## Counts engine and script errors logged during the run, so a script error inside a
## drawing function (which only aborts that function) still fails the run.
class ErrorCapture extends Logger:
	var _mutex: Mutex = Mutex.new()
	var count: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		count += 1
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _init() -> void:
	OS.add_logger(_capture)
	print("Placeholder art generator -> %s" % OUT_DIR)
	var groups: Array[ArtModule] = []
	for path: String in MODULE_PATHS:
		var script: GDScript = load(path) as GDScript
		if script == null or not script.can_instantiate():
			_fail("%s does not compile (see the errors above)" % path)
			continue
		groups.append(script.new(PALETTE) as ArtModule)
	if not _ok:
		OS.remove_logger(_capture)
		print("nothing written, result: FAILED")
		quit(1)
		return
	for group: ArtModule in groups:
		group.build()
		for err: String in group.errors:
			_fail("%s: %s" % [group.get_script().resource_path.get_file(), err])
		for f: ArtFile in group.files:
			_write(f)
	_write_contact_sheet()
	_write_manifest()
	if _capture.count > 0:
		_ok = false
		printerr("ERROR: %d engine/script error(s) were logged during generation (see above)" % _capture.count)
	OS.remove_logger(_capture)
	print("%d files written, result: %s" % [_written.size() + 2, "OK" if _ok else "FAILED"])
	quit(0 if _ok else 1)


func _fail(message: String) -> void:
	_ok = false
	printerr("ERROR: " + message)


func _write(f: ArtFile) -> void:
	var full: String = OUT_DIR.path_join(f.path)
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	if dir_err != OK:
		_fail("cannot create folder %s (%s)" % [full.get_base_dir(), error_string(dir_err)])
		return
	var err: Error = OK
	if f.image != null:
		f.meta["size"] = [f.image.get_width(), f.image.get_height()]
		err = f.image.save_png(full)
	else:
		var file: FileAccess = FileAccess.open(full, FileAccess.WRITE)
		if file == null:
			err = FileAccess.get_open_error()
		else:
			file.store_string(f.text)
			file.close()
	if err != OK:
		_fail("cannot save %s (%s)" % [full, error_string(err)])
		return
	_written.append(f)
	if f.image != null:
		print("  [x] %-44s %4d x %-4d" % [f.path, f.image.get_width(), f.image.get_height()])
	else:
		print("  [x] %-44s %d bytes" % [f.path, f.text.to_utf8_buffer().size()])


## Single source of truth for other agents: every file with size and frame info.
func _write_manifest() -> void:
	var entries: Dictionary = {}
	for f: ArtFile in _written:
		entries[f.path] = f.meta
	entries[CONTACT_SHEET] = {"purpose": "review sheet: every image at 2x with labels (not used in game)"}
	var palette: Dictionary = {}
	for key: String in PALETTE:
		palette[key] = "#" + PALETTE[key].to_html(false)
	var data: Dictionary = {
		"generator": "tools/gen_placeholder_art.gd",
		"root": OUT_DIR,
		"conventions": {
			"light": "from the top-left; 3-tone shading per material",
			"outline": "1 px INK outline on characters, items, nodes, structures and projectiles; none on terrain, floors and FX",
			"tile_size": 16,
			"sheets": "frames left to right, rows top to bottom; 'cell' is the frame size in px",
			"char_rows": ["down", "left", "right", "up"],
			"anchor": "sprites stand on the bottom edge of their cell; 'anchor' is the ground point in px from the cell top-left",
		},
		"palette": palette,
		"files": entries,
	}
	var full: String = OUT_DIR.path_join(MANIFEST)
	var file: FileAccess = FileAccess.open(full, FileAccess.WRITE)
	if file == null:
		_fail("cannot save %s (%s)" % [full, error_string(FileAccess.get_open_error())])
		return
	var text: String = ArtModule.json_text(data)
	file.store_string(text)
	file.close()
	print("  [x] %-44s %d bytes" % [MANIFEST, text.to_utf8_buffer().size()])


## Lays out every previewable image at 2x on a neutral background, grouped by folder,
## with labels drawn in the generated 5x7 font.
func _write_contact_sheet() -> void:
	# First pass: compute placements; second pass: draw.
	var placements: Array[Dictionary] = []
	var x: int = SHEET_MARGIN
	var y: int = SHEET_MARGIN
	var row_h: int = 0
	var current_group: String = ""
	for f: ArtFile in _written:
		if f.image == null or not f.preview:
			continue
		var group: String = f.path.get_base_dir()
		if group != current_group:
			if current_group != "":
				y += row_h + SHEET_GAP * 2
			x = SHEET_MARGIN
			row_h = 0
			placements.append({"kind": "title", "x": x, "y": y, "text": group.to_upper() + "/"})
			y += Font5x7.LINE_HEIGHT + 6
			current_group = group
		var label: String = f.path.get_file().get_basename()
		var iw: int = f.image.get_width() * SHEET_SCALE
		var ih: int = f.image.get_height() * SHEET_SCALE
		var cell_w: int = maxi(iw, Font5x7.text_width(label)) + 4
		var cell_h: int = ih + 4 + Font5x7.LINE_HEIGHT + 2
		if x + cell_w > SHEET_WIDTH - SHEET_MARGIN and x > SHEET_MARGIN:
			x = SHEET_MARGIN
			y += row_h + SHEET_GAP
			row_h = 0
		placements.append({"kind": "image", "x": x, "y": y, "w": cell_w, "h": cell_h, "file": f, "label": label})
		x += cell_w + SHEET_GAP
		row_h = maxi(row_h, cell_h)
	var height: int = y + row_h + SHEET_MARGIN
	var sheet: Canvas = Canvas.new(SHEET_WIDTH, height)
	sheet.img.fill(SHEET_BG)
	var text_color: Color = PALETTE["CREAM"]
	var label_color: Color = PALETTE["INK"]
	for p: Dictionary in placements:
		var px: int = p["x"]
		var py: int = p["y"]
		if p["kind"] == "title":
			Font5x7.draw_text(sheet, px + 1, py + 1, p["text"], label_color)
			Font5x7.draw_text(sheet, px, py, p["text"], text_color)
			continue
		var f: ArtFile = p["file"]
		var cw: int = p["w"]
		var ch: int = p["h"]
		sheet.rect(px, py, cw, ch, SHEET_PANEL)
		sheet.blit_scaled(f.image, px + 2, py + 2, SHEET_SCALE)
		Font5x7.draw_text(sheet, px + 2, py + 4 + f.image.get_height() * SHEET_SCALE, p["label"], text_color)
	var full: String = OUT_DIR.path_join(CONTACT_SHEET)
	var err: Error = sheet.img.save_png(full)
	if err != OK:
		_fail("cannot save %s (%s)" % [full, error_string(err)])
		return
	print("  [x] %-44s %4d x %-4d" % [CONTACT_SHEET, sheet.w, sheet.h])
