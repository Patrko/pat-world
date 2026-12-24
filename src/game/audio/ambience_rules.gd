class_name AmbienceRules
extends RefCounted
## Which ambience beds sound at a place and time, and how loud (SPEC 11.11). Pure: what
## Weather.at() says about the place, the ground under the player and the time go in, a level
## 0..1 for every SoundBank.BEDS comes out. AmbiencePlayer fades between them.

## Ground that is alive: birds and insects.
const GREEN: Array[StringName] = [&"grass", &"forest", &"dirt", &"tilled_dry", &"tilled_wet"]
const WASTES: Array[StringName] = [&"ash", &"basalt", &"lava"]
## Inside a room everything outside is this loud, and dull (AmbiencePlayer).
const SHELTER_GAIN: float = 0.4


## Levels in the order of SoundBank.BEDS. `weather` is one of Weather.IDS, `ground` a
## Terrain name. Under a blood moon every animal is silent.
static func levels(weather: StringName, ground: StringName, night: bool, blood_moon: bool) -> PackedFloat32Array:
	var rain: float = 0.0
	var storm: float = 0.0
	var snow_wind: float = 0.4 if ground == FootstepRules.SNOW else 0.0
	var embers: float = 0.75 if WASTES.has(ground) else 0.0
	var wet: bool = false
	match weather:
		Weather.RAIN:
			rain = 0.8
			wet = true
		Weather.STORM:
			rain = 1.0
			storm = 0.9
			wet = true
		Weather.SNOW:
			snow_wind = 1.0
		Weather.ASH:
			embers = 1.0
	var life: float = 0.0
	if GREEN.has(ground):
		life = 1.0 if ground == &"forest" else 0.7
	elif ground == &"sand" or ground == &"water_shallow":
		life = 0.3
	if wet or blood_moon:
		life = 0.0
	elif weather == Weather.FOG:
		life *= 0.5
	return PackedFloat32Array([rain, storm, snow_wind, 0.0 if night else life, life if night else 0.0, embers])


static func level_of(levels_of_beds: PackedFloat32Array, bed: StringName) -> float:
	return levels_of_beds[SoundBank.BEDS.find(bed)]
