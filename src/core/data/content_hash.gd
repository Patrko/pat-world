class_name ContentHash
extends RefCounted
## A fingerprint of every definition in ContentDB (items, recipes, enemies...), so two
## computers only play together with the same content (SPEC 10.3). It covers the values the
## rules read: all script variables of every definition, by id. Textures and other
## resources count only by their path. Pure.

static var _default: PackedByteArray = PackedByteArray()


## SHA-256 (32 bytes) of the game's content; worked out once.
static func of_game() -> PackedByteArray:
	if _default.is_empty():
		_default = of_db(ContentDB.get_default())
	return _default.duplicate()


static func of_db(db: ContentDB) -> PackedByteArray:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	var kinds: Array[Dictionary] = [db.items, db.nodes, db.recipes, db.crops, db.structures, db.enemies, db.skills,
			db.npcs, db.dialogues, db.quests, db.shops, db.barks, db.jobs, db.animals, db.buffs, db.loot_tables]
	for i: int in kinds.size():
		var ids: Array[String] = []
		for id: Variant in kinds[i]:
			ids.append(str(id))
		ids.sort()
		for id: String in ids:
			var def: Resource = kinds[i][StringName(id)]
			context.update(var_to_bytes([i, id, _values(def)]))
	return context.finish()


static func _values(def: Resource) -> Array:
	var out: Array = []
	for property: Dictionary in def.get_property_list():
		var usage: int = property["usage"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: String = property["name"]
			out.append([name, _plain(def.get(name))])
	return out


## `value` without objects (var_to_bytes would write their id, which changes every run) and
## with StringNames as text.
static func _plain(value: Variant) -> Variant:
	if value is Resource:
		var resource: Resource = value
		return resource.resource_path
	if value is Object:
		return ""
	if value is StringName:
		return String(value)
	if value is Array:
		var out: Array = []
		for item: Variant in value:
			out.append(_plain(item))
		return out
	if value is Dictionary:
		var pairs: Array = []
		var d: Dictionary = value
		for key: Variant in d:
			pairs.append([_plain(key), _plain(d[key])])
		return pairs
	return value
