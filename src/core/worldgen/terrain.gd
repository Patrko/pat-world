class_name Terrain
extends RefCounted
## Terrain ids of the generated base layer (one byte per tile in WorldMap.terrain),
## plus override-only ids that appear in WorldState.tile_overrides but never in the
## generated layer (tilled soil). Visual variants are chosen by the renderer and not
## stored. Water (deep and shallow) is not walkable in the MVP.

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

# Override-only ids (WorldState.tile_overrides), never in WorldMap.terrain.
## Tilled soil, not watered today.
const TILLED_DRY: int = 7
## Tilled soil watered today.
const TILLED_WET: int = 8

## Snow, generated from world generation version 2 on. Its id comes after the tilled ones
## because those are stored in saves (tile_overrides) and cannot be renumbered.
const SNOW: int = 9

# The Ember Wastes, generated from world generation version 3 on.
## Grey ash: the ground of the wastes.
const ASH: int = 10
## Dark volcanic rock, mostly around the lava.
const BASALT: int = 11
## Molten rock: not water, but nothing can stand or build on it. Flying bodies and
## projectiles pass over it.
const LAVA: int = 12

## Ids worldgen can put in WorldMap.terrain, ascending.
const GENERATED: Array[int] = [WATER_DEEP, WATER_SHALLOW, SAND, GRASS, FOREST, DIRT, ROCKY, SNOW, ASH, BASALT,
		LAVA]

## Number of terrain ids including the override-only ones; valid ids are
## 0 .. ALL_COUNT - 1.
const ALL_COUNT: int = 13

const _NAMES: Array[StringName] = [
	&"water_deep", &"water_shallow", &"sand", &"grass", &"forest", &"dirt", &"rocky",
	&"tilled_dry", &"tilled_wet", &"snow", &"ash", &"basalt", &"lava",
]


## True for the ids worldgen can produce (not the override-only tilled soil).
static func is_generated(terrain: int) -> bool:
	return GENERATED.has(terrain)


static func is_water(terrain: int) -> bool:
	return terrain == WATER_DEEP or terrain == WATER_SHALLOW


## Land is every valid terrain a body can stand on: not water and not lava (tilled soil
## included).
static func is_land(terrain: int) -> bool:
	return terrain >= SAND and terrain < ALL_COUNT and terrain != LAVA


## Generated terrain things live and grow on: all of it but lava.
static func is_habitat(terrain: int) -> bool:
	return is_generated(terrain) and terrain != LAVA


## The ground of the Ember Wastes a body can stand on.
static func is_wastes(terrain: int) -> bool:
	return terrain == ASH or terrain == BASALT


## Tilled soil, dry or wet.
static func is_tilled(terrain: int) -> bool:
	return terrain == TILLED_DRY or terrain == TILLED_WET


## Grassland biome: grass and the dirt patches in it.
static func is_grassland(terrain: int) -> bool:
	return terrain == GRASS or terrain == DIRT


## Name for logs and tools, e.g. &"water_deep"; &"" for an unknown id.
static func name_of(terrain: int) -> StringName:
	if terrain < 0 or terrain >= ALL_COUNT:
		return &""
	return _NAMES[terrain]


## Terrain id for a name from name_of(), e.g. &"grass" -> GRASS; -1 for an unknown name.
static func id_of(terrain_name: StringName) -> int:
	return _NAMES.find(terrain_name)
