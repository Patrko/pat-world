class_name AnimalBubble
extends Node2D
## What floats above an animal: a speech bubble with an item in it (what it gives, what it
## likes to eat) or a feeling (ui/emotes.png), the hearts of a taming, or one small heart
## (it wants a baby). A lasting mark (set_mark()) shows until it is changed; a passing one
## (show_item(), show_hearts(), show_emote()) covers it for a while.
##
## The node origin is the bottom centre of what is shown; the owner moves it above the head
## (place()). Unshaded, whole pixels, redrawn only when it changes. View only.

const Z_INDEX: int = 15
const EMOTES: Texture2D = preload("res://assets/placeholder/ui/emotes.png")
const HEARTS: Texture2D = preload("res://assets/placeholder/ui/hearts.png")
const EMOTE_CELL: int = 16
const HEART_CELL: int = 9
## Columns of emotes.png (ui/emotes.json).
const EMOTE_COLUMNS: Dictionary[StringName, int] = {
	&"wave": 0, &"exclaim": 1, &"sleep": 2, &"happy": 3, &"angry": 4, &"music": 5, &"heart": 6, &"question": 7,
	&"food": 8,
}
const HEART_FULL: int = 0
const HEART_EMPTY: int = 2
## Palette: INK, WHITE, PARCHMENT (SPEC 9.1), as the emotes are drawn.
const INK: Color = Color("1a1230")
const PAPER: Color = Color("ffffff")
const PAPER_SHADE: Color = Color("f2e2c0")
## Bubble edge (outline and paper) around an icon, height of its point.
const EDGE: int = 2
const POINT: int = 3
const BOB_SECONDS: float = 1.6
const HEARTS_GAP: int = 1

const _NOTHING: int = 0
const _ITEM: int = 1
const _EMOTE: int = 2
const _HEART_ROW: int = 3
const _SMALL_HEART: int = 4


## One thing to show.
class Content:
	var kind: int = _NOTHING
	var icon: Texture2D = null
	var column: int = 0
	var full: int = 0
	var of: int = 0


static var _used: Dictionary[int, Rect2i] = {}

var _mark: StringName = AnimalLooks.MARK_NONE
var _mark_item: StringName = &""
var _lasting: Content = Content.new()
var _passing: Content = Content.new()
var _passing_left: float = 0.0
var _age: float = 0.0
var _time: float = 0.0
var _phase: float = 0.0


func _init() -> void:
	name = "Bubble"
	z_index = Z_INDEX
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unshaded: CanvasItemMaterial = CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


## Animals of a herd do not bob in step.
func set_phase(phase: float) -> void:
	_phase = phase


## The lasting mark (AnimalLooks.MARK_*); `item` = item id of MARK_PRODUCT.
func set_mark(mark: StringName, item: StringName = &"") -> void:
	if mark == _mark and item == _mark_item:
		return
	_mark = mark
	_mark_item = item
	_lasting = Content.new()
	match mark:
		AnimalLooks.MARK_PRODUCT:
			_lasting.kind = _ITEM
			_lasting.icon = icon_of(item)
		AnimalLooks.MARK_DOWN:
			_lasting.kind = _EMOTE
			_lasting.column = EMOTE_COLUMNS[&"sleep"]
		AnimalLooks.MARK_LOVE:
			_lasting.kind = _SMALL_HEART
	if _passing_left <= 0.0:
		_changed()


## The bubble with item `item` for `seconds`.
func show_item(item: StringName, seconds: float) -> void:
	var content: Content = Content.new()
	content.kind = _ITEM
	content.icon = icon_of(item)
	_pass(content, seconds)


## Emote `key` (ui/emotes.json) for `seconds`.
func show_emote(key: StringName, seconds: float) -> void:
	var content: Content = Content.new()
	content.kind = _EMOTE
	content.column = EMOTE_COLUMNS.get(key, 0)
	_pass(content, seconds)


## `full` of `of` hearts in a row for `seconds` (how far a taming is).
func show_hearts(full: int, of: int, seconds: float) -> void:
	var content: Content = Content.new()
	content.kind = _HEART_ROW
	content.of = maxi(of, 1)
	content.full = clampi(full, 0, content.of)
	_pass(content, seconds)


## Ends what is shown for a while.
func clear_passing() -> void:
	if _passing_left > 0.0:
		_passing_left = 0.0
		_changed()


## True while a passing thing shows.
func is_passing() -> bool:
	return _passing_left > 0.0


