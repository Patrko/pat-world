extends RefCounted
## Base for the asset-group builders of the placeholder art generator: palette access,
## canvas creation, sheet packing and output collection. Subclasses override build().

const Canvas := preload("res://tools/art/canvas.gd")
const ArtFile := preload("res://tools/art/art_file.gd")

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
func ball(cv: Canvas, cx: float, cy: float, rx: float, ry: float, names: PackedStringArray, bias: float = 0.0) -> void:
	var rmp: Array[Color] = ramp(names)
	for y: int in range(floori(cy - ry) - 1, ceili(cy + ry) + 1):
		for x: int in range(floori(cx - rx) - 1, ceili(cx + rx) + 1):
			if not Canvas.in_ellipse(x, y, cx, cy, rx, ry):
				continue
			var nx: float = (float(x) + 0.5 - cx) / rx
			var ny: float = (float(y) + 0.5 - cy) / ry
			cv.px(x, y, Canvas.ramp_pick(rmp, Canvas.light_at(nx, ny) + bias, x, y, true))


## Filled polygon: pixels whose centers lie inside.
func poly(cv: Canvas, pts: PackedVector2Array, col: Color) -> void:
	var r: Rect2 = Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		r = r.expand(p)
	for y: int in range(floori(r.position.y), ceili(r.end.y) + 1):
		for x: int in range(floori(r.position.x), ceili(r.end.x) + 1):
			if Geometry2D.is_point_in_polygon(Vector2(float(x) + 0.5, float(y) + 0.5), pts):
				cv.px(x, y, col)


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
