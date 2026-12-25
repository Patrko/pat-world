class_name EventRules
extends RefCounted
## Which sound the events of version 2.0 make (SPEC 11.3 to 11.8). Pure and static: tables by
## event type for the ones that always sound the same, functions for those that depend on
## what is in them. EventSounds plays them; the older events are in AudioDirector and
## SoundRules. An event in none of these places is silent on purpose: the list with the
## reasons is in tests/game/test_event_sounds.gd, which fails for an event nobody decided on.

## Heard only by the player it happens to, in the middle.
const PRIVATE: Dictionary[StringName, StringName] = {
	&"fish_bite": SoundBank.FISH_BITE,
	&"fish_escaped": SoundBank.FISH_ESCAPE,
	&"player_poisoned": SoundBank.POISONED,
	&"buff_started": SoundBank.POTION_START,
	&"buff_ended": SoundBank.POTION_END,
	&"blood_moon_survived": SoundBank.BLOOD_MOON_SURVIVED,
	&"job_taken": SoundBank.JOB_TAKEN,
	&"job_dropped": SoundBank.UI_BACK,
	&"job_ready": SoundBank.JOB_READY,
	&"quest_ready": SoundBank.JOB_READY,
	&"job_completed": SoundBank.JOB_DONE,
	&"npc_present": SoundBank.GIFT_LIKED,
}
## What a player does to data.tile: in the middle for the player itself.
const DONE_AT_TILE: Dictionary[StringName, StringName] = {
	&"fishing_started": SoundBank.FISH_CAST,
	&"fish_caught": SoundBank.FISH_CATCH,
	&"sand_dug": SoundBank.DIG,
	&"treasure_found": SoundBank.TREASURE,
	&"stump_hit": SoundBank.CHOP,
	&"stump_removed": SoundBank.STUMP_BREAK,
	&"sapling_planted": SoundBank.SAPLING,
	&"sapling_removed": SoundBank.PLUCK,
	&"structure_repaired": SoundBank.REPAIR,
	&"structure_collected": SoundBank.HARVEST,
	&"campfire_lit": SoundBank.FIRE_LIT,
	&"npc_knocked": SoundBank.KNOCK,
}
## What happens on data.tile by itself (a player_id only says whose it is).
const AT_TILE: Dictionary[StringName, StringName] = {
	&"teleporter_linked": SoundBank.UI_CONFIRM,
	&"sprinkler_watered": SoundBank.SPRINKLER,
	&"hive_filled": SoundBank.BEES,
	&"trap_triggered": SoundBank.TRAP,
	&"alarm_rang": SoundBank.ALARM_BELL,
	&"campfire_out": SoundBank.FIRE_OUT,
	&"egg_hatched": SoundBank.EGG_HATCH,
}
## What happens at data.position.
const AT_POSITION: Dictionary[StringName, StringName] = {
	&"ground_slam": SoundBank.SLAM,
	&"fireball_landed": SoundBank.FIRE_BURST,
	&"enemy_blinked": SoundBank.IMP_BLINK,
	&"enemy_split": SoundBank.FIRE_HOP,
	&"animal_born": SoundBank.ANIMAL_HEARTS,
	&"boomerang_turned": SoundBank.BOOMERANG_TURN,
}
## What happens to data.entity_id, heard where it stands.
const AT_ENTITY: Dictionary[StringName, StringName] = {
	&"animal_fed": SoundBank.ANIMAL_EAT,
	&"animal_tamed": SoundBank.ANIMAL_HEARTS,
	&"animal_petted": SoundBank.ANIMAL_HEARTS,
	&"animal_saddled": SoundBank.MOUNT,
	&"enemy_healed": SoundBank.VAMPIRE_HEAL,
}
## The whole world hears these.
const FOR_ALL: Dictionary[StringName, StringName] = {
	&"blood_moon_coming": SoundBank.BLOOD_MOON_COMING,
	&"meteor_shower_coming": SoundBank.STAR_SHOWER,
	&"boss_returned": SoundBank.DRAGON_ROAR,
}
## Events EventSounds handles one by one.
const SPECIAL: Array[StringName] = [
	&"attack_swung", &"projectile_spawned", &"projectile_removed", &"grapple_used", &"shadow_stepped", &"skill_marked", &"charges_changed",
	&"explosion", &"danger_area", &"strike_landed", &"turret_fired", &"structure_damaged", &"structure_destroyed",
	&"player_teleported", &"effect_started", &"egg_warm", &"fishing_ended", &"animal_hit", &"animal_killed", &"animal_collected",
	&"animal_looked", &"pet_following", &"pet_attacked", &"pet_hit", &"pet_fell", &"pet_got_up", &"mounted", &"dismounted",
	&"enemy_despawned", &"enemy_windup", &"enemy_state_changed", &"blood_moon_wave", &"kill_streak", &"kill_streak_ended",
	&"gift_given", &"friendship_changed", &"npc_bark", &"pinged", &"player_joined", &"player_left",
]