func mark() -> StringName:
	return _mark


## Hearts shown as (full, of); zero when none are.
func hearts_shown() -> Vector2i:
	return Vector2i(_passing.full, _passing.of) if is_passing() and _passing.kind == _HEART_ROW else Vector2i.ZERO


## One frame: above the art row `top` (feet-relative, negative).
func place(top: int, delta: float) -> void:
	if _passing_left > 0.0:
		_passing_left -= delta
		if _passing_left <= 0.0:
			_changed()
	if not visible:
		return
	_time += delta
	_age += delta
	position = Vector2(0, top - 1 + NpcRules.bob_offset(_time, BOB_SECONDS, _phase) + EnemyMarker.pop_offset(_age))


func _pass(content: Content, seconds: float) -> void:
	_passing = content
	_passing_left = seconds
	_changed()


func _changed() -> void:
	visible = _shown().kind != _NOTHING
	_age = 0.0
	queue_redraw()


func _shown() -> Content:
	return _passing if _passing_left > 0.0 else _lasting


static func icon_of(item: StringName) -> Texture2D:
	var def: ItemDef = ContentDB.item(item)
	return UiAssets.item_icon(def.icon) if def != null else null


## Visible part of icon `texture` (the whole of it when its image cannot be read).
static func used_part(texture: Texture2D) -> Rect2i:
	var key: int = texture.get_instance_id()
	if not _used.has(key):
		var rect: Rect2i = Rect2i(Vector2i.ZERO, Vector2i(texture.get_size()))
		var image: Image = texture.get_image()
		if image != null and not image.is_empty():
			var used: Rect2i = image.get_used_rect()
			if used.size.x > 0:
				rect = used
		_used[key] = rect
	return _used[key]


## Body of a bubble around `inner` px, its point ending at (0, 0): even width, so that it is
## centred.
static func body_rect(inner: Vector2i) -> Rect2i:
	var size: Vector2i = inner + Vector2i.ONE * 2 * EDGE
	size.x += size.x % 2
	return Rect2i(-(size.x >> 1), -size.y - POINT + 1, size.x, size.y)


func _draw() -> void:
	var content: Content = _shown()
	match content.kind:
		_ITEM:
			_draw_item(content.icon)
		_EMOTE:
			draw_texture_rect_region(EMOTES, Rect2(-EMOTE_CELL * 0.5, -EMOTE_CELL, EMOTE_CELL, EMOTE_CELL),
					Rect2(content.column * EMOTE_CELL, 0, EMOTE_CELL, EMOTE_CELL))
		_HEART_ROW:
			var step: int = HEART_CELL + HEARTS_GAP
			var left: int = -((content.of * step - HEARTS_GAP + 1) >> 1)
			for i: int in content.of:
				_draw_heart(Vector2(left + i * step, -HEART_CELL), HEART_FULL if i < content.full else HEART_EMPTY)
		_SMALL_HEART:
			_draw_heart(Vector2(-5, -HEART_CELL), HEART_FULL)


func _draw_heart(at: Vector2, column: int) -> void:
	draw_texture_rect_region(HEARTS, Rect2(at, Vector2(HEART_CELL, HEART_CELL)),
			Rect2(column * HEART_CELL, 0, HEART_CELL, HEART_CELL))


func _draw_item(icon: Texture2D) -> void:
	if icon == null:
		return
	var part: Rect2i = used_part(icon)
	var body: Rect2 = Rect2(body_rect(part.size))
	draw_rect(body.grow_individual(-1, 0, -1, 0), INK)
	draw_rect(body.grow_individual(0, -1, 0, -1), INK)
	draw_rect(body.grow(-1), PAPER)
	draw_rect(Rect2(body.position.x + 1, body.end.y - 2, body.size.x - 2, 1), PAPER_SHADE)
	# The point: 4, 2 px of paper in ink.
	draw_rect(Rect2(-2, body.end.y - 1, 4, 1), PAPER)
	draw_rect(Rect2(-2, body.end.y, 4, 1), INK)
	draw_rect(Rect2(-1, body.end.y, 2, 1), PAPER)
	draw_rect(Rect2(-1, body.end.y + 1, 2, 1), INK)
	var at: Vector2 = body.position + Vector2(floorf((body.size.x - part.size.x) * 0.5), EDGE)
	draw_texture_rect_region(icon, Rect2(at, part.size), Rect2(part))
