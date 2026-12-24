extends TestCase
## Dialogue (task 18): conditions, actions, the choice command and its rejections, and
## the direction text helper.

var f: NpcFixture


func before_each() -> void:
	f = NpcFixture.new()
	f.freeze_npcs()


func _met(cond: Dictionary) -> bool:
	return Dialogue.condition_met(f.state, f.player, cond)


func test_conditions() -> void:
	var p: PlayerState = f.player
	var quest: Dictionary = {"type": &"quest", "quest": &"hermit_slimes", "state": &"not_started"}
	assert_true(_met(quest), "not started")
	quest["state"] = &"available"
	assert_false(_met(quest), "prerequisite missing")
	p.quests.completed[&"hermit_firewood"] = true
	assert_true(_met(quest), "available once the prerequisite is done")
	Quests.start(f.state, 1, &"hermit_slimes")
	quest["state"] = &"active"
	assert_true(_met(quest), "active")
	quest["state"] = &"ready_to_turn_in"
	assert_false(_met(quest), "not ready yet")
	Quests.set_progress(p, &"hermit_slimes", 0, 5)
	assert_true(_met(quest), "ready")
	quest["state"] = &"active"
	assert_false(_met(quest), "ready is not active")
	Quests.turn_in(f.state, 1, &"hermit_slimes")
	quest["state"] = &"done"
	assert_true(_met(quest), "done")
	var has_item: Dictionary = {"type": &"has_item", "item": &"wood", "count": 3}
	p.inventory.add(&"wood", 2)
	assert_false(_met(has_item), "2 of 3")
	p.inventory.add(&"wood", 1)
	assert_true(_met(has_item), "3 of 3")
	assert_true(_met({"type": &"has_item", "item": &"wood"}), "count defaults to 1")
	var found: Dictionary = {"type": &"npc_found", "npc": &"smith"}
	assert_false(_met(found))
	p.found_npcs[&"smith"] = true
	assert_true(_met(found))
	var troll: Dictionary = {"type": &"boss_defeated", "boss": &"forest_troll"}
	assert_false(_met(troll))
	assert_true(_met({"type": &"boss_defeated", "boss": &"forest_troll", "value": false}))
	f.state.world.defeated_bosses[&"forest_troll"] = true
	assert_true(_met(troll))
	assert_false(_met({"type": &"boss_defeated", "boss": &"yeti"}), "each boss on its own")
	p.level = 1
	assert_false(_met({"type": &"level", "min": 2}))
	p.level = 2
	assert_true(_met({"type": &"level", "min": 2}))
	var flag: Dictionary = {"type": &"flag", "flag": &"x"}
	assert_false(_met(flag))
	assert_true(_met({"type": &"flag", "flag": &"x", "set": false}))
	p.quests.flags[&"x"] = true
	assert_true(_met(flag))
	var north: Dictionary = {"type": &"place", "place": &"ranger"}
	assert_false(_met(north), "no Ranger on this map")
	assert_true(_met({"type": &"place", "place": &"hermit"}), "a dwelling")
	assert_true(_met({"type": &"place", "place": &"lair"}), "a lair")
	assert_false(_met({"type": &"place", "place": &"ice_cave"}), "a lair this map lacks")
	f.state.world.map.dwellings[&"ranger"] = NpcFixture.RANGER_RECT
	assert_true(_met(north), "on the map")
	assert_false(_met({"type": &"place", "place": &"moon"}))
	f.state.world.map = null
	assert_false(_met(north), "no map")
	assert_false(_met({"type": &"nonsense"}), "unknown types never hold")


func test_greeting_offers_only_what_applies() -> void:
	f.run(TalkCommand.new(f.npc(&"hermit").id))
	assert_eq(f.offered_texts(), ["Do you need a hand?", "How are you?", "Goodbye."] as Array[String], "first meeting")
	var current: Dictionary = Dialogue.current(f.state, 1)
	assert_eq([current["npc_id"], current["node"], current["speaker"]], [&"hermit", &"greet", &"hermit"])
	f.player.found_npcs[&"smith"] = true
	assert_true(f.offered_texts().has("I met the Smith."), "npc_found condition")
	f.state.world.defeated_bosses[&"forest_troll"] = true
	assert_true(f.offered_texts().has("How are the woods?"), "boss_defeated condition")


