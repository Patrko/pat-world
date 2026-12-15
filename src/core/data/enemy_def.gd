class_name EnemyDef
extends Resource
## One kind of enemy (SPEC 4.9, 6). Instances are data: data/enemies/<id>.tres, loaded
## and validated by ContentDB. Combat (Combat, Enemies) reads hp, strength, defense,
## agility, body radius, xp and loot; the AI and spawner (task 15b) read speed,
## sight_radius_px, attacks, biomes, night_only, the pack size and
## flee_below_hp_fraction.
##
## The stats are named strength / defense / agility (SPEC: str, def, agi) because
## `str` would shadow the global str() function.
##
## `attacks` lists the enemy's attack patterns (the troll boss has two); the first is
## the primary one. Each entry is a Dictionary with:
##   "kind": StringName       ATTACK_MELEE or ATTACK_PROJECTILE (required);
##   "range_px": float        distance from the body centre at which it attacks (required, > 0);
##   "windup_ticks": int      telegraph before the hit (required, >= 0);
##   "cooldown_ticks": int    ticks between attacks (required, >= 1);
##   "id": StringName         pattern name (optional, for views and the AI);
##   "arc_degrees": float     melee hit arc (optional, default DEFAULT_ARC_DEGREES, 1..360);
##   "power": float           damage multiplier on strength (optional, default 1.0, > 0);
##   "projectile_speed_px": float  projectile speed in px/s (projectile kind; optional,
##                            default DEFAULT_PROJECTILE_SPEED_PX, > 0).
## Read them with the attack_* helpers.

const ATTACK_MELEE: StringName = &"melee"
const ATTACK_PROJECTILE: StringName = &"projectile"
const ATTACK_KINDS: Array[StringName] = [ATTACK_MELEE, ATTACK_PROJECTILE]
const ATTACK_KEYS: Array[String] = ["kind", "range_px", "windup_ticks", "cooldown_ticks", "id", "arc_degrees",
		"power", "projectile_speed_px"]
const DEFAULT_ARC_DEGREES: float = 90.0
const DEFAULT_PROJECTILE_SPEED_PX: float = 120.0

## Unique id; also the file name (data/enemies/<id>.tres).
@export var id: StringName = &""
@export var display_name: String = ""
## Character sheet id (assets/placeholder/chars/<sprite>.png); resolved by views.
@export var sprite: StringName = &""
@export var hp: int = 1
@export var strength: int = 0
@export var defense: int = 0
@export var agility: int = 0
## Movement speed in pixels per second.
@export var speed: float = 0.0
## Notices players within this distance (pixels, body centre to feet centre).
@export var sight_radius_px: float = 0.0
## Body circle radius in pixels: hit tests use the circle, movement the box
## Enemies.box_for_radius(body_radius_px).
@export var body_radius_px: float = 5.0
## Attack patterns, see the class comment. At least one.
@export var attacks: Array[Dictionary] = []
## XP given to the player that kills it.
@export var xp: int = 0
## Rolled when it dies, same shape as NodeDef.drops:
## {"item_id": StringName, "min": int, "max": int, "chance": float (optional)}.
@export var loot: Array[Dictionary] = []
## Terrain names (Terrain.name_of) it spawns on. Empty = never spawned by the biome
## rules (the troll boss lives at its lair).
@export var biomes: Array[StringName] = []
## Spawns only at night.
@export var night_only: bool = false
## Spawned in groups of pack_min..pack_max.
@export var pack_min: int = 1
@export var pack_max: int = 1
## Runs away below this share of its max HP; 0 = never flees.
@export var flee_below_hp_fraction: float = 0.0

## Terrain ids of `biomes`; filled by ContentDB when it loads the definition.
var biome_ids: Array[int] = []


