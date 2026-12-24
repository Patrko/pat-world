extends TestCase
## Friendship (SPEC 11.8): points and hearts, gifts, presents, prices, and conditions on it.

var f: NpcFixture


func before_each() -> void:
	f = NpcFixture.new()
	f.freeze_npcs()


func _set_hearts(npc_id: StringName, hearts: int) -> NpcBond:
	var bond: NpcBond = Friendship.bond_of(f.player, npc_id)
	bond.friendship = hearts * Friendship.POINTS_PER_HEART
	return bond


func _give(item: StringName, npc_id: StringName = &"hermit") -> Array[GameEvent]:
	f.player.inventory.set_slot(3, ItemStack.new(item, 2))
	return f.run(GiveGiftCommand.new(f.npc(npc_id).id, 3))


func test_hearts() -> void:
	assert_eq([Friendship.hearts_for(0), Friendship.hearts_for(19), Friendship.hearts_for(20), Friendship.hearts_for(100)],
			[0, 0, 1, 5])
	var events: Array[GameEvent] = Friendship.add(f.player, &"smith", 25, "job")
	assert_eq(events[0].data, {"npc_id": &"smith", "points": 25, "change": 25, "hearts": 1, "hearts_before": 0,
			"reason": "job"})
	Friendship.add(f.player, &"smith", 500, "job")
	assert_eq(Friendship.points(f.player, &"smith"), Friendship.MAX_POINTS)
	assert_true(Friendship.add(f.player, &"smith", 1, "job").is_empty(), "no change, no event")
	Friendship.add(f.player, &"farmer", -5, "gift")
	assert_eq(Friendship.points(f.player, &"farmer"), 0, "never below 0")


func test_old_characters_start_with_the_friendship_of_their_quests() -> void:
	f.player.quests.completed = {&"hermit_firewood": true, &"hermit_slimes": true, &"smith_ore": true}
	assert_eq([Friendship.points(f.player, &"hermit"), Friendship.points(f.player, &"smith")], [20, 10])
	assert_true(f.player.bonds.is_empty(), "asking changes nothing")
	assert_eq(Friendship.bond_of(f.player, &"hermit").friendship, 20)


func test_gifts() -> void:
	assert_eq(NpcFixture.rejection(_give(&"berries")), "not talking to that npc")
	f.talk(&"hermit")
	var events: Array[GameEvent] = _give(&"berries")
	assert_eq(NpcFixture.rejection(events), "")
	assert_eq(NpcFixture.of_type(events, &"gift_given")[0].data, {"npc": f.npc(&"hermit").id, "npc_id": &"hermit",
			"item": &"berries", "taste": &"liked", "points": 8})
	assert_eq(NpcFixture.of_type(events, &"npc_emote")[0].data["emote"], &"heart")
	assert_eq([Friendship.points(f.player, &"hermit"), f.player.inventory.get_slot(3).count, f.player.dialogue_node],
			[8, 1, &"gift_liked"])
	assert_eq(NpcFixture.rejection(_give(&"berries")), "one gift a day is enough")
	f.state.clock.day += 1
	assert_eq(NpcFixture.rejection(_give(&"wood")), "")
	assert_eq([Friendship.points(f.player, &"hermit"), f.player.dialogue_node], [11, &"gift_okay"])
	f.state.clock.day += 1
	assert_eq(NpcFixture.rejection(_give(&"slime_gel")), "")
	assert_eq([Friendship.points(f.player, &"hermit"), f.player.dialogue_node], [9, &"gift_disliked"])


func test_bad_gifts() -> void:
	f.talk(&"hermit")
	var hermit: int = f.npc(&"hermit").id
	assert_eq(NpcFixture.rejection(_give(&"coin")), "coins are no gift")
	var got: Array = []
	for cmd: GiveGiftCommand in [GiveGiftCommand.new(hermit, -1), GiveGiftCommand.new(hermit, 9999),
			GiveGiftCommand.new(hermit, 20), GiveGiftCommand.new(999, 3), GiveGiftCommand.new(-5, 3)]:
		got.append(NpcFixture.rejection(f.run(cmd)))
	assert_eq(got, ["no such slot", "no such slot", "nothing to give", "no such npc", "no such npc"])
	f.player.position += Vector2(0, 100)
	assert_eq(NpcFixture.rejection(_give(&"berries")), "out of reach")


func test_presents() -> void:
	_set_hearts(&"smith", 3)
	var events: Array[GameEvent] = f.talk(&"smith")
	var present: Array[GameEvent] = NpcFixture.of_type(events, &"npc_present")
	if assert_eq(present.size(), 1, "at 3 hearts"):
		assert_eq([present[0].data["npc_id"], present[0].data["hearts"], present[0].data["recipes"]], [&"smith", 3, []])
	assert_eq(f.player.inventory.count_of(&"iron_bar"), 5)
	assert_true(str(Dialogue.current(f.state, 1)["text"]).contains("Good bars"), "its words")
	f.choose("How are you?")
	f.choose("One more thing...")
	assert_false(str(Dialogue.current(f.state, 1)["text"]).contains("Good bars"), "said once")
	assert_true(NpcFixture.of_type(f.talk(&"smith"), &"npc_present").is_empty(), "given once")
	_set_hearts(&"smith", 5)
	present = NpcFixture.of_type(f.talk(&"smith"), &"npc_present")
	assert_eq(present[0].data["recipes"], [&"goblin_spear"], "a recipe at 5 hearts")
	assert_true(Crafting.is_unlocked(f.player, ContentDB.recipe(&"goblin_spear")))
	assert_true(Friendship.due_present(f.player, ContentDB.npc(&"smith")).is_empty())


