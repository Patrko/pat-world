class_name WeatherFade
extends RefCounted
## Which weather looks how strong right now (SPEC 11.7): every weather of Weather.IDS has a
## weight 0..1, the one that is at the player's place (Weather.at) grows to 1 in FADE_SECONDS
## while the others go. What is on the ground (`wetness`: puddles) takes longer. The first
## advance() and snap() show the weather at once: a loaded world, a co-op resync. Pure.

const FADE_SECONDS: float = 2.0
const WET_SECONDS: float = 8.0
const DRY_SECONDS: float = 25.0
## The light of each weather, multiplied into the day/night tint.
const TINTS: Dictionary[StringName, Color] = {
	Weather.CLEAR: Color(1.0, 1.0, 1.0),
	Weather.RAIN: Color(0.78, 0.85, 0.95),
	Weather.STORM: Color(0.58, 0.65, 0.82),
	Weather.FOG: Color(0.9, 0.94, 0.97),
	Weather.SNOW: Color(0.76, 0.83, 0.95),
	Weather.ASH: Color(0.93, 0.82, 0.78),
}
## At night only this part of a tint counts: the night is dark enough.
const NIGHT_PART: float = 0.35

var weights: Dictionary[StringName, float] = {}
## 0 = dry ground, 1 = puddles.
var wetness: float = 0.0
var _known: bool = false


func _init() -> void:
	for id: StringName in Weather.IDS:
		weights[id] = 0.0


## `now` (one of Weather.IDS) is at the player's place.
func advance(now: StringName, delta: float) -> void:
	if not _known:
		snap(now)
		return
	for id: StringName in weights:
		weights[id] = move_toward(weights[id], 1.0 if id == now else 0.0, delta / FADE_SECONDS)
	var is_wet: bool = now == Weather.RAIN or now == Weather.STORM
	wetness = move_toward(wetness, 1.0 if is_wet else 0.0, delta / (WET_SECONDS if is_wet else DRY_SECONDS))


## Shows `now` alone, without a fade.
func snap(now: StringName) -> void:
	_known = true
	for id: StringName in weights:
		weights[id] = 1.0 if id == now else 0.0
	wetness = 1.0 if now == Weather.RAIN or now == Weather.STORM else 0.0


## The next advance() snaps.
func forget() -> void:
	_known = false


func weight(id: StringName) -> float:
	return weights.get(id, 0.0)


## True when only clear weather shows and the ground is dry: nothing to draw.
func is_clear() -> bool:
	if wetness > 0.0:
		return false
	for id: StringName in weights:
		if id != Weather.CLEAR and weights[id] > 0.0:
			return false
	return true


## What the day/night tint is multiplied with, at `darkness` 0..1 (LightLayer.darkness_at).
func tint(darkness: float) -> Color:
	var out: Color = Color.WHITE
	var part: float = lerpf(1.0, NIGHT_PART, clampf(darkness, 0.0, 1.0))
	for id: StringName in weights:
		if weights[id] > 0.0 and TINTS.has(id):
			out *= Color.WHITE.lerp(TINTS[id], weights[id] * part)
	out.a = 1.0
	return out
