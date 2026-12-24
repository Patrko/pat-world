class_name AnimalLooks
extends RefCounted
## Which picture an animal shows (SPEC 11.3, 11.11): sheet, pose, status mark, and the
## frames of a dragon egg. Pure: reads the state, no nodes. Used by AnimalView, MountRig,
## EggsView and the tests.

const EAT_ACTION: StringName = &"eat"
const SIT_ACTION: StringName = &"sit"
const HURT_ACTION: StringName = &"hurt"
const ATTACK_ACTION: StringName = &"attack"

## What floats above an animal for as long as it is so (AnimalView.STATUS bubble).
const MARK_NONE: StringName = &""
const MARK_PRODUCT: StringName = &"product"
const MARK_DOWN: StringName = &"down"
const MARK_LOVE: StringName = &"love"

## dragon_egg.png frames.
const EGG_WHOLE: int = 0
const EGG_WARM: int = 1
const EGG_CRACK_LIGHT: int = 2
const EGG_CRACK_HEAVY: int = 3
const EGG_HATCHED: int = 4
const EGG_LIGHT_FROM: float = 0.45
const EGG_HEAVY_FROM: float = 0.75
const EGG_GLOW_SECONDS: float = 0.6
## Shaking starts here and comes more often towards the end (seconds between two shakes).
const EGG_SHAKE_FROM: float = 0.7
const EGG_SHAKE_EVERY: Vector2 = Vector2(3.2, 0.7)
const EGG_SHAKE_STEPS: Array[int] = [1, -1, 1, -1, 0]
const EGG_SHAKE_STEP_SECONDS: float = 0.06

static var _exists: Dictionary[StringName, bool] = {}


## The sheet for `animal` now: a baby its own small one, a saddled horse with its saddle, a
## tamed sheep without wool shorn, a tamed wolf with its collar; kinds without such a sheet
## their normal one.
static func sheet_for(animal: EntityState) -> StringName:
	var def: AnimalDef = Animals.def_of(animal)
	var sprite: StringName = def.sprite if def != null else animal.def_id
	return pick_sheet(sprite, Animals.is_baby(animal), Animals.is_tamed(animal), Animals.has_product(animal),
			Animals.is_saddled(animal))


static func pick_sheet(sprite: StringName, baby: bool, tamed: bool, product: bool, saddled: bool) -> StringName:
	if baby:
		return _variant(sprite, "_baby")
	if saddled:
		return _variant(sprite, "_saddled")
	if tamed:
		var tame: StringName = _variant(sprite, "_tame")
		return tame if tame != sprite or product else _variant(sprite, "_shorn")
	return sprite


static func has_sheet(id: StringName) -> bool:
	if not _exists.has(id):
		_exists[id] = ResourceLoader.exists("%s%s.png" % [AnimatedCharacter.CHARS_DIR, id])
	return _exists[id]


static func _variant(sprite: StringName, suffix: String) -> StringName:
	var id: StringName = StringName(String(sprite) + suffix)
	return id if has_sheet(id) else sprite


## The action an animal keeps doing in `ai_state` while it does not walk: eating, sitting (a
## pet that is down or was told to stay); &"" = just standing. `visual` decides what its
## sheet can show.
static func pose_for(visual: AnimatedCharacter, ai_state: StringName, staying: bool, moving: bool) -> StringName:
	if ai_state == AnimalSystem.STATE_DOWN:
		return SIT_ACTION if visual.has_action(SIT_ACTION) else HURT_ACTION
	if moving:
		return &""
	if ai_state == AnimalSystem.STATE_EAT and visual.has_action(EAT_ACTION):
		return EAT_ACTION
	if staying and ai_state == AnimalSystem.STATE_IDLE and visual.has_action(SIT_ACTION):
		return SIT_ACTION
	return &""


## The lasting mark above `animal`.
static func mark_for(animal: EntityState) -> StringName:
	if animal.ai_state == AnimalSystem.STATE_DOWN:
		return MARK_DOWN
	if Animals.has_product(animal):
		return MARK_PRODUCT
	return MARK_LOVE if Animals.is_fed(animal) else MARK_NONE


## Hearts shown for `def`: how many feedings tame it for sure.
static func hearts_needed(def: AnimalDef) -> int:
	return maxi(def.tame_chances.size(), 1) if def != null else 3


# --- The egg ----------------------------------------------------------------------------

## Frame of an egg that is `progress` (Pets.egg_progress) far, `warm` = by a fire, at `time` s.
static func egg_frame(progress: float, warm: bool, time: float) -> int:
	if not warm:
		return EGG_WHOLE
	if progress >= EGG_HEAVY_FROM:
		return EGG_CRACK_HEAVY
	if progress >= EGG_LIGHT_FROM:
		return EGG_CRACK_LIGHT
	return EGG_WARM if fposmod(time, 2.0 * EGG_GLOW_SECONDS) < EGG_GLOW_SECONDS else EGG_WHOLE


## Sideways offset (whole px) of a shaking egg at `time` s.
static func egg_shake(progress: float, time: float) -> int:
	if progress < EGG_SHAKE_FROM:
		return 0
	var late: float = clampf((progress - EGG_SHAKE_FROM) / (1.0 - EGG_SHAKE_FROM), 0.0, 1.0)
	var every: float = lerpf(EGG_SHAKE_EVERY.x, EGG_SHAKE_EVERY.y, snappedf(late, 0.25))
	var step: int = int(fposmod(time, every) / EGG_SHAKE_STEP_SECONDS)
	return EGG_SHAKE_STEPS[step] if step < EGG_SHAKE_STEPS.size() else 0
