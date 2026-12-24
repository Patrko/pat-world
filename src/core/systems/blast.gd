class_name Blast
extends RefCounted
## An explosion that hurts enemies (a cannon ball, a bomb): never players, animals or
## anything built. Changes state.


## Hits every living enemy whose body circle touches the circle `radius_px` around `center`
## with attack power `power` (Combat.hit_enemy: defence, pushed away from the centre),
## in ascending entity id. `attacker_id`: the player who gets the XP, 0 = none. Returns
## `explosion` {position, radius} with that player, then the hits.
static func explode(state: GameState, attacker_id: int, center: Vector2, radius_px: float, power: int) -> Array[GameEvent]:
	var attacker: int = attacker_id if state.players.has(attacker_id) else 0
	var events: Array[GameEvent] = [GameEvent.new(&"explosion", {"position": center, "radius": radius_px}, attacker)]
	for enemy: EntityState in Enemies.living(state):
		var body: Vector2 = Enemies.body_center(enemy)
		if body.distance_to(center) <= radius_px + enemy.radius + Combat.GEOMETRY_EPSILON:
			events.append_array(Combat.hit_enemy(state, attacker, enemy, power, 0.0, body - center))
	return events
