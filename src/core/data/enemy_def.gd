class_name EnemyDef
extends Resource
## One kind of enemy (SPEC 4.9, 6). Instances are data: data/enemies/<id>.tres, loaded
## and validated by ContentDB. Combat (Combat, Enemies) reads hp, strength, defense,
## agility, body radius, xp and loot; the AI (EnemyAISystem) reads speed,
## sight_radius_px, attacks, the movement style fields, keep_min/max_px, pack_alert,
## night_only and flee_below_hp_fraction; the spawner (SpawnSystem) reads biomes,
## spawn_weights, night_only and the pack size; LairBoss reads lair.
##
## The stats are named strength / defense / agility (SPEC: str, def, agi) because
## `str` would shadow the global str() function.
##
## `attacks` lists the enemy's attack patterns (the lair bosses have two); the first is
## the primary one. Each entry is a Dictionary with:
##   "kind": StringName       ATTACK_MELEE or ATTACK_PROJECTILE (required);
##   "range_px": float        distance from the body centre at which it attacks (required, > 0);
##   "windup_ticks": int      telegraph before the hit (required, >= 0);
##   "cooldown_ticks": int    ticks between attacks (required, >= 1);
##   "id": StringName         pattern name (optional, for views and the AI);
##   "arc_degrees": float     melee hit arc (optional, default DEFAULT_ARC_DEGREES, 1..360);
##   "power": float           damage multiplier on strength (optional, default 1.0, > 0);
##   "projectile_speed_px": float  projectile speed in px/s (projectile kind; optional,
##                            default DEFAULT_PROJECTILE_SPEED_PX, > 0);
##   "projectile_item": StringName  item the projectile is (projectile kind; its def_id,
##                            for views; optional, default the attack id; must exist);
##   "effect": StringName     status effect (StatusEffects.IDS) a hit that is not blocked
##                            by a shield puts on the player (optional);
##   "effect_chance": float   chance of it (optional, default 1.0, (0, 1]);
##   "effect_ticks": int      how long it lasts (required with "effect");
##   "fire_ticks": int        the ground it hits burns this long (melee kind and the
##                            dragon's fireballs; optional, BurningGround).
## Read them with the attack_* helpers.

const ATTACK_MELEE: StringName = &"melee"
const ATTACK_PROJECTILE: StringName = &"projectile"
const ATTACK_KINDS: Array[StringName] = [ATTACK_MELEE, ATTACK_PROJECTILE]
const ATTACK_KEYS: Array[String] = ["kind", "range_px", "windup_ticks", "cooldown_ticks", "id", "arc_degrees",
		"power", "projectile_speed_px", "projectile_item", "effect", "effect_chance", "effect_ticks",
		"fire_ticks"]
const DEFAULT_ARC_DEGREES: float = 90.0
## Movement styles: walk (every tick), hop (bursts of hop_move_ticks moving, then
## hop_rest_ticks still), fly (every tick, over water but not over walls or blocking
## nodes: Collision flying rules), ghost (every tick, over and through everything, slower
## inside walls, trees and houses: EnemyPowers.drift).
const MOVE_WALK: StringName = &"walk"
const MOVE_HOP: StringName = &"hop"
const MOVE_FLY: StringName = &"fly"
const MOVE_GHOST: StringName = &"ghost"
const MOVE_STYLES: Array[StringName] = [MOVE_WALK, MOVE_HOP, MOVE_FLY, MOVE_GHOST]
## Values of `brain`: the system that runs the AI, &"" = EnemyAISystem.
const BRAIN_DRAGON: StringName = &"dragon"
const BRAINS: Array[StringName] = [&"", BRAIN_DRAGON]
## Number of difficulty rings (WorldGen.RING_RADII.size() + 1): spawn_weights length.
const RING_COUNT: int = 4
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
## rules (a boss lives at its lair).
@export var biomes: Array[StringName] = []
## Spawns only at night.
@export var night_only: bool = false
## Spawned in groups of pack_min..pack_max.
@export var pack_min: int = 1
@export var pack_max: int = 1
## Runs away below this share of its max HP; 0 = never flees.
@export var flee_below_hp_fraction: float = 0.0
## How it moves: one of MOVE_STYLES.
@export var move_style: StringName = MOVE_WALK
## Hop timing (move_style hop): ticks moving, then ticks still, repeating.
@export var hop_move_ticks: int = 6
@export var hop_rest_ticks: int = 10
## Random turn of the movement direction each tick, up to this many degrees either way
## (erratic flight); 0 = straight.
@export var jitter_degrees: float = 0.0
## Preferred distance band to its target while fighting (pixels, body centre to the
## target's feet centre): backs off when closer than keep_min_px, closes in when
## farther than keep_max_px. Both 0 = closes in to attack range.
@export var keep_min_px: float = 0.0
@export var keep_max_px: float = 0.0
## When one member of its pack notices a player, the whole pack takes that target.
@export var pack_alert: bool = false
## Spawn weight per difficulty ring 0..RING_COUNT - 1 (SpawnSystem). Empty = never
## spawned by the spawn rules.
@export var spawn_weights: Array[float] = []
## Lair id (WorldGen.LAIR_IDS) this enemy is the boss of: spawned once at that lair
## (LairBoss), leashed to it; once defeated it is gone, for good or for returns_after_days.
## &"" = not a boss. A boss's biomes and spawn_weights should be empty; a lair has one boss.
@export var lair: StringName = &""
## In-game days after which a defeated lair boss is back at its lair (LairBoss); 0 = never.
@export var returns_after_days: int = 0
## Status effects (StatusEffects.IDS) it cannot get.
@export var immune: Array[StringName] = []
## Fire jumps over to it from anything that burns near it (StatusEffects).
@export var wooden: bool = false
## Hits do not push it.
@export var heavy: bool = false
## When killed it leaves this many small ones of its kind (EnemyPowers.split); 0 = none.
@export var split_count: int = 0
## Teleports up to this many tiles away when it is hit or a player comes closer than
## keep_min_px (EnemyPowers.try_blink), at most once per blink_cooldown_ticks; 0 = never.
@export var blink_tiles: int = 0
@export var blink_cooldown_ticks: int = 80
## Who runs its AI: one of BRAINS.
@export var brain: StringName = &""
## EnemyDef id of the helpers it calls (the dragon, when it lands); &"" = none.
@export var summons: StringName = &""

