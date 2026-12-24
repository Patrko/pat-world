extends TestCase
## Story content (task 18): NPCs, dialogue, quests and shops in data/ load and validate,
## broken fixtures are rejected, and every quest can be played through its giver's
## dialogue.

const FIXTURES: String = "res://tests/fixtures/content/bad_story"
const HERMIT_CHAIN: Array[StringName] = [&"hermit_firewood", &"hermit_slimes", &"hermit_shelter",
	&"hermit_wolves", &"hermit_lair", &"hermit_troll"]
const RANGER_CHAIN: Array[StringName] = [&"ranger_snowberries", &"ranger_wolves", &"ranger_lanterns",
	&"ranger_cave", &"ranger_yeti"]
const SIDE_QUESTS: Array[StringName] = [&"smith_ore", &"smith_skeletons", &"farmer_harvest", &"farmer_goblins",
	&"farmer_pumpkins"]
const ALCHEMIST_CHAIN: Array[StringName] = [&"alchemist_sulfur", &"alchemist_imps", &"alchemist_nest",
	&"alchemist_dragon"]
const FISHER_CHAIN: Array[StringName] = [&"fisher_first_catch", &"fisher_stew", &"fisher_grumpy", &"fisher_golden"]


func _full_db() -> ContentDB:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR, ContentDB.RECIPES_DIR,
			ContentDB.CROPS_DIR, ContentDB.STRUCTURES_DIR, ContentDB.ENEMIES_DIR, ContentDB.SKILLS_DIR)
	db.load_story(ContentDB.NPCS_DIR, ContentDB.DIALOGUE_DIR, ContentDB.QUESTS_DIR, ContentDB.SHOPS_DIR)
	return db


func _has_error(db: ContentDB, needle: String) -> bool:
	for e: String in db.errors:
		if e.contains(needle):
			return true
	return false


func test_story_data_loads_without_errors() -> void:
	var db: ContentDB = _full_db()
	assert_eq(db.errors.size(), 0, "errors: %s" % "; ".join(db.errors))
	assert_eq(ContentDB.npc_ids(), [&"alchemist", &"farmer", &"fisher", &"hermit", &"ranger", &"smith", &"trader"] as Array[StringName])
	assert_eq(ContentDB.dialogue_ids(), [&"alchemist", &"farmer", &"fisher", &"hermit", &"ranger", &"smith", &"trader"] as Array[StringName])
	assert_eq(ContentDB.shop_ids(), [&"alchemist", &"farmer", &"fisher", &"smith", &"trader"] as Array[StringName])
	assert_eq(ContentDB.quest_ids().size(), 24, "6 hermit quests + 5 ranger + 2 smith + 3 farmer + 4 alchemist + 4 fisher")
	assert_null(ContentDB.npc(&"nobody"))
	assert_null(ContentDB.quest(&"nothing"))


func test_npcs() -> void:
	for npc_id: StringName in [&"hermit", &"smith", &"farmer", &"ranger", &"alchemist", &"fisher"]:
		var def: NpcDef = ContentDB.npc(npc_id)
		assert_eq(def.home_dwelling, npc_id, "%s lives in its dwelling" % npc_id)
		assert_false(def.is_visitor())
		assert_eq(def.sheet, npc_id, "sheet chars/%s.png" % npc_id)
		assert_true(FileAccess.file_exists("res://assets/placeholder/chars/%s.png" % ArtStandIns.sheet(def.sheet)),
				"%s sheet (or its stand-in) exists" % npc_id)
	assert_true(ContentDB.npc(&"trader").is_visitor(), "the trader has no home")
	for npc_id: StringName in [&"hermit", &"ranger"]:
		assert_true(ContentDB.npc(npc_id).shop.is_empty(), "the %s does not trade" % npc_id)
	for npc_id: StringName in [&"smith", &"farmer", &"trader", &"alchemist", &"fisher"]:
		assert_eq(ContentDB.npc(npc_id).shop, npc_id, "%s trades" % npc_id)


## Asserts that `giver` gives every quest of `chain`, each after the one before it.
func _assert_chain(giver: StringName, chain: Array[StringName]) -> void:
	var expected: Array[StringName] = []
	for quest_id: StringName in chain:
		var def: QuestDef = ContentDB.quest(quest_id)
		assert_eq(def.giver, giver)
		assert_eq(def.prerequisites, expected, "%s follows %s" % [quest_id, expected])
		expected = [quest_id]


