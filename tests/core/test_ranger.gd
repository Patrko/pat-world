extends TestCase
## The Ranger and the quests that came with him (task 26c, SPEC 4.11, 10.2): his chain
## played through commands, his greeting, the Hermit's hint, the Farmer's pumpkins, and
## the Ranger moving into worlds saved before he existed. The chain in a real world:
## test_ranger_playthrough.gd.

const CHAIN: Array[StringName] = [&"ranger_snowberries", &"ranger_wolves", &"ranger_lanterns", &"ranger_cave",
	&"ranger_yeti"]

var f: NpcFixture
var p: PlayerState


func before_each() -> void:
	_use(NpcFixture.new(1, true))


func _use(fixture: NpcFixture) -> void:
	f = fixture
	f.freeze_npcs()
	p = f.player


## Submits `cmd` once the action cooldown is over; fails when it is rejected.
func _do(cmd: Command, label: String) -> Array[GameEvent]:
	while p.action_cooldown_ticks > 0:
		f.step()
	p.stamina = p.max_stamina
	var events: Array[GameEvent] = f.run(cmd)
	assert_eq(NpcFixture.rejection(events), "", label)
	return events


## Takes `item_id` from the inventory into the hand.
func _hold(item_id: StringName) -> void:
	for i: int in Inventory.SIZE:
		var stack: ItemStack = p.inventory.get_slot(i)
		if stack != null and stack.item_id == item_id:
			if i != 7:
				_do(MoveItemCommand.new(i, 7), "move %s" % item_id)
			_do(SelectHotbarCommand.new(7), "select %s" % item_id)
			return
	fail("no %s to hold" % item_id)


## Talks to NPC `npc_id`, takes the choices `texts` one after another and leaves.
func _say(npc_id: StringName, texts: Array[String]) -> void:
	assert_eq(NpcFixture.rejection(f.talk(npc_id)), "", "talk to the %s" % npc_id)
	for text: String in texts:
		if not assert_true(f.offered_texts().has(text), "offered \"%s\" of %s" % [text, f.offered_texts()]):
			return
		assert_eq(NpcFixture.rejection(f.choose(text)), "", text)
	if p.dialogue_npc != 0:
		_do(CloseDialogueCommand.new(), "goodbye")


func _status(quest_id: StringName) -> StringName:
	return Quests.status(p, quest_id)


## Text the player's open dialogue node shows.
func _text() -> String:
	return str(Dialogue.current(f.state, p.id).get("text", ""))


## Kills a `def_id` that has 1 HP left with a sword swing.
func _slay(def_id: StringName) -> void:
	_hold(&"iron_sword")
	var radius: float = ContentDB.enemy(def_id).body_radius_px
	var enemy: EntityState = Enemies.spawn(f.state, def_id,
			Interaction.feet_center(p.position) + Vector2(14.0, Enemies.box_for_radius(radius).y * 0.5))
	enemy.hp = 1
	var events: Array[GameEvent] = _do(AttackCommand.new(Vector2.RIGHT), "swing at %s" % def_id)
	assert_eq(NpcFixture.of_type(events, &"enemy_killed").size(), 1, "%s killed" % def_id)


## Steps on every item on the ground.
func _pick_up_loot() -> void:
	f.step(40) # it cannot be picked up at once
	for id: int in f.state.entities.keys():
		var item: EntityState = f.state.entities.get(id, null)
		if item != null and item.kind == EntityState.KIND_GROUND_ITEM:
			p.position = item.position
			f.step(20)


