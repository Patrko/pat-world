class_name StructureDef
extends Resource
## One kind of placeable structure (SPEC 4.7): wall, floor, door, chest, stations, bed,
## torch... Instances are data: data/structures/<id>.tres, loaded and validated by
## ContentDB. Where structures stand is WorldState (floors on their own layer, objects
## in WorldState.structures); the rules for placing, removing and using them live in
## the base building commands.

const LAYER_FLOOR: StringName = &"floor"
const LAYER_OBJECT: StringName = &"object"
## Above objects; carries nothing and never blocks (Shelter).
const LAYER_ROOF: StringName = &"roof"
const LAYERS: Array[StringName] = [LAYER_FLOOR, LAYER_OBJECT, LAYER_ROOF]

## Walls, windows and the doors in them: they hold roofs and hangings and close rooms.
const GROUP_WALL: StringName = &"wall"
## &"" = no autotiling; otherwise views join neighbours of the same group.
const CONNECT_GROUPS: Array[StringName] = [&"", GROUP_WALL, &"fence", &"hedge"]

## Tabs of the build menu, in order; &"" = not in the menu.
const CATEGORY_WALLS: StringName = &"walls"
const CATEGORY_FLOORS: StringName = &"floors"
const CATEGORY_DOORS: StringName = &"doors"
const CATEGORY_FURNITURE: StringName = &"furniture"
const CATEGORY_FARM: StringName = &"farm"
const CATEGORY_DEFENCE: StringName = &"defence"
const CATEGORY_LIGHT: StringName = &"light"
const CATEGORIES: Array[StringName] = [CATEGORY_WALLS, CATEGORY_FLOORS, CATEGORY_DOORS, CATEGORY_FURNITURE,
		CATEGORY_FARM, CATEGORY_DEFENCE, CATEGORY_LIGHT]

## What a structure is made of (its health and what repairs it are max_hp and repair_item).
const MATERIALS: Array[StringName] = [&"wood", &"stone", &"brick", &"iron"]

const INTERACT_NONE: StringName = &""
## Toggles open/closed; blocks movement only while closed.
const INTERACT_DOOR: StringName = &"door"
## Opens its container (container_slots) for the player.
const INTERACT_CHEST: StringName = &"chest"
## Sleep (Sleep rules) and set the spawn point.
const INTERACT_BED: StringName = &"bed"
## Takes what it made (KEY_STOCK x work_item), like a beehive.
const INTERACT_COLLECT: StringName = &"collect"
## Moves the player to its partner; with a hammer in hand, changes its colour (Teleporters).
const INTERACT_TELEPORTER: StringName = &"teleporter"
const INTERACTS: Array[StringName] = [INTERACT_NONE, INTERACT_DOOR, INTERACT_CHEST, INTERACT_BED,
		INTERACT_COLLECT, INTERACT_TELEPORTER]

# What a structure does on its own (`work`); the numbers are the work_* fields.
## Waters the tiles within work_radius_tiles (a square) every dawn.
const WORK_SPRINKLER: StringName = &"sprinkler"
## Crops within work_radius_tiles grow faster, animals keep off (Farming helpers).
const WORK_SCARECROW: StringName = &"scarecrow"
## Makes a work_item every work_ticks (whole days), at most work_power of them wait in it.
const WORK_HIVE: StringName = &"hive"
## Tamed animals within work_radius_tiles eat from its container.
const WORK_TROUGH: StringName = &"trough"
## Hurts walking enemies on it (work_power), at most every work_ticks.
const WORK_SPIKES: StringName = &"spikes"
## Shoots a work_item from its container at the nearest enemy within work_radius_tiles
## (work_power, every work_ticks; blast_radius_tiles > 0: everything around is hit).
const WORK_TURRET: StringName = &"turret"
## Rings when an enemy is within work_radius_tiles, at most every work_ticks.
const WORK_ALARM: StringName = &"alarm"
## work_ticks: how long a player waits before the next jump.
const WORK_TELEPORTER: StringName = &"teleporter"
## A fire that rain puts out (Campfires).
const WORK_FIRE: StringName = &"fire"
const WORKS: Array[StringName] = [&"", WORK_SPRINKLER, WORK_SCARECROW, WORK_HIVE, WORK_TROUGH, WORK_SPIKES,
		WORK_TURRET, WORK_ALARM, WORK_TELEPORTER, WORK_FIRE]

## Unique id; also the file name (data/structures/<id>.tres).
@export var id: StringName = &""
## Placeable item that creates this structure (its ItemDef.placeable is this id);
## removing the structure gives one back.
@export var item_id: StringName = &""
## Blocks movement (a door only while closed).
@export var blocks: bool = false
## LAYER_FLOOR (under objects), LAYER_OBJECT or LAYER_ROOF.
@export var layer: StringName = LAYER_OBJECT
## One of CONNECT_GROUPS: neighbours with the same group connect (view autotiling).
@export var connect_group: StringName = &""
## Light radius in tiles for the night view; 0 = no light.
@export var light_radius_tiles: int = 0
## Container slots (a chest's inventory); 0 = not a container.
@export var container_slots: int = 0
## One of INTERACTS: what the interact key (E) does.
@export var interact: StringName = INTERACT_NONE
## Crafting station this structure provides (a RecipeDef.STATIONS id other than hand);
## &"" = none.
@export var station: StringName = &""

