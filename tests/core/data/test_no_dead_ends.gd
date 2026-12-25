extends TestCase
## Everything in the content can be reached from an empty bag: what can be picked up, hunted,
## grown, fished, made, bought or earned is followed until nothing new comes. Then no item,
## recipe, building, quest or job may be left over.

## Only thrown by enemies, never in a bag.
const NEVER_OWNED: Array[StringName] = [&"ice_boulder", &"imp_fire"]

var _items: Dictionary[StringName, bool] = {}
var _recipes: Dictionary[StringName, bool] = {}
var _changed: bool = false
var _peaceful: bool = false


func before_each() -> void:
	_peaceful = false


func test_everything_can_be_reached() -> void:
	_follow(true)
	_check_all()


## Only the lair bosses are there, and no blood moon; the trader sells what others drop.
func test_everything_can_be_reached_in_a_peaceful_world() -> void:
	_peaceful = true
	_follow(true)
	_check_all()


func _check_all() -> void:
	for id: StringName in ContentDB.item_ids():
		if not _has(id) and not NEVER_OWNED.has(id) and not (_peaceful and id == BloodMoon.CHEST):
			fail("no way to get %s" % id)
	for id: StringName in ContentDB.recipe_ids():
		if not _recipes.has(id):
			fail("recipe %s can never be made" % id)
	for id: StringName in ContentDB.structure_ids():
		var def: StructureDef = ContentDB.structure(id)
		if not def.item_id.is_empty() and not (_peaceful and id == BloodMoon.CHEST):
			assert_true(_has(def.item_id), "building %s" % id)
	for id: StringName in ContentDB.quest_ids():
		for objective: Dictionary in ContentDB.quest(id).objectives:
			_check_objective("quest %s" % id, objective)
	for id: StringName in ContentDB.job_ids():
		_check_objective("job %s" % id, ContentDB.job(id).objective)


## Nobody has to find a shop for the way up to the last weapon: people are rare.
func test_the_best_gear_needs_no_shop() -> void:
	_follow(false)
	for id: StringName in [&"iron_pickaxe", &"frost_sword", &"obsidian_sword", &"dragon_sword", &"star_sword",
			&"star_pickaxe", &"lightning_staff", &"teleporter", &"cannon", &"saddle", &"cooling_charm"]:
		assert_true(_has(id), String(id))


## What is put down can be picked up again as the same item.
func test_every_building_gives_itself_back() -> void:
	for id: StringName in ContentDB.structure_ids():
		var def: StructureDef = ContentDB.structure(id)
		if def.category.is_empty():
			continue
		var item: ItemDef = ContentDB.item(def.item_id)
		assert_true(item != null and item.placeable == id, "%s is the item of building %s" % [def.item_id, id])


# --- Following the sources --------------------------------------------------------------


func _follow(with_people: bool) -> void:
	_items = {}
	_recipes = {}
	_changed = true
	while _changed:
		_changed = false
		_from_the_land()
		_from_animals()
		_from_recipes()
		if with_people:
			_from_people()


func _from_the_land() -> void:
	for id: StringName in ContentDB.node_ids():
		var def: NodeDef = ContentDB.node(id)
		if def.min_tier <= _tier(def.tool_kind):
			_get_drops(def.drops)
			if _tier(&"axe") > 0:
				_get_drops(def.stump_drops)
	for id: StringName in ContentDB.enemy_ids():
		if not _peaceful or ContentDB.enemy(id).lair_boss:
			_get_drops(ContentDB.enemy(id).loot)
	for id: StringName in ContentDB.crop_ids():
		var crop: CropDef = ContentDB.crop(id)
		if _has(crop.seed_item) and _has(&"hoe"):
			_get_drops(crop.harvest)
	if _has(&"fishing_rod"):
		_get_table(&"fishing")
	if _has(&"treasure_map"):
		_get_table(&"treasure")
	if not _peaceful:
		_get_table(&"moon_chest")
		_obtain(BloodMoon.CHEST)
	if _has(&"watering_can"):
		_obtain(&"watering_can_full")
	if _tier(&"pickaxe") > 0 or _has(&"hoe"):
		_obtain(DigSandCommand.SAND_ITEM)
	for id: StringName in ContentDB.structure_ids():
		var def: StructureDef = ContentDB.structure(id)
		if def.work == StructureDef.WORK_HIVE and _has(def.item_id):
			_obtain(def.work_item)


