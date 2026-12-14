class_name CropDef
extends Resource
## One kind of crop (SPEC 4.8, 6). Instances are data: data/crops/<id>.tres, loaded and
## validated by ContentDB. Rules for farming live in Farming and FarmingSystem.
##
## A planted crop starts at stage 0 and is mature (harvestable) at stage `stages` - 1.
## Each day it was watered it gains one day of progress; after `days_per_stage` days it
## moves to the next stage.

## Unique id; also the file name (data/crops/<id>.tres).
@export var id: StringName = &""
## Seed item planted to grow this crop (category &"seed"). One crop per seed item.
@export var seed_item: StringName = &""
## Number of growth stages, including the mature one.
@export var stages: int = 4
## Watered days needed to move to the next stage.
@export var days_per_stage: int = 1
## Rolled on harvest, in order: Array of {"item_id": StringName, "min": int, "max": int,
## "chance": float (optional, 0..1]} (same shape as NodeDef.drops).
@export var harvest: Array[Dictionary] = []
## Stage the crop goes back to after a harvest; -1 = the crop is removed (the tile
## stays tilled).
@export var reharvest_to_stage: int = -1
## Chance (0..1) that a harvest also gives back one seed_item.
@export var seed_return_chance: float = 0.0


## Index of the mature stage.
func final_stage() -> int:
	return stages - 1


## Problems with this definition's values (empty when valid). Item ids are checked by
## ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if seed_item.is_empty():
		out.append("seed_item is empty")
	if stages < 2:
		out.append("stages %d < 2" % stages)
	if days_per_stage < 1:
		out.append("days_per_stage %d < 1" % days_per_stage)
	if harvest.is_empty():
		out.append("no harvest")
	for i: int in harvest.size():
		for problem: String in NodeDef.validate_drop(harvest[i]):
			out.append("harvest %d: %s" % [i, problem])
	if reharvest_to_stage < -1 or reharvest_to_stage >= stages - 1:
		out.append("reharvest_to_stage %d outside -1..%d" % [reharvest_to_stage, stages - 2])
	if seed_return_chance < 0.0 or seed_return_chance > 1.0 or not is_finite(seed_return_chance):
		out.append("seed_return_chance %s outside 0..1" % str(seed_return_chance))
	return out
