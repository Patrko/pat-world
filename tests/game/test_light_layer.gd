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


func test_flicker_on_campfire_and_torch_furnace_steady() -> void:
	_put(Vector2i(2, 2), &"campfire")
	_put(Vector2i(5, 5), &"torch")
	_put(Vector2i(8, 8), &"furnace")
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
	assert_almost_eq(_layer.light_at(Vector2i(8, 8)).texture_scale, 1.0, EPS)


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
