class_name StructureIndex
extends RefCounted
## Where the structures stand that do something on their own (StructureDef.work), so the
## rules for them never go over every wall of a base. WorldState owns one and keeps it up to
## date in put_structure() / erase_structure().
##
## Only a cache: it is rebuilt from the structures when it is first used (a new or loaded
## world) and when their number is not the expected one (`count`: something wrote to
## WorldState.structures directly, as tests do). The tiles are always sorted row by row, so
## every computer goes over them in the same order, however its index came to be.

## Number of structures the index was made for; -1 = not built.
var count: int = -1

## StructureDef.work id -> its tiles (Array[Vector2i]).
var _tiles: Dictionary[StringName, Array] = {}


## Sorted tiles of the structures in `structures` that do `work`.
func tiles(work: StringName, structures: Dictionary[Vector2i, Dictionary]) -> Array[Vector2i]:
	if count != structures.size():
		_rebuild(structures)
	var out: Array[Vector2i] = []
	if _tiles.has(work):
		out = _tiles[work]
	return out


## The structure on `tile` is about to go from `structures`.
func removed(tile: Vector2i, structures: Dictionary[Vector2i, Dictionary]) -> void:
	if count != structures.size():
		count = -1
	if count < 0 or not structures.has(tile):
		return
	for work: StringName in _tiles:
		_tiles[work].erase(tile)
	count -= 1


## `structures` has a new entry on `tile`.
func added(tile: Vector2i, structures: Dictionary[Vector2i, Dictionary]) -> void:
	if count != structures.size() - 1:
		count = -1
	if count < 0:
		return
	count += 1
	var work: StringName = _work_of(structures[tile])
	if not work.is_empty():
		_list(work).append(tile)
		_list(work).sort_custom(is_before)


## Row by row order of tiles.
static func is_before(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)


func _rebuild(structures: Dictionary[Vector2i, Dictionary]) -> void:
	_tiles.clear()
	for tile: Vector2i in structures:
		var work: StringName = _work_of(structures[tile])
		if not work.is_empty():
			_list(work).append(tile)
	for work: StringName in _tiles:
		_tiles[work].sort_custom(is_before)
	count = structures.size()


func _list(work: StringName) -> Array[Vector2i]:
	if not _tiles.has(work):
		var empty: Array[Vector2i] = []
		_tiles[work] = empty
	return _tiles[work]


static func _work_of(entry: Dictionary) -> StringName:
	var def: StructureDef = ContentDB.structure(SerialUtil.to_string_name(entry.get(WorldState.KEY_ID)))
	return &"" if def == null else def.work
