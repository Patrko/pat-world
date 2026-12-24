class_name AnimalDef
extends Resource
## One kind of animal (SPEC 11.3). Instances are data: data/animals/<id>.tres, loaded and
## validated by ContentDB (load_wildlife). An animal on the map is an EntityState of kind
## `animal`; the rules are in Animals (taming, products, babies), AnimalSystem (behaviour,
## spawning), Pets (companions) and Riding.

## Unique id; also the file name.
@export var id: StringName = &""
@export var display_name: String = ""
## Key of the sprite sheet; resolved by views.
@export var sprite: StringName = &""
@export var hp: int = 10
@export var defense: int = 0
@export var body_radius_px: float = 5.0
## Wandering speed, pixels per second.
@export var speed: float = 24.0
## Running away.
@export var flee_speed: float = 60.0
## A companion running after its owner; 0 = flee_speed.
@export var follow_speed: float = 0.0
## Moves over water (Collision's flying rules).
@export var flying: bool = false
## Runs away from players who sprint or ride near it, not only when hit.
@export var shy: bool = false

# Living in the wild.
## Terrain names it spawns on; empty = never spawns by itself.
@export var biomes: Array[StringName] = []
## Chance weight among the kinds of a tile; 0 = never spawns by itself.
@export var spawn_weight: float = 0.0
@export var group_min: int = 1
@export var group_max: int = 1
## What a hunted one drops (NodeDef.drops shape).
@export var loot: Array[Dictionary] = []
@export var xp: int = 3

# Taming.
## Item that tames and feeds it; &"" = cannot be tamed.
@export var food: StringName = &""
## Chance to be tamed at the first, second... feeding; the last entry counts for all
## later ones.
@export var tame_chances: Array[float] = [0.35, 0.65, 1.0]
## Tamed ones give this item (&"" = nothing) ...
@export var product: StringName = &""
@export var product_count: int = 1
## ... every so many days, with this chance per time.
@export var product_days: int = 1
@export var product_chance: float = 1.0
## Item the player must carry to take it (a bucket); not used up.
@export var product_tool: StringName = &""
## What the prompt says: "Collect egg", "Milk", "Shear".
@export var product_verb: String = ""
## Two fed adults near each other have a baby.
@export var breeds: bool = false
## Can be ridden with a saddle.
@export var rideable: bool = false

# Pets.
## Follows its owner instead of staying at home (one at a time; stay / follow on E).
@export var companion: bool = false
## EnemyDef id this one is made from: a weak enemy of that kind fed with `food`.
@export var tamed_from_enemy: StringName = &""
## Attack power of a companion that fights; 0 = it does not.
@export var fight_power: int = 0
@export var fight_range_px: float = 0.0
@export var fight_cooldown_ticks: int = 20

## Terrain ids of `biomes`; filled by ContentDB.
var biome_ids: Array[int] = []


func is_tameable() -> bool:
	return not food.is_empty()


## Problems with this definition's values (empty when valid). Other ids are checked by
## ContentDB.
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if display_name.is_empty():
		out.append("display_name is empty")
	if sprite.is_empty():
		out.append("sprite is empty")
	if hp < 1:
		out.append("hp %d < 1" % hp)
	if not is_finite(body_radius_px) or body_radius_px <= 0.0:
		out.append("body_radius_px must be > 0")
	for value_name: String in ["defense", "speed", "flee_speed", "follow_speed", "spawn_weight", "xp", "fight_power",
			"fight_range_px"]:
		var value: float = get(value_name)
		if value < 0.0 or not is_finite(value):
			out.append("%s must be >= 0" % value_name)
	for biome: StringName in biomes:
		if not Terrain.is_generated(Terrain.id_of(biome)):
			out.append("unknown biome \"%s\"" % biome)
	if spawn_weight > 0.0 and biomes.is_empty():
		out.append("spawn_weight without biomes")
	if group_min < 1 or group_max < group_min:
		out.append("bad group size %d..%d" % [group_min, group_max])
	for i: int in loot.size():
		for problem: String in NodeDef.validate_drop(loot[i]):
			out.append("loot %d: %s" % [i, problem])
	if is_tameable() and tame_chances.is_empty():
		out.append("tame_chances is empty")
	for chance: float in tame_chances:
		if chance < 0.0 or chance > 1.0 or not is_finite(chance):
			out.append("tame chance %s outside 0..1" % str(chance))
	if not product.is_empty():
		if product_count < 1 or product_days < 1:
			out.append("product_count and product_days must be >= 1")
		if product_chance <= 0.0 or product_chance > 1.0:
			out.append("product_chance %s outside (0, 1]" % str(product_chance))
		if product_verb.is_empty():
			out.append("a product needs a product_verb")
	if fight_power > 0 and (fight_range_px <= 0.0 or fight_cooldown_ticks < 1):
		out.append("a fighter needs fight_range_px > 0 and fight_cooldown_ticks >= 1")
	return out
