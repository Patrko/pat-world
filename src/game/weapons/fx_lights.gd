class_name FxLights
extends Node2D
## Short lights of the effects: a fixed pool of PointLight2Ds with the ground pools of
## LightLayer under them, so a fireball or an explosion lights the ground at night. By day
## (darkness 0) none shows. flash() burns down on its own; hold() keeps a light on something
## that moves and is called every frame (it goes out in the frame it is not). A full pool
## takes over the weakest. View only.

const GLOW_SHADER: Shader = preload("res://src/game/weapons/fx_glow.gdshader")
const COUNT: int = 8
## Radius of each size in pixels, and the look for all of them.
const SMALL: int = 0
const MIDDLE: int = 1
const LARGE: int = 2
const RADII: Array[int] = [28, 44, 72]
const ENERGY: float = 0.6
const GLOW_ALPHA: float = 0.4
## Strength of a flash when the player wants less flashing.
const CALM: float = 0.4

static var _light_textures: Array[Texture2D] = []
static var _glow_textures: Array[Texture2D] = []
static var _glow_material: ShaderMaterial = null


class Entry:
	extends RefCounted
	var light: PointLight2D = null
	var glow: Sprite2D = null
	## 0 = a flash.
	var key: int = 0
	var held: bool = false
	var left: float = 0.0
	var seconds: float = 1.0
	var strength: float = 0.0


## Where the ground pools hang (under everything that stands).
var glow_root: Node2D = null
var _entries: Array[Entry] = []


func _init() -> void:
	name = "FxLights"
	glow_root = Node2D.new()
	glow_root.name = "FxGlows"
	if _light_textures.is_empty():
		for radius: int in RADII:
			_light_textures.append(LightLayer.make_texture(radius))
			_glow_textures.append(ImageTexture.create_from_image(LightLayer.make_glow_image(radius)))
		_glow_material = ShaderMaterial.new()
		_glow_material.shader = GLOW_SHADER
	for i: int in COUNT:
		var entry: Entry = Entry.new()
		entry.light = PointLight2D.new()
		entry.light.name = "Light%d" % i
		entry.light.blend_mode = Light2D.BLEND_MODE_ADD
		entry.light.visible = false
		add_child(entry.light)
		entry.glow = Sprite2D.new()
		entry.glow.name = "Glow%d" % i
		entry.glow.material = _glow_material
		entry.glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		entry.glow.visible = false
		glow_root.add_child(entry.glow)
		_entries.append(entry)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(glow_root) and glow_root.get_parent() == null:
		glow_root.free()


## Lights that burn now.
func active_count() -> int:
	var n: int = 0
	for entry: Entry in _entries:
		if entry.left > 0.0:
			n += 1
	return n


func clear() -> void:
	for entry: Entry in _entries:
		entry.left = 0.0
		entry.light.visible = false
		entry.glow.visible = false


## A light of `size` at `at` that burns down in `seconds`.
func flash(at: Vector2, size: int, color: Color, seconds: float, strength: float = 1.0) -> void:
	_light_up(_free_entry(0), at, size, color, seconds, strength * (1.0 if AccessOptions.allows_flashing() else CALM))


## Keeps the light `key` (not 0) burning at `at` for this frame.
func hold(key: int, at: Vector2, size: int, color: Color, strength: float = 1.0) -> void:
	var entry: Entry = _free_entry(key)
	_light_up(entry, at, size, color, 1.0, strength)
	entry.key = key
	entry.held = true


func advance(delta: float, darkness: float) -> void:
	for entry: Entry in _entries:
		if entry.left <= 0.0:
			continue
		if entry.key != 0:
			if not entry.held:
				entry.left = 0.0
			entry.held = false
		else:
			entry.left -= delta
		var is_on: bool = entry.left > 0.0 and darkness > 0.0
		entry.light.visible = is_on
		entry.glow.visible = is_on
		if not is_on:
			continue
		var part: float = clampf(entry.left / entry.seconds, 0.0, 1.0)
		entry.light.energy = ENERGY * entry.strength * darkness * part
		entry.glow.modulate.a = GLOW_ALPHA * entry.strength
		entry.glow.set_instance_shader_parameter(LightLayer.GROWTH, darkness * minf(part * 1.6, 1.0))


func _light_up(entry: Entry, at: Vector2, size: int, color: Color, seconds: float, strength: float) -> void:
	entry.key = 0
	entry.held = false
	entry.left = seconds
	entry.seconds = seconds
	entry.strength = strength
	entry.light.texture = _light_textures[size]
	entry.light.color = color
	entry.light.position = InterpolatedBody.pixel_round(at)
	entry.glow.texture = _glow_textures[size]
	entry.glow.position = entry.light.position
	entry.glow.modulate = Color(color, GLOW_ALPHA)


func _free_entry(key: int) -> Entry:
	var best: Entry = _entries[0]
	for entry: Entry in _entries:
		if key != 0 and entry.key == key and entry.left > 0.0:
			return entry
		if entry.left <= 0.0:
			if best.left > 0.0:
				best = entry
		elif best.left > 0.0 and entry.left * entry.strength < best.left * best.strength:
			best = entry
	return best
