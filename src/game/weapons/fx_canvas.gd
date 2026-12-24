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
## - cracks(): cracks in the ground that stay a moment and fade;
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
## Pictures of cracks made per size.
const CRACK_KINDS: int = 3
## Alpha steps of everything that fades (no smooth gradients).
const FADE_STEPS: float = 4.0
## Positions of a turning ring of dashes between one dash and the next.
const TURNS: int = 8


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
	var bolt: BoltShape = null


static var _cracks: Dictionary[Vector2i, Texture2D] = {}
static var _rings: Dictionary[Vector2i, Texture2D] = {}
static var _dashes: Dictionary[Vector3i, PackedVector2Array] = {}

## All records; those that live or wait, and those to take.
var _items: Array[Item] = []
var _active: Array[Item] = []
var _free: Array[Item] = []
var _serial: int = 0
var _was_drawn: bool = false
## Microseconds of all drawing since the bench last set it to 0.
static var draw_usec: int = 0


func _init(capacity: int = 64, unshaded: bool = false) -> void:
	name = "FxCanvas"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i: int in maxi(capacity, 1):
		var item: Item = Item.new()
		_items.append(item)
		_free.push_front(item)
	if unshaded:
		var light: CanvasItemMaterial = CanvasItemMaterial.new()
		light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = light


func capacity() -> int:
	return _items.size()


## Records that live or wait for their start.
func active_count() -> int:
	return _active.size()


## All records (tests).
func items() -> Array[Item]:
	return _items


## Ends everything at once (the world was replaced).
func clear() -> void:
	for item: Item in _active:
		_drop(item)
	_active.clear()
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
func cracks(at: Vector2, radius: float, color: Color, seconds: float, delay: float = 0.0) -> Item:
	var size: int = ceili(radius) + 2
	var item: Item = image(crack_texture(size, _serial % CRACK_KINDS), at, -Vector2(size, size), color, seconds, 1.0, delay)
	item.fade_from = 0.5
	return item


