class_name MenuBackdrop
extends Node2D
## The title scene behind the main menu (SPEC 9.3): an evening over the world, in layers
## (assets/placeholder/title/, drawn by tools/art/title.gd). From far to near: sky and
## twinkling stars, the big moon with its halo, drifting clouds, the dragon that crosses the
## moon now and then, two mountain ranges, two forests with mist between, and the hill where
## the hero and a wolf sit by the fire and look out over all of it.
##
## - The layers slide against each other with the mouse (LAYERS: the nearer, the more), and
##   sway by themselves. They are SIDE px wider than the screen on both sides.
## - The first time the menu opens the land rises into the picture once (RISE_SECONDS).
## - The far layers are drawn as they are (unshaded). The hill and who sits on it are tinted
##   by a CanvasModulate and lit by the fire, a soft light like those of the game (LightLayer).
## View only: no world, no rules; never reads GameServer state.

const ART: String = "res://assets/placeholder/title/"
const SKY: Texture2D = preload(ART + "sky.png")
const MOON: Texture2D = preload(ART + "moon.png")
const CLOUDS: Texture2D = preload(ART + "clouds.png")
const DRAGON: Texture2D = preload(ART + "dragon.png")
const HILL: Texture2D = preload(ART + "hill.png")
const FIRE: Texture2D = preload("res://assets/placeholder/structures/campfire.png")
const CHARACTER_SCENE: PackedScene = preload("res://src/game/anim/animated_character.tscn")
const SCREEN: Vector2i = Vector2i(480, 270)
const SIDE: int = 24
## The land, far to near: [picture, top row on the screen, how far it slides].
const LAYERS: Array[Array] = [
	[preload(ART + "mountains_far.png"), 100, 4.0],
	[preload(ART + "mountains_near.png"), 130, 7.0],
	[preload(ART + "forest_far.png"), 172, 11.0],
	[preload(ART + "forest_near.png"), 192, 15.0],
]
const HILL_TOP: int = 178
const HILL_SLIDE: float = 20.0
const MOON_AT: Vector2 = Vector2(384, 74)
const MOON_SLIDE: float = 1.5
const CLOUDS_TOP: int = 82
const CLOUD_SPEED: float = 3.0
## Mist over the feet of the mountains and of the far forest: [row, height, strength].
const MIST: Array[Array] = [[178, 60, 0.5], [206, 44, 0.32]]
const MIST_COLOR: Color = Color(0.70588235, 0.23529412, 0.48627451)

## The camp, in the hill's own pixels; its figures are twice the size of the game's.
const CAMP_SCALE: float = 2.0
const FIRE_AT: Vector2 = Vector2(404, 28)
const HERO_AT: Vector2 = Vector2(360, 30)
const WOLF_AT: Vector2 = Vector2(446, 29)
const FIRE_FPS: float = 7.0
const TINT: Color = Color(0.40, 0.33, 0.62)
const LIGHT_RADIUS: int = 128
const LIGHT_COLOR: Color = Color(1.0, 0.74, 0.44)
const LIGHT_ENERGY: float = 1.35
const BLOOM_RADIUS: int = 60
const BLOOM_COLOR: Color = Color(1.0, 0.58, 0.16, 0.5)

const DRAGON_FRAMES: int = 8
const DRAGON_FPS: float = 9.0
## The dragon needs CROSSING seconds from edge to edge, once every ROUND seconds.
const CROSSING: float = 15.0
const ROUND: float = 27.0
const FIRST_FLIGHT: float = 2.5
## After the moon it dives this far, to pass under the logo.
const DIVE: float = 46.0

const STAR_COUNT: int = 90
const EMBER_CAP: int = 40
const EMBER_INTERVAL: Vector2 = Vector2(0.10, 0.28)
const RISE_SECONDS: float = 1.6
## How fast the layers follow the mouse, share per second.
const FOLLOW: float = 2.5
const SWAY: float = 0.25

## The rise is only shown once, not on every way back to the menu.
static var _risen: bool = false

var tint: CanvasModulate = null
var fire_light: PointLight2D = null
var embers: ChipParticles = null
var characters: Array[AnimatedCharacter] = []
var dragon: Sprite2D = null
## Seconds since the menu opened.
var time: float = 0.0

