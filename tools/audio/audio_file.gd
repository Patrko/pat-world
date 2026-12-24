extends RefCounted
## One generated sound: its samples and where and how it is saved.

## Path relative to res://assets/audio/, e.g. "sfx/chop.wav".
var path: String
## Mono samples (-1..1) at Synth.RATE.
var samples: PackedFloat32Array
## Plays in a loop (written as a WAV `smpl` loop over the whole file).
var loop: bool
## What it is, for the manifest.
var purpose: String


func _init(p_path: String, p_samples: PackedFloat32Array, p_loop: bool, p_purpose: String) -> void:
	path = p_path
	samples = p_samples
	loop = p_loop
	purpose = p_purpose


func is_music() -> bool:
	return path.begins_with("music/")


## Music and the ambience beds: worth compressing in memory.
func is_long() -> bool:
	return is_music() or path.begins_with("ambience/")
