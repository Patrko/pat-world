class_name ItemDef
extends Resource
## One kind of item (SPEC 4.5, 6). Instances are data: data/items/<id>.tres, loaded and
## validated by ContentDB. Core never references textures: `icon` is a key into the
## item icon atlas (assets/placeholder/items/items.json) that views resolve.

const CATEGORIES: Array[StringName] = [
	&"resource", &"tool", &"weapon", &"armor", &"food", &"placeable", &"seed", &"ammo", &"misc",
]
## &"" = not a tool.
const TOOL_KINDS: Array[StringName] = [&"", &"axe", &"pickaxe", &"hoe", &"hammer", &"watering_can", &"fishing_rod"]
## &"" = not equippable.
const EQUIP_SLOTS: Array[StringName] = [&"", &"weapon", &"shield", &"armor"]

## How an attack with the item works besides swinging and shooting (SpecialWeapons):
## throws a bomb; a fireball; icy shards; a bolt that jumps between enemies; a boomerang; a
## slam all around; a bolt that goes through an enemy; a hook; every few hits send a star.
const STYLE_BOMB: StringName = &"bomb"
const STYLE_FIREBALL: StringName = &"fireball"
const STYLE_SHARDS: StringName = &"shards"
const STYLE_LIGHTNING: StringName = &"lightning"
const STYLE_BOOMERANG: StringName = &"boomerang"
const STYLE_SLAM: StringName = &"slam"
const STYLE_BOLT: StringName = &"bolt"
const STYLE_GRAPPLE: StringName = &"grapple"
const STYLE_STAR: StringName = &"star"
const ATTACK_STYLES: Array[StringName] = [&"", STYLE_BOMB, STYLE_FIREBALL, STYLE_SHARDS, STYLE_LIGHTNING,
		STYLE_BOOMERANG, STYLE_SLAM, STYLE_BOLT, STYLE_GRAPPLE, STYLE_STAR]
## The styles that work at a distance without ammunition items: they go before gathering what
## stands in front of the player (HeldItemActions).
const FAR_STYLES: Array[StringName] = [STYLE_BOMB, STYLE_FIREBALL, STYLE_SHARDS, STYLE_LIGHTNING,
		STYLE_BOOMERANG, STYLE_GRAPPLE]

const TIER_NONE: int = 0
const TIER_WOOD: int = 1
const TIER_STONE: int = 2
const TIER_COPPER: int = 3
const TIER_IRON: int = 4
const TIER_FROST: int = 5
const TIER_OBSIDIAN: int = 6
const MAX_TIER: int = TIER_OBSIDIAN

## Unique id; also the file name (data/items/<id>.tres).
@export var id: StringName = &""
@export var display_name: String = ""
## Key into the item icon atlas; resolved by views.
@export var icon: StringName = &""
@export var max_stack: int = 1
## One of CATEGORIES.
@export var category: StringName = &"misc"
@export var tags: Array[StringName] = []
## One of TOOL_KINDS.
@export var tool_kind: StringName = &""
## TIER_* (0 = none).
@export var tool_tier: int = TIER_NONE

# Weapon stats (also used by tools, which work as weak weapons).
@export var damage: int = 0
@export var arc_degrees: float = 0.0
@export var reach_px: float = 0.0
@export var swing_cooldown_ticks: int = 0
@export var stamina_cost: float = 0.0
## Ranged weapons (bow): item id of the ammunition fired, one per shot (&"" = melee).
## reach_px is then the projectile's range.
@export var ammo_item: StringName = &""

## One of ATTACK_STYLES; &"" = an ordinary swing or shot. The fields below belong to it.
@export var attack_style: StringName = &""
## Staffs: the item that loads it and the shots one of them gives.
@export var charge_item: StringName = &""
@export var charge_shots: int = 0
## Speed of what it shoots or throws (pixels per second); 0 = Combat.PROJECTILE_SPEED_PX.
@export var projectile_speed_px: float = 0.0
## Shots at once and the angle they (or the search for the first target of a lightning
## staff) cover.
@export var projectile_count: int = 1
@export var spread_degrees: float = 0.0
## A shot goes on through this many enemies.
@export var pierce: int = 0
## Radius of the explosion, and the highest NodeDef.min_tier it breaks (0 = nothing).
@export var blast_radius_px: float = 0.0
@export var blast_tier: int = TIER_NONE
## Lightning: enemies hit in all, and how far it jumps.
@export var chain_targets: int = 0
@export var chain_range_px: float = 0.0
## Star sword: every so many hits send a star.
@export var combo_hits: int = 0
## Tools: how many nodes in a row one swing hits (star pickaxe).
@export var mine_row: int = 1

@export var defense: int = 0
## Shields: share of a blocked frontal hit's damage that is stopped (0..1).
@export var block_fraction: float = 0.0
## Protection from the cold while equipped (Warmth); 0 = none.
@export var warmth: int = 0
## Protection from the heat (Heat): while equipped, or while carried for an item without an
## equip_slot; 0 = none.
@export var cooling: int = 0
## Status effects (StatusEffects.IDS) its wearer cannot get.
@export var resists: Array[StringName] = []
## Weapons and ammunition: the status effect a hit puts on the target (&"" = none), the
## chance of it (0..1] and how long it lasts.
@export var effect: StringName = &""
@export var effect_chance: float = 1.0
@export var effect_ticks: int = 0
## Hunger restored when used.
@export var food_value: float = 0.0
## HP restored when used.
@export var heal_value: int = 0
## BuffDef started when used, for buff_ticks ticks (&"" = none; Buffs).
@export var buff: StringName = &""
@export var buff_ticks: int = 0
## Poisoned for so many ticks when used (FoodPoison); 0 = harmless.
@export var poison_ticks: int = 0
## Use delay in ticks (cosmetic for now).
@export var use_ticks: int = 0
## Structure id placed by this item (&"" = not placeable).
@export var placeable: StringName = &""
## Trees a sapling can become; the last one that lives on the ground is planted (Stumps).
@export var plant_nodes: Array[StringName] = []
## Ammunition that also works in weapons for this other ammo item (feather arrow: arrow).
## Its damage beyond that one's, and its reach_px, are added to the shot.
@export var ammo_like: StringName = &""
## One of EQUIP_SLOTS.
@export var equip_slot: StringName = &""


