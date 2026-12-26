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
## Art direction ("Pat World", docs/SPEC.md section 9): bright, saturated colours and
## clean shapes instead of per-pixel noise. Light from the top-left, 3-tone shading per
## material (lo, mid, hi). A 1 px INK (dark indigo) outline on everything that stands on
## the ground (characters, items, nodes, structures, projectiles); none on terrain,
## floors and effects. Standing art (nodes, structures) bakes a soft shadow ellipse at
## its base: INK at 35 % alpha (ArtModule.shadow()), no outline. Terrain is flat fills:
## variation comes from rare tile variants with hand-placed details, and material edges
## are clean curves with a 1 px darker rim on the lower material's side. Every pixel
## color comes from PALETTE below (alpha aside).

## The palette (docs/SPEC.md 9.1). UI and bar colours are marked "UI".
const PALETTE: Dictionary[String, Color] = {
	# Outline / ink; also the baked shadows (35 % alpha).
	"INK": Color("1a1230"),
	# Wood and earth.
	"UMBER": Color("5a2e1a"), # deepest brown, wet soil
	"WOOD_LO": Color("8a4a26"),
	"WOOD": Color("b8703a"),
	"WOOD_HI": Color("e0954a"),
	"WOOD_PALE": Color("f5c080"), # cut wood, end grain
	# Terrain grass and forest floor.
	"GRASS_LO": Color("46a040"),
	"GRASS": Color("58b848"),
	"GRASS_PATCH": Color("6cc85a"),
	"GRASS_HI": Color("a6e05a"), # tuft tips
	"FOREST": Color("3d9a4a"),
	"FOREST_LO": Color("28703a"),
	# Leaves (trees, bushes, crops) and pines.
	"LEAF_LO": Color("24883e"),
	"LEAF": Color("4cc04a"),
	"LEAF_HI": Color("96e650"),
	"LIME": Color("e0f878"),
	"PINE_LO": Color("16684e"),
	"PINE": Color("239a5e"),
	"PINE_HI": Color("5fd27a"),
	"OLIVE": Color("b8c84a"), # dry grass, stalks, goblin skin
	# Water.
	"WATER_DEEP": Color("1d58b8"),
	"WATER": Color("2a82e0"),
	"WATER_MID": Color("47a8f0"),
	"WATER_HI": Color("5cc4f5"),
	"RIPPLE": Color("3d98ea"),
	"FOAM": Color("ffffff"),
	# Sand and dirt.
	"SAND_LO": Color("e0b058"),
	"SAND": Color("f7d98a"),
	"SAND_HI": Color("fff2be"),
	"DIRT_LO": Color("9a5a30"),
	"DIRT": Color("d08848"),
	"DIRT_HI": Color("eaa864"),
	# Stone and metal.
	"STONE_LO": Color("5a6a96"),
	"STONE": Color("8c9cc8"),
	"STONE_HI": Color("cdd8f5"),
	"ROCK_LO": Color("5e6a86"), # rocky ground: cracks
	"ROCK": Color("7d88a0"), # rocky ground
	"ROCK_HI": Color("a3adc2"), # rocky ground: slab edges, pebbles
	"STEEL": Color("b8c8e0"), # iron
	"COPPER": Color("e0703a"),
	# Skin.
	"SKIN": Color("ffd2a8"),
	"SKIN_LO": Color("e8a078"), # skin shade, clay
	"BLUSH": Color("ff8fa8"),
	# Accents.
	"CREAM": Color("fff6e0"), # UI text
	"PARCHMENT": Color("f2e2c0"), # bone, paper
	"TAN": Color("d9b98a"),
	"GOLD": Color("ffd23f"), # flame core, wheat; UI highlight
	"AMBER": Color("ffa62b"), # flame, carrot; UI hunger bar
	"ORANGE": Color("ff8a1f"),
	"RED": Color("ff4d4d"), # UI health bar
	"RED_LO": Color("c02a3a"), # UI health bar lo
	"BERRY": Color("ff3d5a"),
	"PINK": Color("ff5fa0"), # slime
	"PINK_LO": Color("d83a7a"),
	"BLUE": Color("2f7de0"),
	"BLUE_HI": Color("5aa8ff"),
	"SKY": Color("6fd0ff"),
	"PURPLE_LO": Color("4a3a6a"),
	"PURPLE": Color("8a5ad0"),
	"WHITE": Color("ffffff"),
	# The Frozen North (SPEC 10.2).
	"SNOW": Color("e4f0ff"), # large snow areas, pale fur
	"SNOW_LO": Color("b8d0f0"), # snow shade
	"ICE": Color("96c8ff"), # yeti fur, frosted steel; between SNOW_LO and BLUE_HI
	"CLOAK_LO": Color("3f5650"), # the Ranger's green-grey cloak
	"CLOAK": Color("5f7d6e"),
	"CLOAK_HI": Color("8fae98"),
	# Version 2.0 (SPEC 11.11): ember, ash and star ramps, dark to light.
	"EMBER_DEEP": Color("3a1410"),
	"EMBER_LO": Color("a8281c"),
	"EMBER": Color("f0501e"),
	"EMBER_HI": Color("ffb43c"),
	"EMBER_PALE": Color("fff0a0"),
	"ASH_LO": Color("2c2a33"),
	"ASH": Color("4a4652"),
	"ASH_HI": Color("77707c"),
	"EMBER_MID": Color("cc3c1d"), # between EMBER_LO and EMBER: lava skins, dragon scales
	"EMBER_WARM": Color("fa7226"), # between EMBER and EMBER_HI
	"EMBER_DARK": Color("741a1a"), # between EMBER_DEEP and EMBER_LO: the dragon's shade, scorched scales
	"CINDER_LO": Color("574e59"), # the Ember Wastes: large ash areas, their shade and light
	"CINDER_MID": Color("645a63"),
	"CINDER": Color("6a6069"),
	"CINDER_HI": Color("877c84"),
	"BASALT_LO": Color("403c49"), # basalt columns a little lower or higher than ASH
	"BASALT_HI": Color("575260"),
	"STAR_LO": Color("5a2ca0"),
	"STAR": Color("a050ff"),
	"STAR_HI": Color("ffc8ff"),
	"ROSE_LO": Color("e0708c"), # pigs, muzzles, udders
	"ROSE": Color("ffa8b8"),
	"ROSE_HI": Color("ffd4d8"),
	"BRICK_LO": Color("8e3230"), # brick walls and floors
	"BRICK": Color("c4543c"),
	"BRICK_HI": Color("ec8a60"),
	# The title scene (SPEC 9.3): its sky from the zenith to the horizon, and its hills in
	# front of that, far to near.
	"DUSK_0": Color("0b0820"),
	"DUSK_1": Color("1c1240"),
	"DUSK_2": Color("3a1d66"),
	"DUSK_3": Color("6e2a80"),
	"DUSK_4": Color("b43c7c"),
	"DUSK_5": Color("f0685c"),
	"DUSK_6": Color("ffb060"),
	"HILL_0": Color("7a3a80"),
	"HILL_1": Color("4c2a6c"),
	"HILL_2": Color("2e1c50"),
	"HILL_3": Color("1c1238"),
	# UI.
	"UI_EDGE": Color("0e0a1c"), # UI outer line, text outline
	"UI_INK": Color("241a3a"), # UI panel fill
	"UI_INK_HI": Color("43356a"), # UI panel top highlight
	"UI_SELECT": Color("3a2c5e"), # UI selected slot fill
	"UI_TRACK": Color("150e26"), # UI bar track, sunken wells
	"UI_MUTED": Color("b8a8e8"), # UI secondary text
	# Bar ramps (UI): health RED_HI/RED/RED_LO, hunger AMBER_HI/AMBER/AMBER_LO, stamina
	# GREEN_HI/GREEN/GREEN_LO.
	"RED_HI": Color("ff9a8a"),
	"AMBER_HI": Color("ffd27a"),
	"AMBER_LO": Color("c87010"),
	"GREEN": Color("5de05a"),
	"GREEN_HI": Color("b8ff90"),
	"GREEN_LO": Color("2fa03a"),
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
	"res://tools/art/yeti.gd",
	"res://tools/art/fx.gd",
	"res://tools/art/ui.gd",
	"res://tools/art/shapes.gd",
	"res://tools/art/build_pieces.gd",
	"res://tools/art/dwellings.gd",
	"res://tools/art/furniture.gd",
	"res://tools/art/animals.gd",
	"res://tools/art/baby_dragon.gd",
	"res://tools/art/portraits.gd",
	"res://tools/art/ui_more.gd",
	"res://tools/art/wastes_nodes.gd",
	"res://tools/art/wastes_creatures.gd",
	"res://tools/art/dragon.gd",
	"res://tools/art/fx_more.gd",
	"res://tools/art/ui_events.gd",
	"res://tools/art/title.gd",
	"res://tools/art/map_glyphs.gd",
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
			if f.bytes.is_empty():
				file.store_string(f.text)
			else:
				file.store_buffer(f.bytes)
			file.close()
	if err != OK:
		_fail("cannot save %s (%s)" % [full, error_string(err)])
		return
	_written.append(f)
	if f.image != null:
		print("  [x] %-44s %4d x %-4d" % [f.path, f.image.get_width(), f.image.get_height()])
	else:
		print("  [x] %-44s %d bytes" % [f.path, maxi(f.text.to_utf8_buffer().size(), f.bytes.size())])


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
			"shadow": "nodes and standing structures bake a soft INK shadow ellipse (35% alpha) at their base, inside the cell",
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
