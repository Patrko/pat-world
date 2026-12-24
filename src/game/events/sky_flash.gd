class_name SkyFlash
extends RefCounted
## The flash of lightning over the whole view: for a moment the world shows in full daylight.
## Never a strobe: at most one flash per GAP_SECONDS however many bolts strike, and only CALM of
## it when the player wants less flashing. Pure.

const GAP_SECONDS: float = 1.0
const FADE_SECONDS: float = 0.24
const CALM: float = 0.2

## 0..1: how much of the night and the weather is lifted.
var level: float = 0.0
var _since: float = GAP_SECONDS


## A flash of `strength` (0..1); false when the last one was too short a time ago.
func start(strength: float) -> bool:
	if _since < GAP_SECONDS:
		return false
	_since = 0.0
	level = clampf(strength, 0.0, 1.0) * (1.0 if AccessOptions.allows_flashing() else CALM)
	return true


func advance(delta: float) -> void:
	_since += delta
	level = move_toward(level, 0.0, delta / FADE_SECONDS)


## `tint` of the world in the light of the flash.
func light_up(tint: Color) -> Color:
	return tint.lerp(Color.WHITE, level)
