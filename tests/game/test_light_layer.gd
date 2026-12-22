extends TestCase
## LightLayer (task 7b): one light per light source, redrawn per tile on structure
## events, darkness -> energy curve, deterministic flicker within bounds. The layer is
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
	assert_eq(campfire.blend_mode, Light2D.BLEND_MODE_ADD)
	var offset: Vector2 = LightLayer.look_for(&"campfire")["offset"]
	assert_eq(campfire.position, Vector2(32, 32) + offset)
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


func test_energy_follows_darkness() -> void:
	_put(Vector2i(2, 2), &"campfire")
	_put(Vector2i(8, 8), &"furnace")
	_layer.build(_state.world)
	var campfire: PointLight2D = _layer.light_at(Vector2i(2, 2))
	var furnace: PointLight2D = _layer.light_at(Vector2i(8, 8))
	_layer.update_lights(0.0, 1.0)
	assert_false(campfire.visible, "hidden by day")
	assert_almost_eq(campfire.energy, 0.0, EPS)
	var full: float = LightLayer.look_for(&"furnace")["energy"]
	for darkness: float in [0.25, 0.5, 1.0]:
		_layer.update_lights(darkness, 1.0)
		assert_true(furnace.visible)
		assert_almost_eq(furnace.energy, full * darkness, EPS, "furnace energy at %f" % darkness)
		var base: float = float(LightLayer.look_for(&"campfire")["energy"]) * darkness
		assert_true(absf(campfire.energy - base) <= base * LightLayer.ENERGY_FLICKER + EPS, "campfire energy at %f" % darkness)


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


## On snow (SPEC 10.2) the core of every light is clearly warm and bright, and a light
## never reaches past its glow: bright ground would show that as a pale disc.
func test_lights_on_snow() -> void:
	var snow: Color = Color("e4f0ff")
	var night: Color = Color(snow.r * NightTint.NIGHT.r, snow.g * NightTint.NIGHT.g, snow.b * NightTint.NIGHT.b)
	assert_true(night.get_luminance() < 0.45 and night.b > night.r * 1.8, "unlit snow is dim and blue: %s" % night.to_html(false))
	var last: float = LightLayer.LIGHT_BANDS[LightLayer.LIGHT_BANDS.size() - 1][0]
	for id: StringName in [&"campfire", &"torch", &"furnace", &"lantern"]:
		var core: Color = _lit(snow, id, LightLayer.GLOW_BANDS[0], 1.0)
		assert_true(core.r > core.b * 1.4 and core.s > 0.35, "%s core is warm: %s" % [id, core.to_html(false)])
		assert_true(core.get_luminance() > night.get_luminance() + 0.12, "%s core is clearly lit: %s" % [id, core.to_html(false)])
		var def: StructureDef = ContentDB.structure(id)
		assert_true(float(def.light_radius_tiles) * last <= float(LightLayer.look_for(id)["glow_tiles"]) + EPS,
				"%s: the light ends inside its glow" % id)


func test_each_light_has_an_unshaded_glow_mixed_toward_its_orange() -> void:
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
	assert_eq(glow.scale, Vector2.ONE, "never scaled (dither stays on whole pixels)")
	var mat: ShaderMaterial = glow.material as ShaderMaterial
	if assert_not_null(mat):
		assert_true(mat.shader.code.contains("render_mode unshaded;"), "neither tinted nor lit, mix (default blend)")
		assert_false(mat.shader.code.contains("blend_"), "mix: capped at its orange")
	_layer.update_lights(0.0, 1.0)
	assert_false(glow.visible, "hidden by day")
	for darkness: float in [0.25, 0.5, 1.0]:
		_layer.update_lights(darkness, 1.0)
		assert_true(glow.visible)
		var growth: float = glow.get_instance_shader_parameter(LightLayer.GROWTH)
		assert_almost_eq(growth, darkness, EPS, "the pool grows with the darkness")
		assert_almost_eq(glow.modulate.a, float(LightLayer.look_for(&"furnace")["glow_alpha"]), EPS,
				"never thin, also at dusk (furnace steady)")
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


