extends "res://tools/audio/audio_module.gd"
## Base of the sound effect modules: loudness classes, how an effect is finished, and the
## shapes several sounds share (voices of creatures, impacts, chimes). Every effect ends in
## _done(): low-passed, freed of DC, faded at both ends and brought to its own loudness
## (loudest 50 ms, RMS) relative to the music (MUSIC_RMS = 0.1). A loop ends in _done_loop().

## Loudness classes.
const STEP: float = 0.035
const UI: float = 0.05
const SOFT: float = 0.075
const WORLD: float = 0.1
const STRONG: float = 0.13
const JINGLE: float = 0.115
## Peaks above this are rounded off.
const PEAK_KNEE: float = 0.6
## What stays under this part of the peak to the end is cut off (see `trims`).
const TAIL_LEVEL: float = 0.003

## Cut silent tails? The sounds of version 1 keep their written length.
var trims: bool = true


func _done(name: String, synth: Synth, b: Synth.Bus, target: float, purpose: String, darkness_hz: float = 5000.0,
		tail_s: float = 0.02) -> AudioFile:
	Synth.lowpass(b, darkness_hz)
	Synth.highpass(b, 60.0)
	if trims:
		_trim(b)
	Synth.fade(b, 0.0015, tail_s)
	Synth.scale(b, target / maxf(loudness(b.data), 0.000001))
	Synth.soften(b, PEAK_KNEE)
	report(name, synth)
	return AudioFile.new("sfx/%s.wav" % name, b.data, b.loop, purpose)


static func _env(attack: float, decay: float, release: float = 0.03) -> Synth.Env:
	return Synth.Env.new(attack, decay, 0.0, release)


static func _voice(wave: StringName, attack: float, decay: float, release: float = 0.03) -> Synth.Voice:
	return Synth.Voice.new(wave, _env(attack, decay, release))


## Plays [start s, length s, note] entries with one voice.
func _notes(s: Synth, b: Synth.Bus, list: Array[Array], voice: Synth.Voice, amp: float) -> void:
	for n: Array in list:
		s.tone(b, Synth.samples(float(n[0])), float(n[1]), s.freq(str(n[2])), voice, amp)


func _trim(b: Synth.Bus) -> void:
	var top: float = 0.0
	for v: float in b.data:
		top = maxf(top, absf(v))
	var end: int = b.data.size()
	while end > Synth.RATE / 20 and absf(b.data[end - 1]) < top * TAIL_LEVEL:
		end -= 1
	b.data.resize(end)


## Turns a ring so that it starts where the step from one sample to the next is smallest and
## the wave crosses zero: the loop point is the quietest place there is.
static func _turn(b: Synth.Bus) -> void:
	var data: PackedFloat32Array = b.data
	var best: int = 0
	var least: float = INF
	var last: float = data[data.size() - 1]
	for i: int in data.size():
		var cost: float = absf(data[i]) + absf(last) + absf(data[i] - last)
		last = data[i]
		if cost < least:
			least = cost
			best = i
	b.data = data.slice(best) + data.slice(0, best)


## Finishes a loop: like _done(), but nothing is faded and `target` is the loudness over
## half a second. `folder` "ambience" = a long bed, else "sfx".
func _done_loop(name: String, synth: Synth, b: Synth.Bus, target: float, purpose: String, darkness_hz: float,
		folder: String = "sfx") -> AudioFile:
	Synth.lowpass(b, darkness_hz)
	Synth.highpass(b, 45.0)
	_turn(b)
	Synth.scale(b, target / maxf(loudness(b.data, 0.5), 0.000001))
	Synth.soften(b, PEAK_KNEE)
	report(name, synth)
	return AudioFile.new("%s/%s.wav" % [folder, name], b.data, true, purpose)


## A creature's voice: a saw line (Synth.line) with `breath` noise in it, heard through the
## resonances of a throat. `formants` = [Hz at the start, Hz at the end, q, gain]; `shake` =
## [Hz, depth 0..1] trembles the level (a goat's bleat, a growl).
func _creature(s: Synth, seconds: float, lines: Array[Array], formants: Array[Array], breath: float,
		shake: Array = [], wave: StringName = Synth.SAW) -> Synth.Bus:
	var throat: Synth.Bus = Synth.bus(seconds)
	for l: Array in lines:
		s.line(throat, Synth.samples(float(l[0])), l[1], l[2], wave, 1.0, breath)
	if not shake.is_empty():
		Synth.tremble(throat, float(shake[0]), float(shake[1]))
	var out: Synth.Bus = Synth.bus(seconds)
	Synth.mix(out, throat, 0.12)
	for f: Array in formants:
		Synth.mix(out, Synth.band(throat, float(f[0]), float(f[1]), float(f[2])), float(f[3]))
	return out


## Something heavy lands: a falling thump and the noise of the contact.
func _thump(s: Synth, b: Synth.Bus, at: float, hz: float, end_hz: float, decay: float, amp: float, noise_hz: float,
		noise_amp: float) -> void:
	var start: int = Synth.samples(at)
	s.tone(b, start, 0.02, hz, _voice(Synth.TRIANGLE, 0.002, decay, decay * 0.5), amp, end_hz)
	if noise_amp > 0.0:
		s.noise(b, start, 0.01, noise_hz, noise_hz * 0.55, 0.7, _env(0.002, decay * 0.7, decay * 0.4), noise_amp)


## Metal: inharmonic partials over `hz`, `ring` seconds long.
func _clang(s: Synth, b: Synth.Bus, at: float, hz: float, ring: float, amp: float) -> void:
	for partial: Array in [[1.0, 0.5, 1.0], [1.56, 0.36, 0.8], [2.53, 0.2, 0.5], [3.7, 0.08, 0.3]]:
		s.tone(b, Synth.samples(at), 0.01, hz * float(partial[0]), _voice(Synth.SINE, 0.001, ring * float(partial[2]),
				ring * 0.5 * float(partial[2])), amp * float(partial[1]))


## `count` short grains of noise between `from` and `to` seconds, thinning out: rubble,
## splinters, leaves, crackle.
func _grains(s: Synth, b: Synth.Bus, noise_seed: int, count: int, from: float, to: float, hz: float, amp: float,
		length: float = 0.02) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = noise_seed
	for i: int in count:
		var way: float = pow(rng.randf(), 1.5)
		s.noise(b, Synth.samples(lerpf(from, to, way)), 0.003, hz * rng.randf_range(0.7, 1.35), hz * 0.6, 1.5,
				_env(0.001, length, length), amp * rng.randf_range(0.4, 1.0) * (1.0 - 0.6 * way))


## Rising drops of water at the times of `list` ([start s, Hz, amp]).
func _drops(s: Synth, b: Synth.Bus, list: Array[Array]) -> void:
	for d: Array in list:
		var hz: float = float(d[1])
		s.tone(b, Synth.samples(float(d[0])), 0.025, hz, _voice(Synth.SINE, 0.003, 0.06, 0.03), float(d[2]), hz * 1.6)