func test_ranger_chain() -> void:
	_assert_chain(&"ranger", RANGER_CHAIN)
	var objectives: Array = []
	for quest_id: StringName in RANGER_CHAIN:
		var o: Dictionary = ContentDB.quest(quest_id).objectives[0]
		objectives.append([QuestDef.objective_type(o), QuestDef.objective_target(o), QuestDef.objective_count(o)])
	assert_eq(objectives, [[QuestDef.OBJ_GATHER, &"snowberries", 8], [QuestDef.OBJ_KILL, &"frost_wolf", 4],
			[QuestDef.OBJ_BUILD, &"lantern", 2], [QuestDef.OBJ_REACH, &"ice_cave", 1], [QuestDef.OBJ_KILL, &"yeti", 1]])
	# What the rewards are for: four pelts and the leather make fur armor, the iron bars the
	# lanterns, the frost bars a frost sword.
	var leather: int = ContentDB.quest(&"ranger_wolves").reward_items[&"leather"]
	assert_eq([4, leather], [ContentDB.recipe(&"fur_armor").inputs[&"frost_pelt"],
			ContentDB.recipe(&"fur_armor").inputs[&"leather"]], "fur armor after the wolves")
	assert_eq(ContentDB.quest(&"ranger_wolves").reward_items[&"iron_bar"],
			2 * ContentDB.recipe(&"lantern").inputs[&"iron_bar"], "iron for both lanterns")
	assert_eq(ContentDB.quest(&"ranger_cave").reward_items[&"frost_bar"],
			ContentDB.recipe(&"frost_sword").inputs[&"frost_bar"], "bars for the sword")


func test_alchemist_and_fisher_chains() -> void:
	_assert_chain(&"alchemist", ALCHEMIST_CHAIN)
	_assert_chain(&"fisher", FISHER_CHAIN)
	var ends: Array = []
	for quest_id: StringName in [ALCHEMIST_CHAIN.back(), FISHER_CHAIN.back()]:
		var o: Dictionary = ContentDB.quest(quest_id).objectives[0]
		ends.append([QuestDef.objective_type(o), QuestDef.objective_target(o)])
	assert_eq(ends, [[QuestDef.OBJ_KILL, &"dragon"], [QuestDef.OBJ_CATCH, &"golden_fish"]])


func test_hermit_chain_and_side_quests() -> void:
	_assert_chain(&"hermit", HERMIT_CHAIN)
	var types: Dictionary = {}
	var last: QuestDef = ContentDB.quest(HERMIT_CHAIN.back())
	assert_eq([QuestDef.objective_type(last.objectives[0]), QuestDef.objective_target(last.objectives[0])],
			[QuestDef.OBJ_KILL, &"forest_troll"], "the chain ends with the troll")
	var first: QuestDef = ContentDB.quest(HERMIT_CHAIN[0])
	var offer: String = DialogueDef.text_of(ContentDB.dialogue(&"hermit").node(first.offer_node))
	assert_true(offer.contains("{smith_dir}") and offer.contains("{farmer_dir}"), "the first offer hints at the others")
	var wanted: Dictionary[StringName, int] = {&"smith": 2, &"farmer": 3}
	for giver: StringName in wanted:
		var count: int = 0
		for quest_id: StringName in SIDE_QUESTS:
			if ContentDB.quest(quest_id).giver == giver:
				count += 1
		assert_eq(count, wanted[giver], "%s has %d side quests" % [giver, wanted[giver]])
	for quest_id: StringName in ContentDB.quest_ids():
		var def: QuestDef = ContentDB.quest(quest_id)
		for o: Dictionary in def.objectives:
			types[QuestDef.objective_type(o)] = true
		assert_true(def.reward_xp > 0, "%s gives XP" % quest_id)
	for job_id: StringName in ContentDB.job_ids():
		types[QuestDef.objective_type(ContentDB.job(job_id).objective)] = true
	assert_eq(types.size(), QuestDef.OBJECTIVE_TYPES.size(), "every objective type is used by a quest or a job")
	var unlocked: Array[StringName] = []
	for quest_id: StringName in ContentDB.quest_ids():
		unlocked.append_array(ContentDB.quest(quest_id).reward_recipes)
	for npc_id: StringName in ContentDB.npc_ids():
		for present: Dictionary in ContentDB.npc(npc_id).presents:
			unlocked.append_array(NpcDef.present_recipes(present))
	for recipe_id: StringName in ContentDB.recipe_ids():
		if not ContentDB.recipe(recipe_id).unlocked:
			assert_true(unlocked.has(recipe_id), "locked %s is unlocked by some quest or present" % recipe_id)


## Frozen North loot shop `shop_id` buys -> coins; fails when it sells any of it.
func _sell_prices(shop_id: StringName) -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in ContentDB.shop(shop_id).entries:
		if [&"frost_crystal", &"yeti_horn", &"frost_pelt", &"ice_gel"].has(ShopDef.entry_item(entry)):
			out[ShopDef.entry_item(entry)] = ShopDef.sell_price(entry)
			var for_sale: bool = ShopDef.entry_item(entry) == &"ice_gel"
			assert_eq(ShopDef.buy_price(entry) > 0, for_sale, "%s: %s" % [shop_id, ShopDef.entry_item(entry)])
	return out


