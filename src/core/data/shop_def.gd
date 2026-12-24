class_name ShopDef
extends Resource
## What an NPC trades (SPEC 4.11). Instances are data: data/shops/<id>.tres, loaded and
## validated by ContentDB. Rules live in Trading.
##
## Prices are in `currency` (an item; the game's money is the `coin` item: players get
## coins by selling, from quest rewards and from some enemies' loot). Each entry is
## {"item": StringName, "buy": int, "sell": int}: `buy` = coins the player pays for one
## (0 = the NPC does not sell it), `sell` = coins the player gets for one (0 = the NPC
## does not buy it). Stock is unlimited.

## The game's money, also what quests and jobs pay with.
const MONEY: StringName = &"coin"

## Unique id; also the file name (data/shops/<id>.tres).
@export var id: StringName = &""
## Item id paid and received.
@export var currency: StringName = &"coin"
@export var entries: Array[Dictionary] = []


static func entry_item(entry: Dictionary) -> StringName:
	return SerialUtil.to_string_name(entry.get("item"))


## Coins the player pays per item; 0 = not for sale.
static func buy_price(entry: Dictionary) -> int:
	return maxi(SerialUtil.to_int(entry.get("buy"), 0), 0)


## Coins the player gets per item; 0 = the NPC does not buy it.
static func sell_price(entry: Dictionary) -> int:
	return maxi(SerialUtil.to_int(entry.get("sell"), 0), 0)


## Problems with this definition's values (empty when valid). Item ids are checked by
## ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if currency.is_empty():
		out.append("currency is empty")
	if entries.is_empty():
		out.append("no entries")
	for i: int in entries.size():
		var e: Dictionary = entries[i]
		var item_id: StringName = entry_item(e)
		if item_id.is_empty():
			out.append("entry %d: item is empty" % i)
		elif item_id == currency:
			out.append("entry %d: trades the currency itself" % i)
		if SerialUtil.to_int(e.get("buy"), 0) < 0 or SerialUtil.to_int(e.get("sell"), 0) < 0:
			out.append("entry %d: negative price" % i)
		if buy_price(e) == 0 and sell_price(e) == 0:
			out.append("entry %d: neither bought nor sold" % i)
		if buy_price(e) > 0 and sell_price(e) > buy_price(e):
			out.append("entry %d: sells back for more than it costs" % i)
	return out
