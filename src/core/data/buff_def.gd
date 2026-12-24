class_name BuffDef
extends Resource
## One good effect a player can have for a while (SPEC 11.3: food, potions). Instances are
## data: data/buffs/<id>.tres (ContentDB.load_wildlife). Rules: Buffs.

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
## Key of the HUD icon; resolved by views.
@export var icon: StringName = &""
## Walking and sprinting speed is multiplied by this.
@export var speed_factor: float = 1.0
## Attack power is multiplied by this.
@export var damage_factor: float = 1.0
## Heals 1 HP every so many ticks, hungry or not; 0 = does not heal.
@export var regen_interval_ticks: int = 0
## Added to the chance of a critical hit.
@export var crit_chance: float = 0.0
## Better drops and catches (Buffs.is_lucky).
@export var luck: bool = false
## Melee reach is multiplied by this.
@export var reach_factor: float = 1.0
## Cannot burn, does not feel the heat, and dragon fire does half the damage.
@export var fire_proof: bool = false
## Enemies do not notice the player (bosses do); ends with the first attack (Stealth).
@export var invisible: bool = false
## Walks stumps, bushes and flowers down (TrampleSystem).
@export var tramples: bool = false


func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for text_name: String in ["id", "display_name", "icon"]:
		if str(get(text_name)).is_empty():
			out.append("%s is empty" % text_name)
	if not is_finite(speed_factor) or speed_factor <= 0.0 or speed_factor > 2.0:
		out.append("speed_factor %s outside (0, 2]" % str(speed_factor))
	if not is_finite(damage_factor) or damage_factor <= 0.0:
		out.append("damage_factor must be > 0")
	if not is_finite(reach_factor) or reach_factor <= 0.0:
		out.append("reach_factor must be > 0")
	if regen_interval_ticks < 0:
		out.append("regen_interval_ticks %d < 0" % regen_interval_ticks)
	if not is_finite(crit_chance) or crit_chance < 0.0 or crit_chance > 1.0:
		out.append("crit_chance %s outside 0..1" % str(crit_chance))
	return out