func test_chain_from_start_to_finish_through_commands() -> void:
	p.max_hp = 1000
	p.hp = 1000
	for item: Array in [[&"iron_sword", 1], [&"workbench", 1], [&"wood", 3], [&"ice_gel", 4]]:
		p.inventory.add(item[0], item[1])
	assert_true(Quests.is_available(p, CHAIN[0]))
	for later: int in range(1, CHAIN.size()):
		assert_false(Quests.is_available(p, CHAIN[later]), "%s needs the one before" % CHAIN[later])

	_say(&"ranger", ["Can I help with anything?", "I'll do it."])
	assert_true(p.found_npcs.has(&"ranger"), "found by talking")
	var bush: Vector2i = Vector2i(24, 24)
	while _status(CHAIN[0]) == Quests.STATUS_ACTIVE and bush.x > 18:
		MapFixture.set_node(f.state, bush, &"snowberry_bush")
		f.put_player(bush + Vector2i.DOWN)
		for swing: int in 20:
			if f.state.world.is_node_depleted(bush):
				break
			_do(GatherCommand.new(bush), "pick")
		bush += Vector2i.LEFT
	assert_eq(_status(CHAIN[0]), Quests.STATUS_READY, "eight picked")
	assert_true(p.inventory.count_of(&"snowberries") >= 8, "and kept")

	_say(&"ranger", ["I picked the snowberries.", "Thank you.", "What's out there howling?", "I'll do it."])
	assert_eq(p.inventory.count_of(&"hot_stew"), 3, "warm food before the wolves")
	f.put_player(Vector2i(22, 28))
	for i: int in 4:
		_slay(&"frost_wolf")
	assert_eq(_status(CHAIN[1]), Quests.STATUS_READY, "four wolves")
	_pick_up_loot()
	_say(&"ranger", ["The wolves are dead.", "Thank you.", "It gets dark up here.", "I'll do it."])

	# The pelts and his leather make fur armor, his iron two lanterns.
	f.put_player(Vector2i(22, 28))
	_hold(&"workbench")
	_do(PlaceStructureCommand.new(Vector2i(22, 27)), "workbench")
	_do(CraftCommand.new(&"fur_armor"), "fur armor from what he gave")
	_do(CraftCommand.new(&"lantern", 2), "two lanterns from what he gave")
	_hold(&"lantern")
	_do(PlaceStructureCommand.new(Vector2i(21, 28)), "first lantern")
	assert_eq(_status(CHAIN[2]), Quests.STATUS_ACTIVE, "one is not enough")
	_do(PlaceStructureCommand.new(Vector2i(23, 28)), "second lantern")
	assert_eq(_status(CHAIN[2]), Quests.STATUS_READY)

	_say(&"ranger", ["The lanterns are up.", "Thank you.", "What are you watching for?", "I'll do it."])
	assert_eq(p.inventory.count_of(&"health_potion"), 2)
	f.put_player(NpcFixture.ICE_CAVE_RECT.position + Vector2i(-4, 4))
	f.step()
	assert_eq(_status(CHAIN[3]), Quests.STATUS_READY, "at the cave")
	var yeti: EntityState = LairBoss.living_boss(f.state, &"yeti")
	if not assert_not_null(yeti, "it is home"):
		return

	_say(&"ranger", ["I found the ice cave.", "Thank you.", "What do we do about the yeti?", "I'll do it."])
	f.put_player(Vector2i(22, 28))
	_do(CraftCommand.new(&"frost_sword"), "a frost sword from his bars")
	yeti.hp = 1
	p.position = yeti.position + Vector2(-22, 0)
	_hold(&"iron_sword")
	_do(AttackCommand.new(Vector2.RIGHT), "the last swing")
	assert_true(f.state.world.is_boss_defeated(&"yeti"))
	assert_eq(_status(CHAIN[4]), Quests.STATUS_READY)
	_say(&"ranger", ["The yeti is dead.", "Thank you."])
	assert_eq(p.inventory.count_of(&"frost_shield"), 1, "his shield")
	for quest_id: StringName in CHAIN:
		assert_eq(_status(quest_id), Quests.STATUS_DONE, quest_id)
	f.talk(&"ranger")
	assert_eq(f.offered_texts(), ["How do I stay warm?", "Is there anything worth finding?", "How are you?", "Goodbye."] as Array[String],
			"nothing left to ask")


func test_what_he_teaches() -> void:
	f.talk(&"ranger")
	f.choose("How do I stay warm?")
	for word: String in ["cold", "Fur armor", "campfire"]:
		assert_true(_text().contains(word), "warmth: %s" % word)
	f.choose("Good to know.")
	f.choose("Is there anything worth finding?")
	assert_true(_text().contains("Frost crystals") and _text().contains("iron pickaxe"), "crystals")
	var dialogue: DialogueDef = ContentDB.dialogue(&"ranger")
	for node_id: StringName in [&"yeti_offer", &"yeti_progress"]:
		var text: String = DialogueDef.text_of(dialogue.node(node_id)).to_lower()
		assert_true(text.contains("circle") and text.contains("boulder"), node_id)
	for node_id: StringName in [&"cave_offer", &"cave_progress"]:
		assert_true(DialogueDef.text_of(dialogue.node(node_id)).contains("{ice_cave_dir}"), node_id)