func test_shops() -> void:
	for shop_id: StringName in ContentDB.shop_ids():
		var shop: ShopDef = ContentDB.shop(shop_id)
		assert_eq(shop.currency, &"coin")
		for entry: Dictionary in shop.entries:
			assert_true(ShopDef.sell_price(entry) <= ShopDef.buy_price(entry) or ShopDef.buy_price(entry) == 0,
					"%s: no profit loop on %s" % [shop_id, ShopDef.entry_item(entry)])
	# The north's loot: ore and trophies to the Smith, everything to the Trader, who pays more
	# and sells only the gel (peaceful worlds have no ice slimes).
	assert_eq(_sell_prices(&"smith"), {&"frost_crystal": 6, &"yeti_horn": 45})
	assert_eq(_sell_prices(&"trader"), {&"frost_crystal": 8, &"yeti_horn": 60, &"frost_pelt": 9, &"ice_gel": 4})
	var coin: ItemDef = ContentDB.item(&"coin")
	assert_eq([coin.category, coin.max_stack, coin.icon], [&"misc", 999, &"coin"])


func test_rejects_broken_story_content() -> void:
	var db: ContentDB = ContentDB.load_from(ContentDB.ITEMS_DIR, ContentDB.NODES_DIR, ContentDB.RECIPES_DIR,
			ContentDB.CROPS_DIR, ContentDB.STRUCTURES_DIR, ContentDB.ENEMIES_DIR, ContentDB.SKILLS_DIR)
	db.load_story(FIXTURES.path_join("npcs"), FIXTURES.path_join("dialogue"), FIXTURES.path_join("quests"),
			FIXTURES.path_join("shops"))
	var expected: Array[String] = [
		# NpcDef
		"bad_npc.tres: unknown home_dwelling \"castle\"",
		"bad_npc.tres: wander_radius_tiles 20",
		"bad_npc.tres: dialogue: unknown dialogue \"no_such_dialogue\"",
		"bad_npc.tres: shop: unknown shop \"no_such_shop\"",
		"second_hermit.tres: home_dwelling \"hermit\" already taken",
		# DialogueDef
		"bad_talk.tres: start node \"nowhere\" not found",
		"bad_talk.tres: node 1: duplicate id \"hi\"",
		"next node \"missing_node\" not found",
		"unknown condition type \"weather\"",
		"quest condition state \"half_done\" unknown",
		"choice 0: place condition: unknown place \"moon\"",
		"choice 0: place needs \"place\"",
		"node \"hi\" variant 0: text is empty",
		"node \"hi\" variant 1: no conditions",
		"bad_talk.tres: \"slime\" is not a lair boss",
		"unknown action type \"teleport\"",
		"bad_talk.tres: unknown npc \"ghost\"",
		"bad_talk.tres: unknown item \"no_such_item\"",
		"bad_talk.tres: unknown quest \"no_such_quest\"",
		"start_quest \"good_quest\" is not given by this dialogue's npc",
		# QuestDef
		"bad_quest.tres: giver: unknown npc \"nobody\"",
		"bad_quest.tres: prerequisite: unknown quest \"no_such_quest\"",
		"bad_quest.tres: objective 0: unknown target \"unicorn\"",
		"bad_quest.tres: objective 1: unknown type \"dance\"",
		"bad_quest.tres: objective 2: unknown reach place \"moon\"",
		"bad_quest.tres: objective 3: count < 1",
		"bad_quest.tres: reward_xp -5 < 0",
		"bad_quest.tres: reward: unknown item \"golden_apple\"",
		"bad_quest.tres: reward: unknown recipe \"no_such_recipe\"",
		"bad_quest.tres: progress_node is empty",
		"cycle_a.tres: prerequisites form a cycle",
		"cycle_b.tres: prerequisites form a cycle",
		# ShopDef
		"bad_shop.tres: currency: unknown item \"gold_bar\"",
		"bad_shop.tres: entry 0: unknown item \"no_such_item\"",
		"bad_shop.tres: entry 1: neither bought nor sold",
		"bad_shop.tres: entry 2: negative price",
		"bad_shop.tres: entry 3: sells back for more than it costs",
		"bad_shop.tres: unknown field \"price_list\"",
	]
	for needle: String in expected:
		assert_true(_has_error(db, needle), "reports: %s" % needle)
	for e: String in db.errors:
		assert_false(e.contains("good_npc.tres") or e.contains("good_talk.tres") or e.contains("good_quest.tres")
				or e.contains("good_shop.tres"), "good fixtures stay clean: %s" % e)
	assert_true(db.npcs.has(&"good_npc") and db.quests.has(&"good_quest") and db.shops.has(&"good_shop"))


