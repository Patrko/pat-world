extends TestCase
## LightLayer (task 7b, soft light in 2.1): one light per light source, redrawn per tile on
## structure events, darkness -> strength curve, smooth falloff on every ground,
## deterministic flicker within bounds. The layer is
## not added to the tree (no GameServer), so _ready() and _process() never run.

const EPS: float = 0.0001

var _state: GameState = null
var _layer: LightLayer = null


func before_each() -> void:
	_state = MapFixture.grass_state(16, 16)
	_layer = LightLayer.new()


func after_each() -> void:
	if _layer != null:
		_layer.free()
		_layer = null


func _put(tile: Vector2i, id: StringName) -> void:
	_state.world.structures[tile] = WorldState.make_structure_entry(id)


func _tick(hour: int, minute: int = 0) -> float:
	return float(ClockState.ticks_at(hour, minute))


func test_build_makes_one_light_per_source() -> void:
	_put(Vector2i(2, 2), &"campfire")
	_put(Vector2i(5, 3), &"torch")
	_put(Vector2i(8, 8), &"furnace")
	_put(Vector2i(1, 1), &"wall")
	_layer.build(_state.world)
	assert_eq(_layer.light_count(), _state.world.light_sources().size())
	assert_eq(_layer.tiles(), [Vector2i(2, 2), Vector2i(5, 3), Vector2i(8, 8)] as Array[Vector2i])
	assert_true(_layer.light_at(Vector2i(1, 1)) == null, "wall has no light")
	var campfire: PointLight2D = _layer.light_at(Vector2i(2, 2))
	assert_eq(campfire.texture.get_width(), 5 * 2 * 16, "campfire radius 5 tiles")
	assert_eq(_layer.light_at(Vector2i(5, 3)).texture.get_width(), 4 * 2 * 16, "torch radius 4 tiles")
	assert_eq(_layer.light_at(Vector2i(8, 8)).texture.get_width(), 2 * 2 * 16, "furnace radius 2 tiles")
	assert_eq(campfire.blend_mode, Light2D.BLEND_MODE_MIX, "overlapping lights never burn out")
	var offset: Vector2 = LightLayer.look_for(&"campfire")["offset"]
	assert_eq(campfire.position, Vector2(32, 32) + offset)
	_layer.update_lights(1.0, 0.0)
	var furnace: Color = _layer.light_at(Vector2i(8, 8)).color
	assert_true(furnace.g < campfire.color.g and furnace.b < campfire.color.b, "furnace redder than campfire")


func test_rebuild_replaces_lights() -> void:
	_put(Vector2i(2, 2), &"campfire")
	_layer.build(_state.world)
	_state.world.structures.erase(Vector2i(2, 2))
	_put(Vector2i(4, 4), &"torch")
	_layer.build(_state.world)
	assert_eq(_layer.tiles(), [Vector2i(4, 4)] as Array[Vector2i])
	assert_eq(_layer.get_child_count(), 1)


func test_events_change_only_their_tile() -> void:
	_put(Vector2i(2, 2), &"campfire")
	_layer.build(_state.world)
	var kept: PointLight2D = _layer.light_at(Vector2i(2, 2))
	_put(Vector2i(6, 6), &"torch")
	_layer.refresh_tile(_state.world, Vector2i(6, 6))
	assert_eq(_layer.tiles(), [Vector2i(2, 2), Vector2i(6, 6)] as Array[Vector2i])
	assert_true(_layer.light_at(Vector2i(2, 2)) == kept, "other light untouched")
	_put(Vector2i(7, 7), &"chest")
	_layer.refresh_tile(_state.world, Vector2i(7, 7))
	assert_eq(_layer.light_count(), 2, "non-light structure adds nothing")
	_state.world.structures.erase(Vector2i(6, 6))
	_layer.refresh_tile(_state.world, Vector2i(6, 6))
	assert_eq(_layer.tiles(), [Vector2i(2, 2)] as Array[Vector2i])
	assert_true(_layer.light_at(Vector2i(2, 2)) == kept, "other light untouched")
	assert_eq(_layer.get_child_count(), 1, "removed light node freed")
	_layer.refresh_tile(_state.world, Vector2i(9, 9))
	assert_eq(_layer.light_count(), 1, "empty tile: no change")