func test_greeting_changes_when_the_yeti_is_dead() -> void:
	f.talk(&"ranger")
	var before: String = _text()
	f.state.world.defeated_bosses[&"yeti"] = true
	assert_ne(_text(), before)
	assert_true(_text().begins_with("Quiet out there."), _text())
	f.state.world.defeated_bosses.erase(&"yeti")
	f.state.world.defeated_bosses[&"forest_troll"] = true
	assert_eq(_text(), before, "the troll is not his business")


## Somebody killed the yeti before talking to him: the chain still makes sense and ends.
func test_yeti_killed_before_the_quest() -> void:
	f.state.world.defeated_bosses[&"yeti"] = true
	for i: int in 4:
		p.quests.completed[CHAIN[i]] = true
	f.talk(&"ranger")
	f.choose("What do we do about the yeti?")
	assert_true(_text().begins_with("The tracks go into the cave"), _text())
	assert_eq(f.offered_texts(), ["That was me.", "Maybe later."] as Array[String])
	f.choose("That was me.")
	assert_eq(p.dialogue_node, &"greet", "still talking")
	assert_true(f.offered_texts().has("The yeti is dead."), "ready at once")
	assert_eq(NpcFixture.rejection(f.choose("The yeti is dead.")), "")
	assert_eq(_status(&"ranger_yeti"), Quests.STATUS_DONE)


# --- the Hermit ------------------------------------------------------------------------------

func test_hermit_hints_at_the_ranger_only_where_he_lives() -> void:
	p.quests.completed[&"hermit_firewood"] = true
	f.talk(&"hermit")
	f.choose("Where are the others?")
	var directions: String = _text()
	assert_eq(f.offered_texts(), ["Is that everyone?", "Thanks."] as Array[String], "north")
	f.choose("Is that everyone?")
	assert_true(_text().contains("{ranger_dir}"))
	# Hermit centre (11.5, 7.5), Ranger (31.5, 21.5).
	assert_true(Dialogue.format(f.state, _text()).contains("in the snow to the south-east."), Dialogue.format(f.state, _text()))
	f.choose("Thanks.")
	assert_eq(p.dialogue_node, &"greet")

	_use(NpcFixture.new())
	p.quests.completed[&"hermit_firewood"] = true
	f.talk(&"hermit")
	f.choose("Where are the others?")
	assert_eq(_text(), directions, "the same words as ever")
	assert_eq(f.offered_texts(), ["Thanks."] as Array[String], "no hint without a Ranger")


# --- the Farmer ------------------------------------------------------------------------------

func test_farmer_pumpkins() -> void:
	_use(NpcFixture.new()) # a version 1 map will do
	assert_false(Quests.is_available(p, &"farmer_pumpkins"), "wheat first")
	p.quests.completed[&"farmer_harvest"] = true
	p.inventory.add(&"coin", 10)
	_say(&"farmer", ["What should I grow next?", "I'll do it."])
	var farmer: EntityState = f.npc(&"farmer")
	var seeds: int = -1
	for i: int in ContentDB.shop(&"farmer").entries.size():
		if ShopDef.entry_item(ContentDB.shop(&"farmer").entries[i]) == &"pumpkin_seeds":
			seeds = i
	_do(TradeCommand.new(farmer.id, seeds, 2, true), "he sells the seeds")
	f.put_player(Vector2i(20, 40))
	p.inventory.add(&"hoe", 1)
	var ripe: int = ContentDB.crop(&"pumpkin").final_stage()
	for tile: Vector2i in [Vector2i(19, 40), Vector2i(21, 40)]:
		_hold(&"hoe")
		_do(TillCommand.new(tile), "till")
		_hold(&"pumpkin_seeds")
		_do(PlantCommand.new(tile), "plant")
		f.state.world.crops[tile] = WorldState.make_crop_entry(&"pumpkin", ripe, 0, false) # days pass
		_do(HarvestCommand.new(tile), "harvest")
	assert_eq(_status(&"farmer_pumpkins"), Quests.STATUS_READY, "two plants are enough")
	var coins: int = p.inventory.count_of(&"coin")
	var pumpkins: int = p.inventory.count_of(&"pumpkin")
	_say(&"farmer", ["Here are the pumpkins.", "Thank you."])
	assert_eq(_status(&"farmer_pumpkins"), Quests.STATUS_DONE)
	assert_eq([pumpkins - p.inventory.count_of(&"pumpkin"), p.inventory.count_of(&"coin") - coins,
			p.inventory.count_of(&"pumpkin_soup")], [4, 30, 3], "pumpkins taken, coins and soup given")


