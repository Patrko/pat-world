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
## - every enemy loot item, attack projectile_item and `summons` enemy exists; a lair has one boss;
## - the .tres text sets no property the class does not have (Godot would silently
##   ignore it, so a typo in a field name would go unnoticed);
## - story content (load_story(): NpcDef in data/npcs/, DialogueDef in data/dialogue/,
##   QuestDef in data/quests/, ShopDef in data/shops/): every NPC's dialogue and shop
##   exist and there is one NPC per home dwelling; dialogue speakers and every quest,
##   item, NPC, shop, lair boss and place a condition or action names exist, and quest actions only name
##   quests the dialogue's NPC gives; a quest's giver, prerequisites (no cycles),
##   objective targets (items, enemies, structures), reward items and recipes exist and
##   its offer/progress/complete nodes are in the giver's dialogue; a shop's currency
##   and entry items exist; an NPC's likes, dislikes and presents name known items and
##   recipes;
## - NPC life (load_life(): BarkDef in data/barks/, JobDef in data/jobs/): the ids their
##   conditions, objectives and rewards name exist;
## - wildlife and extras (load_wildlife(): AnimalDef in data/animals/, BuffDef in
##   data/buffs/, LootTableDef in data/loot/): every item, enemy and biome an animal names
##   and every item of a loot table exist, one animal per tamed enemy; an item's buff,
##   ammo_like and plant_nodes exist.
## Problems are logged with push_error once, when the default registry loads.
##
## Read with the static helpers: ContentDB.item(id), ContentDB.node(id),
## ContentDB.recipe(id), ContentDB.crop(id), ContentDB.crop_for_seed(item_id),
## ContentDB.structure(id), ContentDB.enemy(id), ContentDB.skill(id), ContentDB.npc(id),
## ContentDB.dialogue(id), ContentDB.quest(id), ContentDB.shop(id), ContentDB.animal(id),
## ContentDB.buff(id), ContentDB.loot_table(id). Tests
## can build a separate registry from other folders with load_from(), which reports
## problems in `errors` without logging them (then load_story() for story content).

const ITEMS_DIR: String = "res://data/items"
const NODES_DIR: String = "res://data/nodes"
const RECIPES_DIR: String = "res://data/recipes"
const CROPS_DIR: String = "res://data/crops"
const STRUCTURES_DIR: String = "res://data/structures"
const ENEMIES_DIR: String = "res://data/enemies"
const SKILLS_DIR: String = "res://data/skills"
const NPCS_DIR: String = "res://data/npcs"
const DIALOGUE_DIR: String = "res://data/dialogue"
const QUESTS_DIR: String = "res://data/quests"
const SHOPS_DIR: String = "res://data/shops"
const BARKS_DIR: String = "res://data/barks"
const JOBS_DIR: String = "res://data/jobs"
const ANIMALS_DIR: String = "res://data/animals"
const BUFFS_DIR: String = "res://data/buffs"
const LOOT_DIR: String = "res://data/loot"

## Properties a .tres may set besides the class's own script variables.
const _BUILTIN_FIELDS: Array[String] = ["script", "resource_name", "resource_local_to_scene"]

var items: Dictionary[StringName, ItemDef] = {}
var nodes: Dictionary[StringName, NodeDef] = {}
var recipes: Dictionary[StringName, RecipeDef] = {}
var crops: Dictionary[StringName, CropDef] = {}
var structures: Dictionary[StringName, StructureDef] = {}
var enemies: Dictionary[StringName, EnemyDef] = {}
var skills: Dictionary[StringName, SkillDef] = {}
var npcs: Dictionary[StringName, NpcDef] = {}
var dialogues: Dictionary[StringName, DialogueDef] = {}
var quests: Dictionary[StringName, QuestDef] = {}
var shops: Dictionary[StringName, ShopDef] = {}
## Remarks by NPC id.
var barks: Dictionary[StringName, BarkDef] = {}
var jobs: Dictionary[StringName, JobDef] = {}
var animals: Dictionary[StringName, AnimalDef] = {}
var buffs: Dictionary[StringName, BuffDef] = {}
var loot_tables: Dictionary[StringName, LootTableDef] = {}
## Ids of the kinds the rules go over all the time, sorted (animal_ids(), enemy_ids(), npc_ids()).
## Read-only.
var sorted_animal_ids: Array[StringName] = []
var sorted_enemy_ids: Array[StringName] = []
var sorted_npc_ids: Array[StringName] = []
## Seed item id -> crop id.
var crop_by_seed: Dictionary[StringName, StringName] = {}
## Validation problems found by load_from(), "<path>: <problem>".
var errors: PackedStringArray = PackedStringArray()