var _layers: Array[Sprite2D] = []
var _moon: Node2D = null
var _clouds: Sprite2D = null
var _hill: Node2D = null
var _fire: Sprite2D = null
var _bloom: Sprite2D = null
var _flicker: PackedFloat32Array = PackedFloat32Array()
## Where the view leans, -1 (left) to 1 (right).
var _lean: float = 0.0
var _ember_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## The stars: small points, each with its own slow rhythm.
class Stars:
	extends Node2D

	const TOP: int = 150
	const STEP_SECONDS: float = 0.12

	var clock: float = 0.0
	var _at: PackedVector2Array = PackedVector2Array()
	var _pace: PackedFloat32Array = PackedFloat32Array()
	var _bright: PackedFloat32Array = PackedFloat32Array()
	var _left: float = 0.0

	func _init(count: int) -> void:
		name = "Stars"
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 7
		for i: int in count:
			var y: float = rng.randf() * rng.randf() * float(TOP)
			_at.append(Vector2(rng.randi_range(0, SCREEN.x - 1), floorf(y)))
			_pace.append(rng.randf_range(0.6, 2.2))
			_bright.append(rng.randf_range(0.25, 1.0) * (1.0 - y / float(TOP) * 0.7))

	func _process(delta: float) -> void:
		clock += delta
		_left -= delta
		if _left <= 0.0:
			_left = STEP_SECONDS
			queue_redraw()

	func _draw() -> void:
		for i: int in _at.size():
			var a: float = _bright[i] * (0.65 + 0.35 * sin(clock * _pace[i] + float(i)))
			draw_rect(Rect2(_at[i], Vector2.ONE), Color(1.0, 0.96, 0.9, a))
			if _bright[i] > 0.85:
				var soft: Color = Color(1.0, 0.96, 0.9, a * 0.35)
				draw_rect(Rect2(_at[i] - Vector2(1, 0), Vector2(3, 1)), soft)
				draw_rect(Rect2(_at[i] - Vector2(0, 1), Vector2(1, 3)), soft)


func _init() -> void:
	name = "Backdrop"
	_rng.seed = 21


func _ready() -> void:
	_picture(SKY, Vector2.ZERO)
	var stars: Stars = Stars.new(STAR_COUNT)
	stars.material = LightLayer.glow_material()
	add_child(stars)
	_moon = Node2D.new()
	_moon.name = "Moon"
	add_child(_moon)
	_moon.add_child(_soft(150, Color(1.0, 0.62, 0.5, 0.26)))
	_moon.add_child(_soft(64, Color(1.0, 0.86, 0.7, 0.3)))
	for halo: Node in _moon.get_children():
		(halo as Sprite2D).material = _added()
	var disc: Sprite2D = Sprite2D.new()
	disc.texture = MOON
	disc.material = LightLayer.glow_material()
	_moon.add_child(disc)
	_clouds = _picture(CLOUDS, Vector2(0, CLOUDS_TOP))
	_clouds.name = "Clouds"
	_clouds.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_clouds.region_enabled = true
	dragon = _picture(DRAGON, Vector2.ZERO)
	dragon.name = "Dragon"
	dragon.centered = true
	dragon.hframes = DRAGON_FRAMES
	for i: int in LAYERS.size():
		var layer: Sprite2D = _picture(LAYERS[i][0] as Texture2D, Vector2.ZERO)
		layer.name = "Land%d" % i
		_layers.append(layer)
		if i >= 1 and i - 1 < MIST.size():
			_add_mist(MIST[i - 1])
	_build_camp()
	tint = CanvasModulate.new()
	tint.name = "Tint"
	tint.color = TINT
	add_child(tint)
	_place()


func _process(delta: float) -> void:
	time += delta
	if time > RISE_SECONDS:
		_risen = true
	var wish: float = SWAY * sin(time * 0.13)
	if DisplayServer.window_is_focused() and is_inside_tree():
		var mouse: Vector2 = get_viewport().get_mouse_position()
		wish += clampf(mouse.x / float(SCREEN.x) * 2.0 - 1.0, -1.0, 1.0) * (1.0 - SWAY)
	_lean = lerpf(_lean, wish, 1.0 - exp(-FOLLOW * delta))
	_place()
	_burn(delta)


## How much of the rise is still to come: 1 at the start, 0 when the land stands still.
func rise_left() -> float:
	if _risen:
		return 0.0
	return pow(1.0 - clampf(time / RISE_SECONDS, 0.0, 1.0), 3.0)


## Puts every layer where it belongs now.
func _place() -> void:
	var rise: float = rise_left()
	_moon.position = (MOON_AT + Vector2(-_lean * MOON_SLIDE, rise * 40.0)).round()
	_clouds.region_rect = Rect2(floorf(time * CLOUD_SPEED + _lean * 2.0), 0, SCREEN.x, CLOUDS.get_height())
	for i: int in _layers.size():
		var slide: float = LAYERS[i][2]
		var top: int = LAYERS[i][1]
		_layers[i].position = Vector2(-SIDE - _lean * slide, top + rise * slide * 7.0).round()
	_hill.position = Vector2(-SIDE - _lean * HILL_SLIDE, HILL_TOP + rise * 160.0).round()
	var flight: float = fposmod(time - FIRST_FLIGHT, ROUND) / CROSSING
	dragon.visible = time >= FIRST_FLIGHT and flight <= 1.0
	if dragon.visible:
		dragon.frame = int(time * DRAGON_FPS) % DRAGON_FRAMES
		dragon.position = Vector2(lerpf(SCREEN.x + 40.0, -40.0, flight),
				MOON_AT.y - 8.0 + sin(flight * 7.0) * 6.0 + smoothstep(0.2, 0.42, flight) * DIVE).round()


