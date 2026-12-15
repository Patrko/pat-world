class_name ContentDB
extends RefCounted
## Registry of content definitions: every ItemDef in data/items/, NodeDef in
## data/nodes/, RecipeDef in data/recipes/, CropDef in data/crops/, StructureDef in
## data/structures/, EnemyDef in data/enemies/ and SkillDef in data/skills/, loaded once
## on first use and validated:
## - every file holds a definition of the right class whose id equals its file name;
## - ids are unique;
## - the definition's own values are valid (ItemDef/NodeDef/RecipeDef/CropDef/
##   StructureDef.validate());
## - every item a definition refers to exists: node drops, recipe inputs and output,
##   crop seed and harvest items; a crop's seed item has category &"seed" and grows
##   only that crop;
## - a structure's item_id is an item whose `placeable` is that structure; when
##   structures are loaded, every item's `placeable` names a known structure;
## - a ranged weapon's ammo_item is a known item of category &"ammo";
## - every enemy loot item and attack projectile_item exists;
## - the .tres text sets no property the class does not have (Godot would silently
##   ignore it, so a typo in a field name would go unnoticed).
## Problems are logged with push_error once, when the default registry loads.
##
## Read with the static helpers: ContentDB.item(id), ContentDB.node(id),
## ContentDB.recipe(id), ContentDB.crop(id), ContentDB.crop_for_seed(item_id),
## ContentDB.structure(id), ContentDB.enemy(id), ContentDB.skill(id). Tests
## can build a separate registry from other folders with load_from(), which reports
## problems in `errors` without logging them.

const ITEMS_DIR: String = "res://data/items"
const NODES_DIR: String = "res://data/nodes"
const RECIPES_DIR: String = "res://data/recipes"
const CROPS_DIR: String = "res://data/crops"
const STRUCTURES_DIR: String = "res://data/structures"
const ENEMIES_DIR: String = "res://data/enemies"
const SKILLS_DIR: String = "res://data/skills"

## Properties a .tres may set besides the class's own script variables.
const _BUILTIN_FIELDS: Array[String] = ["script", "resource_name", "resource_local_to_scene"]

var items: Dictionary[StringName, ItemDef] = {}
var nodes: Dictionary[StringName, NodeDef] = {}
var recipes: Dictionary[StringName, RecipeDef] = {}
var crops: Dictionary[StringName, CropDef] = {}
var structures: Dictionary[StringName, StructureDef] = {}
var enemies: Dictionary[StringName, EnemyDef] = {}
var skills: Dictionary[StringName, SkillDef] = {}
## Seed item id -> crop id.
var crop_by_seed: Dictionary[StringName, StringName] = {}
## Validation problems found by load_from(), "<path>: <problem>".
var errors: PackedStringArray = PackedStringArray()

static var _default: ContentDB = null


## The registry for data/, loaded (and its problems logged) on first call.
static func get_default() -> ContentDB:
	if _default == null:
		_default = load_from(ITEMS_DIR, NODES_DIR, RECIPES_DIR, CROPS_DIR, STRUCTURES_DIR, ENEMIES_DIR, SKILLS_DIR)
		for problem: String in _default.errors:
			push_error("ContentDB: %s" % problem)
	return _default


## Item definition `id`, or null when unknown.
static func item(id: StringName) -> ItemDef:
	return get_default().item_def(id)


## Node definition `id`, or null when unknown.
static func node(id: StringName) -> NodeDef:
	return get_default().node_def(id)


## Recipe definition `id`, or null when unknown.
static func recipe(id: StringName) -> RecipeDef:
	return get_default().recipe_def(id)


## Crop definition `id`, or null when unknown.
static func crop(id: StringName) -> CropDef:
	return get_default().crop_def(id)


## Crop grown from seed item `item_id`, or null when the item is not a known seed.
static func crop_for_seed(item_id: StringName) -> CropDef:
	return get_default().crop_def_for_seed(item_id)


## Structure definition `id`, or null when unknown.
static func structure(id: StringName) -> StructureDef:
	return get_default().structure_def(id)


## Enemy definition `id`, or null when unknown.
static func enemy(id: StringName) -> EnemyDef:
	return get_default().enemy_def(id)


## Skill definition `id`, or null when unknown.
static func skill(id: StringName) -> SkillDef:
	return get_default().skill_def(id)


