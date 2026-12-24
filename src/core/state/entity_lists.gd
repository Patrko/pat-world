class_name EntityLists
extends RefCounted
## The entities of a GameState sorted by id, all of them and per kind, so the rules that run
## every tick never sort or search the whole map. GameState owns one: read it with
## GameState.sorted_entities(), entities_of() and enemy_kinds().
##
## Only a cache: never saved, not part of StateHash. A new entity always takes the next id and
## no id is used twice, so `next_id` and `count` (of the state the lists were made for) tell
## whether one came or went; then GameState has them made again. The lists are read-only, and
## old ones are never changed: a loop goes on over the entities that were there when it started.

const NONE: Array[EntityState] = []

## GameState.next_entity_id and the number of entities when the lists were made.
var next_id: int = -1
var count: int = -1

## Every entity, in ascending id.
var all: Array[EntityState] = []
## EntityState.KIND_* -> Array[EntityState], in ascending id.
var by_kind: Dictionary[StringName, Array] = {}
## The EnemyDef ids of the enemies on the map, each once.
var enemy_ids: Array[StringName] = []


## Makes the lists for `state` as it is now.
func rebuild(state: GameState) -> void:
	next_id = state.next_entity_id
	count = state.entities.size()
	var ids: Array[int] = []
	ids.assign(state.entities.keys())
	ids.sort()
	all = []
	by_kind = {}
	enemy_ids = []
	for id: int in ids:
		var entity: EntityState = state.entities[id]
		all.append(entity)
		if not by_kind.has(entity.kind):
			var list: Array[EntityState] = []
			by_kind[entity.kind] = list
		by_kind[entity.kind].append(entity)
		if entity.kind == EntityState.KIND_ENEMY and not enemy_ids.has(entity.def_id):
			enemy_ids.append(entity.def_id)
	all.make_read_only()
	enemy_ids.make_read_only()
	for kind: StringName in by_kind:
		by_kind[kind].make_read_only()