const DRAGON: StringName = &"dragon"
const CAMPFIRE_STATION: StringName = &"campfire"
const POTION_TAG: StringName = &"potion"
## Drunk without being tagged a potion.
const DRINKS: Array[StringName] = [&"milk", &"health_potion"]
const _CLOTH: Array[StringName] = [&"carpet_red", &"carpet_blue", &"banner_red", &"banner_blue", &"painting"]
const _STYLES: Dictionary[StringName, StringName] = {
	ItemDef.STYLE_FIREBALL: SoundBank.STAFF_FIRE,
	ItemDef.STYLE_SHARDS: SoundBank.STAFF_ICE,
	ItemDef.STYLE_LIGHTNING: SoundBank.STAFF_LIGHTNING,
	ItemDef.STYLE_BOLT: SoundBank.CROSSBOW,
	ItemDef.STYLE_GRAPPLE: SoundBank.GRAPPLE_SHOT,
	ItemDef.STYLE_BOMB: SoundBank.THROW,
	ItemDef.STYLE_BOOMERANG: SoundBank.SWING,
	ItemDef.STYLE_SLAM: SoundBank.SWING,
	ItemDef.STYLE_STAR: SoundBank.SWING,
}
const _STATIONS: Dictionary[StringName, StringName] = {
	&"furnace": SoundBank.CRAFT_FURNACE,
	&"campfire": SoundBank.CRAFT_FIRE,
	&"cauldron": SoundBank.CRAFT_CAULDRON,
}
const _EFFECTS: Dictionary[StringName, StringName] = {
	&"burning": SoundBank.CATCH_FIRE,
	&"frozen": SoundBank.FREEZE,
	&"poisoned": SoundBank.POISONED,
	&"stunned": SoundBank.STUNNED,
}
const _GIFTS: Dictionary[StringName, StringName] = {
	&"liked": SoundBank.GIFT_LIKED,
	&"okay": SoundBank.GIFT_OKAY,
	&"disliked": SoundBank.GIFT_DISLIKED,
}
## Attacks with a sound of their own: enemy id, "/", attack id. Others are a plain swing.
const _ATTACKS: Dictionary[String, StringName] = {
	"fire_slime/hop": SoundBank.FIRE_HOP,
	"scorpion/sting": SoundBank.SCORPION_STING,
	"lava_golem/smash": SoundBank.GOLEM_SMASH,
	"lava_golem/quake": SoundBank.GOLEM_QUAKE,
	"ash_wraith/touch": SoundBank.WRAITH_TOUCH,
	"dragon/claw": SoundBank.DRAGON_CLAW,
	"dragon/tail": SoundBank.DRAGON_TAIL,
	"dragon/breath": SoundBank.DRAGON_BREATH,
	"dragon/shockwave": SoundBank.DRAGON_LAND,
}
## Semitones of the kill streak's steps: a scale of five notes, so it never clashes.
const _STREAK: Array[int] = [0, 2, 4, 7, 9, 12, 14]


