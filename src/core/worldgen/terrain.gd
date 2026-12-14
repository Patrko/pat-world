class_name Terrain
extends RefCounted
## Terrain ids of the generated base layer (one byte per tile in WorldMap.terrain).
## Visual variants are chosen by the renderer and not stored. Water (deep and shallow)
## is not walkable in the MVP.

const WATER_DEEP: int = 0
const WATER_SHALLOW: int = 1
const SAND: int = 2
## Grassland.
const GRASS: int = 3
## Forest floor.
const FOREST: int = 4
## Bare dirt patches inside grassland.
const DIRT: int = 5
## Rocky hills.
const ROCKY: int = 6

## Number of terrain ids; valid ids are 0 .. COUNT - 1.
const COUNT: int = 7

const _NAMES: Array[StringName] = [
	&"water_deep", &"water_shallow", &"sand", &"grass", &"forest", &"dirt", &"rocky",
]


static func is_water(terrain: int) -> bool:
	return terrain == WATER_DEEP or terrain == WATER_SHALLOW


## Land is every valid terrain that is not water.
static func is_land(terrain: int) -> bool:
	return terrain >= SAND and terrain < COUNT


## Grassland biome: grass and the dirt patches in it.
static func is_grassland(terrain: int) -> bool:
	return terrain == GRASS or terrain == DIRT


## Name for logs and tools, e.g. &"water_deep"; &"" for an unknown id.
static func name_of(terrain: int) -> StringName:
	if terrain < 0 or terrain >= COUNT:
		return &""
	return _NAMES[terrain]


## Terrain id for a name from name_of(), e.g. &"grass" -> GRASS; -1 for an unknown name.
static func id_of(terrain_name: StringName) -> int:
	return _NAMES.find(terrain_name)
