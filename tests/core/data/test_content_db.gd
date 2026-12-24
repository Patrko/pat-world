extends TestCase
## ContentDB: loads every item, node, recipe and crop definition from data/, validates
## them, and rejects broken content (fixtures in tests/fixtures/content/).

const ITEM_IDS: Array[StringName] = [
	&"raw_chicken", &"raw_pork", &"raw_beef", &"raw_mutton", &"raw_venison", &"raw_fish", &"raw_salmon",
	&"pufferfish", &"egg", &"milk", &"truffle", &"roast_chicken", &"pork_chop", &"mutton_chop", &"steak",
	&"venison_steak", &"cooked_fish", &"fried_egg", &"omelette", &"fish_stew", &"cake", &"feather", &"wool",
	&"golden_fish", &"bucket", &"saddle", &"fishing_rod", &"treasure_map", &"dragon_egg", &"sapling",
	&"feather_arrow",
	&"wood", &"stone", &"fiber", &"berries", &"clay", &"coal", &"copper_ore", &"iron_ore", &"copper_bar",
	&"iron_bar", &"raw_meat", &"cooked_meat", &"wheat", &"carrot", &"bread", &"wheat_seeds", &"carrot_seeds",
	&"berry_seeds", &"bandage", &"health_potion", &"arrow", &"bow", &"wooden_sword", &"stone_sword",
	&"copper_sword", &"iron_sword", &"spear", &"wooden_axe", &"stone_axe", &"copper_axe", &"iron_axe",
	&"wooden_pickaxe", &"stone_pickaxe", &"copper_pickaxe", &"iron_pickaxe", &"hoe", &"watering_can",
	&"watering_can_full", &"hammer", &"wooden_shield", &"iron_shield", &"leather_armor", &"iron_armor",
	&"torch", &"slime_gel", &"wolf_pelt", &"bone", &"goblin_spear", &"troll_tusk", &"leather",
	&"wall", &"fence", &"floor", &"door", &"chest", &"workbench", &"campfire", &"furnace", &"bed", &"coin",
	&"snowberries", &"ice_gel", &"frost_pelt", &"frost_crystal", &"yeti_horn", &"frost_bar", &"frost_sword",
	&"frost_axe", &"frost_pickaxe", &"frost_shield", &"fur_armor", &"lantern", &"snowberry_jam", &"hot_stew",
	&"pumpkin", &"pumpkin_seeds", &"pumpkin_soup", &"ice_boulder",
	&"obsidian", &"sulfur", &"fire_petal", &"cactus_fruit", &"obsidian_sword", &"obsidian_axe",
	&"obsidian_pickaxe", &"dragon_scale", &"dragon_heart", &"dragon_egg", &"dragon_sword", &"dragon_armor",
	&"cooling_charm", &"imp_fire",
]
## Recipes a quest reward unlocks (task 18); every other recipe is unlocked from the start.
const LOCKED_RECIPES: Array[StringName] = [&"health_potion", &"iron_armor", &"iron_shield", &"goblin_spear"]
const NODE_IDS: Array[StringName] = [
	&"berry_bush", &"cactus", &"charred_tree", &"clay", &"copper_rock", &"fiber_grass", &"fire_flower",
	&"frost_crystal_rock", &"iron_rock", &"meteor_rock", &"oak_tree", &"obsidian_rock", &"pine_tree", &"rock",
	&"snowberry_bush", &"snowy_pine", &"sulfur_vent",
]
const CROP_IDS: Array[StringName] = [&"berry_bush", &"carrot", &"pumpkin", &"wheat"]
## The structures from before update 3; the new ones are in test_building_content.gd.
const STRUCTURE_IDS: Array[StringName] = [
	&"bed", &"campfire", &"chest", &"door", &"dragon_egg", &"fence", &"floor", &"furnace", &"lantern", &"torch", &"wall",
	&"workbench",
]
const FIXTURES: String = "res://tests/fixtures/content"


func _has_error(db: ContentDB, needle: String) -> bool:
	for e: String in db.errors:
		if e.contains(needle):
			return true
	return false


