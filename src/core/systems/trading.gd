class_name Trading
extends RefCounted
## Trade rules (SPEC 4.11), used by TradeCommand and the trade window. Static; apply()
## changes state, check() is pure. Shop data: ShopDef (prices in its currency item,
## the `coin`; stock is unlimited).
##
## A trade of `count` (1..MAX_COUNT) of shop entry `entry_index` with NPC entity
## `npc_entity_id` needs: a living (not fainted) player; the NPC on the map within
## Npcs.DIALOGUE_RANGE_PX; the NPC has a shop (NpcDef.shop) and the entry exists;
## - buy: the entry is for sale (buy price > 0), the player holds price x count coins,
##   and the items fit once the coins are paid;
## - sell: the NPC buys it (sell price > 0), the player holds count of the item, and
##   the coins fit once the items are given.
## Prices: buy_price_for() (hearts make things cheaper, Friendship.price_for).
## A trade also gives a little friendship (Friendship.add_for_trade).
##
## An open shop is PlayerState.trading_npc: set by the open_shop dialogue action and by
## a trade, cleared (close(): `shop_closed` {npc}) by CloseShopCommand, by a new talk, when
## the player faints, leaves the world or is farther than Npcs.DIALOGUE_RANGE_PX, and
## when the NPC leaves the map. The NPC stands still meanwhile (Npcs.engaged_with).
## Atomic: all or nothing. Events: `traded` {npc, shop, item, count, buy, price (total
## coins)}, `items_gained` {items, source: "trade"} for what the player got,
## `inventory_changed`.

const MAX_COUNT: int = 999
const ITEM_SOURCE: String = "trade"


## The shop of NPC entity `entity_id`, or null.
static func shop_of(state: GameState, entity_id: int) -> ShopDef:
	var def: NpcDef = Npcs.def_of(Npcs.npc_entity(state, entity_id))
	return null if def == null or def.shop.is_empty() else ContentDB.shop(def.shop)


## Ids of the players whose open shop is that of entity `entity_id`, ascending.
static func trading_with(state: GameState, entity_id: int) -> Array[int]:
	var out: Array[int] = []
	if entity_id == 0:
		return out
	for player_id: int in state.players:
		if state.players[player_id].trading_npc == entity_id:
			out.append(player_id)
	out.sort()
	return out


## Closes `player`'s shop: `shop_closed` {npc} for the player. Changes state.
static func close(player: PlayerState) -> GameEvent:
	var npc_entity_id: int = player.trading_npc
	player.trading_npc = 0
	return GameEvent.new(&"shop_closed", {"npc": npc_entity_id}, player.id)


## Coins `player` pays NPC entity `npc_entity_id` for one of `entry`; 0 = not for sale.
static func buy_price_for(state: GameState, player: PlayerState, npc_entity_id: int, entry: Dictionary) -> int:
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	var hearts: int = 0 if entity == null else Friendship.hearts(player, entity.def_id)
	return Friendship.price_for(ShopDef.buy_price(entry), ShopDef.sell_price(entry), hearts)


## "" when the trade can happen, else the reason (class comment).
static func check(state: GameState, player_id: int, npc_entity_id: int, entry_index: int, count: int,
		buy: bool) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	if entity == null:
		return "no such npc"
	if not Npcs.in_dialogue_range(player, entity):
		return "out of reach"
	var shop: ShopDef = shop_of(state, npc_entity_id)
	if shop == null:
		return "does not trade"
	if entry_index < 0 or entry_index >= shop.entries.size():
		return "unknown entry"
	if count < 1 or count > MAX_COUNT:
		return "bad count"
	var entry: Dictionary = shop.entries[entry_index]
	var item_id: StringName = ShopDef.entry_item(entry)
	var trial: Inventory = player.inventory.copy()
	if buy:
		var price: int = buy_price_for(state, player, npc_entity_id, entry)
		if price <= 0:
			return "not for sale"
		if not trial.remove(shop.currency, price * count):
			return "not enough coins"
		if trial.add(item_id, count) > 0:
			return "inventory full"
	else:
		var price: int = ShopDef.sell_price(entry)
		if price <= 0:
			return "not bought here"
		if not trial.remove(item_id, count):
			return "not enough items"
		if trial.add(shop.currency, price * count) > 0:
			return "inventory full"
	return ""


## Makes the trade. Call only when check() returned "". Changes state.
static func apply(state: GameState, player_id: int, npc_entity_id: int, entry_index: int, count: int,
		buy: bool) -> Array[GameEvent]:
	var player: PlayerState = state.players[player_id]
	var shop: ShopDef = shop_of(state, npc_entity_id)
	var entry: Dictionary = shop.entries[entry_index]
	var item_id: StringName = ShopDef.entry_item(entry)
	var each: int = buy_price_for(state, player, npc_entity_id, entry) if buy else ShopDef.sell_price(entry)
	var price: int = each * count
	player.trading_npc = npc_entity_id
	var gained: Dictionary = {}
	if buy:
		player.inventory.remove(shop.currency, price)
		player.inventory.add(item_id, count)
		gained[item_id] = count
	else:
		player.inventory.remove(item_id, count)
		player.inventory.add(shop.currency, price)
		gained[shop.currency] = price
	var events: Array[GameEvent] = [
		GameEvent.new(&"traded", {"npc": npc_entity_id, "shop": shop.id, "item": item_id, "count": count,
				"buy": buy, "price": price}, player_id),
		GameEvent.new(&"items_gained", {"items": gained, "source": ITEM_SOURCE}, player_id),
		GameEvent.new(&"inventory_changed", {}, player_id),
	]
	var entity: EntityState = Npcs.npc_entity(state, npc_entity_id)
	events.append_array(Friendship.add_for_trade(player, entity.def_id, price, state.clock.day))
	return events
