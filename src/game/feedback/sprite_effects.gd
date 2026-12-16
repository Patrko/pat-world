class_name SpriteEffects
extends RefCounted
## Short whole-pixel effects on sprites WorldView owns (resource nodes, structures,
## crops), task 14: node-hit wobble, grow pop, placement squash-stretch and the 1 px
## door / chest nudge. Effects address their sprite by (target kind, tile) through
## `lookup` every frame, so a sprite WorldView frees or re-textures mid-effect simply
## ends it (scale reset, offset left as WorldView set it). Effects start lazily on the
## first advance(), after every GameServer handler of the frame ran (main.gd swaps
## node textures in its own handlers), and capture the sprite's offset and frame rect
## then; they put the offset back when done. Sprites must be non-centred (WorldView's
## are).
##
## A fixed pool of CAPACITY records, allocated once; a new effect on a target that has
## one replaces it (the old one is restored first), a full pool reuses the oldest.
## View only: never changes state.

const TARGET_NODE: int = 0
const TARGET_STRUCTURE: int = 1
const TARGET_CROP: int = 2

const FX_WOBBLE: int = 0
const FX_WOBBLE_WEAK: int = 1
const FX_POP: int = 2
const FX_PLACE: int = 3
## 1 px shorter for FeedbackRules.NUDGE_SECONDS (door toggled, chest closed).
const FX_SQUASH: int = 4
## 1 px taller for FeedbackRules.NUDGE_SECONDS (chest lid pop).
const FX_STRETCH: int = 5

const CAPACITY: int = 64


class Effect:
	extends RefCounted
	var active: bool = false
	var target: int = 0
	var tile: Vector2i = Vector2i.ZERO
	var kind: int = 0
	## Seconds since start; negative while delayed.
	var t: float = 0.0
	var started: bool = false
	var dir: int = 1
	## Frame shown while delayed (-1 = leave), frame set at the start (-1 = leave).
	var hold_frame: int = -1
	var final_frame: int = -1
	var base_offset: Vector2 = Vector2.ZERO
	var base_rect: Rect2i = Rect2i()
	var texture: Texture2D = null
	## Start order, for reusing the oldest.
	var serial: int = 0


## (target: int, tile: Vector2i) -> Sprite2D or null.
var lookup: Callable = Callable()
var _effects: Array[Effect] = []
var _serial: int = 0


func _init(p_lookup: Callable = Callable(), capacity: int = CAPACITY) -> void:
	lookup = p_lookup
	for i: int in maxi(capacity, 1):
		_effects.append(Effect.new())


## Length of effect `kind` in seconds.
static func duration_of(kind: int) -> float:
	match kind:
		FX_WOBBLE, FX_WOBBLE_WEAK:
			return FeedbackRules.wobble_seconds()
		FX_POP:
			return FeedbackRules.POP_SECONDS
		FX_PLACE:
			return FeedbackRules.PLACE_SECONDS
	return FeedbackRules.NUDGE_SECONDS


## Starts effect `kind` on the sprite of (`target`, `tile`) after `delay` s; `dir` is
## the wobble's away side; `hold_frame` is shown while delayed and `final_frame` set
## when it starts (-1: leave the frame alone). Returns the record.
func start(target: int, tile: Vector2i, kind: int, delay: float = 0.0, dir: int = 1,
		hold_frame: int = -1, final_frame: int = -1) -> Effect:
	var e: Effect = _find(target, tile)
	if e != null:
		_restore(e)
	else:
		e = _free_record()
	_serial += 1
	e.active = true
	e.target = target
	e.tile = tile
	e.kind = kind
	e.t = -maxf(delay, 0.0)
	e.started = false
	e.dir = dir
	e.hold_frame = hold_frame
	e.final_frame = final_frame
	e.texture = null
	e.serial = _serial
	return e


## Ends the effect on (`target`, `tile`), if any, putting the sprite back.
func stop(target: int, tile: Vector2i) -> void:
	var e: Effect = _find(target, tile)
	if e != null:
		_restore(e)


