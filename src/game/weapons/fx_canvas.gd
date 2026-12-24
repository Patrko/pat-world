class_name FxCanvas
extends Node2D
## Short effects drawn by one node: a fixed pool of records, made once and reused (a full
## pool takes over the oldest), so any number of explosions, trails and rings allocates no
## nodes and nothing can leak. Everything is drawn on whole pixels at the world's pixel size.
##
## - strip(): an FxSheet once through; decal(): one frame that stays and fades in steps;
## - ring(): a circle growing or shrinking, `gaps` > 0 = broken into that many dashes;
## - disc(): a filled circle that fades (flashes: the caller asks AccessOptions first);
## - streak(): a line that shortens towards its end; bolt(): lightning (BoltShape);
## - cracks(): cracks in the ground that stay a moment;
## - image(): a texture that fades (afterimages, a thrown item).
## Every record may start later (`delay`) and drift (`velocity`). `unshaded` = neither the
## night nor a light changes it (fire, magic). The owner calls advance() once per frame; it
## redraws only while something lives. View only.

const STRIP: int = 0
const DECAL: int = 1
const RING: int = 2
const DISC: int = 3
const STREAK: int = 4
const BOLT: int = 5
const IMAGE: int = 6
const CRACKS: int = 7
## Alpha steps of everything that fades (no smooth gradients).
const FADE_STEPS: float = 4.0


class Item:
	extends RefCounted
	var active: bool = false
	var kind: int = STRIP
	## Seconds since the start; negative = not yet.
	var t: float = 0.0
	var life: float = 0.1
	var at: Vector2 = Vector2.ZERO
	var to: Vector2 = Vector2.ZERO
	var velocity: Vector2 = Vector2.ZERO
	var sheet: FxSheet = null
	var texture: Texture2D = null
	var frame: int = 0
	var count: int = 1
	var fps: float = 15.0
	var color: Color = Color.WHITE
	var from_radius: float = 0.0
	var to_radius: float = 0.0
	var width: float = 1.0
	var gaps: int = 0
	## Part of the life after which it fades.
	var fade_from: float = 0.5
	var scale: float = 1.0
	## Pixels of cracks.
	var cells: PackedVector2Array = PackedVector2Array()
	var bolt: BoltShape = null
	var serial: int = 0


var _items: Array[Item] = []
var _serial: int = 0
var _alive: int = 0
var _was_drawn: bool = false


func _init(capacity: int = 64, unshaded: bool = false) -> void:
	name = "FxCanvas"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i: int in maxi(capacity, 1):
		_items.append(Item.new())
	if unshaded:
		var light: CanvasItemMaterial = CanvasItemMaterial.new()
		light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = light


func capacity() -> int:
	return _items.size()


## Records that live or wait for their start.
func active_count() -> int:
	return _alive


## All records (tests).
func items() -> Array[Item]:
	return _items


## Ends everything at once (the world was replaced).
func clear() -> void:
	for item: Item in _items:
		item.active = false
		item.bolt = null
		item.texture = null
	_alive = 0
	queue_redraw()


## Effect strip `id` once through at `at`, from frame `first`; `fps` 0 = its own speed.
func strip(id: StringName, at: Vector2, delay: float = 0.0, fps: float = 0.0, first: int = 0) -> Item:
	var sheet: FxSheet = FxSheet.of(id)
	if sheet == null:
		return null
	var item: Item = _take(STRIP, at, 0.1, delay)
	item.sheet = sheet
	item.frame = clampi(first, 0, sheet.frames - 1)
	item.count = sheet.frames - item.frame
	item.fps = fps if fps > 0.0 else maxf(sheet.fps, 1.0)
	item.life = float(item.count) / item.fps
	item.fade_from = 1.0
	return item


## Frames `first` .. `first` + `count` - 1 of `id`, spread over `seconds`.
func part(id: StringName, at: Vector2, first: int, count: int, seconds: float, delay: float = 0.0) -> Item:
	var item: Item = strip(id, at, delay, 0.0, first)
	if item != null:
		item.count = clampi(count, 1, item.count)
		item.life = maxf(seconds, 0.01)
		item.fps = float(item.count) / item.life
	return item


## Frame `frame` of `id` for `seconds`, fading after `fade_from` (part of them).
func decal(id: StringName, frame: int, at: Vector2, seconds: float, fade_from: float = 0.5, delay: float = 0.0) -> Item:
	var item: Item = part(id, at, frame, 1, seconds, delay)
	if item != null:
		item.kind = DECAL
		item.fade_from = fade_from
	return item


func ring(at: Vector2, from_radius: float, to_radius: float, color: Color, width: float, seconds: float,
		delay: float = 0.0, gaps: int = 0) -> Item:
	var item: Item = _take(RING, at, seconds, delay)
	item.from_radius = from_radius
	item.to_radius = to_radius
	item.color = color
	item.width = width
	item.gaps = gaps
	return item


func disc(at: Vector2, radius: float, color: Color, seconds: float, delay: float = 0.0) -> Item:
	var item: Item = _take(DISC, at, seconds, delay)
	item.from_radius = radius
	item.to_radius = radius
	item.color = color
	item.fade_from = 0.3
	return item


## A line from `at` (its tail, which catches up) to `to`.
func streak(at: Vector2, to: Vector2, color: Color, width: float, seconds: float, delay: float = 0.0) -> Item:
	var item: Item = _take(STREAK, at, seconds, delay)
	item.to = to
	item.color = color
	item.width = width
	return item


func bolt(shape: BoltShape, seconds: float) -> Item:
	var item: Item = _take(BOLT, Vector2.ZERO, seconds, 0.0)
	item.bolt = shape
	item.fade_from = 1.0
	return item


