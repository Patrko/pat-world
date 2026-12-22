class_name ItemInfo
extends RefCounted
## Item display helpers for the panels (task 10): icon key, name, the tooltip's lines
## and its placement. Static and pure (reads ItemDefs via ContentDB).
##
## Tooltip lines, in order: the name (STYLE_TITLE, highlight color), the category
## (STYLE_MUTED), then the key stats that apply, one per line (STYLE_NORMAL): tool tier
## (axes and pickaxes), watering can water left, damage, ammo, defense, block share,
## warmth, food and health restored.

const STYLE_TITLE: StringName = &"title"
const STYLE_MUTED: StringName = &"muted"
const STYLE_NORMAL: StringName = &"normal"
## Pixels between a tooltip and its slot, and kept free at the screen edge.
const TOOLTIP_GAP: int = 2
const TOOLTIP_TIER_KINDS: Array[StringName] = [&"axe", &"pickaxe"]


## Icon key of `item_id` (ItemDef.icon; the id itself for an unknown item).
static func icon_of(item_id: StringName) -> StringName:
	var def: ItemDef = ContentDB.item(item_id)
	return def.icon if def != null and not def.icon.is_empty() else item_id


## Display name of `item_id` (the id itself for an unknown item).
static func name_of(item_id: StringName) -> String:
	var def: ItemDef = ContentDB.item(item_id)
	return def.display_name if def != null else String(item_id)


## Category text of `def`: the category with a capital first letter ("Weapon").
static func category_text(def: ItemDef) -> String:
	return String(def.category).capitalize()


## Tooltip lines for `stack`: [{text: String, style: STYLE_*}]; empty for null.
static func tooltip_lines(stack: ItemStack) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if stack == null:
		return out
	var def: ItemDef = ContentDB.item(stack.item_id)
	if def == null:
		out.append(_line(String(stack.item_id), STYLE_TITLE))
		return out
	out.append(_line(def.display_name, STYLE_TITLE))
	out.append(_line(category_text(def), STYLE_MUTED))
	if TOOLTIP_TIER_KINDS.has(def.tool_kind):
		out.append(_line("Tool tier %d" % def.tool_tier, STYLE_NORMAL))
	if Farming.is_can(stack):
		out.append(_line("Water %d/%d" % [Farming.can_uses(stack), Farming.CAN_USES], STYLE_NORMAL))
	if def.damage > 0:
		out.append(_line("Damage %d" % def.damage, STYLE_NORMAL))
	if not def.ammo_item.is_empty():
		out.append(_line("Ammo: %s" % name_of(def.ammo_item), STYLE_NORMAL))
	if def.defense > 0:
		out.append(_line("Defense %d" % def.defense, STYLE_NORMAL))
	if def.block_fraction > 0.0:
		out.append(_line("Blocks %d%%" % roundi(def.block_fraction * 100.0), STYLE_NORMAL))
	if def.warmth > 0:
		out.append(_line("Warmth %d" % def.warmth, STYLE_NORMAL))
	if def.food_value > 0.0:
		out.append(_line("Food +%d" % roundi(def.food_value), STYLE_NORMAL))
	if def.heal_value > 0:
		out.append(_line("Health +%d" % def.heal_value, STYLE_NORMAL))
	return out


## Top-left of a tooltip of `size` for the slot at `anchor` (screen rect) on a screen of
## `screen`: right of the slot, top-aligned, TOOLTIP_GAP px away; left of it when it
## would leave the screen; then kept TOOLTIP_GAP px inside the screen. Whole pixels.
static func tooltip_position(anchor: Rect2i, size: Vector2i, screen: Vector2i) -> Vector2i:
	var x: int = anchor.end.x + TOOLTIP_GAP
	if x + size.x > screen.x - TOOLTIP_GAP:
		x = anchor.position.x - TOOLTIP_GAP - size.x
	var y: int = anchor.position.y
	x = clampi(x, TOOLTIP_GAP, maxi(screen.x - TOOLTIP_GAP - size.x, TOOLTIP_GAP))
	y = clampi(y, TOOLTIP_GAP, maxi(screen.y - TOOLTIP_GAP - size.y, TOOLTIP_GAP))
	return Vector2i(x, y)


static func _line(text: String, style: StringName) -> Dictionary:
	return {"text": text, "style": style}