func test_data_folder_loads_without_errors() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR, ContentDB.RECIPES_DIR,
			ContentDB.CROPS_DIR, ContentDB.STRUCTURES_DIR)
	assert_eq(db.errors.size(), 0, "errors: %s" % "; ".join(db.errors))
	assert_true(db.structures.size() >= STRUCTURE_IDS.size(), "structure count")
	# Update 3 adds items and recipes in many places: these are only the ones from before.
	assert_true(db.items.size() >= ITEM_IDS.size(), "item count")
	assert_eq(db.nodes.size(), NODE_IDS.size(), "node count")
	assert_true(db.recipes.size() >= 50, "recipe count")
	assert_eq(db.crops.size(), CROP_IDS.size(), "crop count")


func test_recipes() -> void:
	var stations: Dictionary = {}
	for id: StringName in ContentDB.recipe_ids():
		var recipe: RecipeDef = ContentDB.recipe(id)
		assert_eq(recipe.unlocked, not LOCKED_RECIPES.has(id), "%s unlocked unless a quest or a friend unlocks it" % id)
		assert_not_null(ContentDB.item(recipe.output), "%s output exists" % id)
		for input: StringName in recipe.inputs:
			assert_not_null(ContentDB.item(input), "%s input %s exists" % [id, input])
		stations[recipe.station] = SerialUtil.to_int(stations.get(recipe.station), 0) + 1
	var before: Dictionary = {&"hand": 4, &"workbench": 36, &"campfire": 7, &"furnace": 3}
	for station: StringName in before:
		assert_true(stations[station] >= before[station], "recipes at the %s" % station)
	var workbench: RecipeDef = ContentDB.recipe(&"workbench")
	assert_eq([workbench.station, workbench.inputs, workbench.output, workbench.output_count],
			[&"hand", {&"wood": 8}, &"workbench", 1])
	var torch: RecipeDef = ContentDB.recipe(&"torch")
	assert_eq([torch.station, torch.output_count], [&"hand", 2])
	assert_eq(ContentDB.recipe(&"arrow").output_count, 5)
	assert_eq(ContentDB.recipe(&"furnace").inputs, {&"stone": 15, &"clay": 6})
	assert_eq(ContentDB.recipe(&"leather").inputs, {&"wolf_pelt": 1})
	assert_eq(ContentDB.recipe(&"watering_can").inputs, {&"copper_bar": 2})
	assert_eq(ContentDB.recipe(&"copper_bar").station, &"furnace")
	assert_eq(ContentDB.recipe(&"bread").inputs, {&"wheat": 3})
	assert_eq(ContentDB.recipe(&"health_potion").inputs, {&"berries": 3, &"slime_gel": 1})
	assert_null(ContentDB.recipe(&"no_such_recipe"))


func test_crops() -> void:
	assert_eq(ContentDB.crop_ids(), CROP_IDS)
	for id: StringName in CROP_IDS:
		var crop: CropDef = ContentDB.crop(id)
		assert_eq(crop.stages, 4, "%s stages" % id)
		assert_eq(ContentDB.crop_for_seed(crop.seed_item), crop, "%s found by its seed" % id)
		assert_eq(ContentDB.item(crop.seed_item).category, &"seed")
	assert_eq(ContentDB.crop(&"wheat").seed_item, &"wheat_seeds")
	assert_eq(ContentDB.crop(&"carrot").seed_item, &"carrot_seeds")
	var bush: CropDef = ContentDB.crop(&"berry_bush")
	assert_eq([bush.seed_item, bush.reharvest_to_stage], [&"berry_seeds", 2])
	assert_eq(ContentDB.crop(&"wheat").reharvest_to_stage, -1)
	assert_null(ContentDB.crop_for_seed(&"wood"))
	assert_null(ContentDB.crop(&"no_such_crop"))


func test_rejects_broken_recipes() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR,
			FIXTURES.path_join("bad_recipes"), "")
	var all: String = "; ".join(db.errors)
	assert_true(_has_error(db, "input: unknown item \"no_such_item\""), "unknown input: " + all)
	assert_true(_has_error(db, "input \"wood\" count 0 < 1"), "zero count: " + all)
	assert_true(_has_error(db, "unknown station \"anvil\""), "unknown station: " + all)
	assert_true(_has_error(db, "bad_inputs.tres: unknown field \"colour\""), "unknown field: " + all)
	assert_true(_has_error(db, "output: unknown item \"no_such_output\""), "unknown output: " + all)
	assert_true(_has_error(db, "output_count 0 < 1"), "zero output: " + all)
	assert_false(_has_error(db, "good_torch"), "a valid recipe is fine: " + all)
	assert_eq(db.errors.size(), 6, all)
	assert_eq(db.recipes.size(), 3, "broken recipes are still registered")
	assert_true(db.crops.is_empty(), "no crops folder given")


