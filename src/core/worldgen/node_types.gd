class_name NodeTypes
extends RefCounted
## Resource node ids placed by worldgen, with the rules worldgen and movement need.
## Placeholder table until the data-driven node definitions (task 9) replace it.
##
## TABLE: id -> {"blocks_movement": bool, "biomes": Array of Terrain ids the node may
## stand on}. "biomes" covers natural placement and the trees/rocks guaranteed near
## spawn (which may land in grassland or forest).

const OAK_TREE: StringName = &"oak_tree"
const PINE_TREE: StringName = &"pine_tree"
const ROCK: StringName = &"rock"
const COPPER_ROCK: StringName = &"copper_rock"
const IRON_ROCK: StringName = &"iron_rock"
const BERRY_BUSH: StringName = &"berry_bush"
const FIBER_GRASS: StringName = &"fiber_grass"
const CLAY: StringName = &"clay"

const TABLE: Dictionary = {
	OAK_TREE: {"blocks_movement": true, "biomes": [Terrain.GRASS, Terrain.DIRT, Terrain.FOREST]},
	PINE_TREE: {"blocks_movement": true, "biomes": [Terrain.FOREST]},
	ROCK: {"blocks_movement": true, "biomes": [Terrain.ROCKY, Terrain.GRASS, Terrain.DIRT, Terrain.FOREST]},
	COPPER_ROCK: {"blocks_movement": true, "biomes": [Terrain.ROCKY]},
	IRON_ROCK: {"blocks_movement": true, "biomes": [Terrain.ROCKY]},
	BERRY_BUSH: {"blocks_movement": true, "biomes": [Terrain.GRASS]},
	FIBER_GRASS: {"blocks_movement": false, "biomes": [Terrain.GRASS]},
	CLAY: {"blocks_movement": false, "biomes": [Terrain.SAND]},
}


## Every node id, in table order.
static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in TABLE:
		out.append(id)
	return out


static func is_known(id: StringName) -> bool:
	return TABLE.has(id)


## True for trees, rocks, ore rocks and berry bushes. Unknown ids do not block.
static func blocks_movement(id: StringName) -> bool:
	if not TABLE.has(id):
		return false
	var def: Dictionary = TABLE[id]
	return def["blocks_movement"]


## Terrain ids the node may stand on (empty for an unknown id).
static func biomes(id: StringName) -> Array[int]:
	var out: Array[int] = []
	if TABLE.has(id):
		var def: Dictionary = TABLE[id]
		var list: Array = def["biomes"]
		for terrain: int in list:
			out.append(terrain)
	return out


static func is_tree(id: StringName) -> bool:
	return id == OAK_TREE or id == PINE_TREE