## Colour of `albedo` lit by `id`'s look in glow band `band` (a LightLayer.GLOW_BANDS
## entry) and light band `light_band`, under `tint`: the tint plus the light (scaled by
## the art's colour, as a 2D light does), clamped like the screen, then mixed toward the
## band's orange (`layers` overlapping pools of this look).
func _lit(albedo: Color, id: StringName, band: Array, light_band: float, layers: int = 1,
		tint: Color = NightTint.NIGHT) -> Color:
	var look: Dictionary = LightLayer.look_for(id)
	var light: Color = look["color"]
	var glow: Color = look["glow"]
	glow.g *= float(band[2])
	var lift: float = float(look["energy"]) * light_band * float(layers)
	var out: Color = Color(
		minf(albedo.r * (tint.r + light.r * lift), 1.0),
		minf(albedo.g * (tint.g + light.g * lift), 1.0),
		minf(albedo.b * (tint.b + light.b * lift), 1.0))
	for i: int in layers:
		out = out.lerp(glow, float(look["glow_alpha"]) * float(band[1]))
	return out


## Every glow band, on every ground, with any light band under it: a warm orange pixel.
## Hue 60 is yellow, 45-90 with low value is the olive of the thin edge before task 24b;
## below 6 (over blue rocky ground) it turns red or mauve.
func test_every_lit_pixel_is_orange_never_olive() -> void:
	# Palette GRASS, GRASS_LO, FOREST, FOREST_LO, DIRT, SAND, ROCK (SPEC 9.1).
	var grounds: Array[Color] = [Color("58b848"), Color("46a040"), Color("3d9a4a"), Color("28703a"),
			Color("d08848"), Color("f7d98a"), Color("7d88a0")]
	for id: StringName in [&"campfire", &"torch", &"furnace", &"lantern"]:
		for band: Array in LightLayer.GLOW_BANDS:
			for light_band: Array in LightLayer.LIGHT_BANDS:
				for ground: Color in grounds:
					var c: Color = _lit(ground, id, band, light_band[1])
					var hue: float = c.h * 360.0
					assert_true(hue <= 36.0 and hue >= 6.0, "%s band %s on %s: hue %.0f of %s is orange"
							% [id, band, ground.to_html(false), hue, c.to_html(false)])
					assert_true(c.s > 0.5, "%s band %s on %s: saturated (%s)" % [id, band, ground.to_html(false), c.to_html(false)])
		# Dusk: the small pool is as orange over the bright rose-tinted grass.
		var dusk: Color = _lit(Color("58b848"), id, LightLayer.GLOW_BANDS[0], 0.0, 1, NightTint.DUSK)
		assert_true(dusk.h * 360.0 < 42.0, "%s at dusk on grass: %s" % [id, dusk.to_html(false)])


func test_overlapping_pools_converge_on_orange_not_red() -> void:
	for id: StringName in [&"campfire", &"torch", &"furnace", &"lantern"]:
		for band: Array in LightLayer.GLOW_BANDS:
			var glow: Color = LightLayer.look_for(id)["glow"]
			glow.g *= float(band[2])
			assert_true(glow.h * 360.0 > 14.0, "%s: the cap itself is orange, not red: %s" % [id, glow])
			for ground: Color in [Color("58b848"), Color("d08848"), Color("b8703a")]:
				var one: Color = _lit(ground, id, band, 1.0, 1)
				var three: Color = _lit(ground, id, band, 1.0, 3)
				assert_true(three.r >= one.r - EPS, "%s: overlapping is brighter, not darker" % id)
				# The pool tends to the glow orange: green keeps its share of red (no red cast).
				assert_true(three.g / three.r > glow.g / glow.r * 0.85, "%s x3 on %s stays orange: %s" % [id, ground.to_html(false), three])
				assert_true(three.r <= 1.0 and three.g <= maxf(glow.g, one.g) + 0.15, "%s x3 capped: %s" % [id, three])


func test_glow_bands_strong_to_the_rim_and_reach() -> void:
	var prev: Array = []
	for band: Array in LightLayer.GLOW_BANDS:
		assert_true(float(band[1]) >= 0.7, "no thin band (olive on grass)")
		if not prev.is_empty():
			assert_true(float(band[1]) < float(prev[1]) and float(band[2]) < float(prev[2]), "dimmer and deeper orange outward")
		prev = band
	var campfire: int = LightLayer.glow_radius_px(LightLayer.look_for(&"campfire"))
	var torch: int = LightLayer.glow_radius_px(LightLayer.look_for(&"torch"))
	assert_true(campfire >= 3 * 16 and campfire <= 56, "campfire reach 3-3.5 tiles: %d px" % campfire)
	assert_true(torch >= 2 * 16 and torch <= 40, "torch reach 2-2.5 tiles: %d px" % torch)
	var core: float = float(LightLayer.GLOW_BANDS[1][0]) * float(campfire)
	assert_true(core >= 1.5 * 16 and core <= 2.0 * 16, "campfire core 1.5-2 tiles: %f px" % core)


