class_name UiAssets
extends RefCounted
## Shared loader for UI art. Reads the item icon atlas sidecar
## (assets/placeholder/items/items.json) once and hands out cached AtlasTextures by
## icon key, so every UI view uses the same textures. Static only; never instanced.

const ITEMS_JSON: String = "res://assets/placeholder/items/items.json"
const ITEMS_PNG: String = "res://assets/placeholder/items/items.png"

static var _atlas: Texture2D = null
static var _regions: Dictionary[StringName, Rect2i] = {}
static var _icons: Dictionary[StringName, AtlasTexture] = {}
static var _loaded: bool = false


## 16x16 icon for `key` (an icon name from items.json), or null if the key is unknown.
static func item_icon(key: StringName) -> AtlasTexture:
	_ensure_loaded()
	if _icons.has(key):
		return _icons[key]
	if not _regions.has(key):
		push_warning("UiAssets: unknown item icon '%s'" % key)
		return null
	var tex: AtlasTexture = AtlasTexture.new()
	tex.atlas = _atlas
	tex.region = Rect2(_regions[key])
	_icons[key] = tex
	return tex


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_atlas = load(ITEMS_PNG) as Texture2D
	var json: JSON = load(ITEMS_JSON) as JSON
	if _atlas == null or json == null or not json.data is Dictionary:
		push_error("UiAssets: cannot load %s / %s" % [ITEMS_PNG, ITEMS_JSON])
		return
	var data: Dictionary = json.data
	var tile: int = int(data.get("tile_size", 16))
	var icons: Dictionary = data.get("icons", {})
	for key: String in icons:
		var cell: Array = icons[key]
		_regions[StringName(key)] = Rect2i(int(cell[0]) * tile, int(cell[1]) * tile, tile, tile)
