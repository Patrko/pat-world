class_name ShadowStep
extends RefCounted
## The skill shadow_step (SkillDef.SHAPE_SHADOW, SPEC 11.7): the player stands behind the
## nearest enemy in the aim direction at once, facing it, and its next hit within CRIT_TICKS is
## a critical one (PlayerState.sure_crit_ticks). Static; use() changes state.
##
## The enemy: a living one within range_px whose body the sector of ARC_DEGREES around the aim
## touches, in line of sight, the nearest. "Behind" is the free place nearest to the far side,
## tried in turns of TURN_DEGREES around it.
## Event: `shadow_stepped` {from, position, entity_id}, then `position_corrected` {position}.

const ARC_DEGREES: float = 90.0
const CRIT_TICKS: int = 40
const TURN_DEGREES: float = 30.0
## Room between the bodies.
const GAP_PX: float = 3.0


static func target(state: GameState, player: PlayerState, direction: Vector2, range_px: float) -> EntityState:
	var origin: Vector2 = Interaction.feet_center(player.position)
	var best: EntityState = null
	var best_distance: float = INF
	for enemy: EntityState in Enemies.living(state):
		var center: Vector2 = Enemies.body_center(enemy)
		var distance: float = origin.distance_to(center)
		if distance < best_distance \
				and Combat.sector_hits_circle(origin, direction, range_px, ARC_DEGREES, center, enemy.radius) \
				and EnemyAI.has_line_of_sight(state, origin, center):
			best = enemy
			best_distance = distance
	return best


## The feet position behind `enemy`, or Vector2.INF when there is no room around it. Pure.
static func spot_behind(state: GameState, player: PlayerState, enemy: EntityState) -> Vector2:
	var center: Vector2 = Enemies.body_center(enemy)
	var away: Vector2 = center - Interaction.feet_center(player.position)
	away = away.normalized() if away.length_squared() > 0.000001 else Vector2(player.facing)
	var offset: Vector2 = player.position - Interaction.feet_center(player.position)
	var distance: float = enemy.radius + Combat.PLAYER_BODY_RADIUS_PX + GAP_PX
	for i: int in int(360.0 / TURN_DEGREES):
		# 0, +1, -1, +2, -2 ... turns.
		var turn: float = deg_to_rad(TURN_DEGREES) * float((i + 1) >> 1) * (1.0 if i % 2 == 1 else -1.0)
		var spot: Vector2 = center + away.rotated(turn) * distance + offset
		if not Collision.is_box_blocked(state, spot, Collision.PLAYER_BOX) \
				and EnemyAI.has_line_of_sight(state, center, Interaction.feet_center(spot)):
			return spot
	return Vector2.INF


static func check(state: GameState, player: PlayerState, direction: Vector2, range_px: float) -> String:
	if player.mount != 0:
		return "you are riding"
	if player.forced_ticks_left > 0:
		return "already moving"
	var enemy: EntityState = target(state, player, direction, range_px)
	if enemy == null:
		return "no enemy there"
	return "" if spot_behind(state, player, enemy) != Vector2.INF else "no room behind it"


static func use(state: GameState, player: PlayerState, direction: Vector2, range_px: float) -> Array[GameEvent]:
	var enemy: EntityState = target(state, player, direction, range_px)
	var from: Vector2 = player.position
	player.position = spot_behind(state, player, enemy)
	player.facing = Combat.cardinal(Enemies.body_center(enemy) - Interaction.feet_center(player.position))
	player.is_sprinting = false
	player.sure_crit_ticks = CRIT_TICKS
	return [
		GameEvent.new(&"shadow_stepped", {"from": from, "position": player.position, "entity_id": enemy.id}, player.id),
		GameEvent.new(&"position_corrected", {"position": player.position}, player.id),
	]