## True for a lair boss (`lair` set).
var lair_boss: bool:
	get:
		return not lair.is_empty()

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
		if not Terrain.is_habitat(terrain):
			out.append("unknown biome \"%s\"" % biome)
	if pack_min < 1 or pack_max < pack_min:
		out.append("bad pack size %d..%d" % [pack_min, pack_max])
	if flee_below_hp_fraction < 0.0 or flee_below_hp_fraction >= 1.0 or not is_finite(flee_below_hp_fraction):
		out.append("flee_below_hp_fraction %s outside 0..<1" % str(flee_below_hp_fraction))
	for i: int in loot.size():
		for problem: String in NodeDef.validate_drop(loot[i]):
			out.append("loot %d: %s" % [i, problem])
	if not MOVE_STYLES.has(move_style):
		out.append("unknown move_style \"%s\"" % move_style)
	if hop_move_ticks < 1 or hop_rest_ticks < 0:
		out.append("hop ticks must be move >= 1, rest >= 0")
	if jitter_degrees < 0.0 or jitter_degrees > 180.0 or not is_finite(jitter_degrees):
		out.append("jitter_degrees must be in 0..180")
	if keep_min_px < 0.0 or keep_max_px < keep_min_px or not is_finite(keep_max_px):
		out.append("keep distance must be 0 <= keep_min_px <= keep_max_px")
	if not spawn_weights.is_empty() and spawn_weights.size() != RING_COUNT:
		out.append("spawn_weights needs %d entries (one per ring) or none" % RING_COUNT)
	for weight: float in spawn_weights:
		if weight < 0.0 or not is_finite(weight):
			out.append("spawn_weights must be >= 0")
			break
	if lair_boss and not WorldGen.LAIR_IDS.has(lair):
		out.append("unknown lair \"%s\"" % lair)
	if lair_boss and not (biomes.is_empty() and spawn_weights.is_empty()):
		out.append("a lair boss has no biomes or spawn_weights")
	if returns_after_days < 0 or (returns_after_days > 0 and not lair_boss):
		out.append("returns_after_days must be >= 0, and 0 for all but lair bosses")
	for effect: StringName in immune:
		if not StatusEffects.IDS.has(effect):
			out.append("unknown effect \"%s\" in immune" % effect)
	if split_count < 0 or blink_tiles < 0 or blink_cooldown_ticks < 1:
		out.append("split_count and blink_tiles must be >= 0, blink_cooldown_ticks >= 1")
	if not BRAINS.has(brain):
		out.append("unknown brain \"%s\"" % brain)
	return out


## Spawn weight in difficulty ring `ring` (0 outside spawn_weights).
func spawn_weight(ring: int) -> float:
	if ring < 0 or ring >= spawn_weights.size():
		return 0.0
	return spawn_weights[ring]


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
	if attack.has("projectile_item"):
		var item: Variant = attack["projectile_item"]
		if not (item is String or item is StringName) or str(item).is_empty():
			out.append("projectile_item must be a non-empty name")
	if attack.has("fire_ticks") and (not attack["fire_ticks"] is int or attack_fire_ticks(attack) < 0):
		out.append("fire_ticks must be an int >= 0")
	if attack.has("effect"):
		out.append_array(ItemDef.validate_effect(attack_effect(attack), attack_effect_chance(attack),
				attack_effect_ticks(attack)))
	elif attack.has("effect_chance") or attack.has("effect_ticks"):
		out.append("effect_chance and effect_ticks need an effect")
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
	var value: Variant = attack.get("range_px")
	return value if value is float else SerialUtil.to_float(value, 0.0)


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


static func attack_projectile_item(attack: Dictionary) -> StringName:
	return SerialUtil.to_string_name(attack.get("projectile_item"), attack_id(attack))


static func attack_effect(attack: Dictionary) -> StringName:
	return SerialUtil.to_string_name(attack.get("effect"))


static func attack_effect_chance(attack: Dictionary) -> float:
	return SerialUtil.to_float(attack.get("effect_chance"), 1.0)


static func attack_effect_ticks(attack: Dictionary) -> int:
	return SerialUtil.to_int(attack.get("effect_ticks"), 0)


static func attack_fire_ticks(attack: Dictionary) -> int:
	return SerialUtil.to_int(attack.get("fire_ticks"), 0)


static func _is_number(value: Variant) -> bool:
	return value is int or value is float
