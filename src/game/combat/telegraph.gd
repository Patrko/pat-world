class_name Telegraph
extends Node2D
## Ground telegraph of one enemy attack wind-up (SPEC 4.9 "enemies telegraph attacks",
## task 16b), drawn in code at whole pixels without antialiasing. Telegraphs (its
## manager) creates one on `enemy_windup` and calls advance() every frame with the
## enemy's state, GameServer.tick_fraction() and the drawn body centre.
##
## Shapes (shape_for()):
## - SHAPE_ARC (melee, arc < 360): the hit sector of the core rule (centre = the body
##   centre, radius = range_px, arc_degrees wide around ai.aim): a translucent area, a
##   denser fill growing from the centre with a 1 px edge line (it meets the outline on
##   the hit), and an opaque 1 px outline with a dark rim outside it, pulsing toward
##   cream faster and faster;
## - SHAPE_CIRCLE (melee, arc >= 360, the troll slam): the same as a disc;
## - SHAPE_AIM (projectile): a short dashed aim line along ai.aim (with a dark shadow
##   pixel under each) that fills solid, with a cross-bar tip.
## Colours (SPEC 9.1): RED, CREAM for the pulse, INK for the rim. The node is unshaded (the night tint and lights leave it
## at full colour) and sits on the ground layer under the characters (Telegraphs), so
## it never covers the player.
##
## Timing: progress() = (ticks - windup_left + tick_fraction) / ticks, from the enemy's
## `ai` (EnemyAI.windup_left_of). The wind-up event arrives after the step that set
## windup_left = ticks, and the strike step (the hit: player_hit, enemy_attacked) is
## `ticks` steps later (hit_tick()), so the fill reaches the outline on the frame the
## hit lands. When the enemy leaves the wind-up (the strike) it flashes the whole area
## for IMPACT_SECONDS and frees itself; when the enemy is gone (killed, despawned) it
## frees itself at once. View only.

const SHAPE_ARC: StringName = &"arc"
const SHAPE_CIRCLE: StringName = &"circle"
const SHAPE_AIM: StringName = &"aim"
## SPEC 9.1 health red.
const RED: Color = Color("ff4d4d") # RED (SPEC 9.1)
## Palette CREAM (pulse highlight) and INK (rim, aim shadow).
const PULSE_COLOR: Color = Color("fff6e0") # CREAM
const INK: Color = Color("1a1230") # INK
## Alpha of the whole danger area from the start.
const AREA_ALPHA: float = 0.14
## Alpha of the growing fill (drawn over the area) and of its edge line.
const FILL_ALPHA: float = 0.36
const FILL_EDGE_ALPHA: float = 0.85
## Alpha of the dark rim just outside the outline.
const RIM_ALPHA: float = 0.45
## The outline is opaque; it pulses toward PULSE_COLOR by up to this much.
const PULSE_MIX: float = 0.55
## Pulse rate (cycles per second) at the start and at the end of the wind-up.
const PULSE_HZ_START: float = 2.0
const PULSE_HZ_END: float = 7.0
## The strike flash: the whole area, fading out.
const IMPACT_SECONDS: float = 0.15
const IMPACT_ALPHA: float = 0.5
## Aim line: starts this far from the body centre, this long, dashes of DASH px.
const AIM_GAP_PX: float = 6.0
const AIM_LENGTH_PX: float = 28.0
const AIM_DASH: int = 2
const AIM_SHADOW_ALPHA: float = 0.6

static var _unshaded: CanvasItemMaterial = null

var entity_id: int = 0
var attack_id: StringName = &""
var shape: StringName = SHAPE_ARC
var ticks: int = 1
var range_px: float = 16.0
var arc_degrees: float = 90.0
var aim: Vector2 = Vector2.RIGHT
## Last progress drawn (0..1).
var progress: float = 0.0
## True once the strike happened (flashing out).
var struck: bool = false
## Progress last drawn before the strike (logs and checks).
var progress_before_strike: float = 0.0

var _elapsed: float = 0.0
var _impact_left: float = 0.0


## Shape for EnemyDef attack `attack` (see the class comment).
static func shape_for(attack: Dictionary) -> StringName:
	if EnemyDef.attack_kind(attack) == EnemyDef.ATTACK_PROJECTILE:
		return SHAPE_AIM
	return SHAPE_CIRCLE if EnemyDef.attack_arc_degrees(attack) >= 360.0 else SHAPE_ARC


## The attack of `def` with id `id`; {} when unknown.
static func attack_of(def: EnemyDef, id: StringName) -> Dictionary:
	if def == null:
		return {}
	for attack: Dictionary in def.attacks:
		if EnemyDef.attack_id(attack) == id:
			return attack
	return {}


