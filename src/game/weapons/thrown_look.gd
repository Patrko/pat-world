class_name ThrownLook
extends RefCounted
## How a projectile of the special weapons looks (ThrownWeapons.style_of), on its
## ProjectileView: a bomb in an arc over its shadow with a fuse that blinks faster and faster,
## a fire ball with a trail, ice shards, a spinning boomerang, a heavy bolt, a star. The view
## moves; this picks picture, height and trail every frame and shows the end. View only.

const STYLE_SHEETS: Dictionary[StringName, StringName] = {
	ItemDef.STYLE_BOMB: &"bomb",
	ItemDef.STYLE_FIREBALL: &"fire_staff",
	ItemDef.STYLE_SHARDS: &"ice_staff",
	ItemDef.STYLE_BOOMERANG: &"boomerang",
	ItemDef.STYLE_BOLT: &"crossbow_bolt",
	ItemDef.STYLE_STAR: &"star_sword",
}
## Styles that shine by themselves.
const BRIGHT: Array[StringName] = [ItemDef.STYLE_FIREBALL, ItemDef.STYLE_SHARDS, ItemDef.STYLE_STAR]
## A bomb's arc: this part of the way is the height, within these limits; it leaves the hand at
## HAND_PX and lies on the ground with its centre LYING_PX up.
const ARC_PART: float = 0.38
const ARC_MIN_PX: float = 9.0
const ARC_MAX_PX: float = 34.0
const HAND_PX: float = 12.0
const LYING_PX: float = 5.0
## Little hops after landing: [height px, seconds].
const HOPS: Array[Vector2] = [Vector2(4, 0.16), Vector2(2, 0.1)]
## Seconds between two blinks of the fuse, at the start and at the end.
const BLINK_SLOW: float = 0.4
const BLINK_FAST: float = 0.09
const HOT_COLOR: Color = Color(1.0, 0.35, 0.25, 0.85)
const WHITE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.95)
const SPIN_FPS: float = 20.0
const TRAIL_PX: float = 9.0
const BOLT_TRAIL_PX: float = 4.0
const FUSE_SPARKS: Array[Color] = [Color("ffd23f"), Color("fff6e0"), Color("ff8a1f")]

var view: ProjectileView = null
var fx: WeaponFx = null
var style: StringName = &""
var owner_id: int = 0
## Bomb: where the throw started and ends, ticks of the whole fuse and what is left.
var start: Vector2 = Vector2.ZERO
var target: Vector2 = Vector2.ZERO
var fuse_ticks: int = 1
var fuse_left: float = 0.0
var blast_radius: float = 0.0
## True while the bomb is drawn in its blink.
var is_hot: bool = false

var _shadow: DropShadow = null
var _hot: ShaderMaterial = null
var _time: float = 0.0
var _landed: float = 0.0
var _blink: float = 0.0
var _trail_from: Vector2 = Vector2.INF
var _velocity: Vector2 = Vector2.ZERO


func _init(p_view: ProjectileView, entity: EntityState, p_fx: WeaponFx) -> void:
	view = p_view
	fx = p_fx
	style = ThrownWeapons.style_of(entity)
	owner_id = ProjectileSystem.owner_of(entity)
	var sheet: FxSheet = FxSheet.of(STYLE_SHEETS.get(style, &"star_sword"))
	view.sprite.texture = sheet.texture
	view.sprite.hframes = sheet.frames
	if BRIGHT.has(style):
		var light: CanvasItemMaterial = CanvasItemMaterial.new()
		light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		view.sprite.material = light
	else:
		_shadow = DropShadow.create(Vector2i(8, 3))
		view.add_child(_shadow)
		view.move_child(_shadow, 0)
	start = entity.position
	target = entity.position + entity.velocity.normalized() * ProjectileSystem.range_left_of(entity)
	blast_radius = SerialUtil.to_float(entity.data.get(ProjectileSystem.KEY_BLAST_RADIUS), 0.0)
	fuse_ticks = SpecialWeapons.BOMB_FUSE_TICKS
	push(entity)


