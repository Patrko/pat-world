class_name NodeDef
extends Resource
## One kind of resource node (SPEC 4.2, 4.5): tree, rock, ore, bush... Instances are
## data: data/nodes/<id>.tres, loaded and validated by ContentDB. Where nodes stand is
## decided by worldgen (WorldMap.nodes); what happened to them since is
## WorldState.node_state.
##
## Gathering: a matching tool (tool_kind) of tier T needs
##   max(1, ceil(base_hits / (1 + 0.75 * (T - min_tier))))
## hits (see Gathering). Bare hands, or a tool of another kind, count as tier 0, so a
## node with min_tier 0 can always be gathered by hand; tool_kind &"" means tools give
## no bonus.

const DEPLETED_STUMP: StringName = &"stump"
const DEPLETED_PICKED: StringName = &"picked"
const DEPLETED_NONE: StringName = &"none"
const DEPLETED_KINDS: Array[StringName] = [DEPLETED_STUMP, DEPLETED_PICKED, DEPLETED_NONE]

## Keys of a drop entry. item_id, min and max are required; chance defaults to 1.
## `optional` true: an item that may not exist (yet); the entry is left out while it does not.
const DROP_KEYS: Array[String] = ["item_id", "min", "max", "chance", "optional"]

## Unique id; also the file name (data/nodes/<id>.tres).
@export var id: StringName = &""
@export var blocks_movement: bool = true
## Terrain names (Terrain.name_of) the node may stand on.
@export var biomes: Array[StringName] = []
## Tool kind that speeds up (and, with min_tier >= 1, is required for) gathering;
## &"" = hand only, tools give no bonus.
@export var tool_kind: StringName = &""
## Lowest tool tier that can gather the node; 0 = bare hands work.
@export var min_tier: int = 0
@export var base_hits: int = 1
## Rolled once when the node is depleted, in order: Array of
## {"item_id": StringName, "min": int, "max": int, "chance": float (optional, 0..1]}.
@export var drops: Array[Dictionary] = []
## What is left on the tile once depleted: DEPLETED_*.
@export var depleted_to: StringName = DEPLETED_NONE
## Whether the depleted node still blocks movement (a picked bush does).
@export var depleted_blocks: bool = false
## Axe hits that dig out the stump (with depleted_to stump; Stumps); 0 = cannot be.
@export var stump_hits: int = 0
## Rolled once when the stump is dug out (shape of `drops`).
@export var stump_drops: Array[Dictionary] = []
## In-game days from depletion to regrowth.
@export var regrow_days: float = 1.0
## Gathered once: nothing is left of it and it never grows back (a meteor rock).
@export var single_use: bool = false

## Terrain ids of `biomes`; filled by ContentDB when it loads the definition.
var biome_ids: Array[int] = []


## Problems with this definition's values (empty when valid). Drop item ids are
## checked by ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if biomes.is_empty():
		out.append("no biomes")
	for biome: StringName in biomes:
		var terrain: int = Terrain.id_of(biome)
		# Override-only terrain (tilled soil) is never generated, so it is no biome.
		if not Terrain.is_habitat(terrain):
			out.append("unknown biome \"%s\"" % biome)
	if not ItemDef.TOOL_KINDS.has(tool_kind):
		out.append("unknown tool_kind \"%s\"" % tool_kind)
	if min_tier < 0 or min_tier > ItemDef.MAX_TIER:
		out.append("min_tier %d outside 0..%d" % [min_tier, ItemDef.MAX_TIER])
	if tool_kind.is_empty() and min_tier != 0:
		out.append("min_tier needs a tool_kind")
	if base_hits < 1:
		out.append("base_hits %d < 1" % base_hits)
	if not DEPLETED_KINDS.has(depleted_to):
		out.append("unknown depleted_to \"%s\"" % depleted_to)
	if depleted_to == DEPLETED_NONE and depleted_blocks:
		out.append("depleted_to none cannot block")
	if regrow_days < 0.0 or not is_finite(regrow_days):
		out.append("regrow_days must be >= 0")
	if stump_hits < 0:
		out.append("stump_hits %d < 0" % stump_hits)
	if stump_hits > 0 and depleted_to != DEPLETED_STUMP:
		out.append("stump_hits needs depleted_to stump")
	for i: int in stump_drops.size():
		for problem: String in validate_drop(stump_drops[i]):
			out.append("stump drop %d: %s" % [i, problem])
	for i: int in drops.size():
		for problem: String in validate_drop(drops[i]):
			out.append("drop %d: %s" % [i, problem])
	return out


## Problems with one drop entry (shape and values only).
static func validate_drop(drop: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for key: Variant in drop:
		if not (key is String or key is StringName) or not DROP_KEYS.has(str(key)):
			out.append("unknown field %s" % str(key))
	var item_id: Variant = drop.get("item_id")
	if not (item_id is String or item_id is StringName) or str(item_id).is_empty():
		out.append("item_id missing")
	var min_count: Variant = drop.get("min")
	var max_count: Variant = drop.get("max")
	if not min_count is int or not max_count is int:
		out.append("min and max must be ints")
	else:
		var lo: int = min_count
		var hi: int = max_count
		if lo < 0 or hi < 1 or lo > hi:
			out.append("bad range %d..%d" % [lo, hi])
	if drop.has("optional") and not drop["optional"] is bool:
		out.append("optional must be true or false")
	if drop.has("chance"):
		var chance: Variant = drop["chance"]
		if not (chance is float or chance is int):
			out.append("chance must be a number")
		else:
			var c: float = chance
			if c <= 0.0 or c > 1.0:
				out.append("chance %s outside (0, 1]" % str(c))
	return out


## True when drop entry `drop` can be given: an optional one only when its item exists.
static func is_available(drop: Dictionary) -> bool:
	return not is_optional(drop) or ContentDB.item(drop_item_id(drop)) != null


static func is_optional(drop: Dictionary) -> bool:
	return SerialUtil.to_bool(drop.get("optional"), false)


## Drop entry fields, read with defaults (call on validated drops).
static func drop_item_id(drop: Dictionary) -> StringName:
	return SerialUtil.to_string_name(drop.get("item_id"))


static func drop_min(drop: Dictionary) -> int:
	return SerialUtil.to_int(drop.get("min"), 0)


static func drop_max(drop: Dictionary) -> int:
	return SerialUtil.to_int(drop.get("max"), 0)


static func drop_chance(drop: Dictionary) -> float:
	return SerialUtil.to_float(drop.get("chance"), 1.0)
