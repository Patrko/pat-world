class_name UiAssets
extends RefCounted
## Shared loader for UI art. Reads the icon atlas sidecars once
## (assets/placeholder/items/items.json, assets/placeholder/ui/skill_icons.json,
## assets/placeholder/ui/map_markers.json, assets/placeholder/ui/shape_markers.json) and
## hands out cached AtlasTextures by key, so every UI view uses the same textures. Static
## only; never instanced.

const ITEMS_JSON: String = "res://assets/placeholder/items/items.json"
const ITEMS_PNG: String = "res://assets/placeholder/items/items.png"
const SKILLS_JSON: String = "res://assets/placeholder/ui/skill_icons.json"
const SKILLS_PNG: String = "res://assets/placeholder/ui/skill_icons.png"
const MARKERS_JSON: String = "res://assets/placeholder/ui/map_markers.json"
const MARKERS_PNG: String = "res://assets/placeholder/ui/map_markers.png"
const SHAPES_JSON: String = "res://assets/placeholder/ui/shape_markers.json"
const SHAPES_PNG: String = "res://assets/placeholder/ui/shape_markers.png"
const HEARTS_JSON: String = "res://assets/placeholder/ui/hearts.json"
const HEARTS_PNG: String = "res://assets/placeholder/ui/hearts.png"
const EFFECTS_JSON: String = "res://assets/placeholder/ui/effects.json"
const EFFECTS_PNG: String = "res://assets/placeholder/ui/effects.png"
const EFFECT_PREFIX: String = "buff_"
const EMOTES_JSON: String = "res://assets/placeholder/ui/emotes.json"
const EMOTES_PNG: String = "res://assets/placeholder/ui/emotes.png"
## Map marker cell size (map_markers.json tile_size).
const MARKERS_CELL: int = 11

static var _items: IconAtlas = null
static var _skills: IconAtlas = null
static var _markers: IconAtlas = null
static var _shapes: IconAtlas = null
static var _hearts: IconAtlas = null
static var _effects: IconAtlas = null
static var _emotes: IconAtlas = null


## One icon atlas: a PNG of square cells and its JSON sidecar {tile_size, icons: {key:
## [column, row]}}.
class IconAtlas extends RefCounted:
	var texture: Texture2D = null
	var regions: Dictionary[StringName, Rect2i] = {}
	var icons: Dictionary[StringName, AtlasTexture] = {}

	func _init(png_path: String, json_path: String) -> void:
		texture = load(png_path) as Texture2D
		var json: JSON = load(json_path) as JSON
		if texture == null or json == null or not json.data is Dictionary:
			push_error("UiAssets: cannot load %s / %s" % [png_path, json_path])
			return
		var data: Dictionary = json.data
		var tile: int = int(data.get("tile_size", 16))
		var cells: Dictionary = data.get("icons", {})
		for key: String in cells:
			var cell: Array = cells[key]
			regions[StringName(key)] = Rect2i(int(cell[0]) * tile, int(cell[1]) * tile, tile, tile)

	## The icon `key`, or its stand-in from `stand_ins` while the atlas has no `key`.
	func icon(key: StringName, kind: String, stand_ins: Dictionary[StringName, StringName] = {}) -> AtlasTexture:
		if icons.has(key):
			return icons[key]
		if not regions.has(key) and stand_ins.has(key):
			return icon(stand_ins[key], kind)
		if not regions.has(key):
			push_warning("UiAssets: unknown %s icon '%s'" % [kind, key])
			return null
		var tex: AtlasTexture = AtlasTexture.new()
		tex.atlas = texture
		tex.region = Rect2(regions[key])
		icons[key] = tex
		return tex

	func has(key: StringName) -> bool:
		return regions.has(key)


## 16x16 icon for `key` (an icon name from items.json), or null if the key is unknown.
static func item_icon(key: StringName) -> AtlasTexture:
	if _items == null:
		_items = IconAtlas.new(ITEMS_PNG, ITEMS_JSON)
	return _items.icon(key, "item", ArtStandIns.ITEM_ICONS)


## 16x16 skill icon for `key` (SkillDef.icon, a name from skill_icons.json), or null if
## the key is unknown.
static func skill_icon(key: StringName) -> AtlasTexture:
	if _skills == null:
		_skills = IconAtlas.new(SKILLS_PNG, SKILLS_JSON)
	return _skills.icon(key, "skill")


## World map marker (task 19a; a key from map_markers.json: player_down/left/up/right,
## home, hermit, smith, farmer, ranger, trader, lair, ice_cave, friend_blue/red/green/purple),
## or null if the key is unknown. With colour-blind markers on (AccessOptions) a key that
## shape_markers.json has too gives its shape.
static func map_marker(key: StringName) -> AtlasTexture:
	if AccessOptions.colour_blind_markers and has_shape_marker(key):
		return shape_marker(key)
	if _markers == null:
		_markers = IconAtlas.new(MARKERS_PNG, MARKERS_JSON)
	return _markers.icon(key, "map marker", ArtStandIns.MARKERS)


## A mark with its own shape (a key from shape_markers.json: friend_blue/red/green/purple,
## quest_offer, quest_turn_in, spot_free, spot_blocked), or null if the key is unknown.
static func shape_marker(key: StringName) -> AtlasTexture:
	if _shapes == null:
		_shapes = IconAtlas.new(SHAPES_PNG, SHAPES_JSON)
	return _shapes.icon(key, "shape marker")


## True when shape_markers.json has `key`.
static func has_shape_marker(key: StringName) -> bool:
	if _shapes == null:
		_shapes = IconAtlas.new(SHAPES_PNG, SHAPES_JSON)
	return _shapes.has(key)


## True when items.json has `key`.
static func has_item_icon(key: StringName) -> bool:
	if _items == null:
		_items = IconAtlas.new(ITEMS_PNG, ITEMS_JSON)
	return _items.has(key)


## True when map_markers.json has `key`.
static func has_map_marker(key: StringName) -> bool:
	if _markers == null:
		_markers = IconAtlas.new(MARKERS_PNG, MARKERS_JSON)
	return _markers.has(key)


## True when skill_icons.json has `key`.
static func has_skill_icon(key: StringName) -> bool:
	if _skills == null:
		_skills = IconAtlas.new(SKILLS_PNG, SKILLS_JSON)
	return _skills.has(key)


## 9x9 heart for the friendship rows: `full`, `half` or `empty` (ui/hearts.json).
static func heart(key: StringName) -> AtlasTexture:
	if _hearts == null:
		_hearts = IconAtlas.new(HEARTS_PNG, HEARTS_JSON)
	return _hearts.icon(key, "heart")


## 12x12 icon of an effect on the player (ui/effects.json); a BuffDef.icon ("buff_speed") or
## the plain key ("speed", "burning").
static func effect_icon(key: StringName) -> AtlasTexture:
	if _effects == null:
		_effects = IconAtlas.new(EFFECTS_PNG, EFFECTS_JSON)
	return _effects.icon(StringName(String(key).trim_prefix(EFFECT_PREFIX)), "effect")


## 16x16 emote bubble (ui/emotes.json).
static func emote(key: StringName) -> AtlasTexture:
	if _emotes == null:
		_emotes = IconAtlas.new(EMOTES_PNG, EMOTES_JSON)
	return _emotes.icon(key, "emote")