## Share of lit pixels of `image` (a glow of `radius` px) at `growth` in the ring of
## distances from..to (fractions of the reach).
func _coverage(image: Image, radius: int, growth: float, from: float, to: float) -> float:
	var lit: int = 0
	var total: int = 0
	for y: int in image.get_height():
		for x: int in image.get_width():
			var t: float = Vector2(float(x - radius) + 0.5, float(y - radius) + 0.5).length() / float(radius)
			if t < from or t >= to:
				continue
			total += 1
			var c: Color = image.get_pixel(x, y)
			if c.a > 0.0 and c.r <= growth:
				lit += 1
	return float(lit) / float(maxi(total, 1))


func test_glow_fades_by_dither_and_grows_from_the_flame() -> void:
	var radius: int = LightLayer.glow_radius_px(LightLayer.look_for(&"campfire"))
	var image: Image = LightLayer.make_glow_image(radius)
	assert_eq(image.get_size(), Vector2i(radius, radius) * 2)
	assert_almost_eq(image.get_pixel(0, 0).a, 0.0, 0.01, "nothing past the reach")
	# Each lit pixel is exactly a band's strength (no blur, nothing thinner).
	var seen: Dictionary[int, bool] = {}
	for y: int in image.get_height():
		for x: int in image.get_width():
			var a: float = image.get_pixel(x, y).a
			if a == 0.0:
				continue
			var found: int = -1
			for i: int in LightLayer.GLOW_BANDS.size():
				if absf(a - float(LightLayer.GLOW_BANDS[i][1])) < 0.01:
					found = i
			if found < 0:
				fail("pixel (%d, %d) alpha %f is no band value" % [x, y, a])
				return
			seen[found] = true
	assert_eq(seen.size(), LightLayer.GLOW_BANDS.size(), "every band used")
	# Full at night: solid up to the fade, then fewer and fewer pixels.
	var start: float = 1.0 - LightLayer.RIM_FADE
	assert_almost_eq(_coverage(image, radius, 1.0, 0.0, start - 0.02), 1.0, EPS, "solid inside")
	var third: float = LightLayer.RIM_FADE / 3.0
	var last: float = 1.0
	for i: int in 3:
		var share: float = _coverage(image, radius, 1.0, start + third * i, start + third * (i + 1))
		assert_true(share < last - 0.15 and share > 0.02, "ring %d of the rim: %.2f lit after %.2f" % [i, share, last])
		last = share
	# Dusk and dawn: the same pool, smaller, never past its grown reach.
	last = 0.0
	for growth: float in [0.1, 0.3, 0.5, 0.75, 1.0]:
		var share: float = _coverage(image, radius, growth, 0.0, 1.0)
		assert_true(share > last or growth <= 0.1, "grows with the darkness: %.2f lit at %.2f" % [share, growth])
		assert_almost_eq(_coverage(image, radius, growth, growth, 1.01), 0.0, EPS, "nothing past growth %.2f" % growth)
		last = share


func test_texture_is_banded_radial() -> void:
	var texture: GradientTexture2D = LightLayer.make_texture(64)
	assert_eq(texture.width, 128)
	assert_eq(texture.height, 128)
	assert_eq(texture.fill, GradientTexture2D.FILL_RADIAL)
	assert_eq(texture.gradient.interpolation_mode, Gradient.GRADIENT_INTERPOLATE_CONSTANT)
	var bands: int = texture.gradient.get_point_count() - 1
	assert_true(bands >= 3 and bands <= 4, "3-4 lit bands: %d" % bands)
	var prev: float = 2.0
	for i: int in range(texture.gradient.get_point_count()):
		var v: float = texture.gradient.get_color(i).r
		assert_true(v < prev, "falls off outward")
		prev = v
	assert_almost_eq(prev, 0.0, EPS, "dark at the rim")
