class_name Blast
extends RefCounted
## Explosions: a cannon ball (explode), a fireball or a meteor (burst), a thrown bomb (bomb).
## None of them hurts a friend, a tamed animal or anything built. Changes state.
##
## All return `explosion` {position, radius, source} first, with the player it belongs to;
## source: &"cannon", &"fireball", &"meteor" or &"bomb".

## Attack power of a bomb against the player who threw it; it never knocks out.
const SELF_POWER: int = 16


## Hits every living enemy whose body circle touches the circle `radius_px` around `center`
## with attack power `power` (Combat.hit_enemy: defence, pushed away from the centre),
## in ascending entity id. `attacker_id`: the player who gets the XP, 0 = none. Returns
## `explosion` {position, radius} with that player, then the hits.
static func explode(state: GameState, attacker_id: int, center: Vector2, radius_px: float, power: int) -> Array[GameEvent]:
	var attacker: int = attacker_id if state.players.has(attacker_id) else 0
	var events: Array[GameEvent] = [_event(center, radius_px, &"cannon", attacker)]
	for enemy: EntityState in Enemies.living(state):
		var body: Vector2 = Enemies.body_center(enemy)
		if body.distance_to(center) <= radius_px + enemy.radius + Combat.GEOMETRY_EPSILON:
			events.append_array(Combat.hit_enemy(state, attacker, enemy, power, 0.0, body - center))
	return events


## Like explode(), and wild animals too; everybody hit gets `effect` for `effect_ticks`.
static func burst(state: GameState, attacker_id: int, center: Vector2, radius_px: float, power: int, crit_chance: float,
		effect: StringName, effect_ticks: int, source: StringName) -> Array[GameEvent]:
	var events: Array[GameEvent] = [_event(center, radius_px, source,
			attacker_id if state.players.has(attacker_id) else 0)]
	for body: EntityState in ThrownWeapons.hittable(state):
		if body.hp > 0 and state.entities.has(body.id) and _reaches(center, radius_px, body):
			events.append_array(ThrownWeapons.hit_body(state, attacker_id, body, power, crit_chance,
					Enemies.body_center(body) - center, 1.0, effect, 1.0, effect_ticks))
	return events


## A bomb: burst(), then the nodes with their tile centre in the circle and a min_tier up to
## `tier` break (NodeBreaking), and everybody near is pushed away a little: players and tamed
## animals without harm, the thrower with a few HP less.
static func bomb(state: GameState, thrower_id: int, center: Vector2, radius_px: float, power: int,
		tier: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = burst(state, thrower_id, center, radius_px, power, 0.0, &"", 0, &"bomb")
	var thrower: int = thrower_id if state.players.has(thrower_id) else 0
	if tier > ItemDef.TIER_NONE:
		for tile: Vector2i in BurningGround.tiles_within(center, radius_px):
			events.append_array(NodeBreaking.break_node(state, thrower, tile, tier))
	for animal: EntityState in Animals.all(state):
		if Animals.is_tamed(animal) and Animals.rider_of(animal) == 0 and animal.forced_ticks_left <= 0 \
				and _reaches(center, radius_px, animal):
			Motion.start_entity(animal, Motion.knockback_motion(Enemies.body_center(animal) - center), Motion.KNOCKBACK_TICKS)
	var player_ids: Array[int] = []
	player_ids.assign(state.players.keys())
	player_ids.sort()
	for player_id: int in player_ids:
		var player: PlayerState = state.players[player_id]
		var push: Vector2 = Interaction.feet_center(player.position) - center
		if player.fainted or player.hp <= 0 or push.length() > radius_px + Combat.PLAYER_BODY_RADIUS_PX:
			continue
		var room: int = player.hp - 3
		if player_id == thrower and room > 0:
			events.append_array(Combat.damage_player(state, player_id,
					mini(SELF_POWER, Combat.defense_of(player) + room), center, state.rng.stream(Combat.RNG_STREAM)))
		if player.forced_ticks_left <= 0 and player.mount == 0:
			Motion.start(player, Motion.knockback_motion(push), Motion.KNOCKBACK_TICKS)
	return events


static func _reaches(center: Vector2, radius_px: float, body: EntityState) -> bool:
	return Enemies.body_center(body).distance_to(center) <= radius_px + body.radius + Combat.GEOMETRY_EPSILON


static func _event(center: Vector2, radius_px: float, source: StringName, attacker: int) -> GameEvent:
	return GameEvent.new(&"explosion", {"position": center, "radius": radius_px, "source": source}, attacker)
