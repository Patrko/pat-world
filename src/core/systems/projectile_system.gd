class_name ProjectileSystem
extends System
## Projectiles in flight (arrows; goblin spears): EntityState with kind
## KIND_PROJECTILE, def_id = the item it is (e.g. &"arrow"), `velocity` in pixels per
## tick, `facing` the nearest cardinal of its direction, and `data`:
##   "team": String          TEAM_PLAYER (hits enemies) or TEAM_ENEMY (hits players);
##   "owner": float          player id (team player) or entity id (team enemy) that fired it;
##   "power": float          attack power of the hit;
##   "crit_chance": float    crit chance of the hit (player team);
##   "range_left": float     pixels it may still fly;
##   "flies_over": bool      (only turret shots) nothing on the map stops it;
##   "blast_radius": float   (only bombs) it hits nobody on its way but explodes where it
##                           ends (Blast, player team), whatever ended it.
##   "effect": String, "effect_chance": float, "effect_ticks": float   only when a hit puts
##                           a status effect on the target (set_effect).
## Numbers are floats (whole values for owner/power), as they come back from a JSON save.
##
## Each tick, in ascending entity id, a projectile flies min(speed, range_left) pixels,
## tested every SUBSTEP_PX pixels along the way (start point included), and stops at
## the first point that:
## - lies on a tile that blocks projectiles (blocks_projectile: outside the map, a
##   blocking node, a blocking structure, the solid part of a dwelling or the lair; water does not
##   block flight): removed, reason "blocked";
## - touches a target: team player: a living, not invulnerable enemy whose body circle
##   is within PROJECTILE_RADIUS_PX (nearest first, then lowest id), hit with
##   Combat.hit_enemy (pushed along the flight); team enemy: a living, not invulnerable
##   player whose body circle (Combat.PLAYER_BODY_RADIUS_PX around the feet centre) is
##   within reach, hit with Combat.damage_player (source behind it on its path).
##   Removed, reason "hit".
## Otherwise it moves the full distance; with no range left it is removed, reason
## "range". Removal emits `projectile_removed` {entity_id, position, reason}.
## Projectiles of the special weapons (bombs, fireballs, boomerangs...) fly by the rules of
## ThrownWeapons instead.
## A projectile spawned by a command moves in the same tick. Runs after MotionSystem
## and before CooldownSystem.

const TEAM_PLAYER: StringName = &"player"
const TEAM_ENEMY: StringName = &"enemy"

const KEY_TEAM: String = "team"
const KEY_OWNER: String = "owner"
const KEY_POWER: String = "power"
const KEY_CRIT_CHANCE: String = "crit_chance"
const KEY_RANGE_LEFT: String = "range_left"
const KEY_FLIES_OVER: String = "flies_over"
const KEY_BLAST_RADIUS: String = "blast_radius"
const KEY_EFFECT: String = "effect"
const KEY_EFFECT_CHANCE: String = "effect_chance"
const KEY_EFFECT_TICKS: String = "effect_ticks"

const SUBSTEP_PX: float = 2.0
const PROJECTILE_RADIUS_PX: float = 1.0
## Distance behind the hit point used as the source of a hit on a player.
const SOURCE_BEHIND_PX: float = 16.0


## Creates a projectile of `team` fired by `owner_id` at `position`, flying along
## `direction` (normalized here) at `speed_px_per_second` for `range_px` pixels, and
## returns it. Changes state.
static func spawn(state: GameState, team: StringName, owner_id: int, def_id: StringName, position: Vector2,
		direction: Vector2, speed_px_per_second: float, range_px: float, power: int,
		crit_chance: float) -> EntityState:
	var entity: EntityState = EntityState.new(state.next_entity_id, EntityState.KIND_PROJECTILE, def_id)
	state.next_entity_id += 1
	var dir: Vector2 = direction.normalized() if direction.length_squared() > 0.0 else Vector2.RIGHT
	entity.position = position
	entity.velocity = dir * speed_px_per_second / float(ClockState.TICKS_PER_SECOND)
	entity.facing = Combat.cardinal(dir)
	entity.data = {
		KEY_TEAM: String(team),
		KEY_OWNER: float(owner_id),
		KEY_POWER: float(power),
		KEY_CRIT_CHANCE: crit_chance,
		KEY_RANGE_LEFT: range_px,
	}
	state.entities[entity.id] = entity
	return entity


