class_name WastesAmbience
extends Node
## The land of the Ember Wastes around the player (SPEC 11.6): the glow of the lava on the
## ground, further and brighter the darker it is; hot air over it by day; embers that rise from
## it; ash flakes in the air; steam from the vents; footprints and small puffs in the ash.
## Only what is on the screen costs anything. With "reduce flashing" the hot air stays away.
## WastesFx owns it and lends its pools. View only.

const GLOW_SHADER: Shader = preload("res://src/game/wastes/lava_glow.gdshader")
const SHIMMER_SHADER: Shader = preload("res://src/game/wastes/heat_shimmer.gdshader")
const STEAM: Texture2D = preload("res://assets/placeholder/nodes/sulfur_vent_steam.png")
const STEAM_FRAMES: int = 4
const STEAM_FPS: float = 5.0
const SHIMMER_FPS: float = 7.0
## Hot air only while it is lighter than this.
const SHIMMER_UNTIL_DARKNESS: float = 0.35
const EMBERS_PER_GROUP: float = 0.7
const MAX_EMBER_GROUPS: int = 5
const FLAKES_PER_SECOND: float = 1.6
const PRINT_SECONDS: float = 6.0
const PRINT_COLOR: Color = Color("3a3644")
const PUFF_COLOR: Color = Color("8a8089")
const MAX_LIGHTS: int = 4
const LIGHT_KEY: int = -7000
const EMBERS: Array[Color] = [Color("ff8a1f"), Color("ffb43c"), Color("fff0a0")]

var fx: WastesFx = null
var lava: LavaMap = LavaMap.new()
var glow: Sprite2D = null
var shimmer: Sprite2D = null

var _time: float = 0.0
var _steam_step: int = -1
var _left_foot: Dictionary[int, bool] = {}
var _print: Texture2D = null


func _init() -> void:
	name = "WastesAmbience"


func setup(p_fx: WastesFx, world_view: WorldView) -> void:
	fx = p_fx
	glow = _overlay("LavaGlow", GLOW_SHADER)
	shimmer = _overlay("HeatShimmer", SHIMMER_SHADER)
	for node: Sprite2D in [glow, shimmer]:
		world_view.add_child(node)
		world_view.move_child(node, world_view.entities_root.get_index())
	# The glow lies on the ground itself, under floors and warnings.
	world_view.move_child(glow, world_view.get_node("GroundOverrides").get_index())
	var dots: Image = Image.create_empty(3, 2, false, Image.FORMAT_RGBA8)
	for at: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 0)]:
		dots.set_pixelv(at, Color.WHITE)
	_print = ImageTexture.create_from_image(dots)
	rebuild(world_view.map)


## The map is another one.
func rebuild(map: WorldMap) -> void:
	if map == null or map == lava.map:
		return
	lava.build(map)
	for node: Sprite2D in [glow, shimmer]:
		node.texture = lava.texture
		node.scale = Vector2.ONE * WorldMap.TILE_SIZE
		(node.material as ShaderMaterial).set_shader_parameter(&"map_size", Vector2(lava.size * WorldMap.TILE_SIZE))


func update(state: GameState, view: Rect2, darkness: float, delta: float) -> void:
	_time += delta
	var groups: Array[Vector3] = lava.groups_in(view.grow(LavaMap.REACH * WorldMap.TILE_SIZE))
	glow.visible = not groups.is_empty()
	shimmer.visible = glow.visible and darkness < SHIMMER_UNTIL_DARKNESS and AccessOptions.allows_flashing()
	if glow.visible:
		(glow.material as ShaderMaterial).set_shader_parameter(&"growth", snappedf(darkness, 0.02))
		_light_up(groups, view.get_center(), darkness)
		_embers(groups, view, delta)
	if shimmer.visible:
		(shimmer.material as ShaderMaterial).set_shader_parameter(&"clock", floorf(_time * SHIMMER_FPS))
	_steam(state, view)
	if Terrain.is_wastes(state.world.terrain_at(WorldMap.world_to_tile(view.get_center()))) \
			and fx.rng.randf() < delta * FLAKES_PER_SECOND:
		_flake(view)