func test_light_added_at_night_takes_current_darkness() -> void:
	_layer.build(_state.world)
	_layer.update_lights(1.0, 0.0)
	_put(Vector2i(3, 3), &"furnace")
	_layer.refresh_tile(_state.world, Vector2i(3, 3))
	var light: PointLight2D = _layer.light_at(Vector2i(3, 3))
	assert_true(light.visible, "visible at once")
	assert_almost_eq(light.energy, float(LightLayer.look_for(&"furnace")["energy"]), EPS)


func test_darkness_zero_by_day_full_at_night() -> void:
	for hour: int in [6, 9, 12, 15, 19, 20]:
		assert_almost_eq(LightLayer.darkness_at(_tick(hour)), 0.0, EPS, "%02d:00" % hour)
	for hour: int in [21, 23, 0, 3, 5]:
		assert_almost_eq(LightLayer.darkness_at(_tick(hour)), 1.0, EPS, "%02d:00" % hour)
	assert_almost_eq(LightLayer.darkness_of(NightTint.DAY), 0.0, EPS)
	assert_almost_eq(LightLayer.darkness_of(NightTint.NIGHT), 1.0, EPS)


func test_darkness_smooth_through_dusk_and_dawn() -> void:
	var dusk_mid: float = LightLayer.darkness_at(_tick(20, 30))
	var dawn_mid: float = LightLayer.darkness_at(_tick(5, 30))
	assert_true(dusk_mid > 0.05 and dusk_mid < 0.95, "dusk in between: %f" % dusk_mid)
	assert_true(dawn_mid > 0.05 and dawn_mid < 0.95, "dawn in between: %f" % dawn_mid)
	# Rises through dusk, falls through dawn, never jumps between neighbouring ticks.
	var prev: float = LightLayer.darkness_at(_tick(20))
	for t: int in range(ClockState.ticks_at(20) + 1, ClockState.ticks_at(21) + 1):
		var d: float = LightLayer.darkness_at(float(t))
		assert_true(d >= prev - EPS, "dusk monotonic at tick %d" % t)
		assert_true(d - prev < 0.01, "dusk smooth at tick %d" % t)
		prev = d
	prev = LightLayer.darkness_at(_tick(5))
	for t: int in range(ClockState.ticks_at(5) + 1, ClockState.ticks_at(6) + 1):
		var d: float = LightLayer.darkness_at(float(t))
		assert_true(d <= prev + EPS, "dawn monotonic at tick %d" % t)
		assert_true(prev - d < 0.01, "dawn smooth at tick %d" % t)
		prev = d


## The light the art is seen in at the flame.
func _aim(tile: Vector2i) -> Color:
	var light: PointLight2D = _layer.light_at(tile)
	return Color(light.color * light.energy, 1.0)


func _assert_color(actual: Color, expected: Color, message: String) -> void:
	assert_true(absf(actual.r - expected.r) < 0.001 and absf(actual.g - expected.g) < 0.001
			and absf(actual.b - expected.b) < 0.001, "%s: %s, not %s" % [message, actual, expected])


func test_light_goes_from_the_tint_of_the_moment_to_its_own() -> void:
	_put(Vector2i(8, 8), &"furnace")
	_layer.build(_state.world)
	var furnace: PointLight2D = _layer.light_at(Vector2i(8, 8))
	_layer.update_lights(0.0, 1.0, NightTint.DAY)
	assert_false(furnace.visible, "hidden by day")
	var look: Dictionary = LightLayer.look_for(&"furnace")
	var full: Color = (look["color"] as Color) * float(look["energy"])
	for ambient: Color in [NightTint.DUSK, NightTint.DAWN, NightTint.NIGHT]:
		for darkness: float in [0.0001, 0.25, 0.5, 1.0]:
			_layer.update_lights(darkness, 1.0, ambient)
			assert_true(furnace.visible)
			_assert_color(_aim(Vector2i(8, 8)), ambient.lerp(full, darkness), "at %f" % darkness)
	_layer.update_lights(0.0001, 1.0, NightTint.DUSK)
	_assert_color(_aim(Vector2i(8, 8)), NightTint.DUSK, "no jump when it comes on")