func test_structures() -> void:
	for id: StringName in STRUCTURE_IDS:
		var def: StructureDef = ContentDB.structure(id)
		assert_eq(def.item_id, id, "%s item" % id)
		assert_eq(ContentDB.item(def.item_id).placeable, id, "%s item places it" % id)
		assert_eq(def.layer, &"floor" if id == &"floor" else &"object", "%s layer" % id)
	var lights: Dictionary = {}
	var stations: Dictionary = {}
	var interacts: Dictionary = {}
	var groups: Dictionary = {}
	for id: StringName in STRUCTURE_IDS:
		var def: StructureDef = ContentDB.structure(id)
		if def.light_radius_tiles > 0:
			lights[id] = def.light_radius_tiles
		if not def.station.is_empty():
			stations[id] = def.station
		if not def.interact.is_empty():
			interacts[id] = def.interact
		if not def.connect_group.is_empty():
			groups[id] = def.connect_group
	assert_eq(lights, {&"dragon_egg": 2, &"campfire": 5, &"lantern": 6, &"torch": 4, &"furnace": 2})
	assert_eq(stations, {&"workbench": &"workbench", &"campfire": &"campfire", &"furnace": &"furnace"})
	assert_eq(interacts, {&"chest": &"chest", &"door": &"door", &"bed": &"bed"})
	assert_eq(groups, {&"door": &"wall", &"fence": &"fence", &"wall": &"wall"})
	assert_eq(ContentDB.structure(&"chest").container_slots, 16)
	for id: StringName in [&"wall", &"fence", &"door", &"chest", &"workbench", &"bed"]:
		assert_true(ContentDB.structure(id).blocks, "%s blocks" % id)
	for id: StringName in [&"floor", &"torch", &"lantern"]:
		assert_false(ContentDB.structure(id).blocks, "%s does not block" % id)
	assert_null(ContentDB.structure(&"no_such_structure"))


func test_rejects_broken_structures() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR, "", "",
			FIXTURES.path_join("bad_structures"))
	var all: String = "; ".join(db.errors)
	assert_true(_has_error(db, "bad_floor.tres: item \"wood\" places \"\", not \"bad_floor\""), "item mismatch: " + all)
	assert_true(_has_error(db, "bad_floor.tres: a floor cannot block"), "blocking floor: " + all)
	assert_true(_has_error(db, "bad_chest.tres: item_id: unknown item \"no_such_item\""), "unknown item: " + all)
	assert_true(_has_error(db, "bad_chest.tres: a chest needs container_slots >= 1"), "chest slots: " + all)
	assert_true(_has_error(db, "bad_chest.tres: unknown station \"anvil\""), "unknown station: " + all)
	assert_true(_has_error(db, "bad_chest.tres: unknown field \"colour\""), "unknown field: " + all)
	assert_false(_has_error(db, "bad_structures/wall.tres"), "a valid structure is fine: " + all)
	var in_fixture: int = 0
	for e: String in db.errors:
		if e.contains("bad_structures"):
			in_fixture += 1
	assert_eq(in_fixture, 6, all)
	# Every placeable item must name a known structure: only wall is in the fixture.
	assert_true(_has_error(db, "door.tres: placeable: unknown structure \"door\""), "item without structure: " + all)
	assert_eq(db.errors.size(), 6 + ContentDB.structure_ids().size() - 1, all)
	assert_eq(db.structures.size(), 3, "broken structures are still registered")


func test_structure_value_validation() -> void:
	var def: StructureDef = StructureDef.new()
	def.id = &"s"
	def.item_id = &"wall"
	assert_eq(def.validate().size(), 0, "a minimal structure is valid")
	def.layer = &"cellar"
	def.connect_group = &"rope"
	def.interact = &"sit"
	def.light_radius_tiles = -1
	def.container_slots = -1
	assert_eq(def.validate().size(), 5, "; ".join(def.validate()))
	var door: StructureDef = StructureDef.new()
	door.id = &"d"
	door.item_id = &"door"
	door.interact = StructureDef.INTERACT_DOOR
	assert_eq(door.validate(), PackedStringArray(["a door must block (while closed)"]))
	var box: StructureDef = StructureDef.new()
	box.id = &"b"
	box.item_id = &"chest"
	box.container_slots = 4
	box.station = &"hand"
	# container without chest interact, hand is no structure station
	assert_eq(box.validate().size(), 2, "; ".join(box.validate()))
	var rug: StructureDef = StructureDef.new()
	rug.id = &"r"
	rug.item_id = &"floor"
	rug.layer = StructureDef.LAYER_FLOOR
	rug.station = &"workbench"
	assert_eq(rug.validate(), PackedStringArray(["a floor cannot be interacted with, hold items or be a station"]))