## All item ids, sorted.
static func item_ids() -> Array[StringName]:
	return _sorted_ids(get_default().items.keys())


## All node ids, sorted.
static func node_ids() -> Array[StringName]:
	return _sorted_ids(get_default().nodes.keys())


## All recipe ids, sorted.
static func recipe_ids() -> Array[StringName]:
	return _sorted_ids(get_default().recipes.keys())


## All crop ids, sorted.
static func crop_ids() -> Array[StringName]:
	return _sorted_ids(get_default().crops.keys())


## All structure ids, sorted.
static func structure_ids() -> Array[StringName]:
	return _sorted_ids(get_default().structures.keys())


## All enemy ids, sorted.
static func enemy_ids() -> Array[StringName]:
	return _sorted_ids(get_default().enemies.keys())


## All skill ids, sorted.
static func skill_ids() -> Array[StringName]:
	return _sorted_ids(get_default().skills.keys())


func enemy_def(id: StringName) -> EnemyDef:
	return enemies.get(id, null)


func skill_def(id: StringName) -> SkillDef:
	return skills.get(id, null)


func item_def(id: StringName) -> ItemDef:
	return items.get(id, null)


func node_def(id: StringName) -> NodeDef:
	return nodes.get(id, null)


func recipe_def(id: StringName) -> RecipeDef:
	return recipes.get(id, null)


func crop_def(id: StringName) -> CropDef:
	return crops.get(id, null)


func structure_def(id: StringName) -> StructureDef:
	return structures.get(id, null)


func crop_def_for_seed(item_id: StringName) -> CropDef:
	if not crop_by_seed.has(item_id):
		return null
	return crop_def(crop_by_seed[item_id])


## Loads and validates every .tres in `items_dir`, `nodes_dir`, `recipes_dir`,
## `crops_dir`, `structures_dir`, `enemies_dir` and `skills_dir` (not recursive). An
## empty `recipes_dir`, `crops_dir`, `structures_dir`, `enemies_dir` or `skills_dir`
## loads none of those (an empty `structures_dir` also skips the item -> structure check).
## Never logs: problems go to the returned registry's `errors`. Definitions
## with problems in their own values or references are still registered; duplicates
## are not.
static func load_from(items_dir: String, nodes_dir: String, recipes_dir: String = "",
		crops_dir: String = "", structures_dir: String = "", enemies_dir: String = "",
		skills_dir: String = "") -> ContentDB:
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
	_check_ammo(db, items_dir)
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
	if not recipes_dir.is_empty():
		_load_recipes(db, recipes_dir)
	if not crops_dir.is_empty():
		_load_crops(db, crops_dir)
	if not structures_dir.is_empty():
		_load_structures(db, structures_dir, items_dir)
	if not enemies_dir.is_empty():
		_load_enemies(db, enemies_dir)
	if not skills_dir.is_empty():
		_load_skills(db, skills_dir)
	return db


## Every ranged weapon's ammo_item must be a known item of category &"ammo".
static func _check_ammo(db: ContentDB, items_dir: String) -> void:
	for item_id: StringName in _sorted_ids(db.items.keys()):
		var item: ItemDef = db.items[item_id]
		if item.ammo_item.is_empty():
			continue
		var path: String = items_dir.path_join(String(item_id) + ".tres")
		var ammo: ItemDef = db.item_def(item.ammo_item)
		if ammo == null:
			db.errors.append("%s: ammo_item: unknown item \"%s\"" % [path, item.ammo_item])
		elif ammo.category != &"ammo":
			db.errors.append("%s: ammo_item \"%s\" is not ammo" % [path, item.ammo_item])


