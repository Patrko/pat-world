extends TestCase
## Everything the recipes need can be found in the world: from the nodes the player's tools
## can break, enemies, animals, crops, chests, fishing and what can be made from them. Of the
## shops only the farmer's seeds count.


func test_every_recipe_can_be_made() -> void:
	var got: Dictionary[StringName, bool] = {}
	# Dug at the beach; the farmer's seeds (gift and shop).
	got[DigSandCommand.SAND_ITEM] = true
	got[&"pumpkin_seeds"] = true
	for enemy_id: StringName in ContentDB.enemy_ids():
		_add_drops(ContentDB.enemy(enemy_id).loot, got)
	for animal_id: StringName in ContentDB.animal_ids():
		_add_drops(ContentDB.animal(animal_id).loot, got)
		got[ContentDB.animal(animal_id).product] = true
	for file: String in DirAccess.get_files_at("res://data/loot"):
		# The reward of a blood moon is extra: star shards come out of the meteor rocks.
		if file.begins_with("moon_chest"):
			continue
		var table: LootTableDef = load("res://data/loot/" + file.trim_suffix(".remap"))
		_add_drops(table.always, got)
		_add_drops(table.entries, got)
	var before: int = -1
	while got.size() != before:
		before = got.size()
		for node_id: StringName in ContentDB.node_ids():
			var node: NodeDef = ContentDB.node(node_id)
			if node.min_tier <= _best_tier(node.tool_kind, got):
				_add_drops(node.drops, got)
				_add_drops(node.stump_drops, got)
		for crop_id: StringName in ContentDB.crop_ids():
			if got.has(ContentDB.crop(crop_id).seed_item):
				_add_drops(ContentDB.crop(crop_id).harvest, got)
		for recipe_id: StringName in ContentDB.recipe_ids():
			var recipe: RecipeDef = ContentDB.recipe(recipe_id)
			if (recipe.station == RecipeDef.STATION_HAND or _has_station(recipe.station, got)) \
					and recipe.inputs.keys().all(func(id: StringName) -> bool: return got.has(id)):
				got[recipe.output] = true
		for structure_id: StringName in ContentDB.structure_ids():
			if got.has(ContentDB.structure(structure_id).item_id):
				got[ContentDB.structure(structure_id).work_item] = true
	var missing: Array[String] = []
	for recipe_id: StringName in ContentDB.recipe_ids():
		var recipe: RecipeDef = ContentDB.recipe(recipe_id)
		if not got.has(recipe.output):
			missing.append("%s needs %s" % [recipe_id,
					recipe.inputs.keys().filter(func(id: StringName) -> bool: return not got.has(id))])
	assert_eq(missing, [] as Array[String])
	assert_true(got.has(&"star_shard"), "from a meteor rock, with a pickaxe that can be made")


func _add_drops(drops: Array[Dictionary], got: Dictionary[StringName, bool]) -> void:
	for drop: Dictionary in drops:
		got[SerialUtil.to_string_name(drop.get("item_id"))] = true


func _best_tier(kind: StringName, got: Dictionary[StringName, bool]) -> int:
	var best: int = 0
	for item_id: StringName in got:
		var def: ItemDef = ContentDB.item(item_id)
		if def != null and def.tool_kind == kind:
			best = maxi(best, def.tool_tier)
	return best


func _has_station(station: StringName, got: Dictionary[StringName, bool]) -> bool:
	for structure_id: StringName in ContentDB.structure_ids():
		var def: StructureDef = ContentDB.structure(structure_id)
		if def.station == station and got.has(def.item_id):
			return true
	return false
