extends TestCase
## CraftingModel (task 10): recipe grouping by station and the sort inside a group,
## selection, have/need counts, the station line and the Craft button states.

const START: Vector2 = Vector2(168, 168) # feet centre (168, 165) on tile (10, 10)
## Tile centre (200, 168): 32.1 px from the feet centre (in station range).
const NEAR_TILE: Vector2i = Vector2i(12, 10)

var _state: GameState
var _player: PlayerState


func before_each() -> void:
	_state = MapFixture.grass_state(20, 20, 3)
	_player = MapFixture.add_player(_state, START)
	_player.inventory.add(&"wood", 8)
	_player.inventory.add(&"fiber", 1)


func _group(groups: Array[Dictionary], station: StringName) -> Dictionary:
	for group: Dictionary in groups:
		if group["station"] == station:
			return group
	return {}


func _names(group: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var recipes: Array = group["recipes"]
	for recipe: Dictionary in recipes:
		out.append(str(recipe["name"]))
	return out


func test_groups_follow_the_station_order() -> void:
	var groups: Array[Dictionary] = CraftingModel.groups(_state, 1)
	var stations: Array[StringName] = []
	for group: Dictionary in groups:
		stations.append(SerialUtil.to_string_name(group["station"]))
	var expected: Array[StringName] = RecipeDef.STATIONS.filter(func(station: StringName) -> bool:
		return ContentDB.recipe_ids().any(func(id: StringName) -> bool: return ContentDB.recipe(id).station == station))
	assert_eq(stations, expected, "hand, workbench, campfire, furnace, cauldron")
	assert_eq(_group(groups, &"hand")["title"], "Hand")
	assert_eq(_group(groups, &"workbench")["title"], "Workbench")
	var total: int = 0
	for group: Dictionary in groups:
		var recipes: Array = group["recipes"]
		total += recipes.size()
		for recipe: Dictionary in recipes:
			assert_eq(ContentDB.recipe(recipe["recipe_id"]).station, group["station"], "%s in its station's group" % recipe["recipe_id"])
	var unlocked: int = ContentDB.recipe_ids().filter(func(id: StringName) -> bool: return ContentDB.recipe(id).unlocked).size()
	assert_eq(total, unlocked, "every unlocked recipe once")


func test_craftable_recipes_first_then_by_name() -> void:
	var hand: Dictionary = _group(CraftingModel.groups(_state, 1), &"hand")
	assert_eq(_names(hand).slice(0, 4), ["Torch", "Workbench", "Bandage", "Campfire"],
			"wood 8 + fiber 1 make a torch or a workbench")
	var recipes: Array = hand["recipes"]
	assert_eq(recipes[0]["recipe_id"], &"torch")
	assert_eq(recipes[0]["icon"], ContentDB.item(&"torch").icon)
	assert_eq(recipes[0]["count"], 2, "a torch recipe makes 2")
	assert_true(recipes[0]["craftable"])
	assert_false(recipes[2]["craftable"], "bandage needs 3 fiber")
	var workbench: Dictionary = _group(CraftingModel.groups(_state, 1), &"workbench")
	var names: Array[String] = _names(workbench)
	var sorted: Array[String] = names.duplicate()
	sorted.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	assert_eq(names, sorted, "nothing craftable without a workbench: all by name")


func test_station_range_changes_groups_and_craftability() -> void:
	var before: Array[Dictionary] = CraftingModel.groups(_state, 1)
	assert_true(_group(before, &"hand")["in_range"], "hand is always in range")
	assert_false(_group(before, &"workbench")["in_range"])
	_state.world.structures[NEAR_TILE] = WorldState.make_structure_entry(&"workbench")
	var after: Array[Dictionary] = CraftingModel.groups(_state, 1)
	assert_true(_group(after, &"workbench")["in_range"])
	var names: Array[String] = _names(_group(after, &"workbench"))
	assert_eq(names.slice(0, 4), ["Barrel", "Chair", "Door", "Feeding Trough"], "wood 8 + fiber 1 craftables by name")
	assert_eq(names[names.find("Wooden Sword") + 1], "Alarm Bell", "then the rest by name")
	assert_ne(before, after, "the panel sees the change")
	assert_eq(after, CraftingModel.groups(_state, 1), "same state, same model")


func test_selection_keeps_the_current_recipe_else_the_first_craftable() -> void:
	var groups: Array[Dictionary] = CraftingModel.groups(_state, 1)
	assert_eq(CraftingModel.selection(groups, &""), &"torch")
	assert_eq(CraftingModel.selection(groups, &"furnace"), &"furnace", "kept while listed")
	assert_eq(CraftingModel.selection(groups, &"no_such_recipe"), &"torch")
	_player.inventory = Inventory.new()
	var none: Array[Dictionary] = CraftingModel.groups(_state, 1)
	assert_eq(CraftingModel.selection(none, &""), CraftingModel.recipe_ids(none)[0], "nothing craftable: the first")
	assert_eq(CraftingModel.selection([], &"torch"), &"", "empty list")


func test_inputs_have_need_and_missing() -> void:
	var inputs: Array[Dictionary] = CraftingModel.inputs(_state, 1, &"campfire")
	assert_eq(inputs.size(), 2)
	assert_eq(inputs[0]["item_id"], &"wood")
	assert_eq(inputs[0]["name"], "Wood")
	assert_eq(inputs[0]["have"], 8)
	assert_eq(inputs[0]["need"], 4)
	assert_false(inputs[0]["missing"])
	assert_eq(inputs[1]["item_id"], &"stone")
	assert_eq(inputs[1]["have"], 0)
	assert_eq(inputs[1]["need"], 4)
	assert_true(inputs[1]["missing"])
	assert_eq(CraftingModel.count_text(0, 4), "0/4")
	assert_eq(CraftingModel.count_text(12, 4), "12/4", "have is not capped")
	assert_true(CraftingModel.inputs(_state, 1, &"no_such_recipe").is_empty())
	assert_true(CraftingModel.inputs(_state, 9, &"torch").is_empty(), "unknown player")


func test_details_buttons_and_reasons() -> void:
	var torch: Dictionary = CraftingModel.details(_state, 1, &"torch")
	assert_eq(torch["name"], "Torch")
	assert_eq(torch["count"], 2)
	assert_eq(torch["station_text"], "Made by hand")
	assert_true(torch["station_in_range"])
	var buttons: Array = torch["buttons"]
	assert_eq(buttons.size(), CraftingModel.TIMES.size())
	assert_eq(buttons[0]["times"], 1)
	assert_true(buttons[0]["enabled"], "x1 craftable")
	assert_false(buttons[1]["enabled"], "x5 needs 5 wood and 5 fiber")
	assert_eq(buttons[1]["reason"], "Missing ingredients")
	assert_eq(torch["reason"], "x5: missing ingredients", "only x5 fails")
	var bandage: Dictionary = CraftingModel.details(_state, 1, &"bandage")
	assert_eq(bandage["reason"], "Missing ingredients", "x1 fails: its reason")
	var sword: Dictionary = CraftingModel.details(_state, 1, &"wooden_sword")
	assert_eq(sword["station_text"], "Station: Workbench")
	assert_false(sword["station_in_range"])
	assert_eq(sword["reason"], "Needs workbench")
	assert_eq(sword["category"], "Weapon")
	_state.world.structures[NEAR_TILE] = WorldState.make_structure_entry(&"workbench")
	sword = CraftingModel.details(_state, 1, &"wooden_sword")
	assert_true(sword["station_in_range"])
	assert_eq(sword["reason"], "x5: missing ingredients")
	assert_true(CraftingModel.details(_state, 1, &"no_such_recipe").is_empty())


func test_full_inventory_reason() -> void:
	for i: int in Inventory.SIZE:
		if _player.inventory.get_slot(i) == null:
			_player.inventory.set_slot(i, ItemStack.new(&"stone", 99))
	_player.inventory.set_slot(1, ItemStack.new(&"fiber", 99))
	var bandage: Dictionary = CraftingModel.details(_state, 1, &"bandage")
	assert_eq(bandage["reason"], "Inventory full", "no room for the bandage")


func test_station_titles_and_reason_text() -> void:
	assert_eq(CraftingModel.station_title(&"hand"), "Hand")
	assert_eq(CraftingModel.station_title(&"campfire"), "Campfire")
	assert_eq(CraftingModel.station_text(&"furnace"), "Station: Furnace")
	assert_eq(CraftingModel.reason_text("needs workbench"), "Needs workbench")
	assert_eq(CraftingModel.reason_text(""), "")
