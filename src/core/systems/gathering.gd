class_name Gathering
extends RefCounted
## Rules for gathering resource nodes (SPEC 4.5), shared by GatherCommand and views
## (e.g. to show how many hits a node needs). Static and pure: never changes state.
##
## The tool used is the item in the player's selected hotbar slot. It counts with its
## tool_tier when its tool_kind matches the node's; bare hands and tools of another
## kind count as tier 0. A tier below the node's min_tier cannot gather it. Hits needed:
##   max(1, ceil(base_hits / (1 + TIER_BONUS * (tier - min_tier))))

## Stamina per swing.
const STAMINA_COST: float = 2.0
## Ticks between swings (2.5 swings per second).
const COOLDOWN_TICKS: int = 8
## A node can be gathered when some point of its tile is within this distance of the
## player's feet centre (Interaction.feet_center()). Covers the Interaction target tile
## from anywhere on the feet tile.
const REACH_PX: float = 24.0
## Hit reduction per tool tier above the node's min_tier.
const TIER_BONUS: float = 0.75
const RNG_STREAM: StringName = &"gather"


## Definition of the item in the player's selected hotbar slot, or null for an empty
## slot or an unknown item.
static func held_item(player: PlayerState) -> ItemDef:
	var stack: ItemStack = player.inventory.get_slot(player.hotbar_index)
	if stack == null:
		return null
	return ContentDB.item(stack.item_id)


## Tool tier `tool` counts with on `node` (0 = hand).
static func effective_tier(node: NodeDef, tool: ItemDef) -> int:
	if tool == null or node.tool_kind.is_empty() or tool.tool_kind != node.tool_kind:
		return ItemDef.TIER_NONE
	return tool.tool_tier


## True when tier `tier` can gather `node`.
static func can_gather(node: NodeDef, tier: int) -> bool:
	return tier >= node.min_tier


## Hits `node` needs with a tool of tier `tier` (call only when can_gather()).
static func hits_needed(node: NodeDef, tier: int) -> int:
	return hits_for(node.base_hits, node.min_tier, tier)


## The formula of the class comment (also for stumps, see Stumps).
static func hits_for(base_hits: int, min_tier: int, tier: int) -> int:
	var divisor: float = 1.0 + TIER_BONUS * float(maxi(tier - min_tier, 0))
	# The epsilon keeps exact quotients (8 / 4.0) from rounding up on float error.
	return maxi(1, ceili(float(base_hits) / divisor - 0.000001))


## Why `node` cannot be gathered by hand or with the wrong tool: "needs <tool> tier N".
static func requirement_text(node: NodeDef) -> String:
	return "needs %s tier %d" % [node.tool_kind, node.min_tier]


## True when some point of `tile` is within REACH_PX of the feet centre of a body at
## `player_position`.
static func in_reach(player_position: Vector2, tile: Vector2i) -> bool:
	var feet: Vector2 = Interaction.feet_center(player_position)
	var size: float = float(WorldMap.TILE_SIZE)
	var rect: Rect2 = Rect2(Vector2(tile) * size, Vector2(size, size))
	var closest: Vector2 = feet.clamp(rect.position, rect.end)
	return feet.distance_to(closest) <= REACH_PX


## Rolls `node`'s drops in order with `rng`: for each drop, one randf() against its
## chance when the chance is below 1, then randi_range(min, max). Returns
## [[item_id, count], ...] with zero counts left out.
static func roll_drops(node: NodeDef, rng: RandomNumberGenerator) -> Array:
	return roll_drop_list(node.drops, rng)


## Rolls a drop list of NodeDef.drops shape (node drops, enemy loot) the same way as
## roll_drops().
static func roll_drop_list(drops: Array[Dictionary], rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	for drop: Dictionary in drops:
		if not NodeDef.is_available(drop):
			continue
		var chance: float = NodeDef.drop_chance(drop)
		if chance < 1.0 and rng.randf() >= chance:
			continue
		var count: int = rng.randi_range(NodeDef.drop_min(drop), NodeDef.drop_max(drop))
		if count > 0:
			out.append([NodeDef.drop_item_id(drop), count])
	return out
