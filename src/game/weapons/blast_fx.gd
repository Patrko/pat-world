class_name BlastFx
extends RefCounted
## Every `explosion` event: cannon, bomb, fireball, meteor (the skill), shower (a meteor of a
## shower; its crater is drawn with the world events) and elite (an explosive one). The fire ball of the art, a ring on
## the ground exactly as wide as the blast, smoke that drifts away, flying chunks, a mark on
## the ground, light at night and a shake that gets weaker with the distance. With "reduce
## flashing" the white first picture and the bright disc are left out.

const FIRE_COLOR: Color = Color("ff8a1f") # ORANGE
const CORE_COLOR: Color = Color("fff6e0") # CREAM
const STAR_COLOR: Color = Color("a050ff") # STAR
## Sources that come from the sky.
const STARS: Array[StringName] = [&"meteor", &"shower"]
const SMOKE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.85)
## A blast up to this radius uses the small picture.
const SMALL_RADIUS: float = 28.0
## Farther than this from the player nothing shakes.
const SHAKE_REACH: float = 260.0
const SHAKE_SECONDS: float = 0.28
## Pixels the fire is drawn above the ground.
const LIFT: Vector2 = Vector2(0, -5)

var fx: WeaponFx = null
## The last blast, for the nodes it breaks in the same tick.
var last_center: Vector2 = Vector2.INF
var last_radius: float = 0.0
var last_tick: int = -1


func _init(p_fx: WeaponFx) -> void:
	fx = p_fx


## Pixels of shaking for a blast of `radius` px at `distance` from the player; 0 = none.
static func shake_px(radius: float, distance: float) -> int:
	if distance >= SHAKE_REACH:
		return 0
	return maxi(roundi(clampf(radius / 9.0, 1.0, 5.0) * (1.0 - distance / SHAKE_REACH)), 1)


func show(center: Vector2, radius: float, source: StringName) -> void:
	last_center = center
	last_radius = radius
	last_tick = GameServer.state.tick if GameServer.state != null else -1
	var pixels: int = shake_px(radius, fx.feedback.feet_of(fx.feedback.player_id).distance_to(center))
	if pixels > 0 and fx.shake != null:
		fx.shake.start(pixels, SHAKE_SECONDS)
	if not fx.is_near(center, radius + 40.0):
		return
	var is_star: bool = STARS.has(source)
	var picture: StringName = &"explosion"
	if is_star:
		picture = &"meteor_hit"
	elif radius <= SMALL_RADIUS:
		picture = &"fireball_hit"
	var flashes: bool = AccessOptions.allows_flashing()
	fx.glow.strip(picture, center + LIFT, 0.0, 0.0, 0 if flashes else 1)
	if flashes:
		fx.glow.disc(center + LIFT, radius * 0.6, Color(CORE_COLOR, 0.6), 0.07)
	fx.ground.ring(center, radius * 0.3, radius, CORE_COLOR, 2.0, 0.22)
	fx.ground.ring(center, radius * 0.2, radius, FIRE_COLOR, 1.0, 0.4, 0.05)
	fx.lights.flash(center, FxLights.LARGE if radius > SMALL_RADIUS else FxLights.MIDDLE,
			STAR_COLOR.lerp(FIRE_COLOR, 0.8) if is_star else FIRE_COLOR, 0.5)
	_smoke(center, radius)
	_chunks(center, radius, is_star)
	if radius > SMALL_RADIUS and source != &"shower":
		var hot: float = 1.1 if is_star else 0.5
		fx.ground.decal(&"crater", 0, center, hot, 1.0, 0.1)
		fx.ground.decal(&"crater", 1, center, 4.0 if is_star else 2.0, 0.4, 0.1 + hot)


func _smoke(center: Vector2, radius: float) -> void:
	var count: int = 7 if radius > SMALL_RADIUS else 4
	for i: int in count:
		var out: Vector2 = Vector2.from_angle(TAU * (float(i) + fx.rng.randf_range(-0.2, 0.2)) / float(count))
		var puff: FxCanvas.Item = fx.air.part(&"meteor_trail", center + LIFT + out * radius * 0.55, 2, 3,
				fx.rng.randf_range(0.5, 0.8), 0.28 + 0.03 * float(i % 3))
		if puff != null:
			puff.velocity = Vector2(out.x * 9.0, out.y * 5.0 - 12.0)
			puff.color = SMOKE_COLOR


func _chunks(center: Vector2, radius: float, is_star: bool) -> void:
	var kinds: Array[StringName] = [FeedbackRules.CHIP_DIRT, FeedbackRules.CHIP_STONE]
	fx.feedback.burst(kinds, center, 1, 14 if radius > SMALL_RADIUS else 5, center.y + 8.0, 1.4, true)
	for i: int in 16 if radius > SMALL_RADIUS else 9:
		var out: Vector2 = Vector2.from_angle(fx.rng.randf() * TAU) * fx.rng.randf_range(0.5, 1.0)
		var color: Color = Color("ffc8ff") if is_star and i % 3 == 0 else Color("ffd23f") if i % 2 == 0 else FIRE_COLOR
		fx.sparks.spawn(center + LIFT, Vector2(out.x * radius * 3.4, out.y * radius * 2.2 - 60.0), fx.rng.randf_range(0.35, 0.65),
				230.0, center.y + out.y * radius * 0.7 + 3.0, color, Vector2.ONE * (2.0 if i % 4 == 0 else 1.0))


## A node on `tile` broke: when the last blast did it, its chunks fly away from there.
func node_broke(tile: Vector2i, node_id: StringName, tick: int) -> void:
	var at: Vector2 = WorldState.tile_center(tile)
	if tick != last_tick or at.distance_to(last_center) > last_radius + 1.0 or not fx.is_near(at, 16.0):
		return
	var out: Vector2 = (at - last_center).normalized() if at.distance_to(last_center) > 1.0 else Vector2.UP
	var kinds: Array[StringName] = FeedbackRules.deplete_chips(ContentDB.node(node_id))
	for i: int in 12:
		var kind: StringName = kinds[i % kinds.size()]
		var colors: Array = WorldFeedback.CHIP_COLORS.get(kind, WorldFeedback.CHIP_COLORS[FeedbackRules.CHIP_DIRT])
		var way: Vector2 = out.rotated(fx.rng.randf_range(-0.7, 0.7)) * fx.rng.randf_range(50.0, 120.0)
		fx.feedback.chips.spawn(at + Vector2(0, -4), Vector2(way.x, way.y * 0.6 - fx.rng.randf_range(70.0, 130.0)),
				fx.rng.randf_range(0.55, 0.8), WorldFeedback.CHIP_GRAVITY, at.y + way.y * 0.3 + 6.0, colors[i % colors.size()],
				Vector2.ONE * (2.0 if i % 3 != 0 else 3.0))
