class_name EventArt
extends RefCounted
## The interface pictures of the world events (SPEC 11.7): ui/weather (12x12 icons),
## ui/blood_moon (24x24, four pulses) and ui/streak (40x28, x2 to x5 and their flash).
## Cached. Static only.

const WEATHER: String = "weather"
const MOON: String = "blood_moon"
const STREAK: String = "streak"
const MOON_FRAMES: int = 4
const _PATH: String = "res://assets/placeholder/ui/%s"

static var _icons: Dictionary[String, AtlasTexture] = {}


static func weather_icon(id: StringName) -> AtlasTexture:
	return _icon(WEATHER, String(id))


static func moon(frame: int) -> AtlasTexture:
	return _icon(MOON, "pulse_%d" % posmod(frame, MOON_FRAMES))


static func streak(multiplier: int, is_flash: bool) -> AtlasTexture:
	return _icon(STREAK, "x%d%s" % [clampi(multiplier, 2, 5), "_flash" if is_flash else ""])


static func _icon(sheet: String, key: String) -> AtlasTexture:
	var id: String = sheet + "/" + key
	if _icons.has(id):
		return _icons[id]
	var json: JSON = load((_PATH % sheet) + ".json") as JSON
	var data: Dictionary = SerialUtil.to_dict(json.data) if json != null else {}
	var place: Array = SerialUtil.to_array(SerialUtil.to_dict(data.get("icons")).get(key))
	if place.size() != 2:
		push_warning("EventArt: no picture '%s'" % id)
		return null
	var square: int = SerialUtil.to_int(data.get("tile_size"), 16)
	var cell: Array = SerialUtil.to_array(data.get("cell", [square, square]))
	var out: AtlasTexture = AtlasTexture.new()
	out.atlas = load((_PATH % sheet) + ".png") as Texture2D
	var size: Vector2 = Vector2(float(cell[0]), float(cell[1]))
	out.region = Rect2(Vector2(float(place[0]), float(place[1])) * size, size)
	_icons[id] = out
	return out