## Wind-up progress 0..1 for a wind-up of `p_ticks` ticks with `windup_left` ticks left
## (ai.windup_left after the last step) and `fraction` (GameServer.tick_fraction()) of
## the next step elapsed. 1 for a wind-up of 0 ticks.
static func progress_at(p_ticks: int, windup_left: int, fraction: float) -> float:
	if p_ticks <= 0:
		return 1.0
	return clampf((float(p_ticks - windup_left) + clampf(fraction, 0.0, 1.0)) / float(p_ticks), 0.0, 1.0)


## state.tick at which the hit lands (the state after the strike step) for a wind-up of
## `p_ticks` whose `enemy_windup` was seen with state.tick == `windup_tick`.
static func hit_tick(windup_tick: int, p_ticks: int) -> int:
	return windup_tick + maxi(p_ticks, 0)


## A telegraph for attack `attack` (EnemyDef dictionary) of enemy `p_entity_id` aimed
## along `p_aim`, winding up for `p_ticks`.
static func create(p_entity_id: int, attack: Dictionary, p_aim: Vector2, p_ticks: int) -> Telegraph:
	var t: Telegraph = Telegraph.new()
	t.entity_id = p_entity_id
	t.attack_id = EnemyDef.attack_id(attack)
	t.shape = shape_for(attack)
	t.ticks = maxi(p_ticks, 0)
	t.range_px = EnemyDef.attack_range(attack)
	t.arc_degrees = EnemyDef.attack_arc_degrees(attack)
	t.aim = p_aim.normalized() if p_aim.length_squared() > 0.000001 else Vector2.RIGHT
	t.name = "Telegraph%d" % p_entity_id
	return t


func _init() -> void:
	if _unshaded == null:
		_unshaded = CanvasItemMaterial.new()
		_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = _unshaded


## One frame. `entity` = the enemy now (null = gone), `fraction` = tick fraction,
## `anchor` = its drawn body centre (world). Returns false once it is over (freed).
func advance(entity: EntityState, fraction: float, delta: float, anchor: Vector2) -> bool:
	if entity == null or entity.hp <= 0:
		queue_free()
		return false
	position = InterpolatedBody.pixel_round(anchor)
	_elapsed += delta
	if not struck:
		var winding: bool = EnemyAI.state_of(entity) == EnemyAI.STATE_WINDUP \
				and EnemyAI.attack_id_of(entity) == attack_id
		if winding:
			progress = progress_at(ticks, EnemyAI.windup_left_of(entity), fraction)
		else:
			strike()
	else:
		_impact_left -= delta
		if _impact_left <= 0.0:
			queue_free()
			return false
	queue_redraw()
	return true


## The hit landed: full progress, then the impact flash.
func strike() -> void:
	if struck:
		return
	struck = true
	progress_before_strike = progress
	progress = 1.0
	_impact_left = IMPACT_SECONDS
	queue_redraw()


func is_over() -> bool:
	return struck and _impact_left <= 0.0


## Fade of the impact flash (1 while winding up).
func _fade() -> float:
	return clampf(_impact_left / IMPACT_SECONDS, 0.0, 1.0) if struck else 1.0


## Outline colour now: red pulsing toward cream (faster near the hit); the impact
## flash is cream, fading.
func _outline_color() -> Color:
	if struck:
		return Color(PULSE_COLOR, _fade())
	var hz: float = lerpf(PULSE_HZ_START, PULSE_HZ_END, progress)
	var wave: float = 0.5 - 0.5 * cos(_elapsed * hz * TAU)
	return RED.lerp(PULSE_COLOR, PULSE_MIX * wave)


func _draw() -> void:
	match shape:
		SHAPE_AIM:
			_draw_aim()
		_:
			_draw_area()


func _draw_area() -> void:
	var r: float = roundf(range_px)
	if r < 1.0:
		return
	var outline: Color = _outline_color()
	if struck:
		_fill_sector(r, Color(RED, IMPACT_ALPHA * _fade()))
		_outline_sector(r + 1.0, Color(INK, RIM_ALPHA * _fade()))
		_outline_sector(r, outline)
		return
	_fill_sector(r, Color(RED, AREA_ALPHA))
	var fill_r: float = roundf(r * progress)
	if fill_r >= 1.0:
		_fill_sector(fill_r, Color(RED, FILL_ALPHA))
		if fill_r < r:
			_edge(fill_r, Color(RED, FILL_EDGE_ALPHA))
	_outline_sector(r + 1.0, Color(INK, RIM_ALPHA))
	_outline_sector(r, outline)


