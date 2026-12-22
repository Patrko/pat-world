extends TestCase
## ItemInfo (task 10): tooltip text lines (name highlighted, category muted, key stats)
## and the tooltip's placement beside its slot.

const SCREEN: Vector2i = Vector2i(480, 270)


func _lines(item_id: StringName, data: Dictionary = {}) -> Array[Dictionary]:
	return ItemInfo.tooltip_lines(ItemStack.new(item_id, 1, data))


func _texts(lines: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for line: Dictionary in lines:
		out.append(str(line["text"]))
	return out


func test_name_and_category_lines() -> void:
	var lines: Array[Dictionary] = _lines(&"wood")
	assert_eq(_texts(lines), ["Wood", "Resource"], "no stats for a resource")
	assert_eq(lines[0]["style"], ItemInfo.STYLE_TITLE, "name in the highlight color")
	assert_eq(lines[1]["style"], ItemInfo.STYLE_MUTED, "category muted")


func test_weapon_and_ranged_lines() -> void:
	assert_eq(_texts(_lines(&"iron_sword")), ["Iron Sword", "Weapon", "Damage 18"])
	assert_eq(_texts(_lines(&"bow")), ["Bow", "Weapon", "Damage 8", "Ammo: Arrow"])
	var styles: Array[StringName] = []
	for line: Dictionary in _lines(&"bow"):
		styles.append(SerialUtil.to_string_name(line["style"]))
	assert_eq(styles, [ItemInfo.STYLE_TITLE, ItemInfo.STYLE_MUTED, ItemInfo.STYLE_NORMAL, ItemInfo.STYLE_NORMAL])


func test_tool_tier_only_for_axes_and_pickaxes() -> void:
	assert_eq(_texts(_lines(&"stone_axe")), ["Stone Axe", "Tool", "Tool tier 2", "Damage 4"])
	var hoe: Array[String] = _texts(_lines(&"hoe"))
	assert_eq(hoe.slice(0, 2), ["Hoe", "Tool"])
	assert_false(hoe.has("Tool tier %d" % ContentDB.item(&"hoe").tool_tier), "no tier line for a hoe")


func test_armor_shield_food_and_healing_lines() -> void:
	assert_eq(_texts(_lines(&"iron_armor")), ["Iron Armor", "Armor", "Defense 7"])
	assert_eq(_texts(_lines(&"iron_shield")), ["Iron Shield", "Armor", "Defense 5", "Blocks 70%"])
	assert_eq(_texts(_lines(&"fur_armor")), ["Fur Armor", "Armor", "Defense 5", "Warmth 1"], "warm clothing says so")
	assert_eq(_texts(_lines(&"cooked_meat")), ["Cooked Meat", "Food", "Food +30", "Health +5"])
	assert_eq(_texts(_lines(&"bandage")), ["Bandage", "Misc", "Health +25"])


func test_watering_can_shows_water_left() -> void:
	var full: Array[String] = _texts(ItemInfo.tooltip_lines(Farming.make_can(3)))
	assert_true(full.has("Water 3/%d" % Farming.CAN_USES), "full can: %s" % str(full))
	var empty: Array[String] = _texts(ItemInfo.tooltip_lines(Farming.make_can(0)))
	assert_true(empty.has("Water 0/%d" % Farming.CAN_USES), "empty can: %s" % str(empty))


func test_unknown_item_and_null() -> void:
	assert_eq(_texts(_lines(&"no_such_item")), ["no_such_item"])
	assert_true(ItemInfo.tooltip_lines(null).is_empty())
	assert_eq(ItemInfo.icon_of(&"watering_can"), ContentDB.item(&"watering_can").icon)
	assert_eq(ItemInfo.icon_of(&"no_such_item"), &"no_such_item")
	assert_eq(ItemInfo.name_of(&"iron_bar"), ContentDB.item(&"iron_bar").display_name)


func test_tooltip_sits_right_of_the_slot() -> void:
	var slot: Rect2i = Rect2i(100, 120, 18, 18)
	assert_eq(ItemInfo.tooltip_position(slot, Vector2i(60, 30), SCREEN), Vector2i(120, 120))


func test_tooltip_flips_left_at_the_right_edge() -> void:
	var slot: Rect2i = Rect2i(430, 120, 18, 18)
	assert_eq(ItemInfo.tooltip_position(slot, Vector2i(60, 30), SCREEN), Vector2i(368, 120))


func test_tooltip_stays_on_screen() -> void:
	var low: Rect2i = Rect2i(100, 260, 18, 18)
	assert_eq(ItemInfo.tooltip_position(low, Vector2i(60, 30), SCREEN), Vector2i(120, 238), "lifted above the bottom")
	var huge: Vector2i = Vector2i(500, 300)
	assert_eq(ItemInfo.tooltip_position(Rect2i(10, 10, 18, 18), huge, SCREEN), Vector2i(2, 2), "too big: top-left margin")