## The state of a new tick.
func push(entity: EntityState) -> void:
	_velocity = entity.velocity
	fuse_left = float(SerialUtil.to_int(entity.data.get(ThrownWeapons.KEY_FUSE), 0))
	if style != ItemDef.STYLE_BOMB and style != ItemDef.STYLE_BOOMERANG:
		view.sprite.frame = ProjectileView.direction_frame(_velocity)


## Height over the ground at `part` (0..1) of a throw of `way` px.
static func arc_height(part: float, way: float) -> float:
	var top: float = clampf(way * ARC_PART, ARC_MIN_PX, ARC_MAX_PX)
	return lerpf(HAND_PX, LYING_PX, part) + 4.0 * top * part * (1.0 - part)


## Seconds between two blinks with `part` (1..0) of the fuse left.
static func blink_seconds(part: float) -> float:
	return lerpf(BLINK_FAST, BLINK_SLOW, clampf(part, 0.0, 1.0))


func advance(delta: float) -> void:
	_time += delta
	match style:
		ItemDef.STYLE_BOMB:
			_advance_bomb(delta)
		ItemDef.STYLE_BOOMERANG:
			view.sprite.frame = int(_time * SPIN_FPS) % 8
			_trail(delta)
		_:
			_trail(delta)


func _advance_bomb(delta: float) -> void:
	var way: float = start.distance_to(target)
	var part: float = clampf(start.distance_to(view.position) / way, 0.0, 1.0) if way > 0.5 else 1.0
	var height: float = arc_height(part, way)
	if part >= 0.99:
		if _landed == 0.0 and fx != null and _time > 0.1:
			fx.feedback.fx.strip(WorldFeedback.DUST_FX, view.position)
		_landed += delta
		height = LYING_PX + _hop(_landed)
		view.sprite.frame = [0, 1, 0, 7][int(_time * 10.0) % 4]
	else:
		view.sprite.frame = int(_time * 14.0) % 8
	view.sprite.offset = Vector2(0, -roundf(height))
	var small: bool = height > 18.0
	_shadow.set_size(Vector2i(6, 2) if small else Vector2i(10, 3))
	_blink += delta
	var left: float = fuse_left / float(fuse_ticks)
	var pause: float = blink_seconds(left)
	if _blink >= pause:
		_blink = fmod(_blink, pause)
		is_hot = not is_hot
		_show_hot()
	if fx != null and fx.rng.randf() < delta * 26.0:
		fx.sparks.spawn(view.position + Vector2(1, -roundf(height) - 7.0), Vector2(fx.rng.randf_range(-22, 22),
				fx.rng.randf_range(-34, -10)), 0.3, 120.0, ChipParticles.NO_FLOOR, FUSE_SPARKS[fx.rng.randi() % 3])


## Without flashing the bomb only gets redder instead of blinking white.
func _show_hot() -> void:
	if not is_hot:
		view.sprite.material = null
		return
	if _hot == null:
		_hot = ShaderMaterial.new()
		_hot.shader = AnimatedCharacter.FLASH_SHADER
	var is_white: bool = fuse_left <= 8.0 and AccessOptions.allows_flashing()
	var calm: Color = Color(HOT_COLOR, 0.35)
	_hot.set_shader_parameter(&"flash_color", WHITE_COLOR if is_white else HOT_COLOR if AccessOptions.allows_flashing() else calm)
	view.sprite.material = _hot


static func _hop(seconds: float) -> float:
	var t: float = seconds
	for hop: Vector2 in HOPS:
		if t < hop.y:
			var part: float = t / hop.y
			return 4.0 * hop.x * part * (1.0 - part)
		t -= hop.y
	return 0.0


func _body() -> Vector2:
	return view.position + view.sprite.offset