func test_offer_accept_and_turn_in_through_choices() -> void:
	var hermit: EntityState = f.npc(&"hermit")
	f.run(TalkCommand.new(hermit.id))
	var events: Array[GameEvent] = f.choose("Do you need a hand?")
	var moved: Array[GameEvent] = NpcFixture.of_type(events, &"dialogue_node")
	if assert_eq(moved.size(), 1):
		assert_eq(moved[0].data, {"npc": hermit.id, "npc_id": &"hermit", "node": &"firewood_offer"})
	assert_true(Dialogue.current(f.state, 1)["text"].contains("{smith_dir}"), "raw text keeps the token")
	events = f.choose("I'll do it.")
	assert_eq(NpcFixture.of_type(events, &"quest_started").size(), 1, "quest started")
	assert_eq(NpcFixture.of_type(events, &"dialogue_closed").size(), 1, "no next node: closed")
	assert_eq(Quests.status(f.player, &"hermit_firewood"), Quests.STATUS_ACTIVE)
	f.run(TalkCommand.new(hermit.id))
	assert_eq(f.offered_texts(), ["About the firewood...", "How are you?", "Goodbye."] as Array[String], "active")
	f.player.inventory.add(&"wood", 10)
	f.step()
	assert_eq(f.offered_texts(), ["Here is your wood.", "How are you?", "Goodbye."] as Array[String], "ready (no longer just active)")
	events = f.choose("Here is your wood.")
	assert_eq(NpcFixture.rejection(events), "")
	assert_eq(NpcFixture.of_type(events, &"quest_completed").size(), 1, "turned in")
	assert_eq(f.player.dialogue_node, &"firewood_done", "thanks node")
	assert_eq(f.player.inventory.count_of(&"wood"), 0, "wood taken")


func test_actions() -> void:
	var hermit: EntityState = f.npc(&"hermit")
	var farmer: EntityState = f.npc(&"farmer")
	var actions: Array[Dictionary] = [
		{"type": &"give_item", "item": &"wheat_seeds", "count": 5},
		{"type": &"set_flag", "flag": &"gift"},
		{"type": &"open_shop"},
	]
	assert_eq(Dialogue.actions_check(f.state, 1, farmer, actions), "")
	var events: Array[GameEvent] = Dialogue.apply_actions(f.state, 1, farmer, actions)
	assert_eq(f.player.inventory.count_of(&"wheat_seeds"), 5, "item given")
	assert_true(f.player.quests.flags.has(&"gift"), "flag set")
	var types: Array = events.map(func(e: GameEvent) -> StringName: return e.type)
	assert_eq(types, [&"items_gained", &"inventory_changed", &"shop_opened"])
	assert_eq(events[0].data, {"items": {&"wheat_seeds": 5}, "source": "dialogue"})
	assert_eq(events[2].data, {"npc": farmer.id, "shop": &"farmer"}, "the NPC's own shop")
	var named: Array[Dictionary] = [{"type": &"open_shop", "shop": &"trader"}]
	assert_eq(Dialogue.apply_actions(f.state, 1, hermit, named)[0].data["shop"], &"trader", "a named shop")
	assert_eq(Dialogue.actions_check(f.state, 1, hermit, [{"type": &"open_shop"}] as Array[Dictionary]), "no shop",
			"the hermit has none")
	assert_eq(Dialogue.actions_check(f.state, 1, hermit,
			[{"type": &"start_quest", "quest": &"hermit_slimes"}] as Array[Dictionary]), "quest not available")
	assert_eq(Dialogue.actions_check(f.state, 1, hermit,
			[{"type": &"turn_in_quest", "quest": &"hermit_firewood"}] as Array[Dictionary]), "quest not active")
	assert_true(Dialogue.ends([{"type": &"end"}] as Array[Dictionary]))
	assert_false(Dialogue.ends(actions))
	# A full inventory: the gift lands at the player's feet.
	for i: int in Inventory.SIZE:
		f.player.inventory.set_slot(i, ItemStack.new(&"iron_sword", 1))
	var before: int = f.state.entities.size()
	Dialogue.apply_actions(f.state, 1, farmer, [{"type": &"give_item", "item": &"bread", "count": 2}] as Array[Dictionary])
	assert_eq(f.state.entities.size(), before + 1, "overflow to the ground")


func test_farmer_gift_once_and_end_action() -> void:
	f.talk(&"farmer")
	assert_true(f.offered_texts().has("Any tips for a new farmer?"))
	f.choose("Any tips for a new farmer?")
	assert_eq(f.player.inventory.count_of(&"wheat_seeds"), 5)
	assert_eq(f.player.dialogue_node, &"tips")
	f.choose("Thank you!")
	assert_eq(f.player.dialogue_node, &"greet", "back to the greeting")
	assert_false(f.offered_texts().has("Any tips for a new farmer?"), "only once (flag)")
	# The end action closes even when the choice names a next node.
	var choice_dialogue: DialogueDef = DialogueDef.new()
	choice_dialogue.id = &"t"
	choice_dialogue.start = &"a"
	choice_dialogue.nodes = [{"id": &"a", "text": "x", "choices": [{"text": "bye", "next": &"a",
			"actions": [{"type": &"end"}]}]}]
	assert_true(choice_dialogue.validate().is_empty(), "valid: %s" % ", ".join(choice_dialogue.validate()))
	assert_true(Dialogue.ends(DialogueDef.actions_of(DialogueDef.choices_of(choice_dialogue.node(&"a"))[0])))