## Just the curved edge (no radial sides) at radius `r`.
func _edge(r: float, color: Color) -> void:
	if shape == SHAPE_CIRCLE:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, maxi(24, int(r * 1.5)), color, 1.0, false)
		return
	var half: float = deg_to_rad(arc_degrees * 0.5)
	draw_arc(Vector2.ZERO, r, aim.angle() - half, aim.angle() + half, maxi(6, int(r * half * 1.5)), color, 1.0,
			false)


## Filled sector (or disc) of radius `r` around the origin.
func _fill_sector(r: float, color: Color) -> void:
	if shape == SHAPE_CIRCLE:
		draw_circle(Vector2.ZERO, r, color, true, -1.0, false)
		return
	var half: float = deg_to_rad(arc_degrees * 0.5)
	var a0: float = aim.angle() - half
	var a1: float = aim.angle() + half
	var points: int = maxi(6, int(r * (a1 - a0) * 0.5))
	var poly: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
	for i: int in points + 1:
		var at: Vector2 = (Vector2.from_angle(lerpf(a0, a1, float(i) / float(points))) * r).round()
		if at != poly[poly.size() - 1]:
			poly.append(at)
	# A few px in the first moment have no area on whole pixels.
	if not Geometry2D.triangulate_polygon(poly).is_empty():
		draw_colored_polygon(poly, color)


## 1 px outline of the sector (or circle) of radius `r`.
func _outline_sector(r: float, color: Color) -> void:
	if shape == SHAPE_CIRCLE:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, maxi(24, int(r * 1.5)), color, 1.0, false)
		return
	var half: float = deg_to_rad(arc_degrees * 0.5)
	var a0: float = aim.angle() - half
	var a1: float = aim.angle() + half
	draw_arc(Vector2.ZERO, r, a0, a1, maxi(6, int(r * (a1 - a0) * 0.75)), color, 1.0, false)
	_pixel_line(Vector2i.ZERO, Vector2i((Vector2.from_angle(a0) * r).round()), color, 0)
	_pixel_line(Vector2i.ZERO, Vector2i((Vector2.from_angle(a1) * r).round()), color, 0)


func _draw_aim() -> void:
	var from: Vector2i = Vector2i((aim * AIM_GAP_PX).round())
	var to: Vector2i = Vector2i((aim * (AIM_GAP_PX + AIM_LENGTH_PX)).round())
	var cells: Array[Vector2i] = pixel_line(from, to)
	if cells.is_empty():
		return
	var solid: int = cells.size() if struck else roundi(float(cells.size()) * progress)
	var k: float = _fade()
	var pulse: Color = _outline_color()
	# Tip: a 3 px cross-bar at the end, so the direction reads at a glance.
	var tip: Vector2i = cells[cells.size() - 1]
	var side: Vector2 = aim.orthogonal()
	var lit: Array[Vector2i] = []
	var colors: Array[Color] = []
	for i: int in cells.size():
		@warning_ignore("integer_division")
		var dash_on: bool = (i / AIM_DASH) % 2 == 0
		if i < solid:
			lit.append(cells[i])
			colors.append(Color(RED, k))
		elif dash_on:
			lit.append(cells[i])
			colors.append(pulse)
	for s: float in [-1.0, 1.0]:
		lit.append(tip + Vector2i((side * s).round()))
		colors.append(Color(pulse, k) if not struck else Color(PULSE_COLOR, k))
	for p: Vector2i in lit:
		draw_rect(Rect2(Vector2(p + Vector2i(0, 1)), Vector2.ONE), Color(INK, AIM_SHADOW_ALPHA * k))
	for i: int in lit.size():
		draw_rect(Rect2(Vector2(lit[i]), Vector2.ONE), colors[i])


func _pixel_line(from: Vector2i, to: Vector2i, color: Color, skip_first: int) -> void:
	var cells: Array[Vector2i] = pixel_line(from, to)
	for i: int in range(skip_first, cells.size()):
		draw_rect(Rect2(Vector2(cells[i]), Vector2.ONE), color)


## The pixels of a 1 px line from `from` to `to` (Bresenham, both ends included).
static func pixel_line(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dx: int = absi(to.x - from.x)
	var dy: int = -absi(to.y - from.y)
	var sx: int = 1 if from.x < to.x else -1
	var sy: int = 1 if from.y < to.y else -1
	var err: int = dx + dy
	var p: Vector2i = from
	while true:
		out.append(p)
		if p == to:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			p.x += sx
		if e2 <= dx:
			err += dx
			p.y += sy
	return out
