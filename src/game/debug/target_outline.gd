class_name TargetOutline
extends Node2D
## The interaction target marker (SPEC 9.2, task 23c): four CREAM corner brackets
## (ARM px arms, 1 px thick) with a 1 px UI_EDGE drop shadow (down-right), GAP px clear
## of the target's bounds, pulsing PULSE_PX out and back in (whole pixels). The bounds
## are the target's sprite (a tree: the whole tree; a structure, crop or rock: its art
## merged with its tile; an NPC: its idle art), see target_bounds(); show_tile() frames
## one tile. It lives in the world (main.gd moves it to the target every frame) but is
## unshaded, so the night tint (NightTint, a CanvasModulate) and 2D lights leave it at
## full colour like the rest of the HUD, and drawn at Z_INDEX above the world sprites
## and the light glows. The hammer's red dashed outline is BuildPreview's
## (DashedTileOutline). show_rect() / show_tile() / hide(). View only.

## Palette CREAM.
const COLOR: Color = Color("fff6e0")
## Palette UI_EDGE.
const SHADOW_COLOR: Color = Color("0e0a1c")
## Bracket arm length, px.
const ARM: int = 4
## Clear pixels between the bounds and the brackets at rest.
const GAP: int = 1
## Pulse: out PULSE_PX for the second half of every PULSE_SECONDS.
const PULSE_PX: int = 1
const PULSE_SECONDS: float = 1.0
## Above the y-sorted world sprites and LightLayer's glows (as DashedTileOutline).
const Z_INDEX: int = 5

const _TILE: int = WorldMap.TILE_SIZE

## Bounds size (the node sits at the bounds' top-left).
var _size: Vector2i = Vector2i(_TILE, _TILE)
var _time: float = 0.0
var _grow: int = 0
## Used art rect per texture and source region ("<instance id>:<region>").
static var _used_cache: Dictionary[String, Rect2i] = {}


func _init() -> void:
	name = "TargetOutline"
	visible = false
	z_index = Z_INDEX
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


## Brackets around `tile`.
func show_tile(tile: Vector2i) -> void:
	show_rect(Rect2i(tile * _TILE, Vector2i(_TILE, _TILE)))


## Brackets around `bounds` (world px). The pulse restarts when it was hidden.
func show_rect(bounds: Rect2i) -> void:
	position = Vector2(bounds.position)
	if not visible:
		visible = true
		_time = 0.0
		_grow = 0
		_size = bounds.size
		queue_redraw()
	elif bounds.size != _size:
		_size = bounds.size
		queue_redraw()


## Size of the framed bounds.
func bounds_size() -> Vector2i:
	return _size


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	var grow: int = pulse_at(_time)
	if grow != _grow:
		_grow = grow
		queue_redraw()


func _draw() -> void:
	var rects: Array[Rect2i] = bracket_rects(_size, _grow)
	for r: Rect2i in rects:
		draw_rect(Rect2(r.position + Vector2i.ONE, r.size), SHADOW_COLOR)
	for r: Rect2i in rects:
		draw_rect(Rect2(r), COLOR)


## Outward pulse in whole pixels at `time` s since shown: 0, then PULSE_PX.
static func pulse_at(time: float) -> int:
	return PULSE_PX if fposmod(time, PULSE_SECONDS) >= PULSE_SECONDS * 0.5 else 0


## The eight 1 px wide arms (cream; the shadow is each moved by (1, 1)) for bounds of
## `size` with its top-left at (0, 0), pushed out by `grow` px: per corner (top-left,
## top-right, bottom-left, bottom-right) the horizontal arm, then the vertical arm. The
## bracket lines run GAP + grow px outside the bounds.
static func bracket_rects(size: Vector2i, grow: int = 0) -> Array[Rect2i]:
	var d: int = GAP + grow + 1
	var left: int = -d
	var top: int = -d
	var right: int = size.x - 1 + d
	var bottom: int = size.y - 1 + d
	var out: Array[Rect2i] = []
	for corner: Vector2i in [Vector2i(left, top), Vector2i(right, top), Vector2i(left, bottom), Vector2i(right, bottom)]:
		var hx: int = corner.x if corner.x == left else corner.x - ARM + 1
		var vy: int = corner.y if corner.y == top else corner.y - ARM + 1
		out.append(Rect2i(hx, corner.y, ARM, 1))
		out.append(Rect2i(corner.x, vy, 1, ARM))
	return out