func test_invalid_choices_are_rejected() -> void:
	var hermit: EntityState = f.npc(&"hermit")
	var greet_offer: int = NpcFixture.choice_index(&"hermit", &"greet", "Do you need a hand?")
	var turn_in: int = NpcFixture.choice_index(&"hermit", &"greet", "Here is your wood.")
	assert_eq(NpcFixture.rejection(f.run(DialogueChoiceCommand.new(hermit.id, &"greet", greet_offer))),
			"not talking to that npc", "no dialogue open")
	f.run(TalkCommand.new(hermit.id))
	var smith: EntityState = f.npc(&"smith")
	assert_eq(NpcFixture.rejection(f.run(DialogueChoiceCommand.new(smith.id, &"greet", 0))), "not talking to that npc")
	assert_eq(NpcFixture.rejection(f.run(DialogueChoiceCommand.new(hermit.id, &"firewood_offer", 0))), "stale dialogue")
	assert_eq(NpcFixture.rejection(f.run(DialogueChoiceCommand.new(hermit.id, &"greet", 99))), "no such choice")
	assert_eq(NpcFixture.rejection(f.run(DialogueChoiceCommand.new(hermit.id, &"greet", -1))), "no such choice")
	assert_eq(NpcFixture.rejection(f.run(DialogueChoiceCommand.new(hermit.id, &"greet", turn_in))),
			"choice not available", "conditions fail")
	# Conditions hold but an action cannot run: the deliver items went missing.
	Quests.start(f.state, 1, &"hermit_firewood")
	f.player.inventory.add(&"wood", 10)
	Quests.refresh(f.state, f.player)
	f.player.inventory.remove(&"wood", 10)
	assert_eq(DialogueChoiceCommand.new(hermit.id, &"greet", turn_in).validate(f.state), "missing items")
	f.player.position += Vector2(0, 60)
	assert_eq(NpcFixture.rejection(f.run(DialogueChoiceCommand.new(hermit.id, &"greet", greet_offer))), "out of reach")
	f.player.position -= Vector2(0, 60)
	f.player.fainted = true
	assert_eq(DialogueChoiceCommand.new(hermit.id, &"greet", greet_offer).validate(f.state), "player fainted")
	f.player.fainted = false
	assert_eq([f.player.dialogue_npc, f.player.dialogue_node], [hermit.id, &"greet"], "rejections change nothing")
	var cmd: Command = Command.from_dict(DialogueChoiceCommand.new(hermit.id, &"greet", 2).to_dict())
	assert_true(cmd is DialogueChoiceCommand)
	var c: DialogueChoiceCommand = cmd
	assert_eq([c.npc_entity_id, c.node_id, c.choice_index], [hermit.id, &"greet", 2], "round trip")


func test_format_directions() -> void:
	var state: GameState = f.state
	# Hermit centre (11.5, 7.5); smith (31.5, 7.5) east; farmer (11.5, 31.5) south;
	# lair (37, 37) south-east.
	assert_eq(Dialogue.format(state, "Smith: {smith_dir}, Farmer: {farmer_dir}, lair: {lair_dir}."),
			"Smith: east, Farmer: south, lair: south-east.")
	assert_eq(Dialogue.format(state, "From the smith: {farmer_dir}", &"smith"), "From the smith: south-west")
	assert_eq(Dialogue.format(state, "plain {unknown} text"), "plain {unknown} text", "other text untouched")
	state.world.map.dwellings.erase(&"farmer")
	assert_eq(Dialogue.format(state, "{farmer_dir}"), "somewhere", "no dwelling")
	var words: Array[String] = []
	for d: Vector2 in [Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1),
			Vector2(0, -1), Vector2(1, -1)]:
		words.append(Dialogue.direction_word(Vector2.ZERO, d * 10.0))
	assert_eq(words, ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"] as Array[String])
	assert_eq(Dialogue.direction_word(Vector2(3, 3), Vector2(3, 3)), "here")
	assert_eq(Dialogue.direction_word(Vector2.ZERO, Vector2(10, 3)), "east", "nearest of 8")