func test_less_flashing_keeps_fires_steady() -> void:
	_put(Vector2i(2, 2), &"campfire")
	_layer.build(_state.world)
	var was: bool = AccessOptions.reduce_flashing
	AccessOptions.reduce_flashing = true
	var seen: Dictionary[float, bool] = {}
	for i: int in 30:
		_layer.update_lights(1.0, i * 0.17)
		seen[snappedf(_layer.light_at(Vector2i(2, 2)).energy, 0.0001)] = true
	AccessOptions.reduce_flashing = was
	assert_eq(seen.size(), 1)


func test_flicker_bounds_and_determinism() -> void:
	for tile: Vector2i in [Vector2i(0, 0), Vector2i(3, 7), Vector2i(-12, 40), Vector2i(511, 511)]:
		var params: PackedFloat32Array = LightLayer.flicker_params(tile)
		assert_eq(params, LightLayer.flicker_params(tile), "deterministic per tile")
		var low: float = 2.0
		var high: float = 0.0
		for i: int in range(600):
			var f: float = LightLayer.flicker(params, i * 0.05, LightLayer.ENERGY_FLICKER)
			low = minf(low, f)
			high = maxf(high, f)
		assert_true(low >= 1.0 - LightLayer.ENERGY_FLICKER - EPS and high <= 1.0 + LightLayer.ENERGY_FLICKER + EPS,
				"within bounds: %f..%f" % [low, high])
		assert_true(high - low > LightLayer.ENERGY_FLICKER * 0.5, "it does flicker")
	assert_ne(LightLayer.flicker_params(Vector2i(1, 2)), LightLayer.flicker_params(Vector2i(2, 1)), "differs per tile")


func test_flicker_on_campfire_and_torch_furnace_and_lantern_steady() -> void:
	_put(Vector2i(2, 2), &"campfire")
	_put(Vector2i(5, 5), &"torch")
	_put(Vector2i(8, 8), &"furnace")
	_put(Vector2i(11, 11), &"lantern")
	_layer.build(_state.world)
	var seen: Dictionary = {}
	for tile: Vector2i in _layer.tiles():
		seen[tile] = {}
	for i: int in range(40):
		_layer.update_lights(1.0, i * 0.13)
		for tile: Vector2i in _layer.tiles():
			var light: PointLight2D = _layer.light_at(tile)
			assert_true(absf(light.texture_scale - 1.0) <= LightLayer.SCALE_FLICKER + EPS, "scale bounds")
			seen[tile][snappedf(light.energy, 0.0001)] = true
	assert_true(seen[Vector2i(2, 2)].size() > 10, "campfire flickers")
	assert_true(seen[Vector2i(5, 5)].size() > 10, "torch flickers")
	assert_eq(seen[Vector2i(8, 8)].size(), 1, "furnace steady")
	assert_eq(seen[Vector2i(11, 11)].size(), 1, "lantern steady")
	assert_almost_eq(_layer.light_at(Vector2i(8, 8)).texture_scale, 1.0, EPS)


func test_lantern_reaches_farther_and_is_paler_than_the_torch() -> void:
	_put(Vector2i(4, 4), &"lantern")
	_put(Vector2i(12, 4), &"torch")
	_layer.build(_state.world)
	var radius: int = ContentDB.structure(&"lantern").light_radius_tiles
	assert_eq(_layer.light_at(Vector2i(4, 4)).texture.get_size(), Vector2.ONE * float(radius * 2 * LightLayer.TILE), "radius from its data")
	assert_true(LightLayer.LOOKS.has(&"lantern"), "a look of its own")
	var lantern: Dictionary = LightLayer.look_for(&"lantern")
	var torch: Dictionary = LightLayer.look_for(&"torch")
	assert_true(float(lantern["glow_tiles"]) > float(torch["glow_tiles"]), "bigger pool")
	assert_true((lantern["glow"] as Color).s < (torch["glow"] as Color).s, "paler glow")


