extends TestCase
## Animals, buffs and loot tables as data (ContentDB.load_wildlife) and what their checks
## find.


func test_everything_of_the_design_is_there() -> void:
	assert_eq(ContentDB.animal_ids(), [&"baby_dragon", &"chicken", &"cow", &"deer", &"horse", &"penguin", &"pig",
			&"rabbit", &"sheep", &"wolf"])
	assert_eq(ContentDB.buff_ids(), [&"fire_proof", &"giant", &"invisible", &"luck", &"regen", &"speed", &"strength"])
	assert_not_null(ContentDB.loot_table(&"fishing"))
	assert_not_null(ContentDB.loot_table(&"treasure"))
	var foods: Dictionary[StringName, StringName] = {&"chicken": &"wheat_seeds", &"pig": &"carrot", &"cow": &"wheat",
			&"sheep": &"wheat", &"penguin": &"raw_fish", &"horse": &"carrot", &"wolf": &"bone", &"rabbit": &"", &"deer": &""}
	for id: StringName in foods:
		assert_eq(ContentDB.animal(id).food, foods[id], id)
	assert_eq(ContentDB.recipe(&"cake").inputs, {&"wheat": 3, &"egg": 1, &"milk": 1, &"berries": 2})
	assert_eq(ContentDB.recipe(&"omelette").inputs, {&"egg": 2, &"truffle": 1})
	assert_true(ContentDB.recipe(&"bed_wool").output == &"bed")
	for id: StringName in ContentDB.animal_ids():
		var def: AnimalDef = ContentDB.animal(id)
		assert_true(Enemies.box_for_radius(def.body_radius_px).x <= 16.0, "%s fits through a door" % id)


func test_broken_animals_are_found() -> void:
	var def: AnimalDef = AnimalDef.new()
	def.id = &"x"
	def.display_name = "X"
	def.sprite = &"x"
	assert_eq(def.validate().size(), 0, "\n".join(def.validate()))
	def.spawn_weight = 1.0
	def.hp = 0
	def.group_max = 0
	def.food = &"wheat"
	def.tame_chances = [1.5]
	def.product = &"egg"
	def.fight_power = 3
	def.speed = NAN
	def.loot = [{"item_id": &"egg", "min": 2, "max": 1}]
	assert_eq(def.validate().size(), 8, "\n".join(def.validate()))


func test_broken_buffs_and_loot_are_found() -> void:
	var buff: BuffDef = BuffDef.new()
	buff.id = &"x"
	buff.display_name = "X"
	buff.icon = &"x"
	assert_eq(buff.validate().size(), 0)
	buff.speed_factor = 5.0
	buff.crit_chance = -1.0
	assert_eq(buff.validate().size(), 2)
	var table: LootTableDef = LootTableDef.new()
	table.id = &"x"
	assert_eq(table.validate().size(), 1, "nothing in it")
	table.entries = [{"item_id": &"egg", "min": 1, "max": 1, "weight": 2.0}]
	assert_eq(table.validate().size(), 0)
	table.entries = [{"item_id": &"egg", "min": 1, "max": 1}, {"item_id": &"egg", "min": 1, "max": 1, "weight": 1.0,
			"chance": 0.5}]
	assert_eq(table.validate().size(), 2)


func test_unknown_names_are_found() -> void:
	var db: ContentDB = ContentDB.new()
	db.load_wildlife(ContentDB.ANIMALS_DIR, ContentDB.BUFFS_DIR, ContentDB.LOOT_DIR)
	var all: String = "\n".join(db.errors)
	assert_true(all.contains("cow.tres: product_tool: unknown item \"bucket\""), all)
	assert_true(all.contains("wolf.tres: tamed_from_enemy: unknown enemy \"wolf\""), all)
	assert_true(all.contains("fishing.tres: loot 0: unknown item"), all)