func _from_animals() -> void:
	for id: StringName in ContentDB.animal_ids():
		var def: AnimalDef = ContentDB.animal(id)
		if def.spawn_weight <= 0.0:
			continue
		_get_drops(def.loot)
		if not def.product.is_empty() and _has(def.food) and (def.product_tool.is_empty() or _has(def.product_tool)):
			_obtain(def.product)


func _from_recipes() -> void:
	for id: StringName in ContentDB.recipe_ids():
		var def: RecipeDef = ContentDB.recipe(id)
		if not def.unlocked and not _recipes.has(id) and not _taught.has(id):
			continue
		if not def.inputs.keys().all(_has) or not _has_station(def.station):
			continue
		if not _recipes.has(id):
			_recipes[id] = true
			_changed = true
		_obtain(def.output)


var _taught: Dictionary[StringName, bool] = {}


func _from_people() -> void:
	for id: StringName in ContentDB.shop_ids():
		for entry: Dictionary in ContentDB.shop(id).entries:
			if ShopDef.buy_price(entry) > 0:
				_obtain(SerialUtil.to_string_name(entry.get("item")))
	for id: StringName in ContentDB.quest_ids():
		var quest: QuestDef = ContentDB.quest(id)
		quest.reward_items.keys().map(_obtain)
		quest.reward_recipes.map(_teach)
	for id: StringName in ContentDB.job_ids():
		ContentDB.job(id).reward_items.keys().map(_obtain)
	for id: StringName in ContentDB.npc_ids():
		for present: Dictionary in ContentDB.npc(id).presents:
			(present.get("items", {}) as Dictionary).keys().map(_obtain)
			(present.get("recipes", []) as Array).map(_teach)


func _teach(id: StringName) -> void:
	if not _taught.has(id):
		_taught[id] = true
		_changed = true


func _obtain(id: StringName) -> void:
	if not _items.has(id):
		_items[id] = true
		_changed = true


func _get_drops(drops: Array[Dictionary]) -> void:
	for drop: Dictionary in drops:
		_obtain(SerialUtil.to_string_name(drop.get("item_id")))


func _get_table(id: StringName) -> void:
	var table: LootTableDef = ContentDB.loot_table(id)
	_get_drops(table.always)
	_get_drops(table.entries)


func _has(id: StringName) -> bool:
	return _items.has(id)


## The best tool of `kind` so far (bare hands: no kind needed).
func _tier(kind: StringName) -> int:
	if kind.is_empty():
		return ItemDef.MAX_TIER
	var best: int = 0
	for id: StringName in _items:
		var def: ItemDef = ContentDB.item(id)
		if def.tool_kind == kind:
			best = maxi(best, def.tool_tier)
	return best


func _has_station(station: StringName) -> bool:
	if station == RecipeDef.STATION_HAND:
		return true
	for id: StringName in ContentDB.structure_ids():
		var def: StructureDef = ContentDB.structure(id)
		if def.station == station and _has(def.item_id):
			return true
	return false


func _check_objective(what: String, objective: Dictionary) -> void:
	var target: StringName = QuestDef.objective_target(objective)
	match QuestDef.objective_type(objective):
		QuestDef.OBJ_KILL:
			var enemy: EnemyDef = ContentDB.enemy(target)
			assert_true(enemy != null and (not enemy.spawn_weights.is_empty() or not enemy.lair.is_empty()),
					"%s: %s is somewhere" % [what, target])
		QuestDef.OBJ_BUILD:
			assert_true(_has(ContentDB.structure(target).item_id), "%s: build %s" % [what, target])
		QuestDef.OBJ_REACH:
			pass
		QuestDef.OBJ_TAME:
			assert_true(ContentDB.animal(target).spawn_weight > 0.0 and _has(ContentDB.animal(target).food),
					"%s: tame %s" % [what, target])
		_:
			assert_true(_has(target), "%s: %s" % [what, target])
