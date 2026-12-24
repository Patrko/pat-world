class_name NodeTypes
extends RefCounted
## Resource node ids placed by worldgen, with the rules worldgen and movement need.
## The rules come from the node definitions in data/nodes/ (NodeDef, via ContentDB);
## this class keeps the id constants and the small API worldgen uses.

const OAK_TREE: StringName = &"oak_tree"
const PINE_TREE: StringName = &"pine_tree"
const ROCK: StringName = &"rock"
const COPPER_ROCK: StringName = &"copper_rock"
const IRON_ROCK: StringName = &"iron_rock"
const BERRY_BUSH: StringName = &"berry_bush"
const FIBER_GRASS: StringName = &"fiber_grass"
const CLAY: StringName = &"clay"
const SNOWY_PINE: StringName = &"snowy_pine"
const SNOWBERRY_BUSH: StringName = &"snowberry_bush"
const FROST_CRYSTAL_ROCK: StringName = &"frost_crystal_rock"
const CHARRED_TREE: StringName = &"charred_tree"
const OBSIDIAN_ROCK: StringName = &"obsidian_rock"
const SULFUR_VENT: StringName = &"sulfur_vent"
const FIRE_FLOWER: StringName = &"fire_flower"
const CACTUS: StringName = &"cactus"


## Every node id, sorted.
static func ids() -> Array[StringName]:
	return ContentDB.node_ids()


static func is_known(id: StringName) -> bool:
	return ContentDB.node(id) != null


## True when the (not depleted) node blocks movement: trees, rocks, ore rocks and
## berry bushes. Unknown ids do not block.
static func blocks_movement(id: StringName) -> bool:
	var def: NodeDef = ContentDB.node(id)
	return def != null and def.blocks_movement


## Terrain ids the node may stand on (empty for an unknown id). Covers natural
## placement and the trees/rocks guaranteed near spawn.
static func biomes(id: StringName) -> Array[int]:
	var out: Array[int] = []
	var def: NodeDef = ContentDB.node(id)
	if def != null:
		out.assign(def.biome_ids)
	return out


static func is_tree(id: StringName) -> bool:
	return id == OAK_TREE or id == PINE_TREE or id == SNOWY_PINE or id == CHARRED_TREE