func test_rejects_broken_crops() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR, "",
			FIXTURES.path_join("bad_crops"))
	var all: String = "; ".join(db.errors)
	assert_true(_has_error(db, "seed_item \"wood\" is not a seed"), "not a seed: " + all)
	assert_true(_has_error(db, "harvest 0: unknown item \"no_such_item\""), "unknown harvest item: " + all)
	assert_true(_has_error(db, "reharvest_to_stage 3 outside -1..2"), "bad reharvest stage: " + all)
	assert_true(_has_error(db, "seed_return_chance 1.5 outside 0..1"), "bad seed chance: " + all)
	assert_true(_has_error(db, "seed_item: unknown item \"no_such_seed\""), "unknown seed: " + all)
	assert_true(_has_error(db, "dup_seed_b.tres: seed_item \"wheat_seeds\" already grows \"dup_seed_a\""),
			"duplicate seed: " + all)
	assert_eq(db.errors.size(), 6, all)
	assert_false(db.crops.has(&"dup_seed_b"), "the duplicate seed's crop is not registered")
	assert_eq(db.crop_def_for_seed(&"wheat_seeds").id, &"dup_seed_a")
	assert_true(db.recipes.is_empty(), "no recipes folder given")


func test_recipe_and_crop_value_validation() -> void:
	var recipe: RecipeDef = RecipeDef.new()
	recipe.id = &"r"
	recipe.inputs = {&"wood": 1}
	recipe.output = &"torch"
	assert_eq(recipe.validate().size(), 0, "a minimal recipe is valid")
	recipe.inputs = {}
	recipe.output = &""
	recipe.station = &""
	# no inputs, empty output, unknown station
	assert_eq(recipe.validate().size(), 3, "; ".join(recipe.validate()))
	var crop: CropDef = CropDef.new()
	crop.id = &"c"
	crop.seed_item = &"wheat_seeds"
	crop.harvest = [{"item_id": &"wheat", "min": 1, "max": 2}]
	assert_eq(crop.validate().size(), 0, "a minimal crop is valid")
	assert_eq(crop.final_stage(), 3)
	crop.stages = 1
	crop.days_per_stage = 0
	crop.harvest = []
	crop.reharvest_to_stage = -2
	# stages < 2, days_per_stage < 1, no harvest, reharvest out of range
	assert_eq(crop.validate().size(), 4, "; ".join(crop.validate()))


func test_every_brief_item_and_node_exists() -> void:
	for id: StringName in ITEM_IDS:
		var def: ItemDef = ContentDB.item(id)
		if assert_not_null(def, "item %s" % id):
			assert_eq(def.id, id)
			assert_false(def.icon.is_empty(), "%s icon" % id)
	assert_eq(ContentDB.node_ids(), NODE_IDS, "node ids sorted")
	assert_null(ContentDB.item(&"no_such_item"))
	assert_null(ContentDB.node(&"no_such_node"))


func test_stack_sizes_by_category() -> void:
	for id: StringName in ITEM_IDS:
		var def: ItemDef = ContentDB.item(id)
		match def.category:
			&"resource", &"seed", &"ammo":
				assert_eq(def.max_stack, 99, "%s stacks to 99" % id)
			&"tool", &"weapon", &"armor":
				assert_eq(def.max_stack, 1, "%s does not stack" % id)
			&"food":
				assert_eq(def.max_stack, 20, "%s stacks to 20" % id)
				assert_true(def.food_value > 0.0, "%s restores hunger" % id)
			&"placeable":
				assert_false(def.placeable.is_empty(), "%s places a structure" % id)


