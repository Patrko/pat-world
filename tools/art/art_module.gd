extends RefCounted
## Base for the asset-group builders of the placeholder art generator: palette access,
## canvas creation, sheet packing and output collection. Subclasses override build().

const Canvas := preload("res://tools/art/canvas.gd")
const ArtFile := preload("res://tools/art/art_file.gd")
## Alpha of the baked INK shadow under standing art (docs/SPEC.md 9.1).
const SHADOW_ALPHA: float = 0.35

var pal: Dictionary[String, Color]
var files: Array[ArtFile] = []
var errors: Array[String] = []


func _init(palette: Dictionary[String, Color]) -> void:
	pal = palette


## Builds every asset of the group into `files`.
func build() -> void:
	pass


## Palette color by name; unknown names are recorded as errors (the run then fails).
func c(color_name: String) -> Color:
	if not pal.has(color_name):
		errors.append("unknown palette color '%s'" % color_name)
		push_error("unknown palette color '%s'" % color_name)
		return Color(1, 0, 1)
	return pal[color_name]


## Ramp of palette colors, darkest first.
func ramp(names: PackedStringArray) -> Array[Color]:
	var out: Array[Color] = []
	for n: String in names:
		out.append(c(n))
	return out


## Legend for Canvas.stamp(): one-character keys mapped to palette color names.
func legend(map: Dictionary[String, String]) -> Dictionary[String, Color]:
	var out: Dictionary[String, Color] = {}
	for k: String in map:
		out[k] = c(map[k])
	return out


## Ellipse lit from the top-left with a palette ramp (darkest first); `bias` shifts
## the light (+ brighter, - darker) so overlapping clusters read as separate lumps.
## `dither` false gives clean colour bands (no ordered dither at band edges).
func ball(cv: Canvas, cx: float, cy: float, rx: float, ry: float, names: PackedStringArray, bias: float = 0.0,
		dither: bool = true) -> void:
	var rmp: Array[Color] = ramp(names)
	for y: int in range(floori(cy - ry) - 1, ceili(cy + ry) + 1):
		for x: int in range(floori(cx - rx) - 1, ceili(cx + rx) + 1):
			if not Canvas.in_ellipse(x, y, cx, cy, rx, ry):
				continue
			var nx: float = (float(x) + 0.5 - cx) / rx
			var ny: float = (float(y) + 0.5 - cy) / ry
			cv.px(x, y, Canvas.ramp_pick(rmp, Canvas.light_at(nx, ny) + bias, x, y, dither))


## Rounded lump lit from the top-left with clean colour bands: `mid` body, a `lo`
## crescent on the bottom-right, a `hi` cap on the top-left (palette names).
func lump(cv: Canvas, cx: float, cy: float, rx: float, ry: float, lo: String, mid: String, hi: String) -> void:
	for y: int in range(floori(cy - ry) - 1, ceili(cy + ry) + 1):
		for x: int in range(floori(cx - rx) - 1, ceili(cx + rx) + 1):
			if not Canvas.in_ellipse(x, y, cx, cy, rx, ry):
				continue
			var col: String = mid
			if not Canvas.in_ellipse(x, y, cx - 1.2, cy - 1.4, rx, ry):
				col = lo
			elif Canvas.in_ellipse(x, y, cx - rx * 0.3, cy - ry * 0.4, rx * 0.5, ry * 0.45):
				col = hi
			cv.px(x, y, c(col))


## Baked ground shadow: an INK ellipse at SHADOW_ALPHA, no outline, drawn only on
## transparent pixels (so call it last, after outline(): the art stays on top and
## outline() never treats the shadow as art).
func shadow(cv: Canvas, cx: float, cy: float, rx: float, ry: float) -> void:
	var col: Color = c("INK")
	col.a = SHADOW_ALPHA
	for y: int in range(floori(cy - ry) - 1, ceili(cy + ry) + 1):
		for x: int in range(floori(cx - rx) - 1, ceili(cx + rx) + 1):
			if Canvas.in_ellipse(x, y, cx, cy, rx, ry) and cv.inside(x, y) and cv.get_c(x, y).a == 0.0:
				cv.px(x, y, col)


