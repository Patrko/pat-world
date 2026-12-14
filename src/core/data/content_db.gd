class_name ContentDB
extends RefCounted
## Registry of content definitions: every ItemDef in data/items/ and NodeDef in
## data/nodes/, loaded once on first use and validated:
## - every file holds a definition of the right class whose id equals its file name;
## - ids are unique;
## - the definition's own values are valid (ItemDef.validate(), NodeDef.validate());
## - every drop item exists;
## - the .tres text sets no property the class does not have (Godot would silently
##   ignore it, so a typo in a field name would go unnoticed).
## Problems are logged with push_error once, when the default registry loads.
##
## Read with the static helpers: ContentDB.item(id), ContentDB.node(id). Tests can
## build a separate registry from other folders with load_from(), which reports
## problems in `errors` without logging them.

const ITEMS_DIR: String = "res://data/items"
const NODES_DIR: String = "res://data/nodes"

## Properties a .tres may set besides the class's own script variables.
const _BUILTIN_FIELDS: Array[String] = ["script", "resource_name", "resource_local_to_scene"]

var items: Dictionary[StringName, ItemDef] = {}
var nodes: Dictionary[StringName, NodeDef] = {}
## Validation problems found by load_from(), "<path>: <problem>".
var errors: PackedStringArray = PackedStringArray()

static var _default: ContentDB = null


## The registry for data/, loaded (and its problems logged) on first call.
static func get_default() -> ContentDB:
	if _default == null:
		_default = load_from(ITEMS_DIR, NODES_DIR)
		for problem: String in _default.errors:
			push_error("ContentDB: %s" % problem)
	return _default


## Item definition `id`, or null when unknown.
static func item(id: StringName) -> ItemDef:
	return get_default().item_def(id)


## Node definition `id`, or null when unknown.
static func node(id: StringName) -> NodeDef:
	return get_default().node_def(id)


## All item ids, sorted.
static func item_ids() -> Array[StringName]:
	return _sorted_ids(get_default().items.keys())


## All node ids, sorted.
static func node_ids() -> Array[StringName]:
	return _sorted_ids(get_default().nodes.keys())


func item_def(id: StringName) -> ItemDef:
	return items.get(id, null)


func node_def(id: StringName) -> NodeDef:
	return nodes.get(id, null)


## Loads and validates every .tres in `items_dir` and `nodes_dir` (not recursive).
## Never logs: problems go to the returned registry's `errors`. Definitions with
## problems in their own values are still registered; duplicates are not.
static func load_from(items_dir: String, nodes_dir: String) -> ContentDB:
	var db: ContentDB = ContentDB.new()
	for path: String in _tres_paths(items_dir, db.errors):
		var def: ItemDef = _load_def(path, db.errors) as ItemDef
		if def == null:
			db.errors.append("%s: not an ItemDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), db.errors)
		if db.items.has(def.id):
			db.errors.append("%s: duplicate item id \"%s\"" % [path, def.id])
			continue
		db.items[def.id] = def
	for path: String in _tres_paths(nodes_dir, db.errors):
		var def: NodeDef = _load_def(path, db.errors) as NodeDef
		if def == null:
			db.errors.append("%s: not a NodeDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), db.errors)
		def.biome_ids.clear()
		for biome: StringName in def.biomes:
			var terrain: int = Terrain.id_of(biome)
			if terrain >= 0:
				def.biome_ids.append(terrain)
		for i: int in def.drops.size():
			var drop_item: StringName = NodeDef.drop_item_id(def.drops[i])
			if not drop_item.is_empty() and not db.items.has(drop_item):
				db.errors.append("%s: drop %d: unknown item \"%s\"" % [path, i, drop_item])
		if db.nodes.has(def.id):
			db.errors.append("%s: duplicate node id \"%s\"" % [path, def.id])
			continue
		db.nodes[def.id] = def
	return db


## Sorted .tres paths in `dir`. Uses ResourceLoader.list_directory so exported builds
## (remapped resources) list the same files.
static func _tres_paths(dir: String, errors: PackedStringArray) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		errors.append("%s: folder missing" % dir)
		return out
	for entry: String in ResourceLoader.list_directory(dir):
		if entry.get_extension() == "tres":
			out.append(dir.path_join(entry))
	out.sort()
	return out


static func _load_def(path: String, errors: PackedStringArray) -> Resource:
	var res: Resource = ResourceLoader.load(path)
	if res == null:
		errors.append("%s: failed to load" % path)
	return res


static func _check_definition(path: String, def: Resource, id: StringName, problems: PackedStringArray,
		errors: PackedStringArray) -> void:
	for problem: String in problems:
		errors.append("%s: %s" % [path, problem])
	if String(id) != path.get_file().get_basename():
		errors.append("%s: id \"%s\" does not match the file name" % [path, id])
	for field: String in _unknown_fields(path, def):
		errors.append("%s: unknown field \"%s\"" % [path, field])


## Properties set in the [resource] section of the .tres text that `def` does not
## have. Empty when the text is not available (e.g. a binary-converted export).
static func _unknown_fields(path: String, def: Resource) -> Array[String]:
	var out: Array[String] = []
	if not FileAccess.file_exists(path):
		return out
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		return out
	var known: Dictionary[String, bool] = {}
	for prop: Dictionary in def.get_property_list():
		var usage: int = prop["usage"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			known[str(prop["name"])] = true
	var key_pattern: RegEx = RegEx.create_from_string("^([A-Za-z_][A-Za-z0-9_/]*) = ")
	var in_resource: bool = false
	for line: String in text.split("\n"):
		if line.begins_with("["):
			in_resource = line.begins_with("[resource]")
			continue
		if not in_resource:
			continue
		var m: RegExMatch = key_pattern.search(line)
		if m == null:
			continue
		var key: String = m.get_string(1)
		if known.has(key) or _BUILTIN_FIELDS.has(key) or key.begins_with("metadata/"):
			continue
		out.append(key)
	return out


static func _sorted_ids(keys: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(keys)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out
