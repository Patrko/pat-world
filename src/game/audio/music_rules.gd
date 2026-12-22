class_name MusicRules
extends RefCounted
## Which music track plays in a world (SPEC 10.1), by priority: boss while a boss bar
## shows, else snow, else night from dusk to dawn, else day. The snow only counts once the
## player has stood on it (or off it again) for SNOW_HOLD_SECONDS, so walking along a
## border does not flip the music; the first look (a world just entered) counts at once.
## Pure: main scene values in, a track id out.

const SNOW_HOLD_SECONDS: float = 3.0

var _in_snow: bool = false
var _known: bool = false
## How long the ground has disagreed with _in_snow.
var _other_seconds: float = 0.0


## A new world: the next look at the ground counts at once.
func reset() -> void:
	_known = false
	_other_seconds = 0.0


## One frame: the track that should play now.
func update(delta: float, boss_shown: bool, on_snow: bool, night: bool) -> StringName:
	if not _known:
		_known = true
		_in_snow = on_snow
		_other_seconds = 0.0
	elif on_snow == _in_snow:
		_other_seconds = 0.0
	else:
		_other_seconds += delta
		if _other_seconds >= SNOW_HOLD_SECONDS:
			_in_snow = on_snow
			_other_seconds = 0.0
	return pick(boss_shown, _in_snow, night)


static func pick(boss_shown: bool, in_snow: bool, night: bool) -> StringName:
	if boss_shown:
		return SoundBank.MUSIC_BOSS
	if in_snow:
		return SoundBank.MUSIC_SNOW
	return SoundBank.MUSIC_NIGHT if night else SoundBank.MUSIC_DAY


## Night music from dusk until dawn begins (ClockState.PHASE_*).
static func is_night(phase: StringName) -> bool:
	return phase == ClockState.PHASE_DUSK or phase == ClockState.PHASE_NIGHT