func test_prices() -> void:
	assert_eq([Friendship.price_for(100, 20, 0), Friendship.price_for(100, 20, 1), Friendship.price_for(100, 20, 5)],
			[100, 97, 85])
	assert_eq(Friendship.price_for(2, 0, 5), 2, "rounded")
	assert_eq(Friendship.price_for(1, 0, 5), 1, "never free")
	assert_eq(Friendship.price_for(100, 95, 5), 95, "never below what the shop pays")
	assert_eq(Friendship.price_for(0, 5, 5), 0, "not for sale stays that way")
	var shop: ShopDef = ContentDB.shop(&"smith")
	var index: int = shop.entries.find_custom(func(e: Dictionary) -> bool: return ShopDef.buy_price(e) >= 40)
	var smith: EntityState = f.npc(&"smith")
	_set_hearts(&"smith", 5)
	f.player.position = smith.position + Vector2(0, 16)
	var price: int = Friendship.price_for(ShopDef.buy_price(shop.entries[index]), ShopDef.sell_price(shop.entries[index]), 5)
	assert_true(price < ShopDef.buy_price(shop.entries[index]))
	assert_eq(ShopModel.row(f.state, 1, smith.id, shop, index, true)["price"], price, "the window shows it")
	f.player.inventory.add(&"coin", price)
	assert_eq(NpcFixture.rejection(f.run(TradeCommand.new(smith.id, index, 1, true))), "")
	assert_eq(f.player.inventory.count_of(&"coin"), 0, "paid exactly that")


func test_trades_make_friends_slowly() -> void:
	for i: int in 10:
		Friendship.add_for_trade(f.player, &"smith", Friendship.TRADE_MIN_PRICE, 1)
	Friendship.add_for_trade(f.player, &"smith", 1, 2)
	assert_eq(Friendship.points(f.player, &"smith"), Friendship.TRADE_POINTS_A_DAY, "a little a day")
	Friendship.add_for_trade(f.player, &"smith", 50, 2)
	assert_eq(Friendship.points(f.player, &"smith"), Friendship.TRADE_POINTS_A_DAY + 1)


func test_quests_make_friends() -> void:
	f.talk(&"hermit")
	f.choose("Do you need a hand?")
	f.choose("I'll do it.")
	f.player.inventory.add(&"wood", 50)
	f.step()
	f.talk(&"hermit")
	f.choose("Here is your wood.")
	assert_eq(Friendship.points(f.player, &"hermit"), Friendship.QUEST_POINTS)


func test_friends_do_not_share() -> void:
	var friend: PlayerState = MapFixture.add_player(f.state, f.player.position, 2)
	_set_hearts(&"hermit", 4)
	assert_eq(Friendship.hearts(friend, &"hermit"), 0)


func _met(cond: Dictionary) -> bool:
	return Dialogue.condition_met(f.state, f.player, cond)


func test_conditions() -> void:
	_set_hearts(&"hermit", 2)
	assert_eq([_met({"type": &"friendship", "npc": &"hermit", "min": 2}), _met({"type": &"friendship", "npc": &"hermit",
			"min": 3})], [true, false])
	f.state.clock.tick_in_day = ClockState.ticks_at(22)
	assert_eq([_met({"type": &"time", "from": 21, "to": 5}), _met({"type": &"time", "from": 6, "to": 22}),
			_met({"type": &"time", "from": 22, "to": 23})], [true, false, true])
	f.player.inventory.set_slot(0, ItemStack.new(&"bow", 1))
	f.player.equipment[&"armor"] = &"fur_armor"
	assert_eq([_met({"type": &"holds", "item": &"bow"}), _met({"type": &"holds", "item": &"torch"}),
			_met({"type": &"wears", "item": &"fur_armor"}), _met({"type": &"wears", "item": &"fur_armor", "value": false})],
			[true, false, true, false])
	f.player.hp = 30
	f.player.hunger = 50.0
	assert_eq([_met({"type": &"hurt", "below": 40}), _met({"type": &"hungry", "below": 30})], [true, false])
	f.state.clock.day = 7
	assert_eq([_met({"type": &"day", "min": 7}), _met({"type": &"day_mod", "every": 3, "is": 1}),
			_met({"type": &"day_mod", "every": 3, "is": 2})], [true, true, false])
	assert_eq([_met({"type": &"sky", "is": &"rain"}), _met({"type": &"blood_moon", "within": 1}), _met({"type": &"pet"})],
			[false, false, false], "nothing special until those systems exist")