## Problems with this definition's values (empty when valid). Loot item ids are checked
## by ContentDB.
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
	for value_name: String in ["strength", "defense", "agility", "xp"]:
		var value: int = get(value_name)
		if value < 0:
			out.append("%s must be >= 0" % value_name)
	for value_name: String in ["speed", "sight_radius_px"]:
		var value: float = get(value_name)
		if value < 0.0 or not is_finite(value):
			out.append("%s must be >= 0" % value_name)
	if body_radius_px <= 0.0 or not is_finite(body_radius_px):
		out.append("body_radius_px must be > 0")
	if attacks.is_empty():
		out.append("no attacks")
	for i: int in attacks.size():
		for problem: String in validate_attack(attacks[i]):
			out.append("attack %d: %s" % [i, problem])
	for biome: StringName in biomes:
		var terrain: int = Terrain.id_of(biome)
		if terrain < 0 or terrain >= Terrain.COUNT:
			out.append("unknown biome \"%s\"" % biome)
	if pack_min < 1 or pack_max < pack_min:
		out.append("bad pack size %d..%d" % [pack_min, pack_max])
	if flee_below_hp_fraction < 0.0 or flee_below_hp_fraction >= 1.0 or not is_finite(flee_below_hp_fraction):
		out.append("flee_below_hp_fraction %s outside 0..<1" % str(flee_below_hp_fraction))
	for i: int in loot.size():
		for problem: String in NodeDef.validate_drop(loot[i]):
			out.append("loot %d: %s" % [i, problem])
	return out


## Problems with one attack entry (shape and values).
static func validate_attack(attack: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for key: Variant in attack:
		if not (key is String or key is StringName) or not ATTACK_KEYS.has(str(key)):
			out.append("unknown field %s" % str(key))
	var kind: Variant = attack.get("kind")
	if not (kind is String or kind is StringName) or not ATTACK_KINDS.has(StringName(str(kind))):
		out.append("unknown kind %s" % str(kind))
	var range_px: Variant = attack.get("range_px")
	if not _is_number(range_px) or float(range_px) <= 0.0:
		out.append("range_px must be a number > 0")
	var windup: Variant = attack.get("windup_ticks")
	if not windup is int or int(windup) < 0:
		out.append("windup_ticks must be an int >= 0")
	var cooldown: Variant = attack.get("cooldown_ticks")
	if not cooldown is int or int(cooldown) < 1:
		out.append("cooldown_ticks must be an int >= 1")
	if attack.has("id"):
		var attack_id: Variant = attack["id"]
		if not (attack_id is String or attack_id is StringName) or str(attack_id).is_empty():
			out.append("id must be a non-empty name")
	if attack.has("arc_degrees"):
		var arc: Variant = attack["arc_degrees"]
		if not _is_number(arc) or float(arc) <= 0.0 or float(arc) > 360.0:
			out.append("arc_degrees must be in (0, 360]")
	if attack.has("power"):
		var power: Variant = attack["power"]
		if not _is_number(power) or float(power) <= 0.0:
			out.append("power must be > 0")
	if attack.has("projectile_speed_px"):
		var speed_px: Variant = attack["projectile_speed_px"]
		if not _is_number(speed_px) or float(speed_px) <= 0.0:
			out.append("projectile_speed_px must be > 0")
	return out


## The primary (first) attack, {} when there is none.
func primary_attack() -> Dictionary:
	return attacks[0] if not attacks.is_empty() else {}


## Attack entry fields, read with defaults (call on validated entries).
static func attack_kind(attack: Dictionary) -> StringName:
	return SerialUtil.to_string_name(attack.get("kind"), ATTACK_MELEE)


static func attack_id(attack: Dictionary) -> StringName:
	return SerialUtil.to_string_name(attack.get("id"))


static func attack_range(attack: Dictionary) -> float:
	return SerialUtil.to_float(attack.get("range_px"), 0.0)


static func attack_windup_ticks(attack: Dictionary) -> int:
	return SerialUtil.to_int(attack.get("windup_ticks"), 0)


static func attack_cooldown_ticks(attack: Dictionary) -> int:
	return SerialUtil.to_int(attack.get("cooldown_ticks"), 1)


static func attack_arc_degrees(attack: Dictionary) -> float:
	return SerialUtil.to_float(attack.get("arc_degrees"), DEFAULT_ARC_DEGREES)


static func attack_power(attack: Dictionary) -> float:
	return SerialUtil.to_float(attack.get("power"), 1.0)


static func attack_projectile_speed(attack: Dictionary) -> float:
	return SerialUtil.to_float(attack.get("projectile_speed_px"), DEFAULT_PROJECTILE_SPEED_PX)


static func _is_number(value: Variant) -> bool:
	return value is int or value is float