static func _load_enemies(db: ContentDB, dir: String) -> void:
	for path: String in _tres_paths(dir, db.errors):
		var def: EnemyDef = _load_def(path, db.errors) as EnemyDef
		if def == null:
			db.errors.append("%s: not an EnemyDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), db.errors)
		def.biome_ids.clear()
		for biome: StringName in def.biomes:
			var terrain: int = Terrain.id_of(biome)
			if terrain >= 0:
				def.biome_ids.append(terrain)
		for i: int in def.loot.size():
			var loot_item: StringName = NodeDef.drop_item_id(def.loot[i])
			if not loot_item.is_empty() and not db.items.has(loot_item):
				db.errors.append("%s: loot %d: unknown item \"%s\"" % [path, i, loot_item])
		for i: int in def.attacks.size():
			var attack: Dictionary = def.attacks[i]
			if attack.has("projectile_item") and not db.items.has(EnemyDef.attack_projectile_item(attack)):
				db.errors.append("%s: attack %d: unknown projectile_item \"%s\"" % [path, i,
						EnemyDef.attack_projectile_item(attack)])
		if db.enemies.has(def.id):
			db.errors.append("%s: duplicate enemy id \"%s\"" % [path, def.id])
			continue
		db.enemies[def.id] = def


static func _load_skills(db: ContentDB, dir: String) -> void:
	for path: String in _tres_paths(dir, db.errors):
		var def: SkillDef = _load_def(path, db.errors) as SkillDef
		if def == null:
			db.errors.append("%s: not a SkillDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), db.errors)
		if db.skills.has(def.id):
			db.errors.append("%s: duplicate skill id \"%s\"" % [path, def.id])
			continue
		db.skills[def.id] = def


static func _load_structures(db: ContentDB, dir: String, items_dir: String) -> void:
	for path: String in _tres_paths(dir, db.errors):
		var def: StructureDef = _load_def(path, db.errors) as StructureDef
		if def == null:
			db.errors.append("%s: not a StructureDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), db.errors)
		if not def.item_id.is_empty():
			var item: ItemDef = db.item_def(def.item_id)
			if item == null:
				db.errors.append("%s: item_id: unknown item \"%s\"" % [path, def.item_id])
			elif item.placeable != def.id:
				db.errors.append("%s: item \"%s\" places \"%s\", not \"%s\"" % [path, def.item_id,
						item.placeable, def.id])
		if db.structures.has(def.id):
			db.errors.append("%s: duplicate structure id \"%s\"" % [path, def.id])
			continue
		db.structures[def.id] = def
	for item_id: StringName in _sorted_ids(db.items.keys()):
		var item: ItemDef = db.items[item_id]
		if not item.placeable.is_empty() and not db.structures.has(item.placeable):
			db.errors.append("%s: placeable: unknown structure \"%s\"" % [items_dir.path_join(String(item_id) + ".tres"),
					item.placeable])


static func _load_recipes(db: ContentDB, dir: String) -> void:
	for path: String in _tres_paths(dir, db.errors):
		var def: RecipeDef = _load_def(path, db.errors) as RecipeDef
		if def == null:
			db.errors.append("%s: not a RecipeDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), db.errors)
		for item_id: StringName in def.inputs:
			if not item_id.is_empty() and not db.items.has(item_id):
				db.errors.append("%s: input: unknown item \"%s\"" % [path, item_id])
		if not def.output.is_empty() and not db.items.has(def.output):
			db.errors.append("%s: output: unknown item \"%s\"" % [path, def.output])
		if db.recipes.has(def.id):
			db.errors.append("%s: duplicate recipe id \"%s\"" % [path, def.id])
			continue
		db.recipes[def.id] = def


static func _load_crops(db: ContentDB, dir: String) -> void:
	for path: String in _tres_paths(dir, db.errors):
		var def: CropDef = _load_def(path, db.errors) as CropDef
		if def == null:
			db.errors.append("%s: not a CropDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), db.errors)
		if not def.seed_item.is_empty():
			var seed_def: ItemDef = db.item_def(def.seed_item)
			if seed_def == null:
				db.errors.append("%s: seed_item: unknown item \"%s\"" % [path, def.seed_item])
			elif seed_def.category != &"seed":
				db.errors.append("%s: seed_item \"%s\" is not a seed" % [path, def.seed_item])
		for i: int in def.harvest.size():
			var harvest_item: StringName = NodeDef.drop_item_id(def.harvest[i])
			if not harvest_item.is_empty() and not db.items.has(harvest_item):
				db.errors.append("%s: harvest %d: unknown item \"%s\"" % [path, i, harvest_item])
		if db.crops.has(def.id):
			db.errors.append("%s: duplicate crop id \"%s\"" % [path, def.id])
			continue
		if db.crop_by_seed.has(def.seed_item):
			db.errors.append("%s: seed_item \"%s\" already grows \"%s\"" % [path, def.seed_item,
					db.crop_by_seed[def.seed_item]])
			continue
		db.crops[def.id] = def
		if not def.seed_item.is_empty():
			db.crop_by_seed[def.seed_item] = def.id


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
