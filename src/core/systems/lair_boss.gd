class_name LairBoss
extends RefCounted
## The troll lair's boss (SPEC 4.9): the EnemyDef with lair_boss set (the forest troll;
## the first by id if there were several). Static; SpawnSystem calls check_spawn() every
## tick, Combat.kill_enemy() calls on_killed().
##
## - Spawns once: when the world has a lair (WorldMap.lair, non-zero size), the boss was
##   never defeated (WorldState.boss_defeated), none is alive, and a valid player (not
##   fainted) has its feet within SPAWN_RADIUS_TILES tiles of the lair centre. It
##   stands at spawn_position() (the lair entrance, else the nearest free spot around
##   the lair), which is its AI home; `enemy_spawned`. It is never despawned for
##   distance, so it stays until killed.
## - Leashed: its AI gives up beyond EnemyAI.BOSS_LEASH_PX from home and walks back.
## - Two attack patterns (EnemyDef.attacks, used in turn by the AI):
##   "smash": a slow overhead smash, melee arc 120 degrees in front, range 28 px,
##             24-tick wind-up (views: raise the club toward ai.aim; dodge sideways or
##             back);
##   "slam":   a ground slam hitting every player within 40 px all around it (arc
##             360), 36-tick wind-up, 1.5 x power (views: crouch and show the circle on
##             the ground; dodge out of the circle or through it with i-frames).
## - Death: its loot and XP (big) like any enemy (Combat.kill_enemy), then
##   WorldState.boss_defeated = true and `boss_defeated` {def_id, entity_id}; it never
##   respawns.

const SPAWN_RADIUS_TILES: float = 12.0
## Rings of tiles around the lair searched for a free spawn spot.
const SEARCH_RINGS: int = 4

const _TILE: float = float(WorldMap.TILE_SIZE)


## The boss definition, or null when there is none.
static func boss_def() -> EnemyDef:
	for id: StringName in ContentDB.enemy_ids():
		var def: EnemyDef = ContentDB.enemy(id)
		if def != null and def.lair_boss:
			return def
	return null


static func is_boss(entity: EntityState) -> bool:
	var def: EnemyDef = Enemies.def_of(entity)
	return def != null and def.lair_boss


## The living boss on the map, or null.
static func living_boss(state: GameState) -> EntityState:
	for enemy: EntityState in Enemies.living(state):
		if is_boss(enemy):
			return enemy
	return null


## True when the map has a lair.
static func has_lair(state: GameState) -> bool:
	var map: WorldMap = state.world.map
	return map != null and map.lair.size.x > 0 and map.lair.size.y > 0


## Pixel centre of the lair footprint.
static func lair_center(state: GameState) -> Vector2:
	var lair: Rect2i = state.world.map.lair
	return Vector2(lair.position) * _TILE + Vector2(lair.size) * _TILE * 0.5


## Feet position for a body of `box` standing centred on `tile`.
static func feet_on_tile(tile: Vector2i, box: Vector2) -> Vector2:
	return WorldMap.tile_to_world(tile) + Vector2(0.0, box.y * 0.5)


## Where the boss of `def` spawns: centred on the lair entrance tile when its box is free
## there, else on the first free tile of the rings around the lair (nearest ring first,
## row by row); Vector2.INF when nothing is free.
static func spawn_position(state: GameState, def: EnemyDef) -> Vector2:
	var lair: Rect2i = state.world.map.lair
	var box: Vector2 = Enemies.box_for_radius(def.body_radius_px)
	var entrance: Vector2 = feet_on_tile(WorldMap.entrance_tile(lair), box)
	if not Collision.is_box_blocked(state, entrance, box):
		return entrance
	for ring: int in range(1, SEARCH_RINGS + 1):
		var rect: Rect2i = lair.grow(ring)
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				if x != rect.position.x and x != rect.end.x - 1 and y != rect.position.y and y != rect.end.y - 1:
					continue
				var pos: Vector2 = feet_on_tile(Vector2i(x, y), box)
				if not Collision.is_box_blocked(state, pos, box):
					return pos
	return Vector2.INF


## Spawns the boss when the rules of the class comment allow it. Returns the events.
## Changes state.
static func check_spawn(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if state.world.boss_defeated or not has_lair(state):
		return events
	var center: Vector2 = lair_center(state)
	var radius: float = SPAWN_RADIUS_TILES * _TILE
	var near: bool = false
	for player_id: int in state.players:
		var player: PlayerState = state.players[player_id]
		if EnemyAI.is_valid_target(player) and player.position.distance_to(center) <= radius:
			near = true
			break
	if not near or living_boss(state) != null:
		return events
	var def: EnemyDef = boss_def()
	if def == null:
		return events
	var pos: Vector2 = spawn_position(state, def)
	if not pos.is_finite():
		return events
	var boss: EntityState = Enemies.spawn(state, def.id, pos)
	EnemyAI.init_ai(boss, pos, 0, state.rng.stream(SpawnSystem.RNG_STREAM), state.tick)
	events.append(SpawnSystem.spawned_event(boss))
	return events


## Called by Combat.kill_enemy for every killed enemy: for the boss, marks it defeated
## and returns `boss_defeated` {def_id, entity_id} (global). Changes state.
static func on_killed(state: GameState, enemy: EntityState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if not is_boss(enemy):
		return events
	state.world.boss_defeated = true
	events.append(GameEvent.new(&"boss_defeated", {"def_id": enemy.def_id, "entity_id": enemy.id}))
	return events