## On snow (SPEC 10.2) the core of every light is clearly warm and bright.
func test_lights_on_snow() -> void:
	var snow: Color = Color("e4f0ff")
	var night: Color = _lit(snow, &"torch", 1.0)
	assert_true(night.get_luminance() < 0.45 and night.b > night.r * 1.8, "unlit snow is dim and blue: %s" % night.to_html(false))
	for id: StringName in [&"campfire", &"torch", &"furnace", &"lantern"]:
		var core: Color = _lit(snow, id, 0.0)
		assert_true(core.r > core.b * 1.4 and core.s > 0.3, "%s core is warm: %s" % [id, core.to_html(false)])
		assert_true(core.get_luminance() > night.get_luminance() + 0.25, "%s core is clearly lit: %s" % [id, core.to_html(false)])


func test_each_light_has_an_unshaded_bloom() -> void:
	_put(Vector2i(2, 2), &"campfire")
	_put(Vector2i(8, 8), &"furnace")
	_layer.build(_state.world)
	assert_eq(_layer.glow_root.get_child_count(), 2, "one glow per light, in glow_root")
	var light: PointLight2D = _layer.light_at(Vector2i(8, 8))
	var glow: Sprite2D = null
	for child: Node in _layer.glow_root.get_children():
		var sprite: Sprite2D = child as Sprite2D
		if sprite != null and sprite.position == light.position:
			glow = sprite
	if not assert_not_null(glow, "glow at the light's centre"):
		return
	var radius: int = LightLayer.glow_radius_px(LightLayer.look_for(&"furnace"))
	assert_eq(glow.texture.get_size(), Vector2(radius * 2, radius * 2), "own glow texture, glow_tiles reach")
	var mat: CanvasItemMaterial = glow.material as CanvasItemMaterial
	if assert_not_null(mat):
		assert_eq(mat.light_mode, CanvasItemMaterial.LIGHT_MODE_UNSHADED, "neither tinted nor lit")
		assert_eq(mat.blend_mode, CanvasItemMaterial.BLEND_MODE_MIX, "capped at its orange")
	_layer.update_lights(0.0, 1.0)
	assert_false(glow.visible, "hidden by day")
	for darkness: float in [0.25, 0.5, 1.0]:
		_layer.update_lights(darkness, 1.0)
		assert_true(glow.visible)
		assert_almost_eq(glow.modulate.a, float(LightLayer.look_for(&"furnace")["glow_alpha"]) * darkness, EPS,
				"fades in with the darkness")
	var look: Color = LightLayer.look_for(&"furnace")["glow"]
	assert_almost_eq(glow.modulate.r, look.r, EPS)
	_state.world.structures.erase(Vector2i(8, 8))
	_layer.refresh_tile(_state.world, Vector2i(8, 8))
	assert_eq(_layer.glow_root.get_child_count(), 1, "glow freed with its light")


func test_glows_go_under_the_entities() -> void:
	var world: Node2D = Node2D.new()
	var ground: Node2D = Node2D.new()
	var entities: Node2D = Node2D.new()
	world.add_child(ground)
	world.add_child(entities)
	_layer.place_glows_under(world, entities)
	assert_true(_layer.glow_root.get_parent() == world)
	assert_eq(_layer.glow_root.get_index(), 1, "between the ground and the entities")
	assert_eq(entities.get_index(), 2)
	world.free()


## Colour of `albedo` at night at `t` of the way from the flame to the rim of `id`'s light,
## with `layers` such lights over each other: mixed towards the light, then the bloom.
func _lit(albedo: Color, id: StringName, t: float, layers: int = 1) -> Color:
	var look: Dictionary = LightLayer.look_for(id)
	var light: Color = (look["color"] as Color) * float(look["energy"])
	var out: Color = albedo * NightTint.NIGHT
	for i: int in layers:
		out = out.lerp(albedo * light, LightLayer.falloff(t, LightLayer.LIGHT_FALLOFF)).clamp()
	var bloom: float = LightLayer.falloff(minf(t * float(ContentDB.structure(id).light_radius_tiles) / float(look["glow_tiles"]), 1.0),
			LightLayer.GLOW_FALLOFF)
	for i: int in layers:
		out = out.lerp(look["glow"], bloom * float(look["glow_alpha"]))
	return Color(out, 1.0)


