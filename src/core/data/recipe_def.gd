class_name RecipeDef
extends Resource
## One crafting recipe (SPEC 4.6, 6). Instances are data: data/recipes/<id>.tres,
## loaded and validated by ContentDB. Rules for crafting live in Crafting.

const STATION_HAND: StringName = &"hand"
const STATION_WORKBENCH: StringName = &"workbench"
const STATION_CAMPFIRE: StringName = &"campfire"
const STATION_FURNACE: StringName = &"furnace"
## Potions.
const STATION_CAULDRON: StringName = &"cauldron"
## Known stations, in the order the crafting panel lists them. Every station except
## hand is provided by structures whose StructureDef.station names it.
const STATIONS: Array[StringName] = [STATION_HAND, STATION_WORKBENCH, STATION_CAMPFIRE, STATION_FURNACE,
		STATION_CAULDRON]

## Unique id; also the file name (data/recipes/<id>.tres).
@export var id: StringName = &""
## Item id -> count consumed per craft.
@export var inputs: Dictionary[StringName, int] = {}
## Item made by one craft.
@export var output: StringName = &""
@export var output_count: int = 1
## One of STATIONS.
@export var station: StringName = STATION_HAND
## False: locked until a quest reward unlocks it for a player (QuestDef.reward_recipes,
## PlayerState.unlocked_recipes; see Crafting.is_unlocked).
@export var unlocked: bool = true


## Problems with this definition's values (empty when valid). Item ids are checked by
## ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if inputs.is_empty():
		out.append("no inputs")
	for item_id: StringName in inputs:
		if item_id.is_empty():
			out.append("input with an empty item id")
		elif inputs[item_id] < 1:
			out.append("input \"%s\" count %d < 1" % [item_id, inputs[item_id]])
	if output.is_empty():
		out.append("output is empty")
	if output_count < 1:
		out.append("output_count %d < 1" % output_count)
	if not STATIONS.has(station):
		out.append("unknown station \"%s\"" % station)
	return out
