extends TestCase
## Trade window (task 19a): ShopModel (columns, prices, what the player holds, button
## states with Trading's reasons, the TradeCommand, hint texts) and the ShopPanel view
## (rows bound in place, buttons, coin count).

const TRADER_TILE: Vector2i = Vector2i(12, 10) # right of the player (fixture start)
const BANDAGE: int = 1 # trader entry indices (data/shops/trader.tres)
const ARMOR: int = 6
const PELT: int = 8
const TUSK: int = 10

var _fx: NpcFixture
var _trader: EntityState


func before_each() -> void:
	_fx = NpcFixture.new()
	_fx.freeze_npcs()
	_trader = Npcs.spawn(_fx.state, Npcs.TRADER, TRADER_TILE)
	_fx.player.inventory.set_slot(0, ItemStack.new(&"coin", 10))
	_fx.player.inventory.set_slot(1, ItemStack.new(&"wolf_pelt", 3))


func _row(view: Dictionary, column: String, entry: int) -> Dictionary:
	for row: Dictionary in view.get(column, []):
		if row["entry"] == entry:
			return row
	return {}


func _button(row: Dictionary, count: int) -> Dictionary:
	for button: Dictionary in row.get("buttons", []):
		if button["count"] == count:
			return button
	return {}


func test_columns_follow_the_shop() -> void:
	var view: Dictionary = ShopModel.view(_fx.state, 1, _trader.id)
	var shop: ShopDef = ContentDB.shop(&"trader")
	assert_eq(view["title"], "Wandering Trader")
	assert_eq(view["currency"], &"coin")
	assert_eq(view["coins"], 10)
	var buy_entries: Array[int] = []
	var sell_entries: Array[int] = []
	for i: int in shop.entries.size():
		if ShopDef.buy_price(shop.entries[i]) > 0:
			buy_entries.append(i)
		if ShopDef.sell_price(shop.entries[i]) > 0:
			sell_entries.append(i)
	var shown_buy: Array[int] = []
	for row: Dictionary in view["buy"]:
		shown_buy.append(row["entry"])
		assert_true(row["buy"])
	var shown_sell: Array[int] = []
	for row: Dictionary in view["sell"]:
		shown_sell.append(row["entry"])
		assert_false(row["buy"])
	assert_eq(shown_buy, buy_entries, "Buy: what the NPC sells, in shop order")
	assert_eq(shown_sell, sell_entries, "Sell: what the NPC buys")
	assert_eq(ShopModel.view(_fx.state, 1, _fx.npc(&"hermit").id), {}, "the Hermit has no shop")
	assert_eq(ShopModel.view(_fx.state, 7, _trader.id), {}, "unknown player")


func test_rows_have_names_icons_prices_and_counts() -> void:
	var view: Dictionary = ShopModel.view(_fx.state, 1, _trader.id)
	var bandage: Dictionary = _row(view, "buy", BANDAGE)
	assert_eq(bandage["item_id"], &"bandage")
	assert_eq(bandage["name"], "Bandage")
	assert_eq(bandage["icon"], ContentDB.item(&"bandage").icon)
	assert_eq(bandage["price"], 6, "buy price")
	assert_eq(bandage["have"], 0)
	var pelt: Dictionary = _row(view, "sell", PELT)
	assert_eq(pelt["price"], 5, "sell price")
	assert_eq(pelt["have"], 3)
	assert_eq(_row(view, "buy", TUSK), {}, "tusks are not for sale")


func test_buttons_follow_trading_rules() -> void:
	var view: Dictionary = ShopModel.view(_fx.state, 1, _trader.id)
	var bandage: Dictionary = _row(view, "buy", BANDAGE)
	assert_true(_button(bandage, 1)["enabled"], "6 of 10 coins")
	assert_false(_button(bandage, 5)["enabled"], "30 coins needed")
	assert_eq(_button(bandage, 5)["reason"], "Not enough coins")
	var pelt: Dictionary = _row(view, "sell", PELT)
	assert_true(_button(pelt, 1)["enabled"])
	assert_false(_button(pelt, 5)["enabled"], "3 held")
	assert_eq(_button(pelt, 5)["reason"], "Not enough items")
	_fx.player.position += Vector2(80, 0)
	view = ShopModel.view(_fx.state, 1, _trader.id)
	assert_eq(_button(_row(view, "buy", BANDAGE), 1)["reason"], "Out of reach", "walked off")
	_fx.player.position -= Vector2(80, 0)
	_fx.player.fainted = true
	view = ShopModel.view(_fx.state, 1, _trader.id)
	assert_eq(_button(_row(view, "sell", PELT), 1)["reason"], "Player fainted")


func test_trade_command_buys_through_the_core() -> void:
	var view: Dictionary = ShopModel.view(_fx.state, 1, _trader.id)
	var cmd: TradeCommand = ShopModel.trade_command(_row(view, "buy", BANDAGE), 1, _trader.id, 1)
	assert_eq(cmd.npc_entity_id, _trader.id)
	assert_eq(cmd.entry_index, BANDAGE)
	assert_eq(cmd.count, 1)
	assert_true(cmd.buy)
	assert_eq(cmd.player_id, 1)
	assert_eq(NpcFixture.rejection(_fx.run(cmd)), "")
	assert_eq(_fx.player.inventory.count_of(&"bandage"), 1)
	assert_eq(_fx.player.inventory.count_of(&"coin"), 4)
	var sell: TradeCommand = ShopModel.trade_command(_row(view, "sell", PELT), 1, _trader.id, 1)
	assert_false(sell.buy)
	_fx.run(sell)
	assert_eq(_fx.player.inventory.count_of(&"coin"), 9, "+5 for a pelt")