# --- worlds saved before the Ranger existed --------------------------------------------------

static func _save(state: GameState) -> Dictionary:
	var error: Array[String] = []
	return SaveFormat.parse(SaveFormat.encode(state, SaveInfo.new()), error)


static func _text_of(state: GameState) -> String:
	return JSON.stringify(state.to_dict(), "", false, true)


## A new world of seed 1 as task 26a saved it: a cabin, but no Ranger.
static func _state_without_ranger() -> GameState:
	var state: GameState = Simulation.new_game(1).state
	Npcs.despawn(state, &"ranger")
	state.npcs.erase(&"ranger")
	return state


func test_loading_puts_a_missing_ranger_at_his_door() -> void:
	var old: GameState = _state_without_ranger()
	var saved: Dictionary = _save(old)
	var result: SaveFormat.LoadResult = SaveFormat.from_dict(saved)
	if not assert_true(result.ok(), result.error):
		return
	var state: GameState = result.state
	var ranger: EntityState = Npcs.entity_of(state, &"ranger")
	if not assert_not_null(ranger, "he moved in"):
		return
	var door: Vector2i = WorldMap.entrance_tile(state.world.map.dwellings[&"ranger"])
	assert_eq(ranger.id, old.next_entity_id, "the next free id")
	assert_eq(state.next_entity_id, old.next_entity_id + 1)
	assert_eq(state.npcs[&"ranger"].home_tile, door)
	assert_eq(ranger.position, Npcs.entity_of(Simulation.new_game(1).state, &"ranger").position, "where a new game puts him")
	assert_eq(state.rng.to_dict(), old.rng.to_dict(), "no random numbers used")
	assert_eq(_text_of(SaveFormat.from_dict(saved).state), _text_of(state), "the same every time")
	# Nothing else changed, and the next load finds nobody missing.
	assert_eq(_text_of(SaveFormat.from_dict(_save(state)).state), _text_of(state), "complete from now on")
	Npcs.despawn(state, &"ranger")
	state.npcs.erase(&"ranger")
	state.next_entity_id = old.next_entity_id
	assert_eq(_text_of(state), _text_of(old), "the rest of the world is untouched")


func test_loading_leaves_complete_and_original_worlds_alone() -> void:
	var complete: GameState = Simulation.new_game(1).state
	var entities: int = complete.entities.size()
	assert_eq(_text_of(SaveFormat.from_dict(_save(complete)).state), _text_of(complete), "complete")
	Npcs.place_missing(complete)
	assert_eq(complete.entities.size(), entities, "nobody twice")
	for file_name: String in ["v2_seed1_new", "v2_seed42_troll_dead"]:
		var text: String = FileAccess.get_file_as_string("res://tests/fixtures/saves/%s.json" % file_name)
		var error: Array[String] = []
		var saved: Dictionary = SaveFormat.parse(text, error)
		var state: GameState = SaveFormat.from_dict(saved).state
		assert_eq(state.world.gen_version, WorldGen.VERSION_ORIGINAL, file_name)
		assert_eq(state.entities.size(), SerialUtil.to_dict(saved["entities"]).size(), "%s: same bodies" % file_name)
		assert_eq(state.npcs.size(), SerialUtil.to_dict(saved["npcs"]).size(), "%s: same NPCs" % file_name)
		assert_eq(state.next_entity_id, SerialUtil.to_int(saved["next_entity_id"], 0), file_name)
		assert_false(state.npcs.has(&"ranger"), "%s: no Ranger" % file_name)
	# Not even for an original world that lost an NPC.
	var original: GameState = SaveFormat.from_dict(_save(GameState.create(1))).state
	original.world = WorldState.new(1)
	original.world.gen_version = WorldGen.VERSION_ORIGINAL
	original.world.regenerate_map()
	original.npcs.clear()
	original.entities.clear()
	assert_true(SaveFormat.from_dict(_save(original)).state.entities.is_empty(), "version 1 is never repaired")
