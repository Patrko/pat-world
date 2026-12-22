class_name MusicFader
extends RefCounted
## Crossfade between music tracks (SPEC 10.1): one track is wanted, its level climbs to 1
## over FADE_SECONDS while every other falls to 0 as fast. A change in the middle of a
## fade just turns the levels around, so nothing ever jumps. gain() turns a level into an
## equal-power volume, so the two together stay about as loud as one. Pure; tracks are
## indexes; allocates nothing after _init().

const FADE_SECONDS: float = 2.0
## wanted: silence.
const NONE: int = -1

var wanted: int = NONE
var _levels: PackedFloat32Array = PackedFloat32Array()


func _init(tracks: int) -> void:
	_levels.resize(tracks)


## One frame. Returns true while a level still moves.
func advance(delta: float) -> bool:
	var moving: bool = false
	var step: float = delta / FADE_SECONDS
	for i: int in _levels.size():
		var target: float = 1.0 if i == wanted else 0.0
		if _levels[i] != target:
			_levels[i] = move_toward(_levels[i], target, step)
			moving = moving or _levels[i] != target
	return moving


func level(track: int) -> float:
	return _levels[track]


## Volume factor 0..1 of `track` now.
func gain(track: int) -> float:
	return sin(_levels[track] * PI * 0.5)