## A player's swing or shot with attack style `style` (ItemDef.STYLE_*).
static func swing_effect(style: StringName, ranged: bool) -> StringName:
	return _STYLES.get(style, SoundBank.BOW if ranged else SoundBank.SWING)


static func skill_effect(skill_id: StringName) -> StringName:
	return SoundBank.SHADOW_STEP if skill_id == &"shadow_step" else SoundBank.SKILL


## What an enemy's attack sounds like when it strikes.
static func attack_effect(def_id: StringName, attack_id: StringName) -> StringName:
	return _ATTACKS.get("%s/%s" % [def_id, attack_id], SoundBank.SWING)


static func shot_effect(def_id: StringName) -> StringName:
	return SoundBank.IMP_THROW if def_id == &"imp_fire" else SoundBank.BOW


static func blast_effect(source: StringName) -> StringName:
	if source == &"meteor" or source == &"shower":
		return SoundBank.METEOR_HIT
	return SoundBank.FIRE_BURST if source == &"fireball" else SoundBank.EXPLOSION


static func status_effect(effect: StringName) -> StringName:
	return _EFFECTS.get(effect, &"")


## True when damage in `e` comes from a lasting effect (burning, poison), not from a blow.
static func is_lasting(e: GameEvent) -> bool:
	return not SerialUtil.to_string_name(e.data.get("effect")).is_empty()


static func gift_effect(taste: StringName) -> StringName:
	return _GIFTS.get(taste, SoundBank.GIFT_OKAY)


static func craft_effect(recipe: RecipeDef) -> StringName:
	return _STATIONS.get(recipe.station, SoundBank.CRAFT) if recipe != null else SoundBank.CRAFT


static func use_effect(item: ItemDef) -> StringName:
	if item != null and (item.tags.has(POTION_TAG) or DRINKS.has(item.id)):
		return SoundBank.DRINK
	return SoundBank.EAT


## A piece is put down: by what it is made of.
static func place_effect(def: StructureDef) -> StringName:
	if def == null:
		return SoundBank.PLACE
	if def.layer == StructureDef.LAYER_ROOF:
		return SoundBank.PLACE_ROOF
	if _CLOTH.has(def.id):
		return SoundBank.PLACE_CLOTH
	return _by_material(def, SoundBank.PLACE, SoundBank.PLACE_STONE, SoundBank.PLACE_METAL)


static func damage_effect(def: StructureDef) -> StringName:
	return _by_material(def, SoundBank.DAMAGE_WOOD, SoundBank.DAMAGE_STONE, SoundBank.DAMAGE_METAL)


static func break_effect(def: StructureDef) -> StringName:
	return _by_material(def, SoundBank.BREAK_WOOD, SoundBank.BREAK_STONE, SoundBank.BREAK_METAL)


static func door_effect(def: StructureDef) -> StringName:
	if def != null and def.connect_group == &"fence":
		return SoundBank.GATE
	return _by_material(def, SoundBank.DOOR, SoundBank.HEAVY_DOOR, SoundBank.HEAVY_DOOR)


static func _by_material(def: StructureDef, wood: StringName, stone: StringName, metal: StringName) -> StringName:
	if def == null:
		return wood
	match def.material:
		&"stone", &"brick":
			return stone
		&"iron":
			return metal
	return wood


static func collect_effect(item_id: StringName) -> StringName:
	if item_id == &"milk":
		return SoundBank.MILK
	return SoundBank.SHEAR if item_id == &"wool" else SoundBank.PLUCK


## Pitch of the kill streak's sound at `kills` kills (2 = the first step).
static func streak_pitch(kills: int) -> float:
	return pow(2.0, float(_STREAK[clampi(kills - 2, 0, _STREAK.size() - 1)]) / 12.0)


## Seconds from a flash to its thunder, `distance` px away: enough to tell near from far.
static func thunder_delay(distance: float) -> float:
	return clampf(0.08 + 0.0025 * distance, 0.08, 1.2)
