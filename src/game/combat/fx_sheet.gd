class_name FxSheet
extends RefCounted
## One effect picture (assets/placeholder/fx/<id>.png) with its numbers from fx/fx.json: cell,
## frames, columns, anchor (the pixel of the cell that goes on the place), loop, fps, the
## radius the art covers and the names of its frames. The older strips that are not in the
## table (dust_puff, hit_spark, arrow, ...) are 16x16 cells in one row, centred, played once.
## of() loads each only once. Shared by every view of an effect; pure view data.
##
## A one-shot effect: FxStrip.spawn(). A sprite that shows a loop (a status over a body):
##   var sheet: FxSheet = FxSheet.of(&"status_burning")
##   sheet.apply_to(sprite)                  # once
##   sprite.frame = sheet.frame_at(seconds)  # every frame

const TABLE: String = "res://assets/placeholder/fx/fx.json"
const ART: String = "res://assets/placeholder/"
const OLD_DIR: String = "res://assets/placeholder/fx/"
const OLD_CELL: Vector2i = Vector2i(16, 16)
const OLD_FPS: float = 15.0
## Pictures with one frame per direction: E, SE, S, SW, W, NW, N, NE.
const DIRECTIONS: int = 8

static var _cache: Dictionary[StringName, FxSheet] = {}
static var _table: Dictionary = {}

var id: StringName = &""
var texture: Texture2D = null
var cell: Vector2i = OLD_CELL
var anchor: Vector2i = Vector2i(8, 8)
var frames: int = 1
var columns: int = 1
var loop: bool = false
## 0 = still pictures (variants or directions).
var fps: float = OLD_FPS
var radius: float = 0.0
var names: Array[StringName] = []
var _regions: Array[Rect2] = []


## The effect `p_id`, or null (with a warning, once) when there is no picture.
static func of(p_id: StringName) -> FxSheet:
	if _cache.has(p_id):
		return _cache[p_id]
	var out: FxSheet = _load(p_id)
	if out == null:
		push_warning("FxSheet: no effect picture '%s'" % p_id)
	_cache[p_id] = out
	return out


## Ids in fx.json.
static func table_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for key: String in _entries():
		out.append(StringName(key))
	return out


static func _entries() -> Dictionary:
	if _table.is_empty():
		var json: JSON = load(TABLE) as JSON
		if json != null and json.data is Dictionary:
			_table = SerialUtil.to_dict((json.data as Dictionary).get("fx"))
	return _table


static func _load(p_id: StringName) -> FxSheet:
	var entry: Dictionary = SerialUtil.to_dict(_entries().get(String(p_id)))
	var path: String = ART + str(entry.get("image", "")) if not entry.is_empty() \
			else ArtStandIns.file("%s%s.png" % [OLD_DIR, p_id])
	if not ResourceLoader.exists(path):
		return null
	var out: FxSheet = FxSheet.new()
	out.id = p_id
	out.texture = load(path) as Texture2D
	if out.texture == null:
		return null
	if entry.is_empty():
		@warning_ignore("integer_division")
		out.frames = maxi(out.texture.get_width() / OLD_CELL.x, 1)
		out.columns = out.frames
		return out
	out.cell = _pair(entry.get("cell"), out.cell)
	out.anchor = _pair(entry.get("anchor"), out.anchor)
	out.frames = maxi(SerialUtil.to_int(entry.get("frames"), 1), 1)
	out.columns = maxi(SerialUtil.to_int(entry.get("columns"), out.frames), 1)
	out.loop = entry.get("loop") == true
	out.fps = SerialUtil.to_float(entry.get("fps"), 0.0)
	out.radius = SerialUtil.to_float(entry.get("radius"), 0.0)
	for frame_name: Variant in SerialUtil.to_array(entry.get("frame_names")):
		out.names.append(StringName(str(frame_name)))
	return out


## The part of the texture that holds frame `frame`.
func region(frame: int) -> Rect2:
	if _regions.is_empty():
		for i: int in frames:
			@warning_ignore("integer_division")
			_regions.append(Rect2(Vector2(Vector2i(i % columns, i / columns) * cell), Vector2(cell)))
	return _regions[clampi(frame, 0, frames - 1)]


func rows() -> int:
	return ceili(float(frames) / float(columns))


## Seconds the effect needs once through at its own speed (0 = still pictures).
func seconds() -> float:
	return float(frames) / fps if fps > 0.0 else 0.0


## The frame `t` seconds after the start: a loop goes round, the others stay on the last one.
func frame_at(t: float) -> int:
	var index: int = maxi(int(t * fps), 0)
	return index % frames if loop else mini(index, frames - 1)


## The frame called `frame_name` (0 when there is none).
func frame_named(frame_name: StringName) -> int:
	return maxi(names.find(frame_name), 0)


## Shows frame 0 on `sprite`, its anchor on the sprite's position.
func apply_to(sprite: Sprite2D) -> void:
	sprite.texture = texture
	sprite.hframes = columns
	sprite.vframes = rows()
	sprite.frame = 0
	sprite.centered = false
	sprite.offset = -Vector2(anchor)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


static func _pair(value: Variant, fallback: Vector2i) -> Vector2i:
	if value is Array and (value as Array).size() == 2:
		return Vector2i(int((value as Array)[0]), int((value as Array)[1]))
	return fallback
