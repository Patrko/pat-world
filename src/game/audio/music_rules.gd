class_name MusicRules
extends RefCounted
## Which music track plays in a world (SPEC 10.1, 11.11), by priority: the fight while a boss
## bar shows (the dragon has its own track), else a blood moon, else the land (snow, Ember
## Wastes), else night from dusk to dawn, else day. Another land only counts once the player
## has stood on it for LAND_HOLD_SECONDS, so walking along a border does not flip the music;
## the first look (a world just entered) counts at once.
## Pure: main scene values in, a track id out.

const LAND_HOLD_SECONDS: float = 3.0
## Lands with music of their own; &"" = everywhere else.
const LAND_SNOW: StringName = &"snow"
const LAND_WASTES: StringName = &"wastes"

var _land: StringName = &""
var _known: bool = false
## How long the ground has disagreed with _land.
var _other_seconds: float = 0.0


## A new world: the next look at the ground counts at once.
func reset() -> void:
	_known = false
	_other_seconds = 0.0


## One frame: the track that should play now. `boss` = id of the boss whose bar shows (&"" =
## none), `ground` = Terrain name under the player.
func update(delta: float, boss: StringName, blood_moon: bool, ground: StringName, night: bool) -> StringName:
	var land: StringName = land_of(ground)
	if not _known:
		_known = true
		_land = land
		_other_seconds = 0.0
	elif land == _land:
		_other_seconds = 0.0
	else:
		_other_seconds += delta
		if _other_seconds >= LAND_HOLD_SECONDS:
			_land = land
			_other_seconds = 0.0
	return pick(boss, blood_moon, _land, night)


static func land_of(ground: StringName) -> StringName:
	if FootstepRules.is_snow(ground):
		return LAND_SNOW
	return LAND_WASTES if AmbienceRules.WASTES.has(ground) else &""


static func pick(boss: StringName, blood_moon: bool, land: StringName, night: bool) -> StringName:
	if not boss.is_empty():
		return SoundBank.MUSIC_DRAGON if boss == EventRules.DRAGON else SoundBank.MUSIC_BOSS
	if blood_moon:
		return SoundBank.MUSIC_BLOOD_MOON
	if land == LAND_SNOW:
		return SoundBank.MUSIC_SNOW
	if land == LAND_WASTES:
		return SoundBank.MUSIC_EMBER
	return SoundBank.MUSIC_NIGHT if night else SoundBank.MUSIC_DAY


## Night music from dusk until dawn begins (ClockState.PHASE_*).
static func is_night(phase: StringName) -> bool:
	return phase == ClockState.PHASE_DUSK or phase == ClockState.PHASE_NIGHT