static var _default: ContentDB = null
## Only for _unknown_fields().
static var _key_pattern: RegEx = null
static var _known_fields: Dictionary[Script, Dictionary] = {}


## The registry for data/, loaded (and its problems logged) on first call.
static func get_default() -> ContentDB:
	if _default == null:
		_default = load_from(ITEMS_DIR, NODES_DIR, RECIPES_DIR, CROPS_DIR, STRUCTURES_DIR, ENEMIES_DIR, SKILLS_DIR)
		_default.load_story(NPCS_DIR, DIALOGUE_DIR, QUESTS_DIR, SHOPS_DIR)
		_default.load_wildlife(ANIMALS_DIR, BUFFS_DIR, LOOT_DIR)
		_default.load_life(BARKS_DIR, JOBS_DIR)
		for problem: String in _default.errors:
			push_error("ContentDB: %s" % problem)
	return _default


# item() to buff() are asked for many times per tick: they only call get_default() when nothing
# is loaded yet.

## Item definition `id`, or null when unknown.
static func item(id: StringName) -> ItemDef:
	return (_default if _default != null else get_default()).items.get(id, null)


## Node definition `id`, or null when unknown.
static func node(id: StringName) -> NodeDef:
	return (_default if _default != null else get_default()).nodes.get(id, null)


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
	return (_default if _default != null else get_default()).structures.get(id, null)


## Enemy definition `id`, or null when unknown.
static func enemy(id: StringName) -> EnemyDef:
	return (_default if _default != null else get_default()).enemies.get(id, null)


## Skill definition `id`, or null when unknown.
static func skill(id: StringName) -> SkillDef:
	return get_default().skill_def(id)


## NPC definition `id`, or null when unknown.
static func npc(id: StringName) -> NpcDef:
	return (_default if _default != null else get_default()).npcs.get(id, null)


## Dialogue definition `id`, or null when unknown.
static func dialogue(id: StringName) -> DialogueDef:
	return get_default().dialogues.get(id, null)


## Quest definition `id`, or null when unknown.
static func quest(id: StringName) -> QuestDef:
	return get_default().quests.get(id, null)


## Shop definition `id`, or null when unknown.
static func shop(id: StringName) -> ShopDef:
	return get_default().shops.get(id, null)


## The remarks of NPC `npc_id`, or null.
static func bark(npc_id: StringName) -> BarkDef:
	return get_default().barks.get(npc_id, null)


static func job(id: StringName) -> JobDef:
	return get_default().jobs.get(id, null)


## All job ids, sorted.
static func job_ids() -> Array[StringName]:
	return _sorted_ids(get_default().jobs.keys())


## The jobs NPC `npc_id` offers, sorted by id.
static func jobs_of(npc_id: StringName) -> Array[JobDef]:
	var out: Array[JobDef] = []
	for job_id: StringName in job_ids():
		if job(job_id).giver == npc_id:
			out.append(job(job_id))
	return out


## Animal definition `id`, or null when unknown.
static func animal(id: StringName) -> AnimalDef:
	return (_default if _default != null else get_default()).animals.get(id, null)


## Buff definition `id`, or null when unknown.
static func buff(id: StringName) -> BuffDef:
	return (_default if _default != null else get_default()).buffs.get(id, null)


## Loot table `id`, or null when unknown.
static func loot_table(id: StringName) -> LootTableDef:
	return get_default().loot_tables.get(id, null)


## All animal ids, sorted (do not change the list).
static func animal_ids() -> Array[StringName]:
	return get_default().sorted_animal_ids


## All buff ids, sorted.
static func buff_ids() -> Array[StringName]:
	return _sorted_ids(get_default().buffs.keys())


## All NPC ids, sorted.
static func npc_ids() -> Array[StringName]:
	return get_default().sorted_npc_ids


## All quest ids, sorted.
static func quest_ids() -> Array[StringName]:
	return _sorted_ids(get_default().quests.keys())


## All dialogue ids, sorted.
static func dialogue_ids() -> Array[StringName]:
	return _sorted_ids(get_default().dialogues.keys())