func test_tools_and_tiers() -> void:
	var tiers: Dictionary = {&"wooden": 1, &"stone": 2, &"copper": 3, &"iron": 4, &"frost": 5}
	for material: StringName in tiers:
		for kind: StringName in [&"axe", &"pickaxe"]:
			var def: ItemDef = ContentDB.item(StringName("%s_%s" % [material, kind]))
			assert_eq(def.tool_kind, kind)
			assert_eq(def.tool_tier, tiers[material])
	assert_eq(ContentDB.item(&"hoe").tool_kind, &"hoe")
	assert_eq(ContentDB.item(&"hammer").tool_kind, &"hammer")
	assert_eq(ContentDB.item(&"watering_can_full").tool_kind, &"watering_can")
	assert_true(ContentDB.item(&"bandage").is_usable())
	assert_true(ContentDB.item(&"health_potion").is_usable())
	assert_false(ContentDB.item(&"wood").is_usable())


func test_node_definitions() -> void:
	var oak: NodeDef = ContentDB.node(&"oak_tree")
	assert_eq([oak.tool_kind, oak.min_tier, oak.base_hits, oak.depleted_to, oak.depleted_blocks, oak.regrow_days],
			[&"axe", 0, 8, &"stump", false, 3.0])
	var rock: NodeDef = ContentDB.node(&"rock")
	assert_eq([rock.tool_kind, rock.min_tier, rock.depleted_to, rock.regrow_days], [&"pickaxe", 1, &"none", 5.0])
	assert_eq(ContentDB.node(&"copper_rock").min_tier, 2)
	assert_eq(ContentDB.node(&"iron_rock").min_tier, 3)
	var bush: NodeDef = ContentDB.node(&"berry_bush")
	assert_eq([bush.tool_kind, bush.base_hits, bush.depleted_to, bush.depleted_blocks], [&"", 1, &"picked", true])
	assert_eq(ContentDB.node(&"clay").base_hits, 2)
	assert_false(ContentDB.node(&"fiber_grass").blocks_movement)


## The values the worldgen placeholder table had before the migration.
func test_node_types_match_the_old_table() -> void:
	var old: Dictionary = {
		&"oak_tree": [true, [Terrain.GRASS, Terrain.DIRT, Terrain.FOREST]],
		&"pine_tree": [true, [Terrain.FOREST]],
		&"rock": [true, [Terrain.ROCKY, Terrain.GRASS, Terrain.DIRT, Terrain.FOREST]],
		&"copper_rock": [true, [Terrain.ROCKY]],
		&"iron_rock": [true, [Terrain.ROCKY]],
		&"berry_bush": [true, [Terrain.GRASS]],
		&"fiber_grass": [false, [Terrain.GRASS]],
		&"clay": [false, [Terrain.SAND]],
	}
	for id: StringName in old:
		var expected: Array = old[id]
		assert_true(NodeTypes.is_known(id), "%s known" % id)
		assert_eq(NodeTypes.blocks_movement(id), expected[0], "%s blocks" % id)
		var biomes: Array[int] = NodeTypes.biomes(id)
		var want: Array = expected[1]
		assert_eq(biomes.size(), want.size(), "%s biome count" % id)
		for terrain: int in want:
			assert_true(biomes.has(terrain), "%s on %s" % [id, Terrain.name_of(terrain)])
	assert_false(NodeTypes.blocks_movement(&"unknown"))
	assert_true(NodeTypes.biomes(&"unknown").is_empty())
	assert_eq(NodeTypes.ids().size(), NODE_IDS.size())


func test_rejects_duplicate_item_id() -> void:
	var db: ContentDB = ContentDB.load_from(FIXTURES.path_join("dup_items"), ContentDB.NODES_DIR)
	assert_true(_has_error(db, "duplicate item id \"wood\""), "duplicate reported: %s" % "; ".join(db.errors))
	assert_eq(db.items.size(), 1, "the duplicate is not registered")
	assert_eq(db.item_def(&"wood").display_name, "Wood", "the first file (sorted) wins")


func test_rejects_unknown_drop_item_and_unknown_field() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, FIXTURES.path_join("bad_nodes"))
	assert_true(_has_error(db, "unknown item \"no_such_item\""), "unknown drop item: %s" % "; ".join(db.errors))
	assert_true(_has_error(db, "unknown field \"colour\""), "unknown field: %s" % "; ".join(db.errors))
	assert_false(_has_error(db, "berries"), "a known drop item is fine")


