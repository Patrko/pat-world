class_name DangerRules
extends RefCounted
## Which areas of the ground will hurt soon, read from the state alone: areas_of() the dragon
## (DragonSystem): the wind-up of claw, tail and breath, the fireballs still in the air and
## the circle it lands in; strikes(): the circles of lightning, meteors and blasts (Strikes;
## what comes down in them is drawn elsewhere). So a player who joins in the middle of the fight, or whose game was
## synced again, sees the same as the others. Static and pure; DangerAreas draws them.
##
## Every area has the centre, radius, direction and angle of its `danger_area` event, i.e. of
## the rule that hits, and the progress towards the strike.


## How long each kind of strike is announced.
const STRIKE_TICKS: Dictionary[StringName, int] = {
	Strikes.LIGHTNING: Strikes.LIGHTNING_TICKS, Strikes.METEOR: Meteors.WARN_TICKS, Strikes.BLAST: Elites.BLAST_TICKS,
}


class Area:
	extends RefCounted
	## The same area in the next frame: its place and strike tick, or the entity.
	var key: Vector3i = Vector3i.ZERO
	var entity_id: int = 0
	var attack_id: StringName = &""
	var center: Vector2 = Vector2.ZERO
	var radius: float = 0.0
	var direction: Vector2 = Vector2.RIGHT
	## 360 = a circle.
	var arc_degrees: float = 360.0
	## 0..1, 1 at the strike.
	var progress: float = 0.0
	var seconds_left: float = 0.0
	## A fireball of the dragon that comes down on it.
	var is_falling: bool = false

	func is_circle() -> bool:
		return arc_degrees >= 360.0


static func is_dragon(e: EntityState) -> bool:
	if e.kind != EntityState.KIND_ENEMY:
		return false
	var def: EnemyDef = Enemies.def_of(e)
	return def != null and def.brain == EnemyDef.BRAIN_DRAGON


## The areas of `e` after the step that made `tick`, `fraction` of the next one gone.
static func areas_of(e: EntityState, tick: int, fraction: float) -> Array[Area]:
	var out: Array[Area] = []
	var def: EnemyDef = Enemies.def_of(e)
	if def == null or e.hp <= 0:
		return out
	if e.ai_state == EnemyAI.STATE_WINDUP:
		var attack: Dictionary = DragonSystem.attack_of(def, EnemyAI.attack_id_of(e))
		if not attack.is_empty():
			var area: Area = _area(e, attack, Enemies.body_center(e), float(EnemyAI.windup_left_of(e)) - fraction)
			area.key = Vector3i(-e.id, def.attacks.find(attack), 0)
			area.direction = EnemyAI.aim_of(e)
			out.append(area)
	elif e.ai_state == DragonSystem.STATE_LANDING:
		var wave: Dictionary = DragonSystem.attack_of(def, DragonSystem.SHOCKWAVE)
		if not wave.is_empty():
			var spot: Vector2 = EnemyAI.get_vec(e, DragonSystem.KEY_LAND_AT, EnemyAI.home_of(e))
			var until: int = EnemyAI.get_int(e, DragonSystem.KEY_PHASE_UNTIL)
			var area: Area = _area(e, wave, spot - Vector2(0.0, Enemies.box_of(e).y * 0.5), ticks_to(until, tick, fraction))
			area.key = Vector3i(-e.id, def.attacks.find(wave), until)
			out.append(area)
	if e.ai.has(DragonSystem.KEY_MARKS):
		var ball: Dictionary = DragonSystem.attack_of(def, DragonSystem.FIREBALL)
		for value: Variant in SerialUtil.to_array(e.ai[DragonSystem.KEY_MARKS]):
			var mark: Array = SerialUtil.to_array(value)
			if mark.size() != 3 or ball.is_empty():
				continue
			var at: Vector2 = SerialUtil.vec2_from([mark[0], mark[1]])
			var hits_at: int = SerialUtil.to_int(mark[2], 0)
			var area: Area = _area(e, ball, at, ticks_to(hits_at, tick, fraction))
			area.key = Vector3i(roundi(at.x), roundi(at.y), hits_at)
			area.is_falling = true
			out.append(area)
	return out


## The circles in which something lands by itself (WorldEvents.strikes).
static func strikes(state: GameState, fraction: float) -> Array[Area]:
	var out: Array[Area] = []
	for strike: Dictionary in state.world.events.strikes:
		var area: Area = Area.new()
		var hits_at: int = strike["tick"]
		area.attack_id = strike["kind"]
		area.center = strike["position"]
		area.radius = strike["radius"]
		area.key = Vector3i(roundi(area.center.x), roundi(area.center.y), -hits_at * Strikes.KINDS.size() - Strikes.KINDS.find(area.attack_id))
		_set_time(area, ticks_to(hits_at, state.tick, fraction), STRIKE_TICKS.get(area.attack_id, Strikes.LIGHTNING_TICKS))
		out.append(area)
	return out


## Ticks (with the part of the next one) until the step that runs at state.tick `hits_at` is
## done, seen at `tick`.
static func ticks_to(hits_at: int, tick: int, fraction: float) -> float:
	return maxf(float(hits_at + 1 - tick) - fraction, 0.0)


## The outline of an area of `radius` around (0, 0), whole pixels, no point twice in a row; an
## arc has its tip first.
static func outline(radius: float, direction: Vector2, arc_degrees: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var is_whole: bool = arc_degrees >= 360.0
	var turn: float = TAU if is_whole else deg_to_rad(arc_degrees)
	var parts: int = maxi(8, ceili(radius * turn / 5.0))
	if not is_whole:
		out.append(Vector2.ZERO)
	var from: float = 0.0 if is_whole else direction.angle() - turn * 0.5
	for i: int in parts + (0 if is_whole else 1):
		var point: Vector2 = (Vector2.from_angle(from + turn * float(i) / float(parts)) * radius).round()
		if out.is_empty() or (out[out.size() - 1] != point and out[0] != point):
			out.append(point)
	return out


static func _area(e: EntityState, attack: Dictionary, center: Vector2, ticks_left: float) -> Area:
	var out: Area = Area.new()
	out.entity_id = e.id
	out.attack_id = EnemyDef.attack_id(attack)
	out.center = center
	out.radius = EnemyDef.attack_range(attack)
	out.arc_degrees = EnemyDef.attack_arc_degrees(attack)
	_set_time(out, ticks_left, EnemyDef.attack_windup_ticks(attack))
	return out


static func _set_time(area: Area, ticks_left: float, of_ticks: int) -> void:
	var left: float = maxf(ticks_left, 0.0)
	area.progress = clampf(1.0 - left / float(maxi(of_ticks, 1)), 0.0, 1.0)
	area.seconds_left = left / float(ClockState.TICKS_PER_SECOND)
