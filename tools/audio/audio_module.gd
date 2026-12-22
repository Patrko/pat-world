extends RefCounted
## Base of the audio generator's modules. A module lists its sounds in `jobs`, one
## Callable per sound returning an AudioFile; the generator runs them on worker threads
## (each makes its own Synth, nothing is shared) and saves the results in order.

const Synth := preload("res://tools/audio/synth.gd")
const AudioFile := preload("res://tools/audio/audio_file.gd")

## Level all music tracks are brought to (RMS): -20 dBFS.
const MUSIC_RMS: float = 0.1

var jobs: Array[Callable] = []
## Problems found while composing (bad note names, bars that do not add up).
var errors: Array[String] = []

var _mutex: Mutex = Mutex.new()


## Keeps what went wrong in `synth` for the generator to report.
func report(sound: String, synth: Synth) -> void:
	_mutex.lock()
	for e: String in synth.errors:
		errors.append("%s: %s" % [sound, e])
	_mutex.unlock()


static func rms(data: PackedFloat32Array) -> float:
	var sum: float = 0.0
	for v: float in data:
		sum += v * v
	return sqrt(sum / float(maxi(data.size(), 1)))


## Loudest RMS over any `window_s` seconds: how loud a short sound feels.
static func loudness(data: PackedFloat32Array, window_s: float = 0.05) -> float:
	var window: int = mini(Synth.samples(window_s), data.size())
	var sum: float = 0.0
	var best: float = 0.0
	for i: int in data.size():
		sum += data[i] * data[i]
		if i >= window:
			sum -= data[i - window] * data[i - window]
		best = maxf(best, sum)
	return sqrt(best / float(maxi(window, 1)))
