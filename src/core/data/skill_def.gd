class_name SkillDef
extends Resource
## One combat skill (SPEC 4.9, 6), used from the two skill slots (Q / R) with
## UseSkillCommand. Instances are data: data/skills/<id>.tres, loaded and validated by
## ContentDB. The rules live in Combat (Combat.use_skill).
##
## Shapes:
## - SHAPE_ARC: one melee hit in an arc of arc_degrees (0 = the weapon's arc) and
##   reach_px (0 = the weapon's reach) in the aim direction, attack power x power.
## - SHAPE_CIRCLE: one melee hit on every enemy within reach_px (0 = the weapon's reach)
##   all around the player, attack power x power.
## - SHAPE_DASH: a dash of dash_px in the aim direction (Motion.DASH_TICKS ticks, with
##   collision, no invulnerability), then an arc hit as SHAPE_ARC where the dash ends.
## - SHAPE_HEAL: restores ceil(max HP x heal_fraction) HP, capped at max HP.
## - SHAPE_WHIRL: for duration_ticks the player spins and may walk: a circle hit as
##   SHAPE_CIRCLE every interval_ticks, the first at once (SkillSystem).
## - SHAPE_METEOR: marks a circle of reach_px at the aimed place (at most range_px away);
##   delay_ticks later everything in it is hit and gets `effect` (SkillSystem).
## - SHAPE_SHADOW: jumps behind the nearest enemy in the aim direction within range_px
##   (ShadowStep); the next hit within ShadowStep.CRIT_TICKS is a critical one.
## Attack shapes swing the held melee weapon (or fists: Combat.melee_weapon()).

const SHAPE_ARC: StringName = &"arc"
const SHAPE_CIRCLE: StringName = &"circle"
const SHAPE_DASH: StringName = &"dash"
const SHAPE_HEAL: StringName = &"heal"
const SHAPE_WHIRL: StringName = &"whirl"
const SHAPE_METEOR: StringName = &"meteor"
const SHAPE_SHADOW: StringName = &"shadow"
const SHAPES: Array[StringName] = [SHAPE_ARC, SHAPE_CIRCLE, SHAPE_DASH, SHAPE_HEAL, SHAPE_WHIRL, SHAPE_METEOR,
		SHAPE_SHADOW]

## Unique id; also the file name (data/skills/<id>.tres).
@export var id: StringName = &""
@export var display_name: String = ""
## Icon key; resolved by views.
@export var icon: StringName = &""
## One of SHAPES.
@export var shape: StringName = SHAPE_ARC
@export var stamina_cost: float = 0.0
## Ticks before the skill can be used again (PlayerState.skill_cooldowns).
@export var cooldown_ticks: int = 1
## Attack power multiplier (attack shapes).
@export var power: float = 1.0
## Hit arc (arc and dash shapes); 0 = the weapon's arc.
@export var arc_degrees: float = 0.0
## Hit reach / circle radius in pixels (attack shapes); 0 = the weapon's reach.
@export var reach_px: float = 0.0
## Dash distance in pixels (dash shape).
@export var dash_px: float = 0.0
## Share of max HP restored (heal shape).
@export var heal_fraction: float = 0.0
## Whirl shape: how long it spins and the ticks between its hits.
@export var duration_ticks: int = 0
@export var interval_ticks: int = 0
## Meteor shape: ticks from the mark to the hit.
@export var delay_ticks: int = 0
## How far away the meteor or the enemy of a shadow step may be.
@export var range_px: float = 0.0
## Status effect of the hit (StatusEffects; &"" = none) and how long it lasts.
@export var effect: StringName = &""
@export var effect_ticks: int = 0
## Lowest player level that can assign and use it.
@export var unlock_level: int = 1


## True for the shapes that hit enemies.
func is_attack() -> bool:
	return shape != SHAPE_HEAL and shape != SHAPE_SHADOW


## Problems with this definition's values (empty when valid).
func validate() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if id.is_empty():
		out.append("id is empty")
	if display_name.is_empty():
		out.append("display_name is empty")
	if icon.is_empty():
		out.append("icon is empty")
	if not SHAPES.has(shape):
		out.append("unknown shape \"%s\"" % shape)
	if stamina_cost < 0.0 or not is_finite(stamina_cost):
		out.append("stamina_cost must be >= 0")
	if cooldown_ticks < 1:
		out.append("cooldown_ticks %d < 1" % cooldown_ticks)
	for value_name: String in ["power", "arc_degrees", "reach_px", "dash_px", "heal_fraction", "range_px"]:
		var value: float = get(value_name)
		if value < 0.0 or not is_finite(value):
			out.append("%s must be >= 0" % value_name)
	if arc_degrees > 360.0:
		out.append("arc_degrees %s > 360" % str(arc_degrees))
	if unlock_level < 1:
		out.append("unlock_level %d < 1" % unlock_level)
	if is_attack() and power <= 0.0:
		out.append("an attack skill needs power > 0")
	if shape == SHAPE_DASH and dash_px <= 0.0:
		out.append("a dash skill needs dash_px > 0")
	if shape == SHAPE_WHIRL and (interval_ticks < 1 or duration_ticks < interval_ticks):
		out.append("a whirl skill needs interval_ticks >= 1 and duration_ticks >= interval_ticks")
	if shape == SHAPE_METEOR and (delay_ticks < 1 or reach_px <= 0.0):
		out.append("a meteor skill needs delay_ticks >= 1 and reach_px > 0")
	if (shape == SHAPE_METEOR or shape == SHAPE_SHADOW) and range_px <= 0.0:
		out.append("a %s skill needs range_px > 0" % shape)
	for problem: String in ItemDef.validate_effect(effect, 1.0, effect_ticks):
		out.append(problem)
	if shape == SHAPE_HEAL and (heal_fraction <= 0.0 or heal_fraction > 1.0):
		out.append("a heal skill needs heal_fraction in (0, 1]")
	return out