## World-px bounds the brackets frame for an Interaction.target() result: a resource
## node, structure or crop: its sprite's visible art merged with the tile; an NPC: its
## idle art at its drawn feet; an animal: its body as drawn (AnimalsView.bounds_of()); a
## stump or sapling: like a node; anything else (or no sprite): the tile.
static func target_bounds(target: Dictionary, world_view: WorldView, npcs_view: NpcsView = null) -> Rect2i:
	var tile: Vector2i = target.get("tile", Vector2i.ZERO)
	var tile_rect: Rect2i = Rect2i(tile * _TILE, Vector2i(_TILE, _TILE))
	var kind: StringName = SerialUtil.to_string_name(target.get("kind", Interaction.KIND_NONE))
	if kind == Interaction.KIND_NPC:
		var npc: NpcView = npcs_view.view_of(int(target.get("entity_id", 0))) if npcs_view != null else null
		if npc == null:
			return tile_rect
		var art: Rect2i = npc.visual.art_rect()
		if art.size.x <= 0 or art.size.y <= 0:
			return tile_rect
		return Rect2i(Vector2i(npc.position.round()) + art.position, art.size)
	if world_view == null:
		return tile_rect
	if kind == Interaction.KIND_ANIMAL and world_view.animals_view != null:
		var body: Rect2i = world_view.animals_view.bounds_of(int(target.get("entity_id", 0)))
		return body if body.has_area() else tile_rect
	var sprite: Sprite2D = null
	match kind:
		Interaction.KIND_NODE, Interaction.KIND_STUMP, Interaction.KIND_SAPLING:
			sprite = world_view.node_sprite(tile)
		Interaction.KIND_STRUCTURE:
			sprite = world_view.structure_sprite(tile)
		Interaction.KIND_CROP:
			sprite = world_view.crop_sprite(tile)
	if sprite == null or sprite.texture == null:
		return tile_rect
	return art_on_tile(tile, frame_size(sprite), used_rect(sprite)).merge(tile_rect)


## Bounds of art `used` (inside a frame of `frame` px) drawn the WorldView way: the
## frame standing bottom-centre on `tile` (its rest placement, ignoring effect offsets
## such as the chop wobble).
static func art_on_tile(tile: Vector2i, frame: Vector2i, used: Rect2i) -> Rect2i:
	var center_x: int = tile.x * _TILE + (_TILE >> 1)
	var top_left: Vector2i = Vector2i(center_x - (frame.x >> 1), (tile.y + 1) * _TILE - frame.y)
	return Rect2i(top_left + used.position, used.size)


## Size of the frame `sprite` shows (region, or texture split by hframes / vframes).
static func frame_size(sprite: Sprite2D) -> Vector2i:
	return Vector2i(sprite.get_rect().size)


## Visible (non-transparent) part of the frame `sprite` shows, in frame pixels; the
## whole frame when the image cannot be read (e.g. headless). Cached per texture and
## frame.
static func used_rect(sprite: Sprite2D) -> Rect2i:
	var frame: Vector2i = frame_size(sprite)
	var region: Rect2i
	if sprite.region_enabled:
		region = Rect2i(sprite.region_rect)
	else:
		region = Rect2i(sprite.frame_coords * frame, frame)
	var key: String = "%d:%s" % [sprite.texture.get_instance_id(), region]
	if _used_cache.has(key):
		return _used_cache[key]
	var used: Rect2i = Rect2i(Vector2i.ZERO, frame)
	var image: Image = sprite.texture.get_image()
	if image != null and not image.is_empty():
		if image.is_compressed():
			image = image.duplicate() as Image
			if image.decompress() != OK:
				image = null
		if image != null and Rect2i(Vector2i.ZERO, image.get_size()).encloses(region):
			var r: Rect2i = image.get_region(region).get_used_rect()
			if r.size.x > 0 and r.size.y > 0:
				used = r
	_used_cache[key] = used
	return used
