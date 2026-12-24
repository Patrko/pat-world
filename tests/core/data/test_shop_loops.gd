extends TestCase
## No way to earn endless money: nothing that can be bought (or made only from bought things)
## sells for more than it costs, with every friend's discount and in every shop.

const HEARTS: int = Friendship.MAX_HEARTS


func test_buying_crafting_and_selling_never_pays() -> void:
	var costs: Dictionary[StringName, float] = _cheapest()
	var profits: Array[String] = []
	for shop_id: StringName in ContentDB.shop_ids():
		for entry: Dictionary in ContentDB.shop(shop_id).entries:
			var item_id: StringName = ShopDef.entry_item(entry)
			if costs.has(item_id) and float(ShopDef.sell_price(entry)) > costs[item_id]:
				profits.append("%s: %s costs %.1f, sells for %d" % [shop_id, item_id, costs[item_id], ShopDef.sell_price(entry)])
	assert_eq(profits, [] as Array[String])
	assert_true(costs.has(&"bomb") and costs.has(&"mana_crystal"))


## Item -> the lowest number of coins that gets one, for everything money alone can get.
func _cheapest() -> Dictionary[StringName, float]:
	var costs: Dictionary[StringName, float] = {}
	for shop_id: StringName in ContentDB.shop_ids():
		for entry: Dictionary in ContentDB.shop(shop_id).entries:
			var price: int = ShopDef.buy_price(entry)
			if price > 0:
				var item_id: StringName = ShopDef.entry_item(entry)
				var cheap: int = Friendship.price_for(price, ShopDef.sell_price(entry), HEARTS)
				costs[item_id] = minf(costs.get(item_id, INF), float(cheap))
	var changed: bool = true
	while changed:
		changed = false
		for recipe_id: StringName in ContentDB.recipe_ids():
			var recipe: RecipeDef = ContentDB.recipe(recipe_id)
			var total: float = 0.0
			for input: StringName in recipe.inputs:
				total += costs.get(input, INF) * float(recipe.inputs[input])
			total /= float(recipe.output_count)
			if total < costs.get(recipe.output, INF) - 0.0001:
				costs[recipe.output] = total
				changed = true
	return costs


func test_rare_finds_have_buyers() -> void:
	for wanted: Array in [[&"golden_fish", 60], [&"truffle", 15], [&"star_shard", 10], [&"obsidian", 5]]:
		var best: int = 0
		for shop_id: StringName in ContentDB.shop_ids():
			for entry: Dictionary in ContentDB.shop(shop_id).entries:
				if ShopDef.entry_item(entry) == wanted[0]:
					best = maxi(best, ShopDef.sell_price(entry))
		assert_true(best >= wanted[1], "%s: %d" % [wanted[0], best])


func test_the_alchemist_sells_potions_and_bombs() -> void:
	var sold: Array[StringName] = []
	for entry: Dictionary in ContentDB.shop(&"alchemist").entries:
		if ShopDef.buy_price(entry) > 0:
			sold.append(ShopDef.entry_item(entry))
	for item_id: StringName in [&"speed_potion", &"strength_potion", &"fire_potion", &"invisibility_potion",
			&"giant_potion", &"bomb", &"sulfur", &"mana_crystal"]:
		assert_true(sold.has(item_id), String(item_id))
