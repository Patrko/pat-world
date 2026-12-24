extends "res://tools/audio/effect_module.gd"
## The ambience of version 2.0 (SPEC 11.11): long beds without a place (ambience/, played by
## AmbiencePlayer) and the loops of a spot on the map (lava, sulfur vents; sfx/). All of them
## are rings: the noise is made with Synth.hiss(), single sounds wrap round the end.

## Loudness of a bed over half a second. Well under the music (0.1): it is felt, not heard.
const BED: float = 0.036


func _init() -> void:
	jobs = [_rain, _storm, _snow_wind, _birds, _insects, _embers, _lava, _vent]


func _rng(noise_seed: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = noise_seed
	return rng


func _rain() -> AudioFile:
	var s: Synth = Synth.new(901)
	var b: Synth.Bus = Synth.bus(6.0, true)
	s.hiss(b, 1800.0, 0.5, 0.45, false, [[1, 0.1, 0.0], [3, 0.08, 0.4]])
	s.hiss(b, 420.0, 0.7, 0.35, true, [[2, 0.12, 0.2]])
	# Drops nearby: ticks on leaves and a few rounder ones in puddles.
	var rng: RandomNumberGenerator = _rng(9010)
	for i: int in 142:
		s.noise(b, rng.randi_range(0, b.data.size() - 1), 0.002, rng.randf_range(1300.0, 2900.0), 1200.0, 1.6, _env(0.001, 0.012, 0.01),
				rng.randf_range(0.3, 1.1))
	for i: int in 26:
		var hz: float = rng.randf_range(520.0, 1050.0)
		s.tone(b, rng.randi_range(0, b.data.size() - 1), 0.015, hz, _voice(Synth.SINE, 0.003, 0.035, 0.02), rng.randf_range(0.08, 0.25), hz * 1.5)
	return _done_loop("rain", s, b, BED * 1.1, "rain (bed)", 3000.0, "ambience")


## The wind of a storm over the rain: two gusts of different length per lap.
func _storm() -> AudioFile:
	var s: Synth = Synth.new(902)
	var b: Synth.Bus = Synth.bus(8.0, true)
	s.hiss(b, 430.0, 1.1, 1.0, false, [[2, 0.5, 0.0], [5, 0.25, 0.3]], [[2, 0.35, 0.05], [5, 0.12, 0.35]])
	s.hiss(b, 190.0, 0.7, 1.0, true, [[2, 0.3, 0.1], [3, 0.25, 0.6]])
	s.hiss(b, 1100.0, 2.2, 0.35, false, [[2, 0.8, 0.02], [5, 0.3, 0.5]], [[2, 0.3, 0.07]])
	return _done_loop("storm", s, b, BED * 1.25, "storm wind (bed)", 1900.0, "ambience")


## Thin and lonely: a whistling band that wanders over soft low air.
func _snow_wind() -> AudioFile:
	var s: Synth = Synth.new(903)
	var b: Synth.Bus = Synth.bus(8.0, true)
	s.hiss(b, 640.0, 5.0, 0.8, false, [[1, 0.5, 0.0], [3, 0.35, 0.45]], [[1, 0.28, 0.1], [2, 0.14, 0.6]])
	s.hiss(b, 960.0, 7.0, 0.35, false, [[2, 0.8, 0.5], [5, 0.3, 0.2]], [[2, 0.2, 0.4]])
	s.hiss(b, 320.0, 0.7, 0.6, true, [[1, 0.3, 0.2]])
	return _done_loop("snow_wind", s, b, BED, "wind over the snow (bed)", 2000.0, "ambience")


## Four birds, each with its own call, far apart in time; a little air under them.
func _birds() -> AudioFile:
	var s: Synth = Synth.new(904)
	var seconds: float = 11.5
	var b: Synth.Bus = Synth.bus(seconds, true)
	var chirp: Synth.Voice = _voice(Synth.SINE, 0.008, 0.09, 0.03)
	# [start s, call, how near]
	for call: Array in [[0.4, 0, 1.0], [2.1, 1, 0.6], [3.7, 2, 0.8], [5.6, 0, 0.5], [6.5, 3, 0.7], [8.2, 1, 0.9], [9.4, 2, 0.5], [10.6, 0, 0.8]]:
		var at: float = float(call[0])
		var amp: float = 0.3 * float(call[2])
		match int(call[1]):
			0: # three falling whistles
				for i: int in 3:
					s.tone(b, Synth.samples(at + 0.17 * float(i)), 0.09, 2500.0 - 180.0 * float(i), chirp, amp, 2050.0 - 180.0 * float(i))
			1: # a quick trill
				for i: int in 9:
					s.tone(b, Synth.samples(at + 0.062 * float(i)), 0.03, 2150.0 + 130.0 * float(i % 2), chirp, amp * (0.5 + 0.06 * float(i)), 2350.0)
			2: # two notes, high and low, twice
				for i: int in 4:
					s.tone(b, Synth.samples(at + 0.21 * float(i)), 0.12, 2050.0 if i % 2 == 0 else 1620.0, chirp, amp, 1980.0 if i % 2 == 0 else 1580.0)
			3: # a dove, low and round
				for note: Array in [[0.0, 0.16, 1.0], [0.24, 0.34, 1.0], [0.72, 0.2, 0.8]]:
					s.tone(b, Synth.samples(at + float(note[0])), float(note[1]), 520.0, Synth.Voice.new(Synth.SINE, Synth.Env.new(0.05, 0.3, 0.6, 0.08)),
							amp * 0.8 * float(note[2]), 480.0)
	Synth.reverb(b, 1.4, 0.5)
	s.hiss(b, 900.0, 0.6, 0.035, false, [[1, 0.4, 0.0], [3, 0.3, 0.3]])
	return _done_loop("birds", s, b, BED * 0.95, "birds by day (bed)", 3400.0, "ambience")


## Crickets near and far, in beats that do not line up.
func _insects() -> AudioFile:
	var s: Synth = Synth.new(905)
	var b: Synth.Bus = Synth.bus(6.0, true)
	var wing: Synth.Voice = _voice(Synth.SINE, 0.004, 0.03, 0.01)
	for kind: Array in [[2450.0, 0.75, 4, 0.034, 0.34], [2900.0, 1.2, 6, 0.026, 0.2], [2100.0, 1.5, 3, 0.05, 0.22]]:
		var count: int = roundi(6.0 / float(kind[1]))
		for i: int in count:
			# Each rests now and then.
			if (i * 3 + int(kind[2])) % 5 == 1:
				continue
			for k: int in int(kind[2]):
				s.tone(b, Synth.samples(float(kind[1]) * float(i) + float(kind[3]) * float(k)), 0.012, float(kind[0]), wing, float(kind[4]))
	Synth.reverb(b, 1.0, 0.5)
	s.hiss(b, 600.0, 0.6, 0.02, false, [[1, 0.4, 0.5]])
	return _done_loop("insects", s, b, BED * 0.75, "insects at night (bed)", 3200.0, "ambience")


func _embers() -> AudioFile:
	var s: Synth = Synth.new(906)
	var b: Synth.Bus = Synth.bus(8.0, true)
	# The ground hums in long swells.
	s.hiss(b, 130.0, 1.2, 1.6, true, [[2, 0.45, 0.0], [5, 0.25, 0.3]], [[2, 0.2, 0.2]])
	s.hiss(b, 520.0, 0.8, 0.25, false, [[1, 0.4, 0.4], [3, 0.3, 0.1]], [[1, 0.25, 0.3]])
	var rng: RandomNumberGenerator = _rng(9060)
	for i: int in 64:
		var size: float = pow(rng.randf(), 3.0)
		s.noise(b, rng.randi_range(0, b.data.size() - 1), 0.002 + 0.005 * size, rng.randf_range(1100.0, 2500.0), 1000.0, 1.4,
				_env(0.001, 0.012 + 0.03 * size, 0.014), 0.2 + 1.0 * size)
	return _done_loop("embers", s, b, BED * 1.1, "rumble and embers of the wastes (bed)", 2600.0, "ambience")


# --- Spots on the map ---

func _lava() -> AudioFile:
	var s: Synth = Synth.new(911)
	var b: Synth.Bus = Synth.bus(4.0, true)
	s.hiss(b, 170.0, 0.8, 0.8, true, [[2, 0.3, 0.0], [3, 0.2, 0.5]])
	var rng: RandomNumberGenerator = _rng(9110)
	for i: int in 18:
		var at: int = rng.randi_range(0, b.data.size() - 1)
		var hz: float = rng.randf_range(85.0, 190.0)
		var amp: float = rng.randf_range(0.3, 0.9)
		s.tone(b, at, 0.06, hz, _voice(Synth.SINE, 0.012, 0.1, 0.04), amp, hz * rng.randf_range(1.6, 2.4))
		s.noise(b, at + Synth.samples(0.08), 0.004, 700.0, 450.0, 1.0, _env(0.002, 0.03, 0.02), 0.35 * amp)
	return _done_loop("lava", s, b, UI * 0.95, "lava bubbling nearby (loop)", 1500.0)


func _vent() -> AudioFile:
	var s: Synth = Synth.new(912)
	var b: Synth.Bus = Synth.bus(3.5, true)
	s.hiss(b, 1700.0, 0.6, 0.8, false, [[1, 0.55, 0.0], [3, 0.3, 0.2]], [[1, 0.2, 0.05]])
	s.hiss(b, 320.0, 0.7, 0.4, true, [[1, 0.5, 0.0]])
	return _done_loop("vent", s, b, UI * 0.85, "a sulfur vent nearby (loop)", 2700.0)