## Filled polygon: pixels whose centers lie inside.
func poly(cv: Canvas, pts: PackedVector2Array, col: Color) -> void:
	var r: Rect2 = Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		r = r.expand(p)
	for y: int in range(floori(r.position.y), ceili(r.end.y) + 1):
		for x: int in range(floori(r.position.x), ceili(r.end.x) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(float(x) + 0.5, float(y) + 0.5), pts):
				cv.px(x, y, col)


## Ball of ice without its outline (the yeti's boulder: in its hands, in flight, as an
## item icon): lump shading with straight white facet lines and a cracked shaded side.
func ice_boulder(cv: Canvas, cx: float, cy: float, r: float) -> void:
	lump(cv, cx, cy, r, r, "BLUE", "SKY", "SNOW")
	var x: int = floori(cx)
	var y: int = floori(cy)
	var n: int = roundi(r * 0.5)
	cv.line(x - n, y - 1, x - 1, y - n - 1, c("WHITE"))
	cv.px(x - n, y, c("WHITE"))
	cv.line(x, y + 1, x + n, y - n + 2, c("BLUE_HI"))
	cv.line(x, y + 1, x - 1, y + n + 1, c("BLUE_HI"))
	cv.px(x + n - 1, y + n - 1, c("WATER_DEEP"))


## Orange pumpkin with darker ribs and a green stem (the ripe crop and the item icon).
func big_pumpkin(cv: Canvas, cx: float, cy: float, rx: float, ry: float) -> void:
	lump(cv, cx - rx * 0.45, cy, rx * 0.55, ry, "COPPER", "ORANGE", "AMBER")
	lump(cv, cx + rx * 0.45, cy, rx * 0.55, ry, "COPPER", "ORANGE", "ORANGE")
	lump(cv, cx, cy + 0.2, rx * 0.5, ry, "COPPER", "ORANGE", "AMBER")
	var left: int = roundi(cx - rx * 0.5) - 1
	var right: int = roundi(cx + rx * 0.5)
	cv.vline(left, roundi(cy - ry * 0.45), roundi(cy + ry * 0.55), c("COPPER"))
	cv.vline(right, roundi(cy - ry * 0.45), roundi(cy + ry * 0.55), c("COPPER"))
	var stem: int = roundi(cy - ry)
	cv.box(roundi(cx) - 1, stem - 2, roundi(cx), stem, c("LEAF_LO"))
	cv.px(roundi(cx) - 1, stem - 2, c("LEAF"))
	cv.px(roundi(cx) + 1, stem - 2, c("LEAF"))


func canvas(width: int, height: int) -> Canvas:
	return Canvas.new(width, height)


## Packs equally sized frames left to right, `cols` per row.
func pack(frames: Array[Canvas], cols: int) -> Canvas:
	var fw: int = frames[0].w
	var fh: int = frames[0].h
	var rows: int = ceili(float(frames.size()) / float(cols))
	var out: Canvas = canvas(fw * mini(cols, frames.size()), fh * rows)
	for i: int in range(frames.size()):
		out.blit_image(frames[i].img, (i % cols) * fw, (i / cols) * fh)
	return out


func strip(frames: Array[Canvas]) -> Canvas:
	return pack(frames, frames.size())


func add_png(path: String, cv: Canvas, meta: Dictionary, preview: bool = true) -> void:
	files.append(ArtFile.new(path, cv.img, "", meta, preview))


## JSON sidecar; also listed in the manifest with `purpose`.
func add_json(path: String, data: Dictionary, purpose: String) -> void:
	files.append(ArtFile.new(path, null, json_text(data), {"purpose": purpose}, false))


func add_text(path: String, text: String, meta: Dictionary) -> void:
	files.append(ArtFile.new(path, null, text, meta, false))


static func json_text(data: Dictionary) -> String:
	return JSON.stringify(data, "  ", true) + "\n"