## All shop ids, sorted.
static func shop_ids() -> Array[StringName]:
	return _sorted_ids(get_default().shops.keys())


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
	return get_default().sorted_enemy_ids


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
		_check_drop_items(path, "stump drop", def.stump_drops, db.items, db.errors)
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


## Loads and validates the story content in `npcs_dir`, `dialogue_dir`, `quests_dir` and
## `shops_dir` into this registry (after load_from(), whose items, recipes, structures
## and enemies the references are checked against). Never logs: problems go to `errors`.
func load_story(npcs_dir: String, dialogue_dir: String, quests_dir: String, shops_dir: String) -> void:
	for path: String in _tres_paths(shops_dir, errors):
		var def: ShopDef = _load_def(path, errors) as ShopDef
		if def == null:
			errors.append("%s: not a ShopDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), errors)
		if not def.currency.is_empty() and not items.has(def.currency):
			errors.append("%s: currency: unknown item \"%s\"" % [path, def.currency])
		for i: int in def.entries.size():
			var item_id: StringName = ShopDef.entry_item(def.entries[i])
			if not item_id.is_empty() and not items.has(item_id):
				errors.append("%s: entry %d: unknown item \"%s\"" % [path, i, item_id])
		if shops.has(def.id):
			errors.append("%s: duplicate shop id \"%s\"" % [path, def.id])
			continue
		shops[def.id] = def
	for path: String in _tres_paths(dialogue_dir, errors):
		var def: DialogueDef = _load_def(path, errors) as DialogueDef
		if def == null:
			errors.append("%s: not a DialogueDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), errors)
		if dialogues.has(def.id):
			errors.append("%s: duplicate dialogue id \"%s\"" % [path, def.id])
			continue
		dialogues[def.id] = def
	var homes: Dictionary[StringName, StringName] = {}
	for path: String in _tres_paths(npcs_dir, errors):
		var def: NpcDef = _load_def(path, errors) as NpcDef
		if def == null:
			errors.append("%s: not an NpcDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), errors)
		if not def.dialogue.is_empty() and not dialogues.has(def.dialogue):
			errors.append("%s: dialogue: unknown dialogue \"%s\"" % [path, def.dialogue])
		if not def.shop.is_empty() and not shops.has(def.shop):
			errors.append("%s: shop: unknown shop \"%s\"" % [path, def.shop])
		if not def.home_dwelling.is_empty():
			if homes.has(def.home_dwelling):
				errors.append("%s: home_dwelling \"%s\" already taken by \"%s\"" % [path, def.home_dwelling,
						homes[def.home_dwelling]])
			homes[def.home_dwelling] = def.id
		_check_npc_items(path, def)
		if npcs.has(def.id):
			errors.append("%s: duplicate npc id \"%s\"" % [path, def.id])
			continue
		npcs[def.id] = def
	sorted_npc_ids = _sorted_ids(npcs.keys())
	sorted_npc_ids.make_read_only()
	for path: String in _tres_paths(quests_dir, errors):
		var def: QuestDef = _load_def(path, errors) as QuestDef
		if def == null:
			errors.append("%s: not a QuestDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), errors)
		if quests.has(def.id):
			errors.append("%s: duplicate quest id \"%s\"" % [path, def.id])
			continue
		quests[def.id] = def
	for quest_id: StringName in _sorted_ids(quests.keys()):
		_check_quest_refs(quests_dir.path_join(String(quest_id) + ".tres"), quests[quest_id])
	for dialogue_id: StringName in _sorted_ids(dialogues.keys()):
		_check_dialogue_refs(dialogue_dir.path_join(String(dialogue_id) + ".tres"), dialogues[dialogue_id])


## Loads and validates the remarks in `barks_dir` and the daily jobs in `jobs_dir` into
## this registry, after load_story(). Never logs: problems go to `errors`.
func load_life(barks_dir: String, jobs_dir: String) -> void:
	for path: String in _tres_paths(barks_dir, errors):
		var def: BarkDef = _load_def(path, errors) as BarkDef
		if def == null:
			errors.append("%s: not a BarkDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), errors)
		if not npcs.has(def.id):
			errors.append("%s: unknown npc \"%s\"" % [path, def.id])
		_check_named(path, def.references())
		barks[def.id] = def
	for path: String in _tres_paths(jobs_dir, errors):
		var def: JobDef = _load_def(path, errors) as JobDef
		if def == null:
			errors.append("%s: not a JobDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), errors)
		if not npcs.has(def.giver):
			errors.append("%s: giver: unknown npc \"%s\"" % [path, def.giver])
		_check_target(path, 0, def.objective)
		for item_id: StringName in def.reward_items:
			if not items.has(item_id):
				errors.append("%s: reward: unknown item \"%s\"" % [path, item_id])
		jobs[def.id] = def


## Likes, dislikes and presents of an NPC.
func _check_npc_items(path: String, def: NpcDef) -> void:
	var named: Array[StringName] = def.likes + def.dislikes
	for present: Dictionary in def.presents:
		named.append_array(NpcDef.present_items(present).keys())
		for recipe_id: StringName in NpcDef.present_recipes(present):
			if not recipes.has(recipe_id):
				errors.append("%s: present: unknown recipe \"%s\"" % [path, recipe_id])
	for item_id: StringName in named:
		if not items.has(item_id):
			errors.append("%s: unknown item \"%s\"" % [path, item_id])


## The target of objective `index`, `o`, of a quest or job must exist.
func _check_target(path: String, index: int, o: Dictionary) -> void:
	var target: StringName = QuestDef.objective_target(o)
	var known: bool = true
	match QuestDef.objective_type(o):
		QuestDef.OBJ_GATHER, QuestDef.OBJ_DELIVER, QuestDef.OBJ_CATCH, QuestDef.OBJ_COOK:
			known = items.has(target)
		QuestDef.OBJ_KILL:
			known = enemies.has(target)
		QuestDef.OBJ_BUILD:
			known = structures.has(target)
		QuestDef.OBJ_TAME:
			known = ResourceLoader.exists(ANIMALS_DIR.path_join(String(target) + ".tres"))
	if not target.is_empty() and not known:
		errors.append("%s: objective %d: unknown target \"%s\"" % [path, index, target])


## Loads and validates the animals, buffs and loot tables (after load_from(), whose items,
## nodes and enemies the references are checked against). Never logs: problems go to
## `errors`.
func load_wildlife(animals_dir: String, buffs_dir: String, loot_dir: String) -> void:
	for path: String in _tres_paths(buffs_dir, errors):
		var def: BuffDef = _load_def(path, errors) as BuffDef
		if def == null:
			errors.append("%s: not a BuffDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), errors)
		if buffs.has(def.id):
			errors.append("%s: duplicate buff id \"%s\"" % [path, def.id])
			continue
		buffs[def.id] = def
	for path: String in _tres_paths(loot_dir, errors):
		var def: LootTableDef = _load_def(path, errors) as LootTableDef
		if def == null:
			errors.append("%s: not a LootTableDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), errors)
		_check_drop_items(path, "loot", def.always + def.entries, items, errors)
		if loot_tables.has(def.id):
			errors.append("%s: duplicate loot table id \"%s\"" % [path, def.id])
			continue
		loot_tables[def.id] = def
	var from_enemy: Dictionary[StringName, StringName] = {}
	for path: String in _tres_paths(animals_dir, errors):
		var def: AnimalDef = _load_def(path, errors) as AnimalDef
		if def == null:
			errors.append("%s: not an AnimalDef" % path)
			continue
		_check_definition(path, def, def.id, def.validate(), errors)
		def.biome_ids.clear()
		for biome: StringName in def.biomes:
			var terrain: int = Terrain.id_of(biome)
			if terrain >= 0:
				def.biome_ids.append(terrain)
		_check_drop_items(path, "loot", def.loot, items, errors)
		for field: String in ["food", "product", "product_tool"]:
			var item_id: StringName = def.get(field)
			if not item_id.is_empty() and not items.has(item_id):
				errors.append("%s: %s: unknown item \"%s\"" % [path, field, item_id])
		if not def.tamed_from_enemy.is_empty():
			if not enemies.has(def.tamed_from_enemy):
				errors.append("%s: tamed_from_enemy: unknown enemy \"%s\"" % [path, def.tamed_from_enemy])
			if from_enemy.has(def.tamed_from_enemy):
				errors.append("%s: enemy \"%s\" already becomes \"%s\"" % [path, def.tamed_from_enemy,
						from_enemy[def.tamed_from_enemy]])
			from_enemy[def.tamed_from_enemy] = def.id
		if animals.has(def.id):
			errors.append("%s: duplicate animal id \"%s\"" % [path, def.id])
			continue
		animals[def.id] = def
	sorted_animal_ids = _sorted_ids(animals.keys())
	sorted_animal_ids.make_read_only()
	for item_id: StringName in _sorted_ids(items.keys()):
		var item_def_: ItemDef = items[item_id]
		if not item_def_.buff.is_empty() and not buffs.has(item_def_.buff):
			errors.append("item %s: buff: unknown buff \"%s\"" % [item_id, item_def_.buff])
		if not item_def_.ammo_like.is_empty() and not items.has(item_def_.ammo_like):
			errors.append("item %s: ammo_like: unknown item \"%s\"" % [item_id, item_def_.ammo_like])
		for node_id: StringName in item_def_.plant_nodes:
			if not nodes.has(node_id):
				errors.append("item %s: plant_nodes: unknown node \"%s\"" % [item_id, node_id])


## Every item of drop list `drops` must exist.
static func _check_drop_items(path: String, what: String, drops: Array[Dictionary],
		known: Dictionary[StringName, ItemDef], problems: PackedStringArray) -> void:
	for i: int in drops.size():
		var item_id: StringName = NodeDef.drop_item_id(drops[i])
		if not item_id.is_empty() and not known.has(item_id):
			problems.append("%s: %s %d: unknown item \"%s\"" % [path, what, i, item_id])


## NPC whose `dialogue` is `dialogue_id` (first by id), or null.
func npc_with_dialogue(dialogue_id: StringName) -> NpcDef:
	for npc_id: StringName in _sorted_ids(npcs.keys()):
		if npcs[npc_id].dialogue == dialogue_id:
			return npcs[npc_id]
	return null


func _check_quest_refs(path: String, def: QuestDef) -> void:
	var giver: NpcDef = npcs.get(def.giver, null)
	if not def.giver.is_empty() and giver == null:
		errors.append("%s: giver: unknown npc \"%s\"" % [path, def.giver])
	for prerequisite: StringName in def.prerequisites:
		if not quests.has(prerequisite):
			errors.append("%s: prerequisite: unknown quest \"%s\"" % [path, prerequisite])
	if _prerequisite_cycle(def.id):
		errors.append("%s: prerequisites form a cycle" % path)
	for i: int in def.objectives.size():
		_check_target(path, i, def.objectives[i])
	for item_id: StringName in def.reward_items:
		if not items.has(item_id):
			errors.append("%s: reward: unknown item \"%s\"" % [path, item_id])
	for recipe_id: StringName in def.reward_recipes:
		if not recipes.has(recipe_id):
			errors.append("%s: reward: unknown recipe \"%s\"" % [path, recipe_id])
	if giver == null:
		return
	var dialogue_def: DialogueDef = dialogues.get(giver.dialogue, null)
	for key: String in ["offer_node", "progress_node", "complete_node"]:
		var node_id: StringName = def.get(key)
		if not node_id.is_empty() and (dialogue_def == null or not dialogue_def.has_node(node_id)):
			errors.append("%s: %s \"%s\" not in the %s dialogue" % [path, key, node_id, def.giver])


## True when following prerequisites from `quest_id` leads back to it.
func _prerequisite_cycle(quest_id: StringName) -> bool:
	var stack: Array[StringName] = []
	var seen: Dictionary[StringName, bool] = {}
	stack.append_array(quests[quest_id].prerequisites)
	while not stack.is_empty():
		var current: StringName = stack.pop_back()
		if current == quest_id:
			return true
		if seen.has(current) or not quests.has(current):
			continue
		seen[current] = true
		stack.append_array(quests[current].prerequisites)
	return false


func _check_dialogue_refs(path: String, def: DialogueDef) -> void:
	_check_named(path, def.references())
	var owner: NpcDef = npc_with_dialogue(def.id)
	for n: Dictionary in def.nodes:
		for choice: Dictionary in DialogueDef.choices_of(n):
			for action: Dictionary in DialogueDef.actions_of(choice):
				var type: StringName = DialogueDef.type_of(action)
				if type == DialogueDef.ACTION_START_QUEST or type == DialogueDef.ACTION_TURN_IN_QUEST:
					var quest_def: QuestDef = quests.get(SerialUtil.to_string_name(action.get("quest")), null)
					if quest_def != null and (owner == null or quest_def.giver != owner.id):
						errors.append("%s: node \"%s\": %s \"%s\" is not given by this dialogue's npc" % [path,
								DialogueDef.node_id_of(n), type, quest_def.id])
				elif type == DialogueDef.ACTION_OPEN_SHOP and not action.has("shop"):
					if owner == null or owner.shop.is_empty():
						errors.append("%s: node \"%s\": open_shop but the npc has no shop" % [path,
								DialogueDef.node_id_of(n)])


## Every id in `refs` (DialogueDef.references()) must exist.
func _check_named(path: String, refs: Dictionary) -> void:
	for npc_id: StringName in refs["npcs"]:
		if not npcs.has(npc_id):
			errors.append("%s: unknown npc \"%s\"" % [path, npc_id])
	for item_id: StringName in refs["items"]:
		if not items.has(item_id):
			errors.append("%s: unknown item \"%s\"" % [path, item_id])
	for shop_id: StringName in refs["shops"]:
		if not shops.has(shop_id):
			errors.append("%s: unknown shop \"%s\"" % [path, shop_id])
	for quest_id: StringName in refs["quests"]:
		if not quests.has(quest_id):
			errors.append("%s: unknown quest \"%s\"" % [path, quest_id])
	for boss_id: StringName in refs["bosses"]:
		if not boss_id.is_empty() and (not enemies.has(boss_id) or not enemies[boss_id].lair_boss):
			errors.append("%s: \"%s\" is not a lair boss" % [path, boss_id])


## Every ranged weapon's ammo_item must be a known item of category &"ammo".
static func _check_ammo(db: ContentDB, items_dir: String) -> void:
	for item_id: StringName in _sorted_ids(db.items.keys()):
		var item: ItemDef = db.items[item_id]
		if not item.charge_item.is_empty() and not db.items.has(item.charge_item):
			db.errors.append("item %s: charge_item: unknown item \"%s\"" % [item_id, item.charge_item])
		if item.ammo_item.is_empty():
			continue
		var path: String = items_dir.path_join(String(item_id) + ".tres")
		var ammo: ItemDef = db.item_def(item.ammo_item)
		if ammo == null:
			db.errors.append("%s: ammo_item: unknown item \"%s\"" % [path, item.ammo_item])
		elif ammo.category != &"ammo":
			db.errors.append("%s: ammo_item \"%s\" is not ammo" % [path, item.ammo_item])


static func _load_enemies(db: ContentDB, dir: String) -> void:
	var boss_of: Dictionary[StringName, StringName] = {}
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
		if def.lair_boss:
			if boss_of.has(def.lair):
				db.errors.append("%s: lair \"%s\" already has the boss \"%s\"" % [path, def.lair, boss_of[def.lair]])
			boss_of[def.lair] = def.id
	db.sorted_enemy_ids = _sorted_ids(db.enemies.keys())
	db.sorted_enemy_ids.make_read_only()
	for id: StringName in db.sorted_enemy_ids:
		var summons: StringName = db.enemies[id].summons
		if not summons.is_empty() and not db.enemies.has(summons):
			db.errors.append("%s: unknown enemy \"%s\" in summons" % [dir.path_join(String(id) + ".tres"), summons])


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
		for used: StringName in [def.repair_item, def.work_item]:
			if not used.is_empty() and not db.items.has(used):
				db.errors.append("%s: unknown item \"%s\"" % [path, used])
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
	var start: int = text.find("[resource]")
	if start < 0:
		return out
	var known: Dictionary[String, bool] = _fields_of(def)
	if _key_pattern == null:
		_key_pattern = RegEx.create_from_string("(?m)^([A-Za-z_][A-Za-z0-9_/]*) = ")
	for m: RegExMatch in _key_pattern.search_all(text, start):
		var key: String = m.get_string(1)
		if known.has(key) or _BUILTIN_FIELDS.has(key) or key.begins_with("metadata/"):
			continue
		out.append(key)
	return out


## The names of the script variables of `def`, looked up once per kind of definition.
static func _fields_of(def: Resource) -> Dictionary[String, bool]:
	var script: Script = def.get_script()
	if not _known_fields.has(script):
		var known: Dictionary[String, bool] = {}
		for prop: Dictionary in def.get_property_list():
			var usage: int = prop["usage"]
			if usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				known[str(prop["name"])] = true
		_known_fields[script] = known
	return _known_fields[script]


static func _sorted_ids(keys: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(keys)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out
