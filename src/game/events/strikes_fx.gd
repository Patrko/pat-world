class_name StrikesFx
extends RefCounted
## What the sky throws (SPEC 11.7): the bolt of a storm with its short light over the view and
## a scorch mark, split trees, the meteors of a shower with their growing shadow and crater,
## and the glowing rocks they leave. Uses the pools of WeaponFx; the marked circle before a
## strike is the general danger view, the blast itself BlastFx (`explosion` shower, elite).
## Meteors in the air come from WorldEvents.strikes, so they are right after loading. View only.

const ROCK_GLOW: Texture2D = preload("res://assets/placeholder/nodes/meteor_rock_glow.png")
const ROCK_FRAMES: int = 4
const ROCK_FPS: float = 5.0
const STAR: Color = Color("a050ff")
const FIRE: Color = Color("ff8a1f")
const BOLT_BLUE: Color = Color("bfe0ff")
const INK: Color = Color("1a1230")
const WOOD: Color = Color("e0a060")
const WOOD_DARK: Color = Color("8a5030")
const SPLINTERS: int = 18
const BOLT_SECONDS: float = 0.3
const SCORCH_SECONDS: float = 14.0
const CRATER_HOT_SECONDS: float = 2.5
const CRATER_SECONDS: float = 18.0
const SHAKE_REACH: float = 220.0
## Strength of the light over the view for a bolt that is not on the screen.
const FAR_FLASH: float = 0.45
## Of FxLights.hold(): lights of meteors in the air and of rocks.
const LIGHT_KEYS: int = 90000
const ROCK_KEYS: int = 91000
const MAX_ROCK_LIGHTS: int = 2
const CHECK_SECONDS: float = 0.5

var fx: WeaponFx = null
var flash: SkyFlash = SkyFlash.new()
var shadows: StrikeShadows = StrikeShadows.new()
var rocks: Array[Vector2i] = []
var _check: float = 0.0
var _time: float = 0.0


func setup(p_fx: WeaponFx) -> void:
	fx = p_fx
	var world_view: WorldView = fx.feedback.world_view
	world_view.add_child(shadows)
	world_view.move_child(shadows, world_view.entities_root.get_index())
	fx.filling.connect(_add_meteors)


func update(state: GameState, delta: float) -> void:
	flash.advance(delta)
	_time += delta
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_SECONDS
		rocks = rocks_in(state.world, fx.feedback.view_rect().grow(24.0))
	for i: int in rocks.size():
		var sprite: Sprite2D = fx.feedback.world_view.node_sprite(rocks[i])
		if sprite == null or state.world.is_node_depleted(rocks[i]):
			continue
		if sprite.texture != ROCK_GLOW:
			sprite.texture = ROCK_GLOW
			sprite.hframes = ROCK_FRAMES
		sprite.frame = int(_time * ROCK_FPS) % ROCK_FRAMES
		if i < MAX_ROCK_LIGHTS:
			fx.lights.hold(ROCK_KEYS + i, WorldState.tile_center(rocks[i]), FxLights.SMALL, STAR, 0.75 + 0.15 * sin(_time * 3.0))


func resync() -> void:
	_check = 0.0
	flash.level = 0.0


