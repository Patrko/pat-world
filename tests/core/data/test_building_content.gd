extends TestCase
## The building content of SPEC 11.5: every structure, its item and recipe, categories and
## materials, and the values StructureDef.validate() refuses.

## Category -> the structures in it.
const PIECES: Dictionary = {
	&"walls": [&"wall", &"fence", &"stone_wall", &"brick_wall", &"iron_wall", &"window_wall", &"brick_window", &"hedge",
			&"thatch_roof", &"tile_roof"],
	&"floors": [&"floor", &"stone_floor", &"brick_floor", &"gravel_path", &"carpet_red", &"carpet_blue", &"checker_floor"],
	&"doors": [&"door", &"stone_door", &"iron_door", &"fence_gate"],
	&"furniture": [&"workbench", &"furnace", &"cauldron", &"chest", &"barrel", &"big_chest", &"bed", &"table", &"chair",
			&"bookshelf", &"flower_pot", &"painting", &"banner_red", &"banner_blue", &"armor_stand", &"trophy_troll",
			&"trophy_yeti", &"trophy_dragon", &"teleporter"],
	&"farm": [&"scarecrow", &"sprinkler", &"beehive", &"well", &"feeding_trough"],
	&"defence": [&"spike_trap", &"ballista", &"alarm_bell", &"cannon"],
	&"light": [&"campfire", &"torch", &"lantern", &"wall_torch", &"street_lamp", &"brazier", &"star_lamp"],
}
const HP: Dictionary = {&"wood": 60, &"stone": 160, &"brick": 260, &"iron": 500}
const REPAIRED_WITH: Dictionary = {&"wood": &"wood", &"stone": &"stone", &"brick": &"brick", &"iron": &"iron_bar"}
const NOT_BUILT: Array[StringName] = [&"dragon_egg", &"moon_chest"]


func test_every_piece_is_there() -> void:
	var seen: int = 0
	assert_eq(BuildMenu.categories(), PIECES.keys())
	for category: StringName in PIECES:
		var ids: Array = []
		for def: StructureDef in BuildMenu.pieces(category):
			ids.append(def.id)
			seen += 1
			assert_eq(def.item_id, def.id)
			assert_eq(ContentDB.item(def.id).placeable, def.id)
			assert_eq(def.max_hp, HP[def.material], "%s health" % def.id)
			assert_eq(def.repair_item, REPAIRED_WITH[def.material], "%s repair" % def.id)
		var expected: Array = PIECES[category].duplicate()
		ids.sort()
		expected.sort()
		assert_eq(ids, expected, category)
	# The dragon egg and the moon chest are found, not built: in no tab and without a recipe.
	assert_eq(seen, ContentDB.structure_ids().size() - NOT_BUILT.size(), "every structure is in a tab")


func test_the_menu_is_in_a_fixed_order() -> void:
	var walls: Array[StructureDef] = BuildMenu.pieces(&"walls")
	assert_eq([walls[0].id, walls[1].id], [&"wall", &"fence"], "the first pieces first")
	for category: StringName in BuildMenu.categories():
		var last: int = -1
		for def: StructureDef in BuildMenu.pieces(category):
			assert_true(def.sort_order > last, "%s has its own place" % def.id)
			last = def.sort_order
	assert_eq(BuildMenu.pieces(&"").size(), 0)


func test_every_piece_can_be_made() -> void:
	for id: StringName in ContentDB.structure_ids():
		if NOT_BUILT.has(id):
			continue
		var recipe: RecipeDef = ContentDB.recipe(id)
		if assert_not_null(recipe, "%s recipe" % id):
			assert_eq(recipe.output, id)
			assert_true(recipe.station in [&"hand", &"workbench"], id)


func test_materials() -> void:
	assert_eq([ContentDB.recipe(&"brick").station, ContentDB.recipe(&"brick").inputs], [&"furnace", {&"clay": 2}])
	assert_eq([ContentDB.recipe(&"glass").station, ContentDB.recipe(&"glass").inputs], [&"furnace", {&"sand": 2}])
	assert_eq([ContentDB.recipe(&"nails").output_count, ContentDB.recipe(&"nails").inputs], [8, {&"iron_bar": 1}])
	assert_eq([ContentDB.recipe(&"star_bar").station, ContentDB.recipe(&"star_bar").inputs],
			[&"furnace", {&"star_shard": 3, &"iron_bar": 1}])


func test_containers_and_connections() -> void:
	var slots: Dictionary = {}
	var walls: Array = []
	for id: StringName in ContentDB.structure_ids():
		var def: StructureDef = ContentDB.structure(id)
		if def.container_slots > 0:
			slots[id] = def.container_slots
		if def.is_wall():
			walls.append(id)
	assert_eq(slots, {&"armor_stand": 3, &"ballista": 4, &"barrel": 12, &"big_chest": 32, &"cannon": 4, &"chest": 16,
			&"feeding_trough": 4, &"moon_chest": 12})
	assert_eq(walls, [&"brick_wall", &"brick_window", &"door", &"iron_door", &"iron_wall", &"stone_door", &"stone_wall",
			&"wall", &"window_wall"])
	assert_eq(ContentDB.structure(&"fence_gate").connect_group, &"fence")
	assert_eq(ContentDB.structure(&"cauldron").station, RecipeDef.STATION_CAULDRON)


func test_bad_values_are_refused() -> void:
	var def: StructureDef = StructureDef.new()
	def.id = &"s"
	def.item_id = &"wall"
	def.category = &"toys"
	def.material = &"cheese"
	def.max_hp = 0
	def.work = &"sing"
	def.work_ticks = -1
	assert_eq(def.validate().size(), 5, "; ".join(def.validate()))
	var turret: StructureDef = _working(StructureDef.WORK_TURRET)
	assert_eq(turret.validate().size(), 1, "a turret without ammunition")
	assert_eq(_working(StructureDef.WORK_TROUGH).validate().size(), 1, "a trough without room")
	assert_eq(_working(StructureDef.WORK_HIVE).validate().size(), 1, "a hive that makes nothing")
	assert_eq(_working(StructureDef.WORK_TELEPORTER).validate().size(), 1, "a teleporter nobody can use")
	var roof: StructureDef = _working(&"")
	roof.layer = StructureDef.LAYER_ROOF
	assert_eq(roof.validate().size(), 0)
	roof.blocks = true
	assert_eq(roof.validate().size(), 1, "a roof does not block")


func _working(work: StringName) -> StructureDef:
	var def: StructureDef = StructureDef.new()
	def.id = &"s"
	def.item_id = &"wall"
	def.work = work
	return def
