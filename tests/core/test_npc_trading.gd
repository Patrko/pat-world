extends TestCase
## The open shop (SPEC 11.8): PlayerState.trading_npc keeps the NPC standing still and is
## cleared in every way a trade can end; the trader waits for a trade at dusk.

var f: NpcFixture
var smith: EntityState


func before_each() -> void:
	f = NpcFixture.new()
	smith = f.npc(&"smith")


func _open_shop() -> void:
	f.talk(&"smith")
	var events: Array[GameEvent] = f.choose("Let's trade.")
	assert_eq(NpcFixture.of_type(events, &"shop_opened").size(), 1, "shop opened")


func _closed(events: Array[GameEvent]) -> int:
	return NpcFixture.of_type(events, &"shop_closed").size()


func test_stands_still_while_trading() -> void:
	f.step(200)
	_open_shop()
	assert_eq([f.player.dialogue_npc, f.player.trading_npc], [0, smith.id], "the talk is over, the trade is not")
	var at: Vector2 = smith.position
	f.step(1500)
	assert_eq(smith.position, at, "does not walk off")
	assert_eq([smith.facing, smith.ai_state], [Vector2i.DOWN, NpcLife.STATE_TALK], "faces the player")
	var events: Array[GameEvent] = f.run(CloseShopCommand.new())
	if assert_eq(_closed(events), 1):
		assert_eq(NpcFixture.of_type(events, &"shop_closed")[0].data, {"npc": smith.id})
	assert_eq(f.player.trading_npc, 0)
	f.step(1500)
	assert_ne(smith.position, at, "back to work")
	assert_eq(NpcFixture.rejection(f.run(CloseShopCommand.new())), "no shop open")


func test_every_way_a_trade_ends() -> void:
	_open_shop()
	f.player.position = smith.position + Vector2(0, 60)
	assert_eq(_closed(f.step()), 1, "walked away")
	_open_shop()
	f.player.fainted = true
	f.player.faint_ticks_left = 20
	assert_eq(_closed(f.step()), 1, "fainted")
	f.player.fainted = false
	_open_shop()
	assert_eq(_closed(f.talk(&"smith")), 1, "a new talk")
	f.choose("Let's trade.")
	assert_eq(_closed(Npcs.despawn(f.state, &"smith")), 1, "the NPC is gone")
	assert_eq(f.player.trading_npc, 0)


func test_leaving_the_world_ends_the_trade() -> void:
	var friend: PlayerState = MapFixture.add_player(f.state, smith.position + Vector2(0, 16), 2)
	friend.trading_npc = smith.id
	assert_eq(_closed(Presence.leave(f.state, 2)), 1)
	assert_eq(f.state.away_players[2].trading_npc, 0)


func test_a_trade_counts_as_an_open_shop() -> void:
	f.player.inventory.add(&"coal", 5)
	f.player.position = smith.position + Vector2(0, 16)
	var index: int = ContentDB.shop(&"smith").entries.find_custom(func(e: Dictionary) -> bool:
		return ShopDef.sell_price(e) > 0 and ShopDef.entry_item(e) == &"copper_ore")
	f.player.inventory.add(&"copper_ore", 1)
	assert_eq(NpcFixture.rejection(f.run(TradeCommand.new(smith.id, index, 1, false))), "")
	assert_eq(f.player.trading_npc, smith.id)


func _trader_at_dusk() -> EntityState:
	var trader: EntityState = Npcs.spawn(f.state, Npcs.TRADER, Vector2i(24, 20))
	f.state.npcs[Npcs.TRADER].schedule_day = f.state.clock.day
	f.state.clock.tick_in_day = ClockState.ticks_at(ClockState.DUSK_HOUR) - 10
	f.player.position = trader.position + Vector2(0, 16)
	f.player.trading_npc = trader.id
	return trader


func test_the_trader_waits_for_a_trade_at_dusk() -> void:
	var trader: EntityState = _trader_at_dusk()
	f.step(200)
	assert_true(f.state.entities.has(trader.id), "still trading")
	f.run(CloseShopCommand.new())
	f.step()
	assert_false(f.state.entities.has(trader.id), "goes when the trade is over")


func test_the_trader_waits_no_longer_than_a_minute() -> void:
	var trader: EntityState = _trader_at_dusk()
	f.step(TraderSystem.LATE_TICKS + 5)
	assert_true(f.state.entities.has(trader.id), "just before")
	var events: Array[GameEvent] = f.step(10)
	assert_eq([_closed(events), f.state.entities.has(trader.id)], [1, false])


func test_a_late_trader_is_gone_in_the_morning() -> void:
	var trader: EntityState = _trader_at_dusk()
	f.step(20)
	f.state.clock.day += 1
	f.state.npcs[Npcs.TRADER].schedule_day = f.state.clock.day
	f.state.clock.tick_in_day = ClockState.ticks_at(6)
	f.step()
	assert_false(f.state.entities.has(trader.id))
