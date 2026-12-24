class_name LootTableDef
extends Resource
## A table of things to win (SPEC 11.3: fishing, treasure). Instances are data:
## data/loot/<id>.tres (ContentDB.load_wildlife).
##
## A roll gives everything in `always` (NodeDef.drops shape), then rolls_min..rolls_max
## picks from `entries` by weight.

const ENTRY_KEYS: Array[String] = ["item_id", "min", "max", "weight", "rare"]
## Weight of a rare entry is multiplied by this for a lucky player.
const LUCK_FACTOR: float = 2.0

@export var id: StringName = &""
@export var always: Array[Dictionary] = []
@export var rolls_min: int = 1
@export var rolls_max: int = 1
## {"item_id": StringName, "min": int, "max": int, "weight": float, "rare": bool}
@export var entries: Array[Dictionary] = []


## One roll with `rng`: [[item_id, count], ...]. The same entry can come twice.
func roll(rng: RandomNumberGenerator, lucky: bool = false) -> Array:
	var out: Array = Gathering.roll_drop_list(always, rng)
	if entries.is_empty():
		return out
	var weights: Array[float] = []
	var total: float = 0.0
	for entry: Dictionary in entries:
		var weight: float = SerialUtil.to_float(entry.get("weight"), 0.0) if NodeDef.is_available(entry) else 0.0
		if lucky and SerialUtil.to_bool(entry.get("rare"), false):
			weight *= LUCK_FACTOR
		weights.append(weight)
		total += weight
	for i: int in rng.randi_range(rolls_min, rolls_max):
		var at: float = rng.randf() * total
		var picked: Dictionary = entries[entries.size() - 1]
		for k: int in entries.size():
			at -= weights[k]
			if at < 0.0:
				picked = entries[k]
				break
		out.append([NodeDef.drop_item_id(picked), rng.randi_range(NodeDef.drop_min(picked), NodeDef.drop_max(picked))])
	return out


## Every item id the table can give.
func item_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for entry: Dictionary in always + entries:
		out.append(NodeDef.drop_item_id(entry))
	return out


func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if always.is_empty() and entries.is_empty():
		out.append("nothing in it")
	if rolls_min < 0 or rolls_max < rolls_min:
		out.append("bad rolls %d..%d" % [rolls_min, rolls_max])
	for i: int in always.size():
		for problem: String in NodeDef.validate_drop(always[i]):
			out.append("always %d: %s" % [i, problem])
	for i: int in entries.size():
		for problem: String in _validate_entry(entries[i]):
			out.append("entry %d: %s" % [i, problem])
	return out


static func _validate_entry(entry: Dictionary) -> PackedStringArray:
	var drop: Dictionary = entry.duplicate()
	drop.erase("weight")
	drop.erase("rare")
	var out: PackedStringArray = NodeDef.validate_drop(drop)
	if entry.has("chance"):
		out.append("unknown field chance")
	var weight: Variant = entry.get("weight")
	if not (weight is float or weight is int) or SerialUtil.to_float(weight, 0.0) <= 0.0:
		out.append("weight must be > 0")
	if entry.has("rare") and not entry["rare"] is bool:
		out.append("rare must be true or false")
	return out
