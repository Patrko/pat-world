class_name FxSprites
extends RefCounted
## A fixed pool of Sprite2Ds for task 14's short-lived sprite effects, created once
## under `parent` and reused (a full pool takes over the oldest):
## - ghosts (copies of a world sprite that is already gone or changed): a felled tree
##   squashing down and leaning away, a rock crumbling flat, a removed structure
##   shrinking out, a harvested crop popping up; whole-pixel rects (FeedbackRules
##   poses), fading. Put the ghost pool under WorldView.entities_root so ghosts sort
##   with the world (they keep the original sort point).
## - strips: one-shot fx strips (assets/placeholder/fx, 16x16 cells, anchor centre:
##   dust_puff, pickup_sparkle, water_splash) at FPS.
## - flyers: an item icon flying along FeedbackRules.fly_point() into a moving target
##   (`target_point`, e.g. the player's chest), then a pickup sparkle there.
## Advance once per frame. View only.

const GHOST_FALL: int = 0
const GHOST_CRUMBLE: int = 1
const GHOST_SHRINK: int = 2
const GHOST_HARVEST: int = 3
const STRIP: int = 4
const FLYER: int = 5

const STRIP_FPS: float = 15.0
const ARRIVAL_FX: StringName = &"pickup_sparkle"


class Fx:
	extends RefCounted
	var sprite: Sprite2D = null
	var active: bool = false
	var kind: int = 0
	## Seconds since start; negative while delayed (flyers).
	var t: float = 0.0
	var dir: int = 1
	var base_rect: Rect2i = Rect2i()
	var from: Vector2 = Vector2.ZERO
	var frames: int = 1
	var serial: int = 0


## () -> Vector2: where flyers go (world px). Unset: they go to `from`.
var target_point: Callable = Callable()
## Pool for arrival sparkles of flyers (null: this pool).
var arrival_pool: FxSprites = null
var _fx: Array[Fx] = []
var _serial: int = 0


func _init(parent: Node, capacity: int, z: int = 0) -> void:
	for i: int in maxi(capacity, 1):
		var f: Fx = Fx.new()
		var s: Sprite2D = Sprite2D.new()
		s.name = "Fx%d" % i
		s.centered = false
		s.visible = false
		s.z_index = z
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if parent != null:
			parent.add_child(s)
		f.sprite = s
		_fx.append(f)


func capacity() -> int:
	return _fx.size()


func active_count() -> int:
	var n: int = 0
	for f: Fx in _fx:
		if f.active:
			n += 1
	return n


## All records (tests).
func records() -> Array[Fx]:
	return _fx


## A ghost of `kind` showing `frame` of `texture` (hframes x 1 sheet) placed like a
## WorldView sprite: `position` = sort point, `offset` = its non-centred offset.
func ghost(kind: int, texture: Texture2D, hframes: int, frame: int, position: Vector2, offset: Vector2,
		dir: int = 1) -> Fx:
	if texture == null:
		return null
	var f: Fx = _take()
	f.kind = kind
	f.dir = dir
	var s: Sprite2D = f.sprite
	s.texture = texture
	s.hframes = maxi(hframes, 1)
	s.vframes = 1
	s.frame = clampi(frame, 0, s.hframes - 1)
	s.position = position
	s.offset = offset
	s.scale = Vector2.ONE
	s.modulate = Color.WHITE
	s.centered = false
	var r: Rect2 = s.get_rect()
	f.base_rect = Rect2i(Vector2i(r.position.round()), Vector2i(r.size.round()))
	s.visible = true
	return f


## A ghost copying `source` (texture, frames, placement).
func ghost_of(kind: int, source: Sprite2D, dir: int = 1) -> Fx:
	if source == null:
		return null
	return ghost(kind, source.texture, source.hframes, source.frame, source.position, source.offset, dir)