func test_missing_folder_is_an_error() -> void:
	var db: ContentDB = ContentDB.load_from(FIXTURES.path_join("nope"), FIXTURES.path_join("nope2"))
	assert_true(_has_error(db, "folder missing"))
	assert_true(db.items.is_empty())


func test_value_validation() -> void:
	var item: ItemDef = ItemDef.new()
	item.id = &"x"
	item.display_name = "X"
	item.icon = &"x"
	assert_eq(item.validate().size(), 0, "a minimal item is valid")
	item.max_stack = 0
	item.category = &"weird"
	item.tool_tier = 2
	item.food_value = -1.0
	assert_eq(item.validate().size(), 4, "%s" % "; ".join(item.validate()))
	var node: NodeDef = NodeDef.new()
	node.id = &"n"
	node.biomes = [&"grass"]
	assert_eq(node.validate().size(), 0, "a minimal node is valid")
	node.biomes = [&"tilled_dry"]
	assert_eq(node.validate().size(), 1, "override-only terrain is no biome")
	node.biomes = [&"lava"]
	node.min_tier = 1
	node.depleted_blocks = true
	node.drops = [{"item_id": &"wood", "min": 3, "max": 1, "luck": 2}]
	# unknown biome, min_tier without tool, none cannot block, bad range, unknown field
	assert_eq(node.validate().size(), 5, "%s" % "; ".join(node.validate()))


const ENEMY_IDS: Array[StringName] = [&"ash_wraith", &"cave_bat", &"dragon", &"ember_imp", &"fire_slime",
		&"forest_troll", &"frost_archer", &"frost_wolf", &"goblin", &"ice_slime", &"lava_golem", &"scorpion",
		&"skeleton", &"slime", &"wolf", &"yeti"]
const SKILL_IDS: Array[StringName] = [&"lunge", &"meteor_strike", &"power_strike", &"second_wind",
		&"shadow_step", &"spin_slash", &"whirlwind"]


func test_enemies_and_skills_load() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR, "", "", "",
			ContentDB.ENEMIES_DIR, ContentDB.SKILLS_DIR)
	assert_eq(db.errors.size(), 0, "errors: %s" % "; ".join(db.errors))
	assert_eq(ContentDB.enemy_ids(), ENEMY_IDS)
	assert_eq(ContentDB.skill_ids(), SKILL_IDS)
	for id: StringName in ENEMY_IDS:
		var def: EnemyDef = ContentDB.enemy(id)
		assert_eq(def.sprite, id, "%s sprite" % id)
		assert_true(def.xp > 0, "%s gives xp" % id)
		assert_false(def.loot.is_empty(), "%s has loot" % id)
		assert_eq(def.biome_ids.size(), def.biomes.size(), "%s biome ids" % id)
	assert_true(ContentDB.enemy(&"skeleton").night_only, "skeletons come at night")
	assert_eq([ContentDB.enemy(&"wolf").pack_min, ContentDB.enemy(&"wolf").pack_max], [2, 3])
	assert_eq(EnemyDef.attack_kind(ContentDB.enemy(&"goblin").primary_attack()), EnemyDef.ATTACK_PROJECTILE)
	var troll: EnemyDef = ContentDB.enemy(&"forest_troll")
	assert_eq(troll.attacks.size(), 2, "two troll patterns")
	assert_true(troll.biomes.is_empty(), "the troll lives at its lair, not in a biome")
	assert_eq(EnemyDef.attack_arc_degrees(troll.attacks[1]), 360.0)
	var bosses: Dictionary = {}
	for id: StringName in ENEMY_IDS:
		if ContentDB.enemy(id).lair_boss:
			bosses[ContentDB.enemy(id).lair] = id
	assert_eq(bosses, {WorldGen.LAIR_TROLL: &"forest_troll", WorldGen.LAIR_ICE_CAVE: &"yeti",
			WorldGen.LAIR_DRAGON_NEST: &"dragon"}, "every lair has its boss")
	assert_eq(EnemyDef.attack_arc_degrees({"kind": &"melee"}), EnemyDef.DEFAULT_ARC_DEGREES, "arc default")
	var shapes: Dictionary = {}
	for id: StringName in SKILL_IDS:
		shapes[id] = ContentDB.skill(id).shape
	assert_eq(shapes, {&"lunge": &"dash", &"power_strike": &"arc", &"second_wind": &"heal", &"spin_slash": &"circle",
			&"whirlwind": &"whirl", &"meteor_strike": &"meteor", &"shadow_step": &"shadow"})
	assert_eq(ContentDB.item(&"bow").ammo_item, &"arrow")
	assert_true(ContentDB.item(&"iron_shield").block_fraction > ContentDB.item(&"wooden_shield").block_fraction)
	assert_null(ContentDB.enemy(&"no_such_enemy"))
	assert_null(ContentDB.skill(&"no_such_skill"))


