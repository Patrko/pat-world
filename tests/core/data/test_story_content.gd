extends TestCase
## Story content (task 18): NPCs, dialogue, quests and shops in data/ load and validate,
## broken fixtures are rejected, and every quest can be played through its giver's
## dialogue.

const FIXTURES: String = "res://tests/fixtures/content/bad_story"
const HERMIT_CHAIN: Array[StringName] = [&"hermit_firewood", &"hermit_slimes", &"hermit_shelter",
	&"hermit_wolves", &"hermit_lair", &"hermit_troll"]
const SIDE_QUESTS: Array[StringName] = [&"smith_ore", &"smith_skeletons", &"farmer_harvest", &"farmer_goblins"]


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
	assert_eq(ContentDB.npc_ids(), [&"farmer", &"hermit", &"smith", &"trader"] as Array[StringName])
	assert_eq(ContentDB.dialogue_ids(), [&"farmer", &"hermit", &"smith", &"trader"] as Array[StringName])
	assert_eq(ContentDB.shop_ids(), [&"farmer", &"smith", &"trader"] as Array[StringName])
	assert_eq(ContentDB.quest_ids().size(), 10, "6 hermit quests + 2 smith + 2 farmer")
	assert_null(ContentDB.npc(&"nobody"))
	assert_null(ContentDB.quest(&"nothing"))


func test_npcs() -> void:
	for npc_id: StringName in [&"hermit", &"smith", &"farmer"]:
		var def: NpcDef = ContentDB.npc(npc_id)
		assert_eq(def.home_dwelling, npc_id, "%s lives in its dwelling" % npc_id)
		assert_false(def.is_visitor())
		assert_eq(def.sheet, npc_id, "sheet chars/%s.png" % npc_id)
		assert_true(FileAccess.file_exists("res://assets/placeholder/chars/%s.png" % def.sheet), "%s sheet exists" % npc_id)
	assert_true(ContentDB.npc(&"trader").is_visitor(), "the trader has no home")
	assert_true(ContentDB.npc(&"hermit").shop.is_empty(), "the hermit does not trade")
	for npc_id: StringName in [&"smith", &"farmer", &"trader"]:
		assert_eq(ContentDB.npc(npc_id).shop, npc_id, "%s trades" % npc_id)


func test_hermit_chain_and_side_quests() -> void:
	var previous: StringName = &""
	var types: Dictionary = {}
	for quest_id: StringName in HERMIT_CHAIN:
		var def: QuestDef = ContentDB.quest(quest_id)
		assert_eq(def.giver, &"hermit")
		var expected: Array[StringName] = []
		if not previous.is_empty():
			expected.append(previous)
		assert_eq(def.prerequisites, expected, "%s follows %s" % [quest_id, previous])
		previous = quest_id
	var last: QuestDef = ContentDB.quest(HERMIT_CHAIN.back())
	assert_eq([QuestDef.objective_type(last.objectives[0]), QuestDef.objective_target(last.objectives[0])],
			[QuestDef.OBJ_KILL, &"forest_troll"], "the chain ends with the troll")
	var first: QuestDef = ContentDB.quest(HERMIT_CHAIN[0])
	var offer: String = DialogueDef.text_of(ContentDB.dialogue(&"hermit").node(first.offer_node))
	assert_true(offer.contains("{smith_dir}") and offer.contains("{farmer_dir}"), "the first offer hints at the others")
	for giver: StringName in [&"smith", &"farmer"]:
		var count: int = 0
		for quest_id: StringName in SIDE_QUESTS:
			if ContentDB.quest(quest_id).giver == giver:
				count += 1
		assert_eq(count, 2, "%s has 2 side quests" % giver)
	for quest_id: StringName in ContentDB.quest_ids():
		var def: QuestDef = ContentDB.quest(quest_id)
		for o: Dictionary in def.objectives:
			types[QuestDef.objective_type(o)] = true
		assert_true(def.reward_xp > 0, "%s gives XP" % quest_id)
	assert_eq(types.size(), QuestDef.OBJECTIVE_TYPES.size(), "every objective type is used")
	var unlocked: Array[StringName] = []
	for quest_id: StringName in ContentDB.quest_ids():
		unlocked.append_array(ContentDB.quest(quest_id).reward_recipes)
	for recipe_id: StringName in ContentDB.recipe_ids():
		if not ContentDB.recipe(recipe_id).unlocked:
			assert_true(unlocked.has(recipe_id), "locked %s is unlocked by some quest" % recipe_id)


func test_shops() -> void:
	for shop_id: StringName in ContentDB.shop_ids():
		var shop: ShopDef = ContentDB.shop(shop_id)
		assert_eq(shop.currency, &"coin")
		for entry: Dictionary in shop.entries:
			assert_true(ShopDef.sell_price(entry) <= ShopDef.buy_price(entry) or ShopDef.buy_price(entry) == 0,
					"%s: no profit loop on %s" % [shop_id, ShopDef.entry_item(entry)])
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
		"unknown action type \"teleport\"",
		"bad_talk.tres: unknown npc \"ghost\"",
		"bad_talk.tres: unknown item \"no_such_item\"",
		"bad_talk.tres: unknown quest \"no_such_quest\"",
		"start_quest \"good_quest\" is not given by this dialogue's npc",
		# QuestDef
		"bad_quest.tres: giver: unknown npc \"nobody\"",
		"bad_quest.tres: prerequisite: unknown quest \"no_such_quest\"",
		"bad_quest.tres: objective 0: unknown target \"dragon\"",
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
				events.append(GameEvent.new(&"structure_placed", {"tile": Vector2i(1, 1), "id": target}, 1))
			QuestDef.OBJ_DELIVER:
				f.player.inventory.add(target, count)
			QuestDef.OBJ_REACH:
				f.put_player(Quests.reach_rect(f.state, o).position + Vector2i(-1, 0))
	QuestSystem.process(f.state, events)


func test_every_quest_plays_through_its_givers_dialogue() -> void:
	var f: NpcFixture = NpcFixture.new()
	f.freeze_npcs()
	var order: Array[StringName] = HERMIT_CHAIN.duplicate()
	order.append_array(SIDE_QUESTS)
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
	assert_eq(f.player.unlocked_recipes.keys().size(), 3, "every locked recipe unlocked")
	assert_true(f.player.level >= 5, "the quests are worth a few levels (level %d)" % f.player.level)