## The running effect on (`target`, `tile`), or null.
func effect_on(target: int, tile: Vector2i) -> Effect:
	return _find(target, tile)


func active_count() -> int:
	var n: int = 0
	for e: Effect in _effects:
		if e.active:
			n += 1
	return n


func capacity() -> int:
	return _effects.size()


## One frame.
func advance(delta: float) -> void:
	for e: Effect in _effects:
		if not e.active:
			continue
		var sprite: Sprite2D = _sprite(e)
		if sprite == null:
			e.active = false
			continue
		if e.t < 0.0:
			e.t += delta
			if e.t < 0.0:
				if e.hold_frame >= 0:
					sprite.frame = e.hold_frame
				continue
		if not e.started:
			_begin(e, sprite)
		elif sprite.texture != e.texture:
			sprite.scale = Vector2.ONE
			e.active = false
			continue
		else:
			e.t += delta
		if e.t >= duration_of(e.kind):
			_restore(e)
			continue
		_apply(e, sprite)


func _begin(e: Effect, sprite: Sprite2D) -> void:
	e.started = true
	if e.final_frame >= 0:
		sprite.frame = e.final_frame
	e.texture = sprite.texture
	e.base_offset = sprite.offset
	var r: Rect2 = sprite.get_rect()
	e.base_rect = Rect2i(Vector2i(r.position.round()), Vector2i(r.size.round()))
	e.t = maxf(e.t, 0.0)


func _apply(e: Effect, sprite: Sprite2D) -> void:
	match e.kind:
		FX_WOBBLE, FX_WOBBLE_WEAK:
			sprite.scale = Vector2.ONE
			sprite.offset = e.base_offset + Vector2(FeedbackRules.wobble_px(e.t, e.dir, e.kind == FX_WOBBLE), 0)
		FX_POP:
			var k: float = FeedbackRules.pop_scale(e.t)
			set_rect(sprite, e.base_rect, FeedbackRules.pixel_rect(e.base_rect, Vector2(k, k)))
		FX_PLACE:
			set_rect(sprite, e.base_rect, FeedbackRules.pixel_rect(e.base_rect, FeedbackRules.place_scale(e.t)))
		FX_SQUASH, FX_STRETCH:
			set_rect(sprite, e.base_rect, FeedbackRules.nudge_rect(e.base_rect, e.kind == FX_STRETCH))


## Draws non-centred `sprite`, whose unscaled rect is `base`, as `rect` (whole px).
static func set_rect(sprite: Sprite2D, base: Rect2i, rect: Rect2i) -> void:
	if rect.size.x <= 0 or rect.size.y <= 0 or base.size.x <= 0 or base.size.y <= 0:
		sprite.scale = Vector2(0.0001, 0.0001)
		return
	var s: Vector2 = Vector2(rect.size) / Vector2(base.size)
	sprite.scale = s
	sprite.offset = Vector2(rect.position) / s


func _restore(e: Effect) -> void:
	e.active = false
	if not e.started:
		return
	var sprite: Sprite2D = _sprite(e)
	if sprite == null:
		return
	sprite.scale = Vector2.ONE
	if sprite.texture == e.texture:
		sprite.offset = e.base_offset


func _sprite(e: Effect) -> Sprite2D:
	if not lookup.is_valid():
		return null
	var s: Variant = lookup.call(e.target, e.tile)
	if s == null or not is_instance_valid(s):
		return null
	return s as Sprite2D


func _find(target: int, tile: Vector2i) -> Effect:
	for e: Effect in _effects:
		if e.active and e.target == target and e.tile == tile:
			return e
	return null


func _free_record() -> Effect:
	var oldest: Effect = _effects[0]
	for e: Effect in _effects:
		if not e.active:
			return e
		if e.serial < oldest.serial:
			oldest = e
	_restore(oldest)
	return oldest