func test_rejects_broken_enemies() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR, "", "", "",
			FIXTURES.path_join("bad_enemies"))
	var all: String = "; ".join(db.errors)
	for needle: String in ["bad_wolf.tres: hp 0 < 1", "bad_wolf.tres: body_radius_px must be > 0",
			"attack 0: unknown field reach", "attack 0: unknown kind magic", "attack 0: cooldown_ticks must be an int >= 1",
			"unknown biome \"lava\"", "bad pack size 3..2", "flee_below_hp_fraction 1.5 outside",
			"loot 0: unknown item \"no_such_item\"", "bad_wolf.tres: unknown field \"colour\"",
			"no_attacks.tres: no attacks", "no_attacks.tres: id \"wrong_name\" does not match the file name"]:
		assert_true(_has_error(db, needle), "%s: %s" % [needle, all])
	assert_false(_has_error(db, "good_slime"), "a valid enemy is fine: " + all)
	assert_eq(db.errors.size(), 12, all)
	assert_eq(db.enemies.size(), 3, "broken enemies are still registered")


func test_rejects_broken_skills() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR, "", "", "", "",
			FIXTURES.path_join("bad_skills"))
	var all: String = "; ".join(db.errors)
	for needle: String in ["bad_dash.tres: cooldown_ticks 0 < 1", "bad_dash.tres: unlock_level 0 < 1",
			"bad_dash.tres: an attack skill needs power > 0", "bad_dash.tres: a dash skill needs dash_px > 0",
			"bad_dash.tres: unknown field \"colour\"", "bad_shape.tres: unknown shape \"cone\""]:
		assert_true(_has_error(db, needle), "%s: %s" % [needle, all])
	assert_false(_has_error(db, "good_heal"), "a valid skill is fine: " + all)
	assert_eq(db.errors.size(), 6, all)


func test_rejects_bad_ammo() -> void:
	var db: ContentDB = ContentDB.load_from(FIXTURES.path_join("bad_ammo"), ContentDB.NODES_DIR)
	var all: String = "; ".join(db.errors)
	assert_true(_has_error(db, "sling.tres: ammo_item: unknown item \"no_such_ammo\""), all)
	assert_true(_has_error(db, "stick_bow.tres: ammo_item \"wood\" is not ammo"), all)
	assert_false(_has_error(db, "good_bow"), all)


func test_combat_value_validation() -> void:
	var shield: ItemDef = ItemDef.new()
	shield.id = &"s"
	shield.display_name = "S"
	shield.icon = &"s"
	shield.equip_slot = &"shield"
	assert_eq(shield.validate(), PackedStringArray(["a shield needs block_fraction > 0"]))
	shield.block_fraction = 1.5
	assert_eq(shield.validate(), PackedStringArray(["block_fraction 1.5 outside 0..1"]))
	var bow: ItemDef = ItemDef.new()
	bow.id = &"b"
	bow.display_name = "B"
	bow.icon = &"b"
	bow.ammo_item = &"arrow"
	assert_eq(bow.validate(), PackedStringArray(["a ranged weapon needs reach_px > 0 (its range)"]))
	var heal: SkillDef = SkillDef.new()
	heal.id = &"h"
	heal.display_name = "H"
	heal.icon = &"h"
	heal.shape = SkillDef.SHAPE_HEAL
	assert_eq(heal.validate(), PackedStringArray(["a heal skill needs heal_fraction in (0, 1]"]))
	assert_eq(EnemyDef.validate_attack({"kind": &"projectile", "range_px": 50, "windup_ticks": 0,
			"cooldown_ticks": 1, "projectile_speed_px": 90.0}).size(), 0, "a valid projectile attack")
	assert_eq(EnemyDef.validate_attack({"kind": &"melee", "range_px": 5.0, "windup_ticks": 1.5,
			"cooldown_ticks": 1, "arc_degrees": 400.0, "power": 0}).size(), 3, "float windup, arc, power")
