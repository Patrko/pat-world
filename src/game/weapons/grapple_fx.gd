class_name GrappleFx
extends Node2D
## The rope of the grapple hook (`grapple_used`), for every player: it flies out in a wave,
## the claw catches with a spark, the rope goes tight while it pulls, then the claw comes back.
## One end is always at the drawn player, the other at the claw or the pulled body. View only.

const OUT_SECONDS: float = 0.07
const BACK_SECONDS: float = 0.12
const ROPE: Color = Color("f5c080") # WOOD_PALE
const ROPE_DARK: Color = Color("b8703a") # WOOD
const INK: Color = Color("1a1230")
## From the feet to the hand.
const HAND: Vector2 = Vector2(0, -8)
const LIFT: Vector2 = Vector2(0, -5)
const CAPACITY: int = 8


class Rope:
	extends RefCounted
	var active: bool = false
	var player_id: int = 0
	var entity_id: int = 0
	var hook: Vector2 = Vector2.ZERO
	var landing: Vector2 = Vector2.ZERO
	var t: float = 0.0
	var pull_seconds: float = 0.0
	var caught: bool = false
	var landed: bool = false


var fx: WeaponFx = null
var _ropes: Array[Rope] = []
var _alive: int = 0
var _was_drawn: bool = false


func _init(p_fx: WeaponFx) -> void:
	name = "GrappleRopes"
	fx = p_fx
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i: int in CAPACITY:
		_ropes.append(Rope.new())


func active_count() -> int:
	return _alive


func clear() -> void:
	for rope: Rope in _ropes:
		rope.active = false
	_alive = 0
	queue_redraw()


func start(e: GameEvent) -> void:
	var rope: Rope = _ropes[0]
	for r: Rope in _ropes:
		if not r.active:
			rope = r
			break
		if r.t > rope.t:
			rope = r
	if not rope.active:
		_alive += 1
	rope.active = true
	rope.player_id = e.player_id
	rope.entity_id = SerialUtil.to_int(e.data.get("entity_id"), 0)
	rope.hook = _vector(e.data.get("to"))
	rope.landing = _vector(e.data.get("landing"))
	rope.pull_seconds = float(SerialUtil.to_int(e.data.get("ticks"), 1)) / float(ClockState.TICKS_PER_SECOND)
	rope.t = 0.0
	rope.caught = false
	rope.landed = false


func advance(delta: float) -> void:
	if _alive == 0:
		if _was_drawn:
			_was_drawn = false
			queue_redraw()
		return
	for rope: Rope in _ropes:
		if not rope.active:
			continue
		rope.t += delta
		if not rope.caught and rope.t >= OUT_SECONDS:
			rope.caught = true
			_catch(rope)
		var end: float = OUT_SECONDS + rope.pull_seconds
		if rope.caught and not rope.landed and rope.entity_id != 0 and fx.rng.randf() < delta * 24.0:
			fx.feedback.fx.strip(WorldFeedback.DUST_FX, _claw(rope) - LIFT)
		if not rope.landed and rope.t >= end:
			rope.landed = true
			_land(rope)
		if rope.t >= end + BACK_SECONDS:
			rope.active = false
			_alive -= 1
	_was_drawn = true
	queue_redraw()


func _catch(rope: Rope) -> void:
	var at: Vector2 = rope.hook + LIFT
	fx.glow.strip(&"lightning_hit", at, 0.0, 0.0, 1)
	fx.air.ring(at, 2.0, 9.0, Color("fff6e0"), 1.0, 0.15)
	var tile: Vector2i = WorldMap.world_to_tile(rope.hook)
	if rope.entity_id == 0 and GameServer.state != null:
		var node_id: StringName = GameServer.state.world.live_node_at(tile)
		var kinds: Array[StringName] = [FeedbackRules.CHIP_WOOD]
		if not node_id.is_empty():
			kinds = FeedbackRules.hit_chips(ContentDB.node(node_id))
			fx.feedback.effects.start(SpriteEffects.TARGET_NODE, tile, SpriteEffects.FX_WOBBLE, 0.0,
					FeedbackRules.away_sign(rope.hook.x, _hand(rope).x))
		fx.feedback.burst(kinds, at, 1, 7, rope.hook.y + 6.0, 0.9, true)


func _land(rope: Rope) -> void:
	var at: Vector2 = rope.landing if rope.entity_id == 0 else _claw(rope) - LIFT
	fx.feedback.fx.strip(WorldFeedback.DUST_FX, at + Vector2(-5, -1))
	fx.feedback.fx.strip(WorldFeedback.DUST_FX, at + Vector2(5, -1))
	fx.ground.ring(at + Vector2(0, -2), 4.0, 13.0, Color("fff2be"), 1.0, 0.22)


## The hand of the player as drawn.
func _hand(rope: Rope) -> Vector2:
	var view: PlayerView = fx.view_of(rope.player_id)
	return (view.position if view != null else fx.feedback.feet_of(rope.player_id)) + HAND


## Where the claw holds: the drawn body it pulls, or the place it hit.
func _claw(rope: Rope) -> Vector2:
	var body: Node2D = fx.body_of(rope.entity_id) if rope.entity_id != 0 else null
	return body.position + Vector2(0, -8) if body != null else rope.hook + LIFT


func _draw() -> void:
	for rope: Rope in _ropes:
		if rope.active:
			_draw_rope(rope)


func _draw_rope(rope: Rope) -> void:
	var hand: Vector2 = _hand(rope)
	var claw: Vector2 = _claw(rope)
	var way: Vector2 = claw - hand
	var end: float = OUT_SECONDS + rope.pull_seconds
	var out: float = 1.0
	if rope.t < OUT_SECONDS:
		out = rope.t / OUT_SECONDS
	elif rope.t > end:
		out = 1.0 - (rope.t - end) / BACK_SECONDS
	var tip: Vector2 = hand + way * out
	draw_rope(self, hand, tip, 3.0 if rope.t < OUT_SECONDS or rope.t > end else 0.0, rope.t * 40.0)
	var sheet: FxSheet = FxSheet.of(&"grapple_hook")
	draw_texture_rect_region(sheet.texture, Rect2(InterpolatedBody.pixel_round(tip) - Vector2(sheet.anchor), Vector2(sheet.cell)),
			sheet.region(ProjectileView.direction_frame(way)))


## A twisted rope with a dark rim from `from` to `to`, waving `wave` px to the sides.
static func draw_rope(canvas: CanvasItem, from: Vector2, to: Vector2, wave: float, phase: float) -> void:
	var cells: Array[Vector2i] = Telegraph.pixel_line(Vector2i(from.round()), Vector2i(to.round()))
	var side: Vector2 = (to - from).normalized().orthogonal()
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in cells.size():
		var p: Vector2 = Vector2(cells[i])
		if wave > 0.0:
			# Still at both ends.
			var part: float = float(i) / float(maxi(cells.size() - 1, 1))
			p = (p + side * sin(float(i) * 0.35 + phase) * wave * sin(part * PI)).round()
		points.append(p)
	for p: Vector2 in points:
		canvas.draw_rect(Rect2(p - Vector2.ONE, Vector2(3, 3)), INK)
	for i: int in points.size():
		canvas.draw_rect(Rect2(points[i], Vector2.ONE), ROPE if i % 4 < 2 else ROPE_DARK)


static func _vector(value: Variant) -> Vector2:
	return value if value is Vector2 else Vector2.ZERO