## Bent cracks from `at` outwards to about `radius` px.
func cracks(at: Vector2, radius: float, color: Color, seconds: float, rng: RandomNumberGenerator, delay: float = 0.0) -> Item:
	var item: Item = _take(CRACKS, at, seconds, delay)
	item.color = color
	item.cells = PackedVector2Array()
	var rays: int = 7
	for i: int in rays:
		var angle: float = TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(rays)
		var flat: Vector2 = Vector2(1.0, 0.7)
		var end: Vector2 = Vector2.from_angle(angle) * radius * rng.randf_range(0.6, 1.0) * flat
		var way: Array[Vector2i] = BoltShape.bent(Vector2.from_angle(angle) * radius * 0.25 * flat, end, rng, 3.0)
		var fork: Vector2i = way[way.size() >> 1]
		way.append_array(Telegraph.pixel_line(fork, fork + Vector2i((Vector2.from_angle(angle + 0.8) * radius * 0.25).round())))
		for cell: Vector2i in way:
			item.cells.append(Vector2(cell))
	return item


## `texture` with its top-left corner `offset` px from `at`, in `color`, fading.
func image(texture: Texture2D, at: Vector2, offset: Vector2, color: Color, seconds: float, scale_by: float = 1.0,
		delay: float = 0.0) -> Item:
	if texture == null:
		return null
	var item: Item = _take(IMAGE, at, seconds, delay)
	item.texture = texture
	item.to = offset
	item.color = color
	item.scale = scale_by
	item.fade_from = 0.0
	return item


func advance(delta: float) -> void:
	if _alive == 0:
		if _was_drawn:
			_was_drawn = false
			queue_redraw()
		return
	for item: Item in _items:
		if not item.active:
			continue
		item.t += delta
		if item.t >= item.life:
			_release(item)
		elif item.t > 0.0:
			item.at += item.velocity * delta
	_was_drawn = true
	queue_redraw()


func _take(kind: int, at: Vector2, seconds: float, delay: float) -> Item:
	var out: Item = null
	for item: Item in _items:
		if not item.active:
			out = item
			break
		if out == null or item.serial < out.serial:
			out = item
	if not out.active:
		_alive += 1
	_serial += 1
	out.serial = _serial
	out.active = true
	out.kind = kind
	out.t = -maxf(delay, 0.0)
	out.life = maxf(seconds, 0.01)
	out.at = InterpolatedBody.pixel_round(at)
	out.velocity = Vector2.ZERO
	out.color = Color.WHITE
	out.scale = 1.0
	out.fade_from = 0.5
	out.sheet = null
	out.texture = null
	out.bolt = null
	return out


func _release(item: Item) -> void:
	item.active = false
	item.bolt = null
	item.texture = null
	_alive -= 1


## Opacity at `part_done` (0..1) of a life that fades after `fade_from`, in FADE_STEPS steps.
static func fade(part_done: float, fade_from: float) -> float:
	if part_done <= fade_from or fade_from >= 1.0:
		return 1.0
	return ceilf((1.0 - (part_done - fade_from) / (1.0 - fade_from)) * FADE_STEPS) / FADE_STEPS


func _draw() -> void:
	if _alive == 0:
		return
	for item: Item in _items:
		if item.active and item.t >= 0.0:
			_draw_item(item)


func _draw_item(item: Item) -> void:
	var done: float = item.t / item.life
	var color: Color = Color(item.color, item.color.a * fade(done, item.fade_from))
	var at: Vector2 = InterpolatedBody.pixel_round(item.at)
	match item.kind:
		STRIP, DECAL:
			var index: int = item.frame + mini(int(item.t * item.fps), item.count - 1)
			draw_texture_rect_region(item.sheet.texture, Rect2(at - Vector2(item.sheet.anchor) * item.scale,
					Vector2(item.sheet.cell) * item.scale), item.sheet.region(index), color)
		RING:
			var eased: float = 1.0 - (1.0 - done) * (1.0 - done)
			draw_ring(self, at, roundf(lerpf(item.from_radius, item.to_radius, eased)), color, item.width, item.gaps, 0.0)
		DISC:
			draw_circle(at, item.from_radius, color, true, -1.0, false)
		STREAK:
			var tail: Vector2 = item.at.lerp(item.to, done)
			for p: Vector2i in Telegraph.pixel_line(Vector2i(tail.round()), Vector2i(item.to.round())):
				draw_rect(Rect2(Vector2(p), Vector2(1.0, item.width)), color)
		BOLT:
			item.bolt.draw_on(self, done)
		CRACKS:
			for cell: Vector2 in item.cells:
				draw_rect(Rect2(at + cell, Vector2.ONE), color)
		IMAGE:
			draw_texture_rect(item.texture, Rect2(at + item.to, item.texture.get_size() * item.scale), false, color)


## A circle on `canvas`, whole (`gaps` 0) or in `gaps` dashes turned by `turn` radians.
static func draw_ring(canvas: CanvasItem, at: Vector2, radius: float, color: Color, width: float, gaps: int,
		turn: float) -> void:
	if radius < 1.0:
		return
	if gaps <= 0:
		canvas.draw_arc(at, radius, 0.0, TAU, maxi(16, int(radius * 1.5)), color, width, false)
		return
	var step: float = TAU / float(gaps)
	var points: int = maxi(3, int(radius * step * 0.6))
	for i: int in gaps:
		canvas.draw_arc(at, radius, turn + step * float(i), turn + step * (float(i) + 0.6), points, color, width, false)
