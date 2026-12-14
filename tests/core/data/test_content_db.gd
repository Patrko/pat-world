extends TestCase
## ContentDB: loads every item and node definition from data/, validates them, and
## rejects broken content (fixtures in tests/fixtures/content/).

const ITEM_IDS: Array[StringName] = [
	&"wood", &"stone", &"fiber", &"berries", &"clay", &"coal", &"copper_ore", &"iron_ore", &"copper_bar",
	&"iron_bar", &"raw_meat", &"cooked_meat", &"wheat", &"carrot", &"bread", &"wheat_seeds", &"carrot_seeds",
	&"berry_seeds", &"bandage", &"health_potion", &"arrow", &"bow", &"wooden_sword", &"stone_sword",
	&"copper_sword", &"iron_sword", &"spear", &"wooden_axe", &"stone_axe", &"copper_axe", &"iron_axe",
	&"wooden_pickaxe", &"stone_pickaxe", &"copper_pickaxe", &"iron_pickaxe", &"hoe", &"watering_can",
	&"watering_can_full", &"hammer", &"wooden_shield", &"iron_shield", &"leather_armor", &"iron_armor",
	&"torch", &"slime_gel", &"wolf_pelt", &"bone", &"goblin_spear", &"troll_tusk", &"leather",
	&"wall", &"fence", &"floor", &"door", &"chest", &"workbench", &"campfire", &"furnace", &"bed",
]
const NODE_IDS: Array[StringName] = [
	&"berry_bush", &"clay", &"copper_rock", &"fiber_grass", &"iron_rock", &"oak_tree", &"pine_tree", &"rock",
]
const FIXTURES: String = "res://tests/fixtures/content"


func _has_error(db: ContentDB, needle: String) -> bool:
	for e: String in db.errors:
		if e.contains(needle):
			return true
	return false


func test_data_folder_loads_without_errors() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR)
	assert_eq(db.errors.size(), 0, "errors: %s" % "; ".join(db.errors))
	assert_eq(db.items.size(), ITEM_IDS.size(), "item count")
	assert_eq(db.nodes.size(), NODE_IDS.size(), "node count")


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
	var tiers: Dictionary = {&"wooden": 1, &"stone": 2, &"copper": 3, &"iron": 4}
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
	assert_eq(NodeTypes.ids().size(), 8)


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
	node.biomes = [&"lava"]
	node.min_tier = 1
	node.depleted_blocks = true
	node.drops = [{"item_id": &"wood", "min": 3, "max": 1, "luck": 2}]
	# unknown biome, min_tier without tool, none cannot block, bad range, unknown field
	assert_eq(node.validate().size(), 5, "%s" % "; ".join(node.validate()))