## Meteor rocks on the tiles of `view` that nobody has mined. Pure.
static func rocks_in(world: WorldState, view: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for tile: Vector2i in world.planted:
		if view.has_point(WorldState.tile_center(tile)) and world.live_node_at(tile) == Meteors.ROCK:
			out.append(tile)
	return out


## Seconds until `strike` lands, `fraction` of the running tick gone. Pure.
static func seconds_left(state: GameState, strike: Dictionary, fraction: float) -> float:
	return maxf(float(int(strike["tick"]) - state.tick) - fraction, 0.0) / float(ClockState.TICKS_PER_SECOND)


## The meteors in the air (WeaponFx fills its marks and meteors now).
func _add_meteors(state: GameState, delta: float) -> void:
	var dark: Array[Vector3] = []
	var index: int = 0
	for strike: Dictionary in state.world.events.strikes:
		var target: Vector2 = strike["position"]
		if strike["kind"] != Strikes.METEOR or not fx.is_near(target, 60.0):
			continue
		var left: float = seconds_left(state, strike, GameServer.tick_fraction())
		var shadow: Vector3 = StrikeShadows.shadow_of(target, strike["radius"], left)
		if shadow.z > 0.0:
			dark.append(shadow)
		var at: Vector2 = fx.meteors.add(target, left)
		if at.is_finite():
			fx.lights.hold(LIGHT_KEYS + index, target, FxLights.LARGE, STAR.lerp(FIRE, 0.6), 1.0 - left / MeteorsView.FALL_SECONDS)
			if fx.rng.randf() < delta * 50.0:
				fx.glow.strip(&"meteor_trail", at + Vector2(12, -22) + fx.scatter(5.0))
		index += 1
	shadows.show_all(dark)


func on_event(e: GameEvent) -> void:
	match e.type:
		&"strike_landed":
			var place: Variant = e.data.get("position")
			if place is Vector2:
				match SerialUtil.to_string_name(e.data.get("kind")):
					Strikes.LIGHTNING:
						_bolt(place)
					Strikes.METEOR:
						_crater(place)
		&"tree_split":
			var tile: Variant = e.data.get("tile")
			if tile is Vector2i:
				_splinters(tile)
		&"meteor_rock_left":
			_check = 0.0


func _bolt(at: Vector2) -> void:
	var is_seen: bool = fx.is_near(at)
	flash.start(1.0 if is_seen else FAR_FLASH)
	if not is_seen:
		return
	var top: Vector2 = Vector2(at.x + fx.rng.randf_range(-46.0, 46.0), fx.feedback.view_rect().position.y - 12.0)
	var points: PackedVector2Array = PackedVector2Array([top])
	var bends: int = maxi(int((at.y - top.y) / 46.0), 1)
	for i: int in range(1, bends):
		points.append(top.lerp(at, float(i) / float(bends)) + Vector2(fx.rng.randf_range(-15.0, 15.0), 0.0))
	points.append(at)
	var wide: Array[bool] = []
	wide.resize(points.size())
	wide.fill(true)
	fx.glow.bolt(BoltShape.through(points, wide, fx.rng), BOLT_SECONDS)
	fx.glow.strip(&"lightning_flash", at, 0.0, 0.0, 0 if AccessOptions.allows_flashing() else 1)
	fx.lights.flash(at, FxLights.LARGE, BOLT_BLUE, 0.4)
	fx.ground.ring(at, 5.0, Strikes.LIGHTNING_RADIUS_PX, BOLT_BLUE, 1.0, 0.25)
	fx.ground.disc(at, 6.0, Color(INK, 0.45), SCORCH_SECONDS)
	fx.ground.cracks(at, 15.0, INK, SCORCH_SECONDS)
	for i: int in 14:
		fx.sparks.spawn(at + Vector2(0, -3), fx.scatter(85.0) + Vector2(0, -55), fx.rng.randf_range(0.3, 0.6), 220.0, at.y + 6.0,
				Color.WHITE if i % 3 == 0 else BOLT_BLUE, Vector2.ONE)
	for i: int in 3:
		var puff: FxCanvas.Item = fx.air.part(&"meteor_trail", at + fx.scatter(5.0), 2, 3, 0.9, 0.2 + 0.12 * float(i))
		if puff != null:
			puff.velocity = Vector2(2, -13)
	_shake(at, 2, 0.16)


## The crater under the blast that BlastFx draws, hot at first.
func _crater(at: Vector2) -> void:
	if not fx.is_near(at, 40.0):
		return
	fx.ground.decal(&"crater", 0, at, CRATER_HOT_SECONDS, 1.0, 0.08)
	fx.ground.decal(&"crater", 1, at, CRATER_SECONDS, 0.6, 0.08 + CRATER_HOT_SECONDS)
	for i: int in 8:
		var out: Vector2 = Vector2.from_angle(TAU * float(i) / 8.0)
		var puff: FxCanvas.Item = fx.air.strip(WorldFeedback.DUST_FX, at + out * Vector2(20, 13), 0.03 * float(i % 3), 9.0)
		if puff != null:
			puff.velocity = out * Vector2(34, 20)


## The tree on `tile` bursts.
func _splinters(tile: Vector2i) -> void:
	var at: Vector2 = WorldState.tile_center(tile)
	if not fx.is_near(at):
		return
	var wood: Array[StringName] = [FeedbackRules.CHIP_WOOD]
	var leaves: Array[StringName] = [FeedbackRules.CHIP_LEAF, FeedbackRules.CHIP_WOOD]
	fx.feedback.burst(wood, at + Vector2(0, -10), 1, 18, at.y + 9.0, 1.9, true)
	fx.feedback.burst(leaves, at + Vector2(0, -24), 1, 16, at.y + 9.0, 1.3, true, 180.0)
	for i: int in SPLINTERS:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var flight: Vector2 = Vector2(side * fx.rng.randf_range(25.0, 95.0), fx.rng.randf_range(-130.0, -50.0))
		fx.sparks.spawn(at + Vector2(side * 2.0, fx.rng.randf_range(-22.0, -4.0)), flight, fx.rng.randf_range(0.7, 1.1), 340.0,
				at.y + fx.rng.randf_range(2.0, 14.0), WOOD if i % 3 != 0 else WOOD_DARK, Vector2(3, 2) if i % 4 < 2 else Vector2(2, 3))
	for i: int in 8:
		fx.spark(at + Vector2(0, -12) + fx.scatter(8.0), Vector2(fx.rng.randf_range(-12, 12), fx.rng.randf_range(-34, -12)),
				fx.rng.randf_range(0.5, 1.0), FIRE)


func _shake(at: Vector2, pixels: int, seconds: float) -> void:
	var distance: float = fx.feedback.feet_of(fx.feedback.player_id).distance_to(at)
	if distance < SHAKE_REACH and fx.shake != null:
		fx.shake.start(maxi(roundi(float(pixels) * (1.0 - distance / SHAKE_REACH)), 1), seconds)
