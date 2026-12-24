class_name EnemyPowers
extends RefCounted
## What special kinds of enemies can do (SPEC 11.6), switched on by EnemyDef fields. Static.
## Randomness comes from the stream the caller passes, or EnemyAI.RNG_STREAM.
##
## - split_count (fire slime): split() leaves that many small ones where it died: SMALL_*
##   of its HP and size, minor (Enemies.is_minor), so they do not split again.
##   `enemy_spawned` each, then `enemy_split` {entity_id, position, into: [entity ids]}.
## - blink_tiles (ember imp): try_blink() teleports it to a random free tile when it was hit
##   this tick or its target is closer than keep_min_px. `enemy_blinked` {entity_id, from,
##   position}.
## - move_style ghost (ash wraith): drift() moves it straight ahead through everything, at
##   GHOST_WALL_FACTOR of its speed while it overlaps something solid. It still needs line of
##   sight to hit anybody (EnemyAISystem), so it must come out of the wall first.

const SMALL_HP_FRACTION: float = 0.4
const SMALL_RADIUS_FACTOR: float = 0.7
const BLINK_TRIES: int = 12
const GHOST_WALL_FACTOR: float = 0.4
## EntityState.ai key: state.tick from which it may teleport again.
const KEY_BLINK_READY: String = "blink_ready"


static func split(state: GameState, enemy: EntityState, def: EnemyDef) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var into: Array[int] = []
	for i: int in def.split_count:
		var small: EntityState = Enemies.spawn(state, enemy.def_id, enemy.position)
		small.radius = enemy.radius * SMALL_RADIUS_FACTOR
		Enemies.make_minor(small, roundi(float(def.hp) * SMALL_HP_FRACTION))
		var side: Vector2 = Vector2.from_angle(TAU * float(i) / float(def.split_count)) * enemy.radius
		small.position = Collision.move_and_slide(state, enemy.position, side, Enemies.box_of(small),
				Enemies.is_flying(small))
		small.invulnerable_ticks = Combat.ENEMY_HIT_INVULNERABLE_TICKS
		EnemyAI.init_ai(small, small.position, EnemyAI.pack_of(enemy), state.rng.stream(EnemyAI.RNG_STREAM), state.tick)
		into.append(small.id)
		events.append(SpawnSystem.spawned_event(small))
	events.append(GameEvent.new(&"enemy_split", {"entity_id": enemy.id, "position": enemy.position, "into": into}))
	return events


## `dist`: how far `e` is from its target. True when it teleported. Changes state.
static func try_blink(state: GameState, e: EntityState, def: EnemyDef, dist: float, rng: RandomNumberGenerator,
		events: Array[GameEvent]) -> bool:
	if state.tick < EnemyAI.get_int(e, KEY_BLINK_READY) or e.forced_ticks_left > 0 \
			or (dist >= def.keep_min_px and EnemyAI.hit_tick_of(e) != state.tick):
		return false
	EnemyAI.set_num(e, KEY_BLINK_READY, float(state.tick + def.blink_cooldown_ticks))
	var box: Vector2 = Enemies.box_of(e)
	var center: Vector2 = Enemies.body_center(e)
	var tile: Vector2i = WorldMap.world_to_tile(center)
	for i: int in BLINK_TRIES:
		var to: Vector2i = tile + Vector2i(rng.randi_range(-def.blink_tiles, def.blink_tiles),
				rng.randi_range(-def.blink_tiles, def.blink_tiles))
		var position: Vector2 = LairBoss.feet_on_tile(to, box)
		if to == tile or Collision.is_box_blocked(state, position, box) or Collision.is_tile_under_body(state, to) \
				or not EnemyAI.has_line_of_sight(state, center, WorldMap.tile_to_world(to)):
			continue
		var from: Vector2 = e.position
		e.position = position
		e.velocity = Vector2.ZERO
		e.ai.erase(EnemyAI.KEY_PATH)
		events.append(GameEvent.new(&"enemy_blinked", {"entity_id": e.id, "from": from, "position": position}))
		return true
	return false


static func is_ghost(entity: EntityState) -> bool:
	var def: EnemyDef = Enemies.def_of(entity)
	return def != null and def.move_style == EnemyDef.MOVE_GHOST


## One step of `distance` px along `direction` (normalized), inside the map. Changes state.
static func drift(state: GameState, entity: EntityState, direction: Vector2, distance: float) -> void:
	var start: Vector2 = entity.position
	var box: Vector2 = Enemies.box_of(entity)
	if Collision.is_box_blocked(state, start, box, true):
		distance *= GHOST_WALL_FACTOR
	var limit: Vector2 = Vector2(state.world.width, state.world.height) * float(WorldMap.TILE_SIZE)
	var to: Vector2 = start + direction * distance
	entity.position = to.clamp(Vector2(box.x * 0.5, box.y), limit - Vector2(box.x * 0.5, 0.001))
	entity.velocity = entity.position - start
	if entity.velocity.length_squared() > 0.000001:
		entity.facing = Combat.cardinal(entity.velocity)