## The greet choice of `giver` that asks for `quest_id` in quest state `wanted`.
static func _greet_choice(giver: StringName, quest_id: StringName, wanted: StringName) -> String:
	var dialogue: DialogueDef = ContentDB.dialogue(ContentDB.npc(giver).dialogue)
	for choice: Dictionary in DialogueDef.choices_of(dialogue.node(dialogue.start)):
		for cond: Dictionary in DialogueDef.conditions_of(choice):
			if SerialUtil.to_string_name(cond.get("quest")) == quest_id \
					and SerialUtil.to_string_name(cond.get("state")) == wanted:
				return DialogueDef.choice_text(choice)
	return ""


## Meets every objective of `quest_id` for player 1 (events and items; the lair visit).
func _complete_objectives(f: NpcFixture, quest_id: StringName) -> void:
	var def: QuestDef = ContentDB.quest(quest_id)
	var events: Array[GameEvent] = []
	for o: Dictionary in def.objectives:
		var target: StringName = QuestDef.objective_target(o)
		var count: int = QuestDef.objective_count(o)
		match QuestDef.objective_type(o):
			QuestDef.OBJ_GATHER:
				events.append(GameEvent.new(&"items_gained", {"items": {target: count}, "source": "harvest"}, 1))
			QuestDef.OBJ_KILL:
				for i: int in count:
					events.append(GameEvent.new(&"enemy_killed", {"def_id": target, "killer": 1}, 1))
			QuestDef.OBJ_BUILD:
				for i: int in count:
					events.append(GameEvent.new(&"structure_placed", {"tile": Vector2i(1 + i, 1), "id": target}, 1))
			QuestDef.OBJ_DELIVER:
				f.player.inventory.add(target, count)
			QuestDef.OBJ_REACH:
				f.put_player(Quests.reach_rect(f.state, o).position + Vector2i(-1, 0))
			QuestDef.OBJ_CATCH:
				for i: int in count:
					events.append(GameEvent.new(&"fish_caught", {"item_id": target}, 1))
			QuestDef.OBJ_COOK:
				events.append(GameEvent.new(&"item_crafted", {"recipe_id": target, "times": count}, 1))
	QuestSystem.process(f.state, events)


func test_every_quest_plays_through_its_givers_dialogue() -> void:
	var f: NpcFixture = NpcFixture.new(1, true, true)
	f.freeze_npcs()
	var order: Array[StringName] = HERMIT_CHAIN.duplicate()
	order.append_array(RANGER_CHAIN)
	order.append_array(SIDE_QUESTS)
	order.append_array(ALCHEMIST_CHAIN)
	order.append_array(FISHER_CHAIN)
	assert_eq(order.size(), ContentDB.quest_ids().size(), "all of them")
	for quest_id: StringName in order:
		var def: QuestDef = ContentDB.quest(quest_id)
		f.talk(def.giver)
		var offer: String = _greet_choice(def.giver, quest_id, Quests.STATUS_AVAILABLE)
		if not assert_true(f.offered_texts().has(offer), "%s offered (%s)" % [quest_id, offer]):
			return
		f.choose(offer)
		assert_eq(f.player.dialogue_node, def.offer_node, "%s offer node" % quest_id)
		assert_eq(NpcFixture.rejection(f.choose("I'll do it.")), "", "%s accepted" % quest_id)
		assert_eq(Quests.status(f.player, quest_id), Quests.STATUS_ACTIVE, "%s active" % quest_id)
		f.talk(def.giver)
		f.choose(_greet_choice(def.giver, quest_id, Quests.STATUS_ACTIVE))
		assert_eq(f.player.dialogue_node, def.progress_node, "%s progress node" % quest_id)
		_complete_objectives(f, quest_id)
		f.talk(def.giver)
		f.step()
		var ready: String = _greet_choice(def.giver, quest_id, Quests.STATUS_READY)
		if not assert_true(f.offered_texts().has(ready), "%s ready (%s)" % [quest_id, ready]):
			return
		var events: Array[GameEvent] = f.choose(ready)
		assert_eq(NpcFixture.rejection(events), "", "%s turned in" % quest_id)
		assert_eq(f.player.dialogue_node, def.complete_node, "%s thanks node" % quest_id)
		assert_eq(Quests.status(f.player, quest_id), Quests.STATUS_DONE, "%s done" % quest_id)
	assert_eq(f.player.unlocked_recipes.keys().size(), 3, "every recipe a quest unlocks")
	assert_true(f.player.level >= 5, "the quests are worth a few levels (level %d)" % f.player.level)
