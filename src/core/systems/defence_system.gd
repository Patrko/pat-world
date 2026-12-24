class_name DefenceSystem
extends System
## Structures that fight and warn (SPEC 11.5; StructureDef.work). Goes only over the working
## ones (WorldState.working_structures()), row by row. Runs with the combat systems, before
## CooldownSystem.
##
## - spikes: an enemy on them that does not fly is hit with work_power, one hit per trap every
##   work_ticks. `trap_triggered` {tile, entity_id} (global), then the hit;
## - turret, looking every LOOK_TICKS ticks (not all in the same one): with a work_item in its
##   container it shoots at the enemy nearest to it within work_radius_tiles, over walls and
##   trees. `turret_fired` {tile, id, position (aimed at)} (global), `projectile_spawned`,
##   `container_changed`. With blast_radius_tiles the shot explodes there (Blast);
## - alarm, looking as often: `alarm_rang` {tile, position (of the enemy), def_id} (global)
##   when an enemy is within work_radius_tiles, then quiet for work_ticks.
## Kills count for the player who built it (KEY_OWNER) while that player is in the world.

const LOOK_TICKS: int = 5
const TURRET_SPEED_PX: float = 260.0


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if state.world.structures.is_empty():
		return events
	_tick_spikes(state, events)
	_tick_lookouts(state, events)
	return events


func _tick_spikes(state: GameState, events: Array[GameEvent]) -> void:
	var world: WorldState = state.world
	if world.working_structures(StructureDef.WORK_SPIKES).is_empty():
		return
	for enemy: EntityState in Enemies.living(state):
		if enemy.invulnerable_ticks > 0 or Enemies.is_flying(enemy):
			continue
		for tile: Vector2i in Collision.tiles_under(enemy.position, Enemies.box_of(enemy)):
			var def: StructureDef = world.structure_def_at(tile)
			if def == null or def.work != StructureDef.WORK_SPIKES or not _is_ready(state, tile):
				continue
			world.structures[tile][WorldState.KEY_READY] = state.tick + def.work_ticks
			events.append(GameEvent.new(&"trap_triggered", {"tile": tile, "entity_id": enemy.id}))
			events.append_array(Combat.hit_enemy(state, _owner_in_world(state, tile), enemy, def.work_power, 0.0, Vector2.ZERO))
			break


func _tick_lookouts(state: GameState, events: Array[GameEvent]) -> void:
	var enemies: Array[EntityState] = []
	var has_looked: bool = false
	for work: StringName in [StructureDef.WORK_TURRET, StructureDef.WORK_ALARM]:
		for tile: Vector2i in state.world.working_structures(work):
			if posmod(state.tick + tile.x * 3 + tile.y, LOOK_TICKS) != 0 or not _is_ready(state, tile):
				continue
			var def: StructureDef = state.world.structure_def_at(tile)
			if def == null or def.work != work:
				continue
			if work == StructureDef.WORK_TURRET and not _has_ammo(state.world, tile, def):
				continue
			if not has_looked:
				enemies = Enemies.living(state)
				has_looked = true
			var enemy: EntityState = _nearest(enemies, WorldState.tile_center(tile), def.work_radius_tiles * WorldMap.TILE_SIZE)
			if enemy == null:
				continue
			state.world.structures[tile][WorldState.KEY_READY] = state.tick + def.work_ticks
			if work == StructureDef.WORK_TURRET:
				_shoot(state, tile, def, enemy, events)
			else:
				events.append(GameEvent.new(&"alarm_rang", {"tile": tile, "position": enemy.position, "def_id": enemy.def_id}))


static func _shoot(state: GameState, tile: Vector2i, def: StructureDef, enemy: EntityState, events: Array[GameEvent]) -> void:
	state.world.container_at(tile).remove(def.work_item, 1)
	var from: Vector2 = WorldState.tile_center(tile)
	var target: Vector2 = Enemies.body_center(enemy)
	var blast_px: float = def.blast_radius_tiles * WorldMap.TILE_SIZE
	# A shot that explodes does so where the enemy was; an arrow flies on for the full range.
	var distance: float = maxf(from.distance_to(target), 1.0) if blast_px > 0.0 else def.work_radius_tiles * WorldMap.TILE_SIZE
	var shot: EntityState = ProjectileSystem.spawn(state, ProjectileSystem.TEAM_PLAYER,
			_owner_in_world(state, tile), def.work_item, from, target - from, TURRET_SPEED_PX, distance, def.work_power, 0.0)
	shot.data[ProjectileSystem.KEY_FLIES_OVER] = true
	if blast_px > 0.0:
		shot.data[ProjectileSystem.KEY_BLAST_RADIUS] = blast_px
	events.append(GameEvent.new(&"turret_fired", {"tile": tile, "id": def.id, "position": target}))
	events.append(ProjectileSystem.spawned_event(shot))
	events.append(GameEvent.new(&"container_changed", {"tile": tile}))


## The enemy of `enemies` (ascending ids) nearest to `from` within `radius_px`, or null.
static func _nearest(enemies: Array[EntityState], from: Vector2, radius_px: float) -> EntityState:
	var best: EntityState = null
	var best_distance: float = INF
	for enemy: EntityState in enemies:
		var distance: float = Enemies.body_center(enemy).distance_to(from)
		if distance <= radius_px and distance < best_distance:
			best = enemy
			best_distance = distance
	return best


static func _has_ammo(world: WorldState, tile: Vector2i, def: StructureDef) -> bool:
	var container: Inventory = world.container_at(tile)
	return container != null and container.has(def.work_item)


static func _is_ready(state: GameState, tile: Vector2i) -> bool:
	return state.tick >= state.world.structure_int(tile, WorldState.KEY_READY)


## The builder when it is in the world now, else 0: a friend who left gets no XP.
static func _owner_in_world(state: GameState, tile: Vector2i) -> int:
	var owner: int = state.world.structure_int(tile, WorldState.KEY_OWNER)
	return owner if state.players.has(owner) else 0
