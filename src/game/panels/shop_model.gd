class_name ShopModel
extends RefCounted
## Pure helpers behind the trade window (task 19a, SPEC 4.11). Static and node-free:
## built from ShopDef and Trading.check() (the core rules), never changes state.
## Results are plain Dictionaries, so the window can compare two with == and redraw
## only when something changed.
##
## view(): the shop of the NPC a player trades with: the player's coins, the Buy column
## (entries the NPC sells: buy price > 0) and the Sell column (entries it buys: sell
## price > 0), both in the shop's order. Each row has the price per item, how many the
## player holds, and one button per COUNTS entry, enabled when Trading.check() passes
## for that count, else disabled with its reason (first letter capitalized, e.g. "Not
## enough coins", "Inventory full", "Out of reach").

## Trade button counts, left to right.
const COUNTS: Array[int] = [1, 5]


## {npc (entity id), npc_id, shop, title (NPC name), currency, coins, buy: [row],
## sell: [row], points (friendship), mood (Portraits face)} (rows: row()); {} when there is
## no such player or the NPC has no shop.
static func view(state: GameState, player_id: int, npc_entity_id: int) -> Dictionary:
	var shop: ShopDef = Trading.shop_of(state, npc_entity_id)
	if shop == null or not state.players.has(player_id):
		return {}
	var player: PlayerState = state.players[player_id]
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	var def: NpcDef = Npcs.def_of(entity)
	var buy: Array = []
	var sell: Array = []
	for i: int in shop.entries.size():
		var entry: Dictionary = shop.entries[i]
		if ShopDef.buy_price(entry) > 0:
			buy.append(row(state, player_id, npc_entity_id, shop, i, true))
		if ShopDef.sell_price(entry) > 0:
			sell.append(row(state, player_id, npc_entity_id, shop, i, false))
	return {
		"npc": npc_entity_id,
		"npc_id": entity.def_id,
		"shop": shop.id,
		"title": def.display_name if def != null else String(shop.id),
		"currency": shop.currency,
		"coins": player.inventory.count_of(shop.currency),
		"buy": buy,
		"sell": sell,
		"points": Friendship.points(player, entity.def_id),
		"mood": PortraitMood.mood_of(null, entity, &""),
	}


## One column row: {entry (index in ShopDef.entries), item_id, name, icon, price (per
## item; what this player pays, cheaper for friends), full_price (what others pay), have
## (count held), buy: bool, buttons: [{count, enabled, reason}] (COUNTS order)}.
static func row(state: GameState, player_id: int, npc_entity_id: int, shop: ShopDef, entry_index: int,
		buy: bool) -> Dictionary:
	var entry: Dictionary = shop.entries[entry_index]
	var item_id: StringName = ShopDef.entry_item(entry)
	var buttons: Array = []
	for count: int in COUNTS:
		var reason: String = Trading.check(state, player_id, npc_entity_id, entry_index, count, buy)
		buttons.append({"count": count, "enabled": reason.is_empty(), "reason": CraftingModel.reason_text(reason)})
	return {
		"entry": entry_index,
		"item_id": item_id,
		"name": ItemInfo.name_of(item_id),
		"icon": ItemInfo.icon_of(item_id),
		"price": Trading.buy_price_for(state, state.players[player_id], npc_entity_id, entry) if buy \
				else ShopDef.sell_price(entry),
		"full_price": ShopDef.buy_price(entry) if buy else ShopDef.sell_price(entry),
		"have": state.players[player_id].inventory.count_of(item_id),
		"buy": buy,
		"buttons": buttons,
	}


## `rows` (view()'s Sell column) in the order the window shows them when it opens: what the
## player holds first, then the rest, both in shop order. As entry indices.
static func sell_order(rows: Array) -> Array[int]:
	var held: Array[int] = []
	var rest: Array[int] = []
	for shop_row: Dictionary in rows:
		(held if SerialUtil.to_int(shop_row.get("have"), 0) > 0 else rest).append(SerialUtil.to_int(shop_row.get("entry"), -1))
	return held + rest


## `rows` in the order `entries` (sell_order()); rows that are not in it come last.
static func ordered(rows: Array, entries: Array[int]) -> Array:
	var out: Array = []
	for entry: int in entries:
		out.append_array(rows.filter(func(shop_row: Dictionary) -> bool: return shop_row["entry"] == entry))
	out.append_array(rows.filter(func(shop_row: Dictionary) -> bool: return not entries.has(shop_row["entry"])))
	return out


## The TradeCommand of `shop_row`'s button for `count` items with NPC `npc_entity_id`.
static func trade_command(shop_row: Dictionary, count: int, npc_entity_id: int, player_id: int) -> TradeCommand:
	var cmd: TradeCommand = TradeCommand.new(npc_entity_id, SerialUtil.to_int(shop_row.get("entry"), -1), count,
			SerialUtil.to_bool(shop_row.get("buy"), true))
	cmd.player_id = player_id
	return cmd


## What a button does, for the hint line: "Buy 5 Arrows for 10 coins" / "Sell 1 Bone
## for 1 coin" (more than one: the plural name, QuestLogModel.plural()).
static func action_text(shop_row: Dictionary, count: int) -> String:
	var total: int = SerialUtil.to_int(shop_row.get("price"), 0) * count
	var verb: String = "Buy" if SerialUtil.to_bool(shop_row.get("buy"), true) else "Sell"
	var item_name: String = str(shop_row.get("name", ""))
	if count > 1:
		item_name = QuestLogModel.plural(item_name)
	return "%s %d %s for %s" % [verb, count, item_name, coins_text(total)]


## "1 coin" / "N coins".
static func coins_text(amount: int) -> String:
	return "%d coin%s" % [amount, "" if amount == 1 else "s"]


## Hint line for `shop_row`'s button `count`: its reason when disabled, else
## action_text(). "" for a count the row has no button for.
static func button_hint(shop_row: Dictionary, count: int) -> String:
	for button: Dictionary in shop_row.get("buttons", []):
		if SerialUtil.to_int(button.get("count"), 0) != count:
			continue
		if SerialUtil.to_bool(button.get("enabled"), false):
			return action_text(shop_row, count)
		return str(button.get("reason", ""))
	return ""
