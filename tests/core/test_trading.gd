extends TestCase
## Trading (task 18): buying and selling for coins, and every rejection.

var f: NpcFixture
var p: PlayerState
var smith: EntityState


func before_each() -> void:
	f = NpcFixture.new()
	f.freeze_npcs()
	p = f.player
	smith = f.npc(&"smith")
	p.position = smith.position + Vector2(0, 16)


static func _entry(shop_id: StringName, item_id: StringName) -> int:
	var shop: ShopDef = ContentDB.shop(shop_id)
	for i: int in shop.entries.size():
		if ShopDef.entry_item(shop.entries[i]) == item_id:
			return i
	return -1


func _trade(item_id: StringName, count: int, buy: bool) -> Array[GameEvent]:
	return f.run(TradeCommand.new(smith.id, _entry(&"smith", item_id), count, buy))


func test_buy() -> void:
	var price: int = ShopDef.buy_price(ContentDB.shop(&"smith").entries[_entry(&"smith", &"iron_bar")])
	p.inventory.add(&"coin", price * 3 + 1)
	var events: Array[GameEvent] = _trade(&"iron_bar", 3, true)
	assert_eq(NpcFixture.rejection(events), "")
	assert_eq(p.inventory.count_of(&"iron_bar"), 3)
	assert_eq(p.inventory.count_of(&"coin"), 1, "paid")
	var types: Array = events.map(func(e: GameEvent) -> StringName: return e.type)
	assert_eq(types, [&"traded", &"items_gained", &"inventory_changed", &"friendship_changed"])
	assert_eq(events[0].data, {"npc": smith.id, "shop": &"smith", "item": &"iron_bar", "count": 3, "buy": true,
			"price": price * 3})
	assert_eq(events[1].data, {"items": {&"iron_bar": 3}, "source": "trade"})


func test_sell() -> void:
	p.inventory.add(&"troll_tusk", 2)
	var events: Array[GameEvent] = _trade(&"troll_tusk", 2, false)
	assert_eq(NpcFixture.rejection(events), "")
	assert_eq(p.inventory.count_of(&"troll_tusk"), 0)
	assert_eq(p.inventory.count_of(&"coin"), 60, "2 x 30")
	assert_eq(events[0].data["price"], 60)
	assert_eq(events[1].data, {"items": {&"coin": 60}, "source": "trade"})


func test_rejections() -> void:
	p.inventory.add(&"coin", 5)
	assert_eq(NpcFixture.rejection(_trade(&"iron_bar", 1, true)), "not enough coins")
	assert_eq(NpcFixture.rejection(_trade(&"troll_tusk", 1, true)), "not for sale", "the smith only buys tusks")
	assert_eq(NpcFixture.rejection(_trade(&"copper_bar", 1, false)), "not enough items")
	assert_eq(NpcFixture.rejection(f.run(TradeCommand.new(smith.id, 999, 1, true))), "unknown entry")
	assert_eq(NpcFixture.rejection(f.run(TradeCommand.new(smith.id, -1, 1, true))), "unknown entry")
	assert_eq(NpcFixture.rejection(_trade(&"coal", 0, true)), "bad count")
	assert_eq(NpcFixture.rejection(_trade(&"coal", Trading.MAX_COUNT + 1, true)), "bad count")
	assert_eq(NpcFixture.rejection(f.run(TradeCommand.new(f.npc(&"hermit").id, 0, 1, true))), "out of reach")
	p.position = f.npc(&"hermit").position + Vector2(0, 16)
	assert_eq(NpcFixture.rejection(f.run(TradeCommand.new(f.npc(&"hermit").id, 0, 1, true))), "does not trade")
	p.position = smith.position + Vector2(0, 60)
	assert_eq(NpcFixture.rejection(_trade(&"coal", 1, true)), "out of reach", "beyond the dialogue range")
	p.position = smith.position + Vector2(0, 40)
	assert_eq(NpcFixture.rejection(_trade(&"coal", 1, true)), "", "within 48 px is fine")
	assert_eq(NpcFixture.rejection(f.run(TradeCommand.new(9999, 0, 1, true))), "no such npc")
	p.fainted = true
	assert_eq(TradeCommand.new(smith.id, 0, 1, true).validate(f.state), "player fainted")
	p.fainted = false
	assert_eq(p.inventory.count_of(&"coin"), 2, "only the accepted coal was paid for")


func test_full_inventory() -> void:
	# Buying: every slot taken, the coins' stack stays: no room for the bars.
	for i: int in Inventory.SIZE - 1:
		p.inventory.set_slot(i, ItemStack.new(&"iron_sword", 1))
	p.inventory.set_slot(Inventory.SIZE - 1, ItemStack.new(&"coin", 500))
	assert_eq(NpcFixture.rejection(_trade(&"iron_bar", 1, true)), "inventory full")
	# Paying with the whole coin stack frees its slot: that works.
	p.inventory.set_slot(Inventory.SIZE - 1, ItemStack.new(&"coin", 18))
	assert_eq(NpcFixture.rejection(_trade(&"iron_bar", 1, true)), "", "the coins' slot takes the bar")
	assert_eq(p.inventory.count_of(&"iron_bar"), 1)
	# Selling part of a stack with no slot for the coins.
	p.inventory.set_slot(Inventory.SIZE - 1, ItemStack.new(&"bone", 10))
	assert_eq(NpcFixture.rejection(_trade(&"bone", 5, false)), "inventory full")
	assert_eq(NpcFixture.rejection(_trade(&"bone", 10, false)), "", "the whole stack frees its slot")
	assert_eq(p.inventory.count_of(&"coin"), 10)


func test_command_round_trip() -> void:
	var cmd: Command = Command.from_dict(TradeCommand.new(12, 3, 7, false).to_dict())
	assert_true(cmd is TradeCommand)
	var t: TradeCommand = cmd
	assert_eq([t.npc_entity_id, t.entry_index, t.count, t.buy], [12, 3, 7, false])