## Tab of the build menu (one of CATEGORIES, &"" = not in it) and the place in it.
@export var category: StringName = &""
@export var sort_order: int = 0
## One of MATERIALS.
@export var material: StringName = &"wood"
@export var max_hp: int = 60
## Item the hammer uses to repair it (&"" = cannot be repaired).
@export var repair_item: StringName = &""
## Hangs on a wall: a structure of GROUP_WALL has to stand on the tile above (north).
@export var needs_wall: bool = false
## Keeps players within Warmth.CAMPFIRE_RADIUS_TILES warm.
@export var warms: bool = false
## A watering can (or bucket) can be filled at it.
@export var gives_water: bool = false
## Containers: what may be put in: item ids, item categories or tags (empty = anything).
@export var container_accepts: Array[StringName] = []
## One of WORKS, with its numbers.
@export var work: StringName = &""
@export var work_radius_tiles: float = 0.0
@export var work_power: int = 0
@export var work_ticks: int = 0
@export var work_item: StringName = &""
@export var blast_radius_tiles: float = 0.0


## True for structures on the floor layer.
func is_floor() -> bool:
	return layer == LAYER_FLOOR


func is_roof() -> bool:
	return layer == LAYER_ROOF


## True for walls, windows and the doors in them.
func is_wall() -> bool:
	return connect_group == GROUP_WALL


## True when it remembers who built it (what it kills gives that player the XP).
func has_owner() -> bool:
	return work == WORK_SPIKES or work == WORK_TURRET


## True when item `item` may be put into this container.
func accepts(item: ItemDef) -> bool:
	if container_accepts.is_empty():
		return true
	if item == null:
		return false
	for name: StringName in container_accepts:
		if name == item.id or name == item.category or item.tags.has(name):
			return true
	return false


## Problems with this definition's values (empty when valid). The item reference is
## checked by ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if item_id.is_empty():
		out.append("item_id is empty")
	if not LAYERS.has(layer):
		out.append("unknown layer \"%s\"" % layer)
	if not CONNECT_GROUPS.has(connect_group):
		out.append("unknown connect_group \"%s\"" % connect_group)
	if not INTERACTS.has(interact):
		out.append("unknown interact \"%s\"" % interact)
	if light_radius_tiles < 0:
		out.append("light_radius_tiles %d < 0" % light_radius_tiles)
	if container_slots < 0:
		out.append("container_slots %d < 0" % container_slots)
	if not station.is_empty() and (station == RecipeDef.STATION_HAND or not RecipeDef.STATIONS.has(station)):
		out.append("unknown station \"%s\"" % station)
	if layer == LAYER_FLOOR:
		if blocks:
			out.append("a floor cannot block")
		if interact != INTERACT_NONE or container_slots > 0 or not station.is_empty():
			out.append("a floor cannot be interacted with, hold items or be a station")
	if layer == LAYER_ROOF and (blocks or interact != INTERACT_NONE or container_slots > 0
			or not station.is_empty() or not work.is_empty() or not connect_group.is_empty()):
		out.append("a roof cannot do anything")
	if not category.is_empty() and not CATEGORIES.has(category):
		out.append("unknown category \"%s\"" % category)
	if not MATERIALS.has(material):
		out.append("unknown material \"%s\"" % material)
	if max_hp < 1:
		out.append("max_hp %d < 1" % max_hp)
	if not WORKS.has(work):
		out.append("unknown work \"%s\"" % work)
	for value_name: String in ["work_radius_tiles", "work_power", "work_ticks", "blast_radius_tiles"]:
		var value: float = get(value_name)
		if value < 0.0 or not is_finite(value):
			out.append("%s must be >= 0" % value_name)
	if work == WORK_TURRET and (container_slots < 1 or work_item.is_empty()):
		out.append("a turret needs container_slots >= 1 and a work_item (its ammunition)")
	if work == WORK_TROUGH and container_slots < 1:
		out.append("a trough needs container_slots >= 1")
	if work == WORK_HIVE and (work_item.is_empty() or work_ticks < ClockState.TICKS_PER_DAY or work_power < 1):
		out.append("a hive needs a work_item, work_ticks of a day or more and work_power >= 1 (its room)")
	if interact == INTERACT_COLLECT and work != WORK_HIVE:
		out.append("interact \"collect\" without a work that makes something")
	if (interact == INTERACT_TELEPORTER) != (work == WORK_TELEPORTER):
		out.append("interact and work \"teleporter\" go together")
	if interact == INTERACT_DOOR and not blocks:
		out.append("a door must block (while closed)")
	if interact == INTERACT_CHEST and container_slots < 1:
		out.append("a chest needs container_slots >= 1")
	if container_slots > 0 and interact != INTERACT_CHEST:
		out.append("container_slots set without interact \"chest\"")
	return out