func test_hint_texts() -> void:
	var view: Dictionary = ShopModel.view(_fx.state, 1, _trader.id)
	var bandage: Dictionary = _row(view, "buy", BANDAGE)
	assert_eq(ShopModel.action_text(bandage, 1), "Buy 1 Bandage for 6 coins")
	assert_eq(ShopModel.action_text(bandage, 5), "Buy 5 Bandages for 30 coins", "plural")
	assert_eq(ShopModel.action_text(_row(view, "sell", PELT), 1), "Sell 1 Wolf Pelt for 5 coins")
	assert_eq(ShopModel.coins_text(1), "1 coin")
	assert_eq(ShopModel.coins_text(0), "0 coins")
	assert_eq(ShopModel.button_hint(bandage, 1), "Buy 1 Bandage for 6 coins", "enabled: what it does")
	assert_eq(ShopModel.button_hint(bandage, 5), "Not enough coins", "disabled: why")
	assert_eq(ShopModel.button_hint(bandage, 3), "", "no such button")


func test_panel_binds_rows_and_sends_trades() -> void:
	var panel: ShopPanel = ShopPanel.new()
	var sent: Array[Command] = []
	panel.command_requested.connect(func(cmd: Command) -> void: sent.append(cmd))
	panel.set_npc(_trader.id)
	panel.bind(_fx.state)
	assert_eq(panel.title_label.text, "Wandering Trader")
	assert_eq(panel.coins_label.text, "10")
	var view: Dictionary = panel.view()
	assert_eq(panel.lists[true].get_child_count(), view["buy"].size(), "one Buy row per entry")
	assert_eq(panel.lists[false].get_child_count(), view["sell"].size())
	var x1: Button = panel.button("b%d" % BANDAGE, 1)
	var x5: Button = panel.button("b%d" % BANDAGE, 5)
	if not assert_not_null(x1) or not assert_not_null(x5):
		panel.free()
		return
	assert_false(x1.disabled)
	assert_true(x5.disabled)
	assert_eq(x5.tooltip_text, "Not enough coins")
	var armor_price: Label = panel.row_widgets["b%d" % ARMOR]["price"]
	assert_eq(armor_price.theme_type_variation, &"LabelWarning", "unaffordable price in red")
	x1.pressed.emit()
	assert_eq(sent.size(), 1)
	if sent.size() == 1 and assert_true(sent[0] is TradeCommand):
		_fx.run(sent[0])
	var row_node: Node = panel.row_widgets["b%d" % BANDAGE]["row"]
	panel.bind(_fx.state)
	assert_eq(panel.coins_label.text, "4", "coins update")
	assert_eq(panel.row_widgets["b%d" % BANDAGE]["row"], row_node, "rows updated in place")
	assert_true(panel.button("b%d" % BANDAGE, 1).disabled, "4 coins left: not enough")
	panel.hover_button("b%d" % BANDAGE, 1)
	assert_eq(panel.hint_label.text, "Not enough coins")
	panel.hover_button("", 0)
	assert_eq(panel.hint_label.text, ShopPanel.HINT_IDLE)
	panel.free()


## Entries of the panel's Sell rows from top to bottom, as shown.
func _shown_sell(panel: ShopPanel) -> Array[int]:
	var out: Array[int] = []
	for row: Node in panel.lists[false].get_children():
		out.append(String(row.name).trim_prefix("Row_s").to_int())
	return out


func test_sell_starts_with_what_the_player_has() -> void:
	_fx.player.inventory.set_slot(2, ItemStack.new(&"troll_tusk", 1))
	var in_shop_order: Array[int] = []
	for row: Dictionary in ShopModel.view(_fx.state, 1, _trader.id)["sell"]:
		in_shop_order.append(row["entry"])
	var panel: ShopPanel = ShopPanel.new()
	panel.set_npc(_trader.id)
	panel.bind(_fx.state)
	var opened: Array[int] = _shown_sell(panel)
	assert_eq(opened.slice(0, 2), [PELT, TUSK] as Array[int], "held first, in shop order")
	assert_eq(opened.slice(2), in_shop_order.filter(func(e: int) -> bool: return e != PELT and e != TUSK), "then the rest")
	assert_eq((panel.row_widgets["s%d" % PELT]["name"] as Label).theme_type_variation, &"")
	assert_eq((panel.row_widgets["s%d" % opened[2]]["name"] as Label).theme_type_variation, &"LabelMuted", "dimmed")
	# Every button trades the row it stands in.
	var sent: Array[Command] = []
	panel.command_requested.connect(func(cmd: Command) -> void: sent.append(cmd))
	for i: int in opened.size():
		(panel.lists[false].get_child(i).get_node("X1") as Button).pressed.emit()
		assert_eq((sent[-1] as TradeCommand).entry_index, opened[i])
		assert_false((sent[-1] as TradeCommand).buy)
	# Selling the last one does not move anything, nor does getting something new.
	_fx.run(sent[1])
	assert_eq(_fx.player.inventory.count_of(&"troll_tusk"), 0, "the tusk is sold")
	assert_eq(_fx.player.inventory.count_of(&"wolf_pelt"), 3)
	_fx.player.inventory.set_slot(3, ItemStack.new(ShopDef.entry_item(ContentDB.shop(&"trader").entries[opened[-1]]), 1))
	panel.bind(_fx.state)
	assert_eq(_shown_sell(panel), opened, "the order stays while the shop is open")
	panel.start()
	panel.bind(_fx.state)
	assert_eq(_shown_sell(panel).slice(0, 2), [PELT, opened[-1]] as Array[int], "opened again: put in order")
	panel.free()