## The fire: its flames, its light and its embers.
func _burn(delta: float) -> void:
	_fire.frame = 1 + int(time * FIRE_FPS) % 3
	var strength: float = 1.0
	if AccessOptions.allows_flashing():
		strength = LightLayer.flicker(_flicker, time, LightLayer.ENERGY_FLICKER)
	fire_light.energy = LIGHT_ENERGY * strength
	_bloom.modulate = Color(BLOOM_COLOR, BLOOM_COLOR.a * strength)
	embers.advance(delta)
	_ember_left -= delta
	if _ember_left > 0.0 or embers.alive >= EMBER_CAP:
		return
	_ember_left = _rng.randf_range(EMBER_INTERVAL.x, EMBER_INTERVAL.y)
	var colors: Array = WorldFeedback.CHIP_COLORS[FeedbackRules.CHIP_EMBER]
	embers.spawn(FIRE_AT + Vector2(_rng.randf_range(-7.0, 7.0), -14.0), Vector2(_rng.randf_range(-9.0, 4.0), -_rng.randf_range(16.0, 34.0)),
			_rng.randf_range(1.0, 2.4), -5.0, ChipParticles.NO_FLOOR, colors[_rng.randi_range(0, colors.size() - 1)], Vector2.ONE)


func _build_camp() -> void:
	_hill = Node2D.new()
	_hill.name = "Hill"
	add_child(_hill)
	var ground: Sprite2D = Sprite2D.new()
	ground.texture = HILL
	ground.centered = false
	_hill.add_child(ground)
	_bloom = _soft(BLOOM_RADIUS, BLOOM_COLOR)
	_bloom.position = FIRE_AT + Vector2(0, -8)
	_hill.add_child(_bloom)
	_fire = Sprite2D.new()
	_fire.name = "Fire"
	_fire.texture = FIRE
	_fire.hframes = 4
	_fire.centered = false
	_fire.offset = Vector2(-8, -15)
	_fire.scale = Vector2.ONE * CAMP_SCALE
	_fire.position = FIRE_AT
	_fire.material = LightLayer.glow_material()
	_hill.add_child(_fire)
	_add_character(&"player", HERO_AT, Vector2i.UP, &"")
	_add_character(&"wolf_tame", WOLF_AT, Vector2i.LEFT, &"sit")
	fire_light = PointLight2D.new()
	fire_light.name = "FireLight"
	fire_light.texture = LightLayer.make_texture(LIGHT_RADIUS)
	fire_light.blend_mode = Light2D.BLEND_MODE_MIX
	fire_light.color = LIGHT_COLOR
	fire_light.energy = LIGHT_ENERGY
	fire_light.position = FIRE_AT + Vector2(0, -8)
	_hill.add_child(fire_light)
	_flicker = LightLayer.flicker_params(Vector2i(FIRE_AT))
	embers = ChipParticles.new(EMBER_CAP, true)
	embers.name = "Embers"
	embers.set_process(false)
	_hill.add_child(embers)


func _add_character(id: StringName, at: Vector2, facing: Vector2i, loop: StringName) -> void:
	var character: AnimatedCharacter = CHARACTER_SCENE.instantiate() as AnimatedCharacter
	if not character.setup(id):
		character.free()
		return
	character.position = at
	character.scale = Vector2.ONE * CAMP_SCALE
	character.set_facing(facing)
	if not loop.is_empty():
		character.set_loop_override(loop)
	character.set_loop_phase(0.9 * float(characters.size()))
	_hill.add_child(character)
	characters.append(character)


## A picture of the scene that no light and no tint changes.
func _picture(texture: Texture2D, at: Vector2) -> Sprite2D:
	var out: Sprite2D = Sprite2D.new()
	out.texture = texture
	out.centered = false
	out.position = at
	out.material = LightLayer.glow_material()
	add_child(out)
	return out


## Light on the sky: added to what is behind it.
static func _added() -> CanvasItemMaterial:
	var out: CanvasItemMaterial = CanvasItemMaterial.new()
	out.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	out.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return out


## A soft round shine around its place.
func _soft(radius: int, color: Color) -> Sprite2D:
	var out: Sprite2D = Sprite2D.new()
	out.texture = LightLayer.make_glow_texture(radius)
	out.modulate = color
	out.material = LightLayer.glow_material()
	return out


func _add_mist(entry: Array) -> void:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	gradient.colors = PackedColorArray([Color(MIST_COLOR, 0.0), Color(MIST_COLOR, entry[2]), Color(MIST_COLOR, 0.0)])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(0, 1)
	texture.width = 4
	texture.height = entry[1]
	var out: Sprite2D = _picture(texture, Vector2(0, entry[0]))
	out.name = "Mist"
	out.scale = Vector2(SCREEN.x / 4.0, 1.0)