func _trail(_delta: float) -> void:
	if fx == null:
		return
	var at: Vector2 = _body()
	if style == ItemDef.STYLE_FIREBALL:
		fx.lights.hold(view.entity_id, view.position, FxLights.MIDDLE, BlastFx.FIRE_COLOR)
	elif BRIGHT.has(style):
		fx.lights.hold(view.entity_id, view.position, FxLights.SMALL, Color("2050e0") if style == ItemDef.STYLE_SHARDS
				else BlastFx.STAR_COLOR, 0.6)
	if not _trail_from.is_finite():
		_trail_from = at
	if at.distance_to(_trail_from) < (BOLT_TRAIL_PX if style == ItemDef.STYLE_BOLT else TRAIL_PX):
		return
	var back: Vector2 = (_trail_from - at).normalized()
	match style:
		ItemDef.STYLE_FIREBALL:
			var puff: FxCanvas.Item = fx.glow.strip(&"meteor_trail", at + back * 5.0, 0.0, 14.0)
			if puff != null:
				puff.velocity = Vector2(0, -8)
			fx.spark(at + back * 4.0, back * 24.0 + fx.scatter(14.0), 0.35, Color("ffd23f"))
		ItemDef.STYLE_SHARDS:
			fx.spark(at + back * 5.0 + fx.scatter(2.0), back * 12.0, 0.3, Color("e4f0ff"))
			fx.glow.streak(at + back * 13.0, at + back * 5.0, Color("5aa8ff", 0.6), 1.0, 0.12)
		ItemDef.STYLE_STAR:
			for i: int in 2:
				fx.twinkle(at + back * 6.0 + fx.scatter(4.0), 0.4 + 0.1 * float(i), i == 0)
		ItemDef.STYLE_BOLT:
			# Never longer than the way flown: not behind the shooter.
			var tail: float = minf(26.0, start.distance_to(view.position))
			if tail > 12.0:
				fx.air.streak(at + back * tail, at + back * 7.0, Color("fff6e0", 0.75), 1.0, 0.1)
				fx.air.streak(at + back * (tail - 5.0) + Vector2(0, 1), at + back * 7.0 + Vector2(0, 1), Color("b8c8e0", 0.75), 1.0, 0.08)
		ItemDef.STYLE_BOOMERANG:
			var sheet: FxSheet = FxSheet.of(&"boomerang")
			var ghost: FxCanvas.Item = fx.air.decal(&"boomerang", view.sprite.frame, at, 0.16, 0.0)
			if ghost != null and sheet != null:
				ghost.color = Color(1.0, 1.0, 1.0, 0.45)
	_trail_from = at


## True when the picture is gone at once at the end `reason` (what happens there covers it);
## else it flies on to its last place.
func ends_at_once(reason: String) -> bool:
	return reason == "exploded" or reason == "hit" or (style == ItemDef.STYLE_FIREBALL)


## The projectile ended at `at`.
func show_end(reason: String, at: Vector2) -> void:
	if fx == null or not fx.is_near(at, 24.0):
		return
	var place: Vector2 = at + Vector2(0, -ProjectileView.LIFT_PX)
	match style:
		ItemDef.STYLE_SHARDS:
			fx.glow.strip(&"ice_hit", place)
			fx.frost_puff(place)
		ItemDef.STYLE_STAR:
			for i: int in 6:
				fx.twinkle(place + Vector2.from_angle(TAU * float(i) / 6.0) * 7.0, 0.35 + 0.05 * float(i % 3), i % 2 == 0)
			fx.glow.ring(place, 2.0, 11.0, Color("ffc8ff"), 1.0, 0.25)
		ItemDef.STYLE_BOLT:
			if reason != "range":
				fx.air.streak(place - _velocity * 2.0, place, Color("fff6e0", 0.8), 1.0, 0.1)
				fx.feedback.burst([FeedbackRules.CHIP_WOOD, FeedbackRules.CHIP_IRON] as Array[StringName], place,
						-int(signf(_velocity.x)) if absf(_velocity.x) > 0.5 else 1, 6, at.y + 5.0, 0.8, absf(_velocity.x) <= 0.5)
				fx.glow.strip(&"lightning_hit", place, 0.0, 0.0, 1).color = Color("ffe8c0")
		ItemDef.STYLE_BOOMERANG:
			if reason == "caught":
				var hand: Vector2 = fx.feedback.feet_of(owner_id) + Vector2(0, -6)
				fx.air.ring(hand, 8.0, 3.0, Color("fff6e0"), 1.0, 0.14, 0.04)
				fx.feedback.sparkles(FeedbackRules.CHIP_SPARK, hand, 3)
			else:
				fx.feedback.fx.strip(WorldFeedback.DUST_FX, at)
