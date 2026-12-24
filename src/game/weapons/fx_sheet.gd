class_name FxSheet
extends RefCounted
## One effect strip of version 2.0 (assets/placeholder/fx/<id>.png) with its numbers from
## fx/fx.json: cell, frames, anchor (the pixel that goes on the place), fps, the radius the
## art covers. of() loads each once. Pure view data.

const TABLE: String = "res://assets/placeholder/fx/fx.json"
const ART: String = "res://assets/placeholder/"

static var _cache: Dictionary[StringName, FxSheet] = {}
static var _table: Dictionary = {}

var id: StringName = &""
var texture: Texture2D = null
var cell: Vector2i = Vector2i(16, 16)
var anchor: Vector2i = Vector2i(8, 8)
var frames: int = 1
var columns: int = 1
var fps: float = 0.0
var radius: float = 0.0
var _regions: Array[Rect2] = []


## The strip `id`, or null (with an error) when there is none.
static func of(p_id: StringName) -> FxSheet:
	if _cache.has(p_id):
		return _cache[p_id]
	if _table.is_empty():
		var json: JSON = load(TABLE) as JSON
		if json != null and json.data is Dictionary:
			_table = SerialUtil.to_dict((json.data as Dictionary).get("fx"))
	var entry: Dictionary = SerialUtil.to_dict(_table.get(String(p_id)))
	var path: String = ART + str(entry.get("image", ""))
	if entry.is_empty() and FxStrip.texture_of(p_id) != null:
		# An older strip of 16x16 cells (dust_puff), centred.
		var plain: FxSheet = FxSheet.new()
		plain.id = p_id
		plain.texture = FxStrip.texture_of(p_id)
		plain.frames = maxi(FxStrip.frame_count(p_id), 1)
		plain.columns = plain.frames
		plain.fps = 15.0
		_cache[p_id] = plain
		return plain
	if entry.is_empty() or not ResourceLoader.exists(path):
		push_error("FxSheet: no effect strip '%s'" % p_id)
		return null
	var out: FxSheet = FxSheet.new()
	out.id = p_id
	out.texture = load(path) as Texture2D
	out.cell = _pair(entry.get("cell"), out.cell)
	out.anchor = _pair(entry.get("anchor"), out.anchor)
	out.frames = maxi(SerialUtil.to_int(entry.get("frames"), 1), 1)
	out.columns = maxi(SerialUtil.to_int(entry.get("columns"), out.frames), 1)
	out.fps = SerialUtil.to_float(entry.get("fps"), 0.0)
	out.radius = SerialUtil.to_float(entry.get("radius"), 0.0)
	_cache[p_id] = out
	return out


## The part of the texture that holds frame `frame`.
func region(frame: int) -> Rect2:
	if _regions.is_empty():
		for i: int in frames:
			@warning_ignore("integer_division")
			_regions.append(Rect2(Vector2(Vector2i(i % columns, i / columns) * cell), Vector2(cell)))
	return _regions[clampi(frame, 0, frames - 1)]


## Seconds the strip needs once through at its own speed.
func seconds() -> float:
	return float(frames) / fps if fps > 0.0 else 0.0


static func _pair(value: Variant, fallback: Vector2i) -> Vector2i:
	if value is Array and (value as Array).size() == 2:
		return Vector2i(int((value as Array)[0]), int((value as Array)[1]))
	return fallback
