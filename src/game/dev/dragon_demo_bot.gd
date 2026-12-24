class_name DragonDemoBot
extends RefCounted
## A careful player for dragon_demo: it holds the keys a person would (Input), sees only what
## is drawn (DangerRules, burning ground), leaves every marked area, dodges when it is late,
## hits the dragon or its helpers when it can and drinks when low. Dev only.

const DIRECTIONS: int = 8
const DRINK_BELOW: float = 0.45

var controller: PlayerController = null
var dragon: EntityState = null
var faints: int = 0
var hits_taken: int = 0
var _tick: int = -1
var _areas: Array[DangerRules.Area] = []


func _init(p_controller: PlayerController, p_dragon: EntityState) -> void:
	controller = p_controller
	dragon = p_dragon
	controller.aim_override_enabled = true


func note(e: GameEvent) -> void:
	if e.type == &"player_fainted":
		faints += 1
	elif e.type == &"player_hit":
		hits_taken += 1


func release() -> void:
	for action: StringName in [&"move_left", &"move_right", &"move_up", &"move_down", &"attack", &"sprint_dodge"]:
		Input.action_release(action)


func act(state: GameState) -> void:
	if state.tick == _tick:
		return
	_tick = state.tick
	release()
	var player: PlayerState = state.players[1]
	if player.fainted:
		return
	_areas = DangerRules.areas_of(dragon, state.tick, 0.0)
	var here: Vector2 = Interaction.feet_center(player.position)
	if not _is_safe(state, here):
		_flee(state, player, here)
		return
	if float(player.hp) < DRINK_BELOW * float(player.max_hp):
		for i: int in Inventory.SIZE:
			var stack: ItemStack = player.inventory.get_slot(i)
			if stack != null and stack.item_id == &"health_potion":
				var drink: UseItemCommand = UseItemCommand.new(i)
				drink.player_id = 1
				GameServer.submit(drink)
				return
	var target: EntityState = _target(state, player)
	if target == null:
		return
	var way: Vector2 = Enemies.body_center(target) - here
	controller.aim_override = Enemies.body_center(target)
	if way.length() > Combat.weapon_of(player).reach_px + target.radius - 5.0:
		if _is_safe(state, here + way.normalized() * 8.0):
			_walk(way)
	elif player.stamina > 35.0:
		Input.action_press(&"attack")


func _target(state: GameState, player: PlayerState) -> EntityState:
	var best: EntityState = null
	for enemy: EntityState in Enemies.living(state):
		var away: float = enemy.position.distance_to(player.position)
		if (enemy == dragon and DragonSystem.is_airborne(dragon)) or (enemy != dragon and away > 90.0):
			continue
		if best == null or away < best.position.distance_to(player.position):
			best = enemy
	return best


func _is_safe(state: GameState, at: Vector2) -> bool:
	if BurningGround.is_burning(state, WorldMap.world_to_tile(at)) \
			or state.world.terrain_at(WorldMap.world_to_tile(at)) == Terrain.LAVA:
		return false
	for area: DangerRules.Area in _areas:
		if Combat.sector_hits_circle(area.center, area.direction, area.radius, area.arc_degrees, at, Combat.PLAYER_BODY_RADIUS_PX + 3.0):
			return false
	return true


func _flee(state: GameState, player: PlayerState, here: Vector2) -> void:
	var best: Vector2 = Vector2.DOWN
	var best_score: float = INF
	for i: int in DIRECTIONS:
		var way: Vector2 = Vector2.from_angle(TAU * float(i) / float(DIRECTIONS))
		for away: int in range(6, 120, 6):
			var at: Vector2 = here + way * float(away)
			if Collision.is_box_blocked(state, at + Vector2(0, 3), Collision.PLAYER_BOX):
				break
			if _is_safe(state, at):
				var score: float = float(away) + at.distance_to(EnemyAI.home_of(dragon)) * 0.1
				if score < best_score:
					best_score = score
					best = way
				break
	_walk(best)
	var soonest: float = 10.0
	for area: DangerRules.Area in _areas:
		soonest = minf(soonest, area.seconds_left)
	if player.stamina > 25.0 and (soonest < 0.5 or best_score > 40.0):
		Input.action_press(&"sprint_dodge")


func _walk(way: Vector2) -> void:
	var dir: Vector2 = way.normalized()
	if absf(dir.x) > 0.38:
		Input.action_press(&"move_right" if dir.x > 0.0 else &"move_left")
	if absf(dir.y) > 0.38:
		Input.action_press(&"move_down" if dir.y > 0.0 else &"move_up")