## `projectile_spawned` {entity_id, def_id, position, velocity, team, owner} for a new
## projectile (player id = owner for the player team, else 0).
static func spawned_event(entity: EntityState) -> GameEvent:
	return GameEvent.new(&"projectile_spawned", {
		"entity_id": entity.id, "def_id": entity.def_id, "position": entity.position,
		"velocity": entity.velocity, "team": team_of(entity), "owner": owner_of(entity),
	}, _event_player(entity))


## Makes a hit of `entity` put `effect` on the target (&"" = nothing). Changes state.
static func set_effect(entity: EntityState, effect: StringName, chance: float, ticks: int) -> void:
	if effect.is_empty():
		return
	entity.data[KEY_EFFECT] = String(effect)
	entity.data[KEY_EFFECT_CHANCE] = chance
	entity.data[KEY_EFFECT_TICKS] = float(ticks)


static func _effect_of_hit(state: GameState, entity: EntityState, target: RefCounted, hit: Array[GameEvent],
		by: int) -> Array[GameEvent]:
	if not entity.data.has(KEY_EFFECT):
		return [] as Array[GameEvent]
	return StatusEffects.from_hit(state, target, hit, SerialUtil.to_string_name(entity.data[KEY_EFFECT]),
			SerialUtil.to_float(entity.data.get(KEY_EFFECT_CHANCE), 1.0),
			SerialUtil.to_int(entity.data.get(KEY_EFFECT_TICKS), 0), by)


static func team_of(entity: EntityState) -> StringName:
	return SerialUtil.to_string_name(entity.data.get(KEY_TEAM))


static func owner_of(entity: EntityState) -> int:
	return SerialUtil.to_int(entity.data.get(KEY_OWNER), 0)


static func power_of(entity: EntityState) -> int:
	return SerialUtil.to_int(entity.data.get(KEY_POWER), 0)


static func crit_chance_of(entity: EntityState) -> float:
	return SerialUtil.to_float(entity.data.get(KEY_CRIT_CHANCE), 0.0)


static func range_left_of(entity: EntityState) -> float:
	return SerialUtil.to_float(entity.data.get(KEY_RANGE_LEFT), 0.0)


## True when a projectile cannot fly over `tile` (see the class comment).
static func blocks_projectile(state: GameState, tile: Vector2i) -> bool:
	return Collision.is_tile_blocked_flying(state, tile)


## Those of `bodies` that something flying `travel` px from `start` can touch, in the same order:
## the others need no look at every step of the way. A bit generous, so rounding decides nothing.
static func in_reach(bodies: Array[EntityState], start: Vector2, travel: float) -> Array[EntityState]:
	var out: Array[EntityState] = []
	for body: EntityState in bodies:
		if body.position.distance_to(start) <= travel + body.radius * 1.5 + PROJECTILE_RADIUS_PX + 8.0:
			out.append(body)
	return out


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for entity: EntityState in state.entities_of(EntityState.KIND_PROJECTILE):
		if not state.entities.has(entity.id):
			continue
		if ThrownWeapons.is_thrown(entity):
			events.append_array(ThrownWeapons.advance(state, entity))
		else:
			events.append_array(_advance(state, entity))
	return events


