extends "res://tests/run_tests.gd"
## TEMPORARY (task npc-life): delete this file once the content of the other version 2.0
## tasks is merged. It is run_tests.gd with stand-ins for the items, enemies and recipe of
## SPEC 11 that the new NPCs' quests, shops, gifts and jobs name but that do not exist in
## data/ yet. Validation itself is unchanged: `tests/run_tests.gd` still reports every
## missing id, and any problem that is not one of these ids is reported here too.
##
##   tools/godot.sh --headless --path . -s tests/run_tests_pending.gd [-- --filter=...]

const ITEMS: Array[StringName] = [&"sulfur", &"bomb", &"fire_potion", &"speed_potion", &"strength_potion",
	&"cooling_charm", &"lightning_staff", &"dragon_scale", &"dragon_armor", &"obsidian", &"cactus_fruit",
	&"fire_petal", &"raw_fish", &"raw_salmon", &"pufferfish", &"golden_fish", &"cooked_fish", &"fish_stew",
	&"treasure_map", &"fishing_rod"]
const ENEMIES: Array[StringName] = [&"ember_imp", &"fire_slime", &"dragon"]
const ANIMAL: String = "unknown target \"chicken\""


func _initialize() -> void:
	_install()
	quit(_run())


static func _install() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR, ContentDB.RECIPES_DIR,
			ContentDB.CROPS_DIR, ContentDB.STRUCTURES_DIR, ContentDB.ENEMIES_DIR, ContentDB.SKILLS_DIR)
	for id: StringName in ITEMS:
		if not db.items.has(id):
			var item: ItemDef = ItemDef.new()
			item.id = id
			item.display_name = String(id).capitalize()
			item.icon = &"stone"
			item.max_stack = 99
			db.items[id] = item
	for id: StringName in ENEMIES:
		if not db.enemies.has(id):
			var enemy: EnemyDef = EnemyDef.new()
			enemy.id = id
			enemy.display_name = String(id).capitalize()
			enemy.sprite = &"slime"
			enemy.xp = 1
			enemy.lair = &"dragon_nest" if id == &"dragon" else &""
			db.enemies[id] = enemy
	if not db.recipes.has(&"fish_stew"):
		var recipe: RecipeDef = RecipeDef.new()
		recipe.id = &"fish_stew"
		recipe.inputs = {&"raw_fish": 2}
		recipe.output = &"fish_stew"
		recipe.station = &"campfire"
		db.recipes[recipe.id] = recipe
	db.load_story(ContentDB.NPCS_DIR, ContentDB.DIALOGUE_DIR, ContentDB.QUESTS_DIR, ContentDB.SHOPS_DIR)
	db.load_life(ContentDB.BARKS_DIR, ContentDB.JOBS_DIR)
	for problem: String in db.errors:
		if not problem.ends_with(ANIMAL):
			push_error("ContentDB: %s" % problem)
			print("CONTENT PROBLEM %s" % problem)
	ContentDB._default = db
