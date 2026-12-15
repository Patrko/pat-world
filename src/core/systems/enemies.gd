class_name Enemies
extends RefCounted
## Enemies on the map: EntityState with kind KIND_ENEMY and def_id = EnemyDef id.
## Static helpers shared by combat, the projectile system, the AI and the spawner.
##
## An enemy's `position` is its feet. Its body is a circle of EntityState.radius
## (EnemyDef.body_radius_px) centred on body_center() (hit tests), and its collision
## box is box_for_radius(radius): 2r x r at the feet, like the player's flat feet box
## (movement, knockback, building checks). `hp` counts down from EnemyDef.hp; an enemy
## at 0 HP is removed by Combat.kill_enemy(). The `ai` Dictionary and `ai_state` belong
## to EnemyAISystem (keys: EnemyAI), which fills them on the enemy's first tick.
## Flying enemies (EnemyDef.MOVE_FLY) move and are knocked back with the Collision
## flying rules (over water).


## enemy_despawned reasons: crumbled at dawn (night-only kinds) / far from every player.
const DESPAWN_DAWN: String = "dawn"
const DESPAWN_FAR: String = "far"


## Creates an enemy of `def_id` with its feet at `position`, full HP, and returns it;
## null (and nothing created) for an unknown def.
static func spawn(state: GameState, def_id: StringName, position: Vector2) -> EntityState:
	var def: EnemyDef = ContentDB.enemy(def_id)
	if def == null:
		return null
	var entity: EntityState = EntityState.new(state.next_entity_id, EntityState.KIND_ENEMY, def_id)
	state.next_entity_id += 1
	entity.position = position
	entity.hp = def.hp
	entity.radius = def.body_radius_px
	state.entities[entity.id] = entity
	return entity


## Collision box of a body circle of `radius` pixels: 2r wide, r high, at the feet.
static func box_for_radius(radius: float) -> Vector2:
	return Vector2(radius * 2.0, radius)


## Collision box of `entity`: from its radius, Collision.PLAYER_BOX when it has none.
static func box_of(entity: EntityState) -> Vector2:
	if entity.radius > 0.0:
		return box_for_radius(entity.radius)
	return Collision.PLAYER_BOX


## Centre of `entity`'s body circle (and of its collision box).
static func body_center(entity: EntityState) -> Vector2:
	return entity.position - Vector2(0.0, box_of(entity).y * 0.5)


## True when `entity` flies (its EnemyDef move_style is MOVE_FLY).
static func is_flying(entity: EntityState) -> bool:
	var def: EnemyDef = def_of(entity)
	return def != null and def.move_style == EnemyDef.MOVE_FLY


## Definition of `entity`, or null when unknown.
static func def_of(entity: EntityState) -> EnemyDef:
	return ContentDB.enemy(entity.def_id)


## Removes `entity` from the map without a death (no loot, no XP) and returns
## `enemy_despawned` {entity_id, def_id, reason} (global). Changes state.
static func despawn(state: GameState, entity: EntityState, reason: String) -> GameEvent:
	state.entities.erase(entity.id)
	return GameEvent.new(&"enemy_despawned", {"entity_id": entity.id, "def_id": entity.def_id, "reason": reason})


## Living enemies (HP > 0), in ascending entity id.
static func living(state: GameState) -> Array[EntityState]:
	var out: Array[EntityState] = []
	var ids: Array[int] = []
	ids.assign(state.entities.keys())
	ids.sort()
	for entity_id: int in ids:
		var entity: EntityState = state.entities[entity_id]
		if entity.kind == EntityState.KIND_ENEMY and entity.hp > 0:
			out.append(entity)
	return out