## A one-shot strip `id` centred at `at` (whole px); null when the strip is missing.
func strip(id: StringName, at: Vector2, fps: float = STRIP_FPS) -> Fx:
	var tex: Texture2D = FxStrip.texture_of(id)
	if tex == null:
		return null
	var f: Fx = _take()
	f.kind = STRIP
	f.frames = FxStrip.frame_count(id)
	f.from = Vector2(fps, 0.0)
	var s: Sprite2D = f.sprite
	s.texture = tex
	s.hframes = f.frames
	s.vframes = 1
	s.frame = 0
	s.scale = Vector2.ONE
	s.modulate = Color.WHITE
	s.centered = true
	s.offset = Vector2.ZERO
	s.position = InterpolatedBody.pixel_round(at)
	s.visible = true
	return f


## An icon flying from `from` into target_point() after `delay` s.
func fly(texture: Texture2D, from: Vector2, delay: float = 0.0) -> Fx:
	if texture == null:
		return null
	var f: Fx = _take()
	f.kind = FLYER
	f.t = -maxf(delay, 0.0)
	f.from = from
	var s: Sprite2D = f.sprite
	s.texture = texture
	s.hframes = 1
	s.vframes = 1
	s.frame = 0
	s.scale = Vector2.ONE
	s.modulate = Color.WHITE
	s.centered = true
	s.offset = Vector2.ZERO
	s.position = InterpolatedBody.pixel_round(from)
	s.visible = f.t >= 0.0
	return f


## One frame.
func advance(delta: float) -> void:
	for f: Fx in _fx:
		if not f.active:
			continue
		f.t += delta
		match f.kind:
			STRIP:
				var index: int = int(f.t * f.from.x)
				if index >= f.frames:
					_end(f)
				else:
					f.sprite.frame = index
			FLYER:
				_advance_flyer(f)
			_:
				_advance_ghost(f)


func _advance_flyer(f: Fx) -> void:
	if f.t < 0.0:
		return
	var to: Vector2 = f.from
	if target_point.is_valid():
		to = target_point.call()
	var u: float = f.t / FeedbackRules.FLY_SECONDS
	if u >= 1.0:
		_end(f)
		var pool: FxSprites = arrival_pool if arrival_pool != null else self
		pool.strip(ARRIVAL_FX, to)
		return
	f.sprite.visible = true
	f.sprite.position = FeedbackRules.fly_point(f.from, to, u)


func _advance_ghost(f: Fx) -> void:
	var rect: Rect2i = f.base_rect
	var alpha: float = 1.0
	var done: float = 0.0
	match f.kind:
		GHOST_FALL:
			done = FeedbackRules.FELL_SECONDS
			rect = FeedbackRules.fell_rect(f.base_rect, f.t, f.dir)
			alpha = FeedbackRules.fell_alpha(f.t)
		GHOST_CRUMBLE:
			done = FeedbackRules.CRUMBLE_SECONDS
			rect = FeedbackRules.crumble_rect(f.base_rect, f.t)
			alpha = FeedbackRules.crumble_alpha(f.t)
		GHOST_SHRINK:
			done = FeedbackRules.SHRINK_SECONDS
			rect = FeedbackRules.shrink_rect(f.base_rect, f.t)
			alpha = FeedbackRules.shrink_alpha(f.t)
		GHOST_HARVEST:
			done = FeedbackRules.HARVEST_SECONDS
			rect = FeedbackRules.harvest_rect(f.base_rect, f.t)
			alpha = FeedbackRules.harvest_alpha(f.t)
	if f.t >= done:
		_end(f)
		return
	SpriteEffects.set_rect(f.sprite, f.base_rect, rect)
	f.sprite.modulate.a = alpha


func _end(f: Fx) -> void:
	f.active = false
	f.sprite.visible = false


func _take() -> Fx:
	_serial += 1
	var chosen: Fx = null
	for f: Fx in _fx:
		if not f.active:
			chosen = f
			break
	if chosen == null:
		chosen = _fx[0]
		for f: Fx in _fx:
			if f.serial < chosen.serial:
				chosen = f
	chosen.active = true
	chosen.t = 0.0
	chosen.serial = _serial
	return chosen
