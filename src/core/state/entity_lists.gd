class_name EntityLists
extends RefCounted
## The entities of a GameState sorted by id, all of them and per kind, so the rules that run
## every tick never sort or search the whole map. GameState owns one (GameState.entities_of()).
##
## Only a cache: never saved, not part of StateHash. A new entity always takes the next id and
## no id is used twice, so `next_entity_id` and the number of entities tell whether one came or
## went; then the lists are made again when somebody asks. The lists are read-only, and old ones
## are never changed: a loop goes on over the entities that were there when it started.

const _NONE: Array[EntityState] = []

var _next_id: int = -1
var _count: int = -1
var _all: Array[EntityState] = []
## EntityState.KIND_* -> Array[EntityState]
var _by_kind: Dictionary[StringName, Array] = {}
var _enemy_ids: Array[StringName] = []


## Makes the lists again when `state` got or lost an entity. Call before reading them.
func update(state: GameState) -> void:
	if state.next_entity_id == _next_id and state.entities.size() == _count:
		return
	_next_id = state.next_entity_id
	_count = state.entities.size()
	var ids: Array[int] = []
	ids.assign(state.entities.keys())
	ids.sort()
	_all = []
	_by_kind = {}
	_enemy_ids = []
	for id: int in ids:
		var entity: EntityState = state.entities[id]
		_all.append(entity)
		if not _by_kind.has(entity.kind):
			var list: Array[EntityState] = []
			_by_kind[entity.kind] = list
		_by_kind[entity.kind].append(entity)
		if entity.kind == EntityState.KIND_ENEMY and not _enemy_ids.has(entity.def_id):
			_enemy_ids.append(entity.def_id)
	_all.make_read_only()
	_enemy_ids.make_read_only()
	for kind: StringName in _by_kind:
		_by_kind[kind].make_read_only()


## Every entity, in ascending id.
func all() -> Array[EntityState]:
	return _all


## The entities of `kind` (EntityState.KIND_*), in ascending id.
func of_kind(kind: StringName) -> Array[EntityState]:
	if _by_kind.has(kind):
		return _by_kind[kind]
	return _NONE


## The EnemyDef ids of the enemies on the map, each once.
func enemy_ids() -> Array[StringName]:
	return _enemy_ids
