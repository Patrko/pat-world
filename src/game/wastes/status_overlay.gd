class_name StatusOverlay
extends Node2D
## The status effects (StatusEffects) on one body: a looping picture each (fx "status_<id>",
## "_big" for large bodies), drawn over it. A child of the body's view, so it moves, sorts and
## leaves with it. StatusOverlays gives it the effects every frame; one that ended goes at
## once. View only.

const BIG_SUFFIX: String = "_big"
## A body wider or higher than this takes the big pictures.
const SMALL_ART_PX: int = 25
## What is over the head instead of over the body.
const AT_HEAD: StringName = StatusEffects.STUNNED

var is_big: bool = false

var _sprites: Dictionary[StringName, Sprite2D] = {}
var _sheets: Dictionary[StringName, FxSheet] = {}
var _time: float = 0.0


func _init() -> void:
	name = "StatusOverlay"


static func is_big_body(art: Rect2i) -> bool:
	return maxi(art.size.x, art.size.y) > SMALL_ART_PX


## Shows exactly `effects` (keys) on a body whose art is `head` px high and whose feet are at
## `offset` from the view's origin.
func show_effects(effects: Dictionary[StringName, Vector2i], big: bool, head: int, offset: Vector2, delta: float) -> void:
	_time += delta
	if big != is_big:
		is_big = big
		for sprite: Sprite2D in _sprites.values():
			sprite.free()
		_sprites.clear()
		_sheets.clear()
	position = offset
	for id: StringName in _sprites:
		if not effects.has(id):
			_sprites[id].visible = false
	for id: StringName in StatusEffects.IDS:
		if not effects.has(id):
			continue
		var sprite: Sprite2D = _sprites.get(id, null)
		if sprite == null:
			sprite = _make(id)
		sprite.visible = true
		sprite.frame = _sheets[id].frame_at(_time)
		if id == AT_HEAD:
			sprite.position = Vector2(0, -head)


## The effects shown now (tests).
func shown() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in StatusEffects.IDS:
		if _sprites.has(id) and _sprites[id].visible:
			out.append(id)
	return out


func _make(id: StringName) -> Sprite2D:
	var sheet: FxSheet = FxSheet.of(StringName("status_%s%s" % [id, BIG_SUFFIX if is_big else ""]))
	var sprite: Sprite2D = Sprite2D.new()
	sprite.name = String(id)
	sheet.apply_to(sprite)
	if id == StatusEffects.BURNING:
		var light: CanvasItemMaterial = CanvasItemMaterial.new()
		light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		sprite.material = light
	add_child(sprite)
	_sheets[id] = sheet
	_sprites[id] = sprite
	return sprite