## From the flame outwards every ground only gets darker, in steps too small to see, and it
## ends at the night around it.
func test_light_is_smooth_on_every_ground() -> void:
	# Palette GRASS, FOREST, DIRT, SAND, ROCK, SNOW (SPEC 9.1).
	for ground: Color in [Color("58b848"), Color("3d9a4a"), Color("d08848"), Color("f7d98a"), Color("7d88a0"), Color("e4f0ff")]:
		for id: StringName in [&"campfire", &"torch", &"furnace", &"lantern"]:
			var radius: int = ContentDB.structure(id).light_radius_tiles * LightLayer.TILE
			var last: Color = _lit(ground, id, 0.0)
			for px: int in range(1, radius + 1):
				var now: Color = _lit(ground, id, float(px) / float(radius))
				assert_true(now.get_luminance() <= last.get_luminance() + 0.002, "%s on %s at %d px: not brighter outwards" % [id, ground.to_html(false), px])
				var step: float = maxf(absf(now.r - last.r), maxf(absf(now.g - last.g), absf(now.b - last.b)))
				assert_true(step < 0.05, "%s on %s at %d px: step of %.3f" % [id, ground.to_html(false), px, step])
				last = now
			_assert_color(last, _lit(ground, id, 1.0), "ends")
			_assert_color(last, Color(ground * NightTint.NIGHT, 1.0), "%s: nothing left at the rim" % id)


## Lit ground is seen in its own colours, warmer: grass stays green or gold, never red or blue.
func test_lit_ground_is_warm() -> void:
	for id: StringName in [&"campfire", &"torch", &"furnace", &"lantern"]:
		for ground: Color in [Color("58b848"), Color("3d9a4a"), Color("d08848"), Color("7d88a0")]:
			var night: Color = Color(ground * NightTint.NIGHT, 1.0)
			for t: float in [0.0, 0.25, 0.5]:
				var c: Color = _lit(ground, id, t)
				assert_true(c.r - c.b > night.r - night.b + 0.05, "%s on %s at %.2f is warmer than the night: %s"
						% [id, ground.to_html(false), t, c.to_html(false)])


func test_many_lights_do_not_burn_out() -> void:
	for id: StringName in [&"campfire", &"torch", &"furnace", &"lantern"]:
		var look: Dictionary = LightLayer.look_for(id)
		var light: Color = (look["color"] as Color) * float(look["energy"])
		for ground: Color in [Color("58b848"), Color("d08848"), Color("7d88a0")]:
			var six: Color = _lit(ground, id, 0.2, 6)
			var glow: Color = look["glow"]
			assert_true(six.g <= maxf(ground.g * light.g, glow.g) + 0.01 and six.b <= maxf(ground.b * light.b, glow.b) + 0.01,
					"%s x6 on %s: %s" % [id, ground.to_html(false), six.to_html(false)])


func test_falloff_has_no_edge() -> void:
	for steepness: float in [LightLayer.LIGHT_FALLOFF, LightLayer.GLOW_FALLOFF]:
		assert_almost_eq(LightLayer.falloff(0.0, steepness), 1.0, EPS)
		assert_almost_eq(LightLayer.falloff(1.0, steepness), 0.0, EPS)
		assert_almost_eq(LightLayer.falloff(1.5, steepness), 0.0, EPS)
		assert_true(LightLayer.falloff(0.97, steepness) < 0.015, "comes in softly at the rim")
	assert_true(LightLayer.falloff(0.5, LightLayer.GLOW_FALLOFF) < LightLayer.falloff(0.5, LightLayer.LIGHT_FALLOFF))


func test_textures_are_smooth_and_round() -> void:
	for texture: GradientTexture2D in [LightLayer.make_texture(64), LightLayer.make_glow_texture(64)]:
		assert_eq(texture.get_size(), Vector2(128, 128))
		assert_eq(texture.fill, GradientTexture2D.FILL_RADIAL)
		assert_eq(texture.gradient.interpolation_mode, Gradient.GRADIENT_INTERPOLATE_LINEAR)
		var last: float = 1.0
		for i: int in 65:
			var a: float = texture.gradient.sample(float(i) / 64.0).a
			assert_true(a <= last + EPS and last - a < 0.05, "no step at %d: %f after %f" % [i, a, last])
			last = a
		assert_almost_eq(last, 0.0, EPS, "nothing at the rim")