## True for items UseItemCommand can consume (food, bandages, potions).
func is_usable() -> bool:
	return food_value > 0.0 or heal_value > 0 or not buff.is_empty()


## Problems with this definition's values (empty when valid). Cross-references (other
## ids) are checked by ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if display_name.is_empty():
		out.append("display_name is empty")
	if icon.is_empty():
		out.append("icon is empty")
	if max_stack < 1:
		out.append("max_stack %d < 1" % max_stack)
	if not CATEGORIES.has(category):
		out.append("unknown category \"%s\"" % category)
	if not TOOL_KINDS.has(tool_kind):
		out.append("unknown tool_kind \"%s\"" % tool_kind)
	if tool_tier < TIER_NONE or tool_tier > MAX_TIER:
		out.append("tool_tier %d outside 0..%d" % [tool_tier, MAX_TIER])
	if tool_kind.is_empty() and tool_tier != TIER_NONE:
		out.append("tool_tier set without a tool_kind")
	if not tool_kind.is_empty() and tool_tier == TIER_NONE:
		out.append("tool_kind \"%s\" needs a tool_tier >= 1" % tool_kind)
	if not EQUIP_SLOTS.has(equip_slot):
		out.append("unknown equip_slot \"%s\"" % equip_slot)
	if category == &"placeable" and placeable.is_empty():
		out.append("placeable item without a placeable structure id")
	if block_fraction < 0.0 or block_fraction > 1.0 or not is_finite(block_fraction):
		out.append("block_fraction %s outside 0..1" % str(block_fraction))
	if equip_slot == &"shield" and block_fraction <= 0.0:
		out.append("a shield needs block_fraction > 0")
	for problem: String in validate_effect(effect, effect_chance, effect_ticks):
		out.append(problem)
	for resisted: StringName in resists:
		if not StatusEffects.IDS.has(resisted):
			out.append("unknown effect \"%s\" in resists" % resisted)
	if arc_degrees > 360.0:
		out.append("arc_degrees %s > 360" % str(arc_degrees))
	if not ammo_item.is_empty() and reach_px <= 0.0:
		out.append("a ranged weapon needs reach_px > 0 (its range)")
	for problem: String in _validate_style():
		out.append(problem)
	if buff.is_empty() != (buff_ticks <= 0):
		out.append("buff and buff_ticks belong together")
	if not ammo_like.is_empty() and category != &"ammo":
		out.append("ammo_like on an item that is not ammo")
	for value_name: String in ["damage", "arc_degrees", "reach_px", "swing_cooldown_ticks", "stamina_cost",
			"defense", "warmth", "cooling", "effect_ticks", "food_value", "heal_value", "use_ticks", "buff_ticks",
			"poison_ticks", "charge_shots", "projectile_speed_px", "spread_degrees", "pierce", "blast_radius_px",
			"blast_tier", "chain_targets", "chain_range_px", "combo_hits"]:
		var value: float = get(value_name)
		if value < 0.0 or not is_finite(value):
			out.append("%s must be >= 0" % value_name)
	return out


func _validate_style() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if not ATTACK_STYLES.has(attack_style):
		out.append("unknown attack_style \"%s\"" % attack_style)
	if charge_item.is_empty() != (charge_shots <= 0):
		out.append("charge_item and charge_shots belong together")
	if not charge_item.is_empty() and not equip_slot.is_empty():
		out.append("a staff cannot be equipped: its charges are kept on the stack")
	if FAR_STYLES.has(attack_style) and reach_px <= 0.0:
		out.append("attack_style %s needs reach_px > 0" % attack_style)
	if (attack_style == STYLE_BOMB or attack_style == STYLE_FIREBALL) and blast_radius_px <= 0.0:
		out.append("attack_style %s needs blast_radius_px > 0" % attack_style)
	if attack_style == STYLE_LIGHTNING and (chain_targets < 1 or chain_range_px <= 0.0):
		out.append("a lightning weapon needs chain_targets and chain_range_px")
	if attack_style == STYLE_STAR and combo_hits < 1:
		out.append("a star weapon needs combo_hits >= 1")
	if projectile_count < 1:
		out.append("projectile_count %d < 1" % projectile_count)
	if mine_row < 1:
		out.append("mine_row %d < 1" % mine_row)
	return out


## Problems with the effect of a weapon or an attack (empty when valid; &"" = no effect).
static func validate_effect(p_effect: StringName, chance: float, ticks: int) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if p_effect.is_empty():
		return out
	if not StatusEffects.IDS.has(p_effect):
		out.append("unknown effect \"%s\"" % p_effect)
	if not (chance > 0.0 and chance <= 1.0):
		out.append("effect_chance %s outside 0..1" % str(chance))
	if ticks < 1:
		out.append("an effect needs effect_ticks >= 1")
	return out