## A foot of body `key` came down at `feet`.
func step(state: GameState, key: int, feet: Vector2) -> void:
	if state == null or not fx.is_near(feet):
		return
	var tile: Vector2i = WorldMap.world_to_tile(Interaction.feet_center(feet))
	if state.world.terrain_at(tile) != Terrain.ASH or not state.world.floor_at(tile).is_empty():
		return
	var is_left: bool = not _left_foot.get(key, false)
	_left_foot[key] = is_left
	var item: FxCanvas.Item = fx.ground.image(_print, feet + Vector2(-3 if is_left else 1, -2), Vector2.ZERO,
			Color(PRINT_COLOR, 0.75), PRINT_SECONDS)
	if item != null:
		item.fade_from = 0.5
	for i: int in 2:
		fx.dust.spawn(feet + Vector2(fx.rng.randf_range(-3, 3), -1), Vector2(fx.rng.randf_range(-9, 9), fx.rng.randf_range(-14, -6)),
				0.4, 40.0, feet.y, PUFF_COLOR)


func _overlay(node_name: String, shader: Shader) -> Sprite2D:
	var out: Sprite2D = Sprite2D.new()
	out.name = node_name
	out.centered = false
	out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	out.visible = false
	var look: ShaderMaterial = ShaderMaterial.new()
	look.shader = shader
	out.material = look
	return out


## Real lights over the nearest lava, for the bodies beside it.
func _light_up(groups: Array[Vector3], center: Vector2, darkness: float) -> void:
	if darkness <= 0.0:
		return
	groups.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return Vector2(a.x, a.y).distance_squared_to(center) < Vector2(b.x, b.y).distance_squared_to(center))
	for i: int in mini(groups.size(), MAX_LIGHTS):
		var at: Vector2 = Vector2(groups[i].x, groups[i].y)
		var strength: float = clampf(groups[i].z / 12.0, 0.4, 1.0) * clampf((260.0 - at.distance_to(center)) / 80.0, 0.0, 1.0)
		if strength > 0.0:
			fx.ambient_lights.hold(LIGHT_KEY - hash(Vector2i(at)) % 100000, at, FxLights.LARGE, EMBERS[0], strength * 0.8)


func _embers(groups: Array[Vector3], view: Rect2, delta: float) -> void:
	for i: int in mini(groups.size(), MAX_EMBER_GROUPS):
		if fx.rng.randf() >= delta * EMBERS_PER_GROUP:
			continue
		var at: Vector2 = Vector2(groups[i].x, groups[i].y) + fx.scatter(40.0)
		if view.has_point(at) and lava.map.terrain_at(WorldMap.world_to_tile(at)) == Terrain.LAVA:
			fx.sparks.spawn(at, Vector2(fx.rng.randf_range(-7, 7), fx.rng.randf_range(-24, -12)), fx.rng.randf_range(1.2, 2.4),
					-3.0, ChipParticles.NO_FLOOR, EMBERS[fx.rng.randi() % EMBERS.size()])


func _flake(view: Rect2) -> void:
	var kind: int = mini(fx.rng.randi() % 5, 2) if fx.rng.randf() < 0.85 else 3
	var at: Vector2 = view.position + Vector2(fx.rng.randf() * view.size.x, fx.rng.randf() * view.size.y * 0.7)
	var flake: FxCanvas.Item = fx.air.decal(&"ash_flake", kind, at, 3.0, 0.5)
	if flake != null:
		flake.velocity = Vector2(fx.rng.randf_range(4, 9), fx.rng.randf_range(9, 15))


func _steam(state: GameState, view: Rect2) -> void:
	var step_now: int = int(_time * STEAM_FPS)
	if step_now == _steam_step:
		return
	_steam_step = step_now
	for tile: Vector2i in lava.vents_in(view.grow(16.0)):
		var sprite: Sprite2D = fx.feedback.world_view.node_sprite(tile)
		if sprite == null or not sprite.visible or state.world.is_node_depleted(tile):
			continue
		if sprite.texture != STEAM:
			sprite.texture = STEAM
			sprite.hframes = STEAM_FRAMES
		sprite.frame = (step_now + tile.x) % STEAM_FRAMES
