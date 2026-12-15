class_name StructureDef
extends Resource
## One kind of placeable structure (SPEC 4.7): wall, floor, door, chest, stations, bed,
## torch... Instances are data: data/structures/<id>.tres, loaded and validated by
## ContentDB. Where structures stand is WorldState (floors on their own layer, objects
## in WorldState.structures); the rules for placing, removing and using them live in
## the base building commands.

const LAYER_FLOOR: StringName = &"floor"
const LAYER_OBJECT: StringName = &"object"
const LAYERS: Array[StringName] = [LAYER_FLOOR, LAYER_OBJECT]

## &"" = no autotiling; otherwise views join neighbours of the same group.
const CONNECT_GROUPS: Array[StringName] = [&"", &"wall", &"fence"]

const INTERACT_NONE: StringName = &""
## Toggles open/closed; blocks movement only while closed.
const INTERACT_DOOR: StringName = &"door"
## Opens its container (container_slots) for the player.
const INTERACT_CHEST: StringName = &"chest"
## Sleep (Sleep rules) and set the spawn point.
const INTERACT_BED: StringName = &"bed"
const INTERACTS: Array[StringName] = [INTERACT_NONE, INTERACT_DOOR, INTERACT_CHEST, INTERACT_BED]

## Unique id; also the file name (data/structures/<id>.tres).
@export var id: StringName = &""
## Placeable item that creates this structure (its ItemDef.placeable is this id);
## removing the structure gives one back.
@export var item_id: StringName = &""
## Blocks movement (a door only while closed).
@export var blocks: bool = false
## LAYER_FLOOR (under objects) or LAYER_OBJECT.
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


## True for structures on the floor layer.
func is_floor() -> bool:
	return layer == LAYER_FLOOR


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
	if interact == INTERACT_DOOR and not blocks:
		out.append("a door must block (while closed)")
	if interact == INTERACT_CHEST and container_slots < 1:
		out.append("a chest needs container_slots >= 1")
	if container_slots > 0 and interact != INTERACT_CHEST:
		out.append("container_slots set without interact \"chest\"")
	return out