## Picture `kind` of white cracks, `size` px from the middle to each side; made once.
static func crack_texture(size: int, kind: int) -> Texture2D:
	var key: Vector2i = Vector2i(size, kind)
	if _cracks.has(key):
		return _cracks[key]
	var picture: Image = Image.create_empty(size * 2 + 1, size * 2 + 1, false, Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 31 + kind
	var radius: float = float(size - 2)
	var flat: Vector2 = Vector2(1.0, 0.7)
	# None straight down: below a body it would look like a leg.
	var rays: int = 7
	for i: int in rays:
		var angle: float = TAU * (float(i) + 0.25 + rng.randf_range(-0.2, 0.2)) / float(rays)
		var end: Vector2 = Vector2.from_angle(angle) * radius * rng.randf_range(0.6, 1.0) * flat
		var way: Array[Vector2i] = BoltShape.bent(Vector2.from_angle(angle) * radius * 0.25 * flat, end, rng, 3.0)
		var fork: Vector2i = way[way.size() >> 1]
		way.append_array(Telegraph.pixel_line(fork, fork + Vector2i((Vector2.from_angle(angle + 0.8) * radius * 0.25).round())))
		for cell: Vector2i in way:
			picture.set_pixelv((cell + Vector2i(size, size)).clamp(Vector2i.ZERO, Vector2i(size, size) * 2), Color.WHITE)
	_cracks[key] = ImageTexture.create_from_image(picture)
	return _cracks[key]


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
	if _active.is_empty():
		if _was_drawn:
			_was_drawn = false
			queue_redraw()
		return
	var kept: int = 0
	for item: Item in _active:
		item.t += delta
		if item.t >= item.life:
			_drop(item)
			continue
		if item.t > 0.0 and item.velocity != Vector2.ZERO:
			item.at += item.velocity * delta
		_active[kept] = item
		kept += 1
	_active.resize(kept)
	_was_drawn = true
	queue_redraw()


func _take(kind: int, at: Vector2, seconds: float, delay: float) -> Item:
	var out: Item = null
	if _free.is_empty():
		# The oldest gives way (records are kept in the order they started).
		out = _active.pop_front()
	else:
		out = _free.pop_back()
	_active.append(out)
	_serial += 1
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


## Lets `item` go; the caller takes it out of _active.
func _drop(item: Item) -> void:
	item.active = false
	item.bolt = null
	item.texture = null
	_free.append(item)


## Opacity at `part_done` (0..1) of a life that fades after `fade_from`, in FADE_STEPS steps.
static func fade(part_done: float, fade_from: float) -> float:
	if part_done <= fade_from or fade_from >= 1.0:
		return 1.0
	return ceilf((1.0 - (part_done - fade_from) / (1.0 - fade_from)) * FADE_STEPS) / FADE_STEPS


func _draw() -> void:
	var start: int = Time.get_ticks_usec()
	for item: Item in _active:
		if item.t >= 0.0:
			_draw_item(item)
	draw_usec += Time.get_ticks_usec() - start


func _draw_item(item: Item) -> void:
	var done: float = item.t / item.life
	var color: Color = item.color
	if done > item.fade_from:
		color.a *= fade(done, item.fade_from)
	var at: Vector2 = InterpolatedBody.pixel_round(item.at) if item.velocity != Vector2.ZERO else item.at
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
			var half: Vector2 = Vector2(0.5, 0.5)
			draw_line(item.at.lerp(item.to, done).round() + half, item.to + half, color, item.width, false)
		BOLT:
			item.bolt.draw_on(self, done)
		IMAGE:
			draw_texture_rect(item.texture, Rect2(at + item.to, item.texture.get_size() * item.scale), false, color)


## A circle on `canvas`, whole (`gaps` 0) or in `gaps` dashes turned by `turn` radians.
static func draw_ring(canvas: CanvasItem, at: Vector2, radius: float, color: Color, width: float, gaps: int,
		turn: float) -> void:
	if radius < 1.0:
		return
	if gaps <= 0:
		var picture: Texture2D = ring_texture(int(radius), int(width))
		canvas.draw_texture(picture, at - (picture.get_size() * 0.5).floor(), color)
		return
	canvas.draw_set_transform(at)
	canvas.draw_multiline(_dashes_of(int(radius), gaps, turn), color, width, false)
	canvas.draw_set_transform(Vector2.ZERO)


## A white circle line of `radius` px, `width` px thick inwards; made once per size.
static func ring_texture(radius: int, width: int) -> Texture2D:
	var key: Vector2i = Vector2i(radius, width)
	if _rings.has(key):
		return _rings[key]
	var picture: Image = Image.create_empty(radius * 2 + 1, radius * 2 + 1, false, Image.FORMAT_RGBA8)
	var middle: Vector2i = Vector2i(radius, radius)
	for line: int in mini(maxi(width, 1), radius):
		var steps: int = maxi((radius - line) * 9, 8)
		for i: int in steps:
			picture.set_pixelv(middle + Vector2i((Vector2.from_angle(TAU * float(i) / float(steps)) * float(radius - line)).round()), Color.WHITE)
	_rings[key] = ImageTexture.create_from_image(picture)
	return _rings[key]


## The dashes of a ring as pairs of points; kept, for the few radii and TURNS positions.
static func _dashes_of(radius: int, gaps: int, turn: float) -> PackedVector2Array:
	var step: float = TAU / float(gaps)
	var position_now: int = int(fposmod(turn, step) / step * float(TURNS))
	var key: Vector3i = Vector3i(radius, gaps, position_now)
	if _dashes.has(key):
		return _dashes[key]
	var out: PackedVector2Array = PackedVector2Array()
	var parts: int = maxi(2, int(radius * step * 0.3))
	for i: int in gaps:
		var start: float = step * (float(i) + float(position_now) / float(TURNS))
		for k: int in parts:
			out.append(Vector2.from_angle(start + step * 0.6 * float(k) / float(parts)) * float(radius))
			out.append(Vector2.from_angle(start + step * 0.6 * float(k + 1) / float(parts)) * float(radius))
	_dashes[key] = out
	return out
