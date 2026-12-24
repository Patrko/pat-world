class_name DragonFighter
extends RefCounted
## A careful player for tests of the dragon fight: it leaves every announced danger area
## (`danger_area`) and burning ground, dodges when it cannot walk out in time, hits when the
## dragon can be reached and drinks a potion when low. It only uses commands and what a real
## player can see.

const DRINK_BELOW: float = 0.4

var f: CombatFixture
var dragon: EntityState
## {"event": GameEvent, "hits_at": int}
var _dangers: Array[Dictionary] = []


func _init(p_fixture: CombatFixture, p_dragon: EntityState) -> void:
	f = p_fixture
	dragon = p_dragon


## One tick; returns its events.
func step() -> Array[GameEvent]:
	for cmd: Command in _decide():
		cmd.player_id = f.player.id
		f.sim.submit(cmd)
	var now: int = f.state.tick
	var events: Array[GameEvent] = f.sim.step()
	for e: GameEvent in CombatFixture.of_type(events, &"danger_area"):
		_dangers.append({"event": e, "hits_at": now + int(e.data["ticks"])})
	_dangers = _dangers.filter(func(d: Dictionary) -> bool: return f.state.tick <= int(d["hits_at"]))
	return events


func _decide() -> Array[Command]:
	var out: Array[Command] = []
	var p: PlayerState = f.player
	if p.fainted:
		return out
	var here: Vector2 = f.center()
	if not _is_safe(here, 1000):
		var escape: Vector2 = _escape()
		var soonest: int = _soonest(here)
		if soonest <= 3 and p.stamina >= Combat.DODGE_STAMINA_COST and p.dodge_cooldown_ticks == 0:
			out.append(DodgeCommand.new(escape))
		else:
			out.append(_move(escape, p.stamina > 25.0))
		return out
	if float(p.hp) < DRINK_BELOW * float(p.max_hp) and p.inventory.has(&"health_potion"):
		for i: int in Inventory.SIZE:
			var stack: ItemStack = p.inventory.get_slot(i)
			if stack != null and stack.item_id == &"health_potion":
				out.append(UseItemCommand.new(i))
				return out
	var target: EntityState = _target()
	if target == null:
		return out
	var to_target: Vector2 = Enemies.body_center(target) - here
	var weapon: Combat.Weapon = Combat.weapon_of(p)
	if to_target.length() > weapon.reach_px + target.radius - 4.0:
		var walk: MoveCommand = _move(to_target.normalized(), false)
		if _is_safe(walk.target_position - Vector2(0.0, Collision.PLAYER_BOX.y * 0.5), 1000):
			out.append(walk)
	elif p.action_cooldown_ticks == 0 and p.stamina >= weapon.stamina_cost + Combat.DODGE_STAMINA_COST:
		out.append(AttackCommand.new(to_target.normalized()))
	return out


## The nearest helper that came close, else the dragon when it is on the ground.
func _target() -> EntityState:
	var best: EntityState = null
	for enemy: EntityState in Enemies.living(f.state):
		var near: float = enemy.position.distance_to(f.player.position)
		if enemy == dragon:
			if DragonSystem.is_airborne(dragon):
				continue
		elif near > 70.0 and not DragonSystem.is_airborne(dragon):
			continue
		if best == null or near < best.position.distance_to(f.player.position):
			best = enemy
	return best


func _move(direction: Vector2, sprint: bool) -> MoveCommand:
	var step_px: float = MoveCommand.speed(sprint, false, StatusEffects.speed_factor(f.player)) / 20.0
	var to: Vector2 = Collision.move_and_slide(f.state, f.player.position, direction * step_px, Collision.PLAYER_BOX)
	return MoveCommand.new(to, Combat.cardinal(direction), sprint)


## The direction that gets out of danger soonest; of equal ones the one that stays nearest to
## the middle of the arena (running off lets the dragon go home and rest).
func _escape() -> Vector2:
	var best: Vector2 = Vector2.DOWN
	var best_score: float = INF
	for i: int in 16:
		var dir: Vector2 = Vector2.from_angle(TAU * float(i) / 16.0)
		var score: float = 1000.0
		var at: Vector2 = f.player.position
		for distance: int in range(4, 96, 4):
			at = Collision.move_and_slide(f.state, at, dir * 4.0, Collision.PLAYER_BOX)
			if _is_safe(at - Vector2(0.0, Collision.PLAYER_BOX.y * 0.5), 1000):
				score = float(distance) + at.distance_to(EnemyAI.home_of(dragon)) * 0.1
				break
		if score < best_score:
			best_score = score
			best = dir
	return best


func _soonest(at: Vector2) -> int:
	var out: int = 1000
	for danger: Dictionary in _dangers:
		if covers(danger["event"], at, 2.0):
			out = mini(out, int(danger["hits_at"]) - f.state.tick)
	return out


func _is_safe(at: Vector2, within: int) -> bool:
	return _soonest(at) >= within and not BurningGround.is_burning(f.state, WorldMap.world_to_tile(at))


## True when a player whose feet centre is at `at` stands in the area of `danger`.
static func covers(danger: GameEvent, at: Vector2, margin: float = 0.0) -> bool:
	var from: Vector2 = danger.data["position"]
	var direction: Vector2 = danger.data["direction"]
	var radius: float = danger.data["radius"]
	var arc: float = danger.data["arc_degrees"]
	return Combat.sector_hits_circle(from, direction, radius, arc, at, Combat.PLAYER_BODY_RADIUS_PX + margin)