func _advance(state: GameState, entity: EntityState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var speed: float = entity.velocity.length()
	var range_left: float = range_left_of(entity)
	if not is_finite(speed) or speed <= 0.0 or not is_finite(range_left) or range_left <= 0.0:
		events.append_array(_end(state, entity, "range"))
		return events
	var dir: Vector2 = entity.velocity / speed
	var travel: float = minf(speed, range_left)
	var steps: int = maxi(1, ceili(travel / SUBSTEP_PX))
	var start: Vector2 = entity.position
	var team: StringName = team_of(entity)
	var flies_over: bool = SerialUtil.to_bool(entity.data.get(KEY_FLIES_OVER), false)
	var enemies: Array[EntityState] = []
	var animals: Array[EntityState] = []
	if team == TEAM_PLAYER:
		enemies = in_reach(state.entities_of(EntityState.KIND_ENEMY), start, travel)
		animals = in_reach(Animals.all(state), start, travel)
	for i: int in range(0, steps + 1):
		var p: Vector2 = start + dir * (travel * float(i) / float(steps))
		if not flies_over and blocks_projectile(state, WorldMap.world_to_tile(p)):
			entity.position = p
			events.append_array(_end(state, entity, "blocked"))
			return events
		if entity.data.has(KEY_BLAST_RADIUS):
			continue
		if team == TEAM_PLAYER:
			var enemy: EntityState = _enemy_at(enemies, p)
			if enemy != null:
				entity.position = p
				var attacker: int = owner_of(entity)
				var by: int = attacker if state.players.has(attacker) else 0
				var hit: Array[GameEvent] = Combat.hit_enemy(state, by, enemy, power_of(entity), crit_chance_of(entity), dir)
				events.append_array(hit)
				events.append_array(_effect_of_hit(state, entity, enemy, hit, by))
				events.append(_remove(state, entity, "hit"))
				return events
			var animal: EntityState = Animals.huntable_at(animals, p, PROJECTILE_RADIUS_PX + Combat.GEOMETRY_EPSILON)
			if animal != null:
				entity.position = p
				var hunter: int = owner_of(entity) if state.players.has(owner_of(entity)) else 0
				var wound: Array[GameEvent] = Animals.hurt(state, hunter, animal, power_of(entity), crit_chance_of(entity), dir)
				events.append_array(wound)
				events.append_array(_effect_of_hit(state, entity, animal, wound, hunter))
				events.append(_remove(state, entity, "hit"))
				return events
		elif team == TEAM_ENEMY:
			var player: PlayerState = _player_at(state, p)
			if player != null:
				entity.position = p
				var hit: Array[GameEvent] = Combat.damage_player(state, player.id, power_of(entity),
						p - dir * SOURCE_BEHIND_PX, state.rng.stream(Combat.RNG_STREAM))
				events.append_array(hit)
				events.append_array(_effect_of_hit(state, entity, player, hit, 0))
				events.append_array(Elites.after_hit(state, state.entities.get(owner_of(entity), null), player, hit))
				events.append(_remove(state, entity, "hit"))
				return events
	entity.position = start + dir * travel
	range_left -= travel
	entity.data[KEY_RANGE_LEFT] = range_left
	if range_left <= 0.000001:
		events.append_array(_end(state, entity, "range"))
	return events


## Removes `entity`; one with a blast radius explodes where it is.
func _end(state: GameState, entity: EntityState, reason: String) -> Array[GameEvent]:
	var events: Array[GameEvent] = [_remove(state, entity, reason)]
	var radius: float = SerialUtil.to_float(entity.data.get(KEY_BLAST_RADIUS), 0.0)
	if is_finite(radius) and radius > 0.0:
		events.append_array(Blast.explode(state, owner_of(entity), entity.position, radius, power_of(entity)))
	return events


## The one of `enemies` that is alive, not invulnerable and whose body circle touches `p`
## (nearest, then lowest id), or null.
func _enemy_at(enemies: Array[EntityState], p: Vector2) -> EntityState:
	var best: EntityState = null
	var best_dist: float = INF
	for enemy: EntityState in enemies:
		if enemy.invulnerable_ticks > 0 or enemy.hp <= 0:
			continue
		var dist: float = p.distance_to(Enemies.body_center(enemy))
		if dist <= enemy.radius + PROJECTILE_RADIUS_PX + Combat.GEOMETRY_EPSILON and dist < best_dist:
			best = enemy
			best_dist = dist
	return best


## The living, not invulnerable player whose body circle touches `p` (nearest, then
## lowest id), or null.
func _player_at(state: GameState, p: Vector2) -> PlayerState:
	var best: PlayerState = null
	var best_dist: float = INF
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if player.fainted or player.hp <= 0 or player.invulnerable_ticks > 0:
			continue
		var dist: float = p.distance_to(Interaction.feet_center(player.position))
		if dist <= Combat.PLAYER_BODY_RADIUS_PX + PROJECTILE_RADIUS_PX + Combat.GEOMETRY_EPSILON \
				and (dist < best_dist or (dist == best_dist and player_id < best.id)):
			best = player
			best_dist = dist
	return best


func _remove(state: GameState, entity: EntityState, reason: String) -> GameEvent:
	state.entities.erase(entity.id)
	return GameEvent.new(&"projectile_removed",
			{"entity_id": entity.id, "position": entity.position, "reason": reason}, _event_player(entity))


static func _event_player(entity: EntityState) -> int:
	return owner_of(entity) if team_of(entity) == TEAM_PLAYER else 0
