extends "res://tools/audio/effect_module.gd"
## Sound effects of version 2.0, part 1 (SPEC 11.3, 11.4): the voices of the animals and pets,
## riding, fishing, digging, trees and stumps. Every animal has two sounds: voice_<animal>
## (calm, also a pet's bark) and hurt_<animal>.

## An animal's voice: seconds, lines ([start, pitch points, level points]), formants, breath,
## shake ([Hz, depth], may be empty), low-pass (Hz), loudness.
const VOICES: Dictionary[String, Array] = {
	# Three clucks, the last one drawn up.
	"voice_chicken": [0.52, [
			[0.0, [Vector2(0, 430), Vector2(0.03, 620), Vector2(0.07, 400)], [Vector2(0, 0), Vector2(0.01, 1), Vector2(0.07, 0)]],
			[0.13, [Vector2(0, 430), Vector2(0.03, 640), Vector2(0.07, 400)], [Vector2(0, 0), Vector2(0.01, 0.8), Vector2(0.07, 0)]],
			[0.26, [Vector2(0, 460), Vector2(0.08, 840), Vector2(0.2, 520)], [Vector2(0, 0), Vector2(0.03, 1), Vector2(0.12, 0.7), Vector2(0.22, 0)]],
			], [[950, 1150, 3.0, 1.0], [2100, 1900, 3.0, 0.35]], 0.08, [], 3600, SOFT],
	"hurt_chicken": [0.3, [
			[0.0, [Vector2(0, 700), Vector2(0.06, 1050), Vector2(0.26, 560)], [Vector2(0, 0), Vector2(0.015, 1), Vector2(0.14, 0.7), Vector2(0.27, 0)]],
			], [[1200, 950, 2.5, 1.0], [2200, 1800, 3.0, 0.4]], 0.2, [34, 0.5], 3600, SOFT],
	"voice_pig": [0.46, [
			[0.0, [Vector2(0, 120), Vector2(0.06, 165), Vector2(0.15, 105)], [Vector2(0, 0), Vector2(0.02, 1), Vector2(0.1, 0.7), Vector2(0.16, 0)]],
			[0.2, [Vector2(0, 130), Vector2(0.07, 185), Vector2(0.22, 100)], [Vector2(0, 0), Vector2(0.02, 1), Vector2(0.13, 0.7), Vector2(0.24, 0)]],
			], [[480, 720, 2.5, 1.0], [1350, 1100, 3.0, 0.5]], 0.35, [36, 0.7], 2800, SOFT],
	"hurt_pig": [0.42, [
			[0.0, [Vector2(0, 380), Vector2(0.08, 720), Vector2(0.2, 640), Vector2(0.38, 330)], [Vector2(0, 0), Vector2(0.03, 1), Vector2(0.22, 0.8), Vector2(0.4, 0)]],
			], [[900, 1100, 2.0, 1.0], [2000, 1700, 3.0, 0.35]], 0.15, [28, 0.35], 3200, SOFT],
	"voice_cow": [1.05, [
			[0.0, [Vector2(0, 118), Vector2(0.3, 152), Vector2(0.7, 142), Vector2(1.0, 108)],
				[Vector2(0, 0), Vector2(0.16, 0.5), Vector2(0.35, 1), Vector2(0.72, 0.8), Vector2(1.02, 0)]],
			], [[260, 640, 2.5, 1.0], [780, 1000, 3.5, 0.4]], 0.05, [], 1900, SOFT],
	"hurt_cow": [0.5, [
			[0.0, [Vector2(0, 170), Vector2(0.1, 225), Vector2(0.46, 125)], [Vector2(0, 0), Vector2(0.03, 1), Vector2(0.25, 0.8), Vector2(0.48, 0)]],
			], [[520, 640, 2.2, 1.0], [1050, 900, 3.0, 0.5]], 0.14, [19, 0.3], 2300, SOFT],
	"voice_sheep": [0.68, [
			[0.0, [Vector2(0, 300), Vector2(0.1, 335), Vector2(0.62, 285)], [Vector2(0, 0), Vector2(0.05, 1), Vector2(0.42, 0.8), Vector2(0.65, 0)]],
			], [[720, 800, 3.0, 1.0], [1500, 1400, 3.5, 0.55]], 0.1, [8.5, 0.75], 2800, SOFT],
	"hurt_sheep": [0.4, [
			[0.0, [Vector2(0, 390), Vector2(0.06, 460), Vector2(0.36, 310)], [Vector2(0, 0), Vector2(0.02, 1), Vector2(0.2, 0.8), Vector2(0.38, 0)]],
			], [[850, 780, 2.5, 1.0], [1650, 1400, 3.0, 0.5]], 0.15, [13, 0.6], 3000, SOFT],
	"hurt_rabbit": [0.24, [
			[0.0, [Vector2(0, 760), Vector2(0.05, 1080), Vector2(0.2, 720)], [Vector2(0, 0), Vector2(0.015, 1), Vector2(0.1, 0.6), Vector2(0.21, 0)]],
			], [[1100, 1000, 2.0, 1.0]], 0.12, [], 2600, SOFT],
	"voice_deer": [0.42, [
			[0.0, [Vector2(0, 330), Vector2(0.12, 410), Vector2(0.38, 300)], [Vector2(0, 0), Vector2(0.06, 1), Vector2(0.22, 0.7), Vector2(0.4, 0)]],
			], [[620, 760, 2.5, 1.0], [1300, 1200, 3.0, 0.25]], 0.12, [], 2200, SOFT],
	"hurt_deer": [0.32, [
			[0.0, [Vector2(0, 420), Vector2(0.04, 520), Vector2(0.28, 230)], [Vector2(0, 0), Vector2(0.015, 1), Vector2(0.14, 0.7), Vector2(0.3, 0)]],
			], [[800, 600, 2.0, 1.0], [1500, 1100, 2.5, 0.4]], 0.3, [30, 0.3], 2600, SOFT],
	"voice_penguin": [0.5, [
			[0.0, [Vector2(0, 330), Vector2(0.1, 440), Vector2(0.18, 390)], [Vector2(0, 0), Vector2(0.02, 1), Vector2(0.14, 0.8), Vector2(0.19, 0)]],
			[0.22, [Vector2(0, 360), Vector2(0.1, 470), Vector2(0.24, 340)], [Vector2(0, 0), Vector2(0.02, 1), Vector2(0.17, 0.8), Vector2(0.26, 0)]],
			], [[900, 1050, 3.0, 1.0], [1750, 1600, 3.0, 0.4]], 0.06, [27, 0.7], 3000, SOFT],
	"hurt_penguin": [0.32, [
			[0.0, [Vector2(0, 560), Vector2(0.05, 640), Vector2(0.28, 360)], [Vector2(0, 0), Vector2(0.015, 1), Vector2(0.17, 0.8), Vector2(0.3, 0)]],
			], [[1050, 850, 2.5, 1.0], [1900, 1600, 3.0, 0.4]], 0.12, [32, 0.6], 3000, SOFT],
	# A low nicker through the nose.
	"voice_horse": [0.72, [
			[0.0, [Vector2(0, 170), Vector2(0.15, 215), Vector2(0.68, 130)], [Vector2(0, 0), Vector2(0.06, 1), Vector2(0.4, 0.7), Vector2(0.7, 0)]],
			], [[420, 340, 2.0, 1.0], [1200, 850, 2.5, 0.45]], 0.3, [13, 0.85], 2400, SOFT],
	# A whinny, falling in waves.
	"hurt_horse": [0.85, [
			[0.0, [Vector2(0, 520), Vector2(0.12, 930), Vector2(0.22, 820), Vector2(0.3, 900), Vector2(0.4, 720), Vector2(0.48, 780),
				Vector2(0.6, 560), Vector2(0.82, 380)], [Vector2(0, 0), Vector2(0.05, 1), Vector2(0.5, 0.75), Vector2(0.83, 0)]],
			], [[950, 760, 2.0, 1.0], [1900, 1500, 3.0, 0.35]], 0.14, [15, 0.4], 3000, SOFT],
	# Two friendly barks.
	"voice_wolf": [0.42, [
			[0.0, [Vector2(0, 250), Vector2(0.03, 430), Vector2(0.12, 190)], [Vector2(0, 0), Vector2(0.01, 1), Vector2(0.06, 0.7), Vector2(0.13, 0)]],
			[0.21, [Vector2(0, 260), Vector2(0.03, 460), Vector2(0.14, 200)], [Vector2(0, 0), Vector2(0.01, 1), Vector2(0.07, 0.7), Vector2(0.15, 0)]],
			], [[620, 700, 1.8, 1.0], [1400, 1200, 2.5, 0.4]], 0.25, [], 2700, SOFT],
	"hurt_wolf": [0.36, [
			[0.0, [Vector2(0, 560), Vector2(0.06, 820), Vector2(0.32, 430)], [Vector2(0, 0), Vector2(0.02, 1), Vector2(0.16, 0.6), Vector2(0.34, 0)]],
			], [[900, 800, 2.0, 1.0]], 0.08, [], 2600, SOFT],
	# A small purring trill that ends in a question.
	"voice_baby_dragon": [0.5, [
			[0.0, [Vector2(0, 240), Vector2(0.18, 330), Vector2(0.3, 300), Vector2(0.46, 560)],
				[Vector2(0, 0), Vector2(0.05, 1), Vector2(0.3, 0.8), Vector2(0.48, 0)]],
			], [[600, 1050, 2.2, 1.0], [1500, 1900, 3.0, 0.35]], 0.12, [31, 0.7], 3000, SOFT],
	"hurt_baby_dragon": [0.38, [
			[0.0, [Vector2(0, 640), Vector2(0.06, 760), Vector2(0.35, 280)], [Vector2(0, 0), Vector2(0.02, 1), Vector2(0.2, 0.7), Vector2(0.36, 0)]],
			], [[1100, 700, 2.0, 1.0], [1900, 1400, 3.0, 0.35]], 0.25, [35, 0.5], 3000, SOFT],
}


func _init() -> void:
	var noise_seed: int = 500
	for id: String in VOICES:
		noise_seed += 1
		jobs.append(_voice_of.bind(id, noise_seed))
	jobs.append(_hoof.bind(1))
	jobs.append(_hoof.bind(2))
	jobs.append_array([_voice_rabbit, _animal_eat, _animal_hearts, _egg_hatch, _pet_call, _mount, _dismount, _milk, _shear,
			_fish_cast, _fish_plop, _fish_bite, _fish_reel, _fish_catch, _fish_escape, _dig, _treasure,
			_tree_fall, _stump_break, _sapling])


# --- Animals ---

func _voice_of(id: String, noise_seed: int) -> AudioFile:
	var s: Synth = Synth.new(noise_seed)
	var v: Array = VOICES[id]
	var lines: Array[Array] = []
	lines.assign(v[1])
	var formants: Array[Array] = []
	formants.assign(v[2])
	var b: Synth.Bus = _creature(s, float(v[0]), lines, formants, float(v[3]), v[4])
	var animal: String = id.get_slice("_", 1) if not id.ends_with("dragon") else "baby dragon"
	return _done(id, s, b, float(v[6]), "%s, %s" % [animal, "calm" if id.begins_with("voice") else "hurt"], float(v[5]), 0.03)


## Rabbits say nothing: two quick thumps of the foot and a sniff.
func _voice_rabbit() -> AudioFile:
	var s: Synth = Synth.new(520)
	var b: Synth.Bus = Synth.bus(0.34)
	_thump(s, b, 0.0, 190.0, 110.0, 0.05, 0.7, 700.0, 0.3)
	_thump(s, b, 0.1, 180.0, 105.0, 0.05, 0.6, 700.0, 0.25)
	for i: int in 3:
		s.noise(b, Synth.samples(0.2 + 0.035 * float(i)), 0.006, 2100.0, 1600.0, 1.2, _env(0.004, 0.02, 0.012), 0.4)
	return _done("voice_rabbit", s, b, SOFT * 0.8, "rabbit, calm", 3000.0)


func _hoof(version: int) -> AudioFile:
	var s: Synth = Synth.new(521 + version)
	var b: Synth.Bus = Synth.bus(0.16)
	# Two hooves shortly after each other.
	for step: Array in [[0.0, 1.0], [0.062, 0.7]]:
		var hz: float = (340.0 - 34.0 * float(version)) * (1.0 if float(step[0]) == 0.0 else 1.14)
		s.tone(b, Synth.samples(float(step[0])), 0.008, hz, _voice(Synth.TRIANGLE, 0.001, 0.045), 0.8 * float(step[1]), hz * 0.55)
		s.noise(b, Synth.samples(float(step[0])), 0.006, 900.0, 600.0, 0.8, _env(0.002, 0.03, 0.02), 0.4 * float(step[1]))
	return _done("hoof_%d" % version, s, b, STEP * 1.35, "hooves while riding", 2400.0)


func _animal_eat() -> AudioFile:
	var s: Synth = Synth.new(524)
	var b: Synth.Bus = Synth.bus(0.56)
	for i: int in 4:
		var at: float = 0.13 * float(i)
		s.noise(b, Synth.samples(at), 0.035, 900.0 + 90.0 * float(i % 2), 620.0, 0.9, _env(0.012, 0.05, 0.03), 0.6)
		_grains(s, b, 5240 + i, 3, at, at + 0.05, 1900.0, 0.3, 0.012)
	return _done("animal_eat", s, b, SOFT * 0.8, "an animal munches", 2600.0)


func _animal_hearts() -> AudioFile:
	var s: Synth = Synth.new(525)
	var b: Synth.Bus = Synth.bus(0.95)
	_notes(s, b, [[0.0, 0.1, "E5"], [0.11, 0.1, "G5"], [0.22, 0.1, "A5"], [0.33, 0.3, "C6"]],
			_voice(Synth.TRIANGLE, 0.006, 0.4, 0.16), 0.5)
	_notes(s, b, [[0.0, 0.3, "C4"], [0.33, 0.3, "F4"]], Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.01, 0.4, 0.4, 0.2)), 0.35)
	Synth.echo(b, 0.13, 0.3, 0.22)
	return _done("animal_hearts", s, b, JINGLE * 0.8, "an animal is tamed, petted, born", 3600.0, 0.12)


func _egg_hatch() -> AudioFile:
	var s: Synth = Synth.new(526)
	var b: Synth.Bus = Synth.bus(0.8)
	for crack: Array in [[0.0, 0.5], [0.16, 0.7], [0.3, 1.0]]:
		s.tone(b, Synth.samples(float(crack[0])), 0.004, 820.0, _voice(Synth.TRIANGLE, 0.001, 0.03), 0.4 * float(crack[1]), 520.0)
		_grains(s, b, 5260 + int(float(crack[0]) * 100.0), 6, float(crack[0]), float(crack[0]) + 0.06, 2000.0, 0.6 * float(crack[1]), 0.012)
	_notes(s, b, [[0.42, 0.06, "G5"], [0.5, 0.06, "C6"], [0.58, 0.12, "E6"]], _voice(Synth.SINE, 0.004, 0.2, 0.08), 0.35)
	return _done("egg_hatch", s, b, WORLD, "the dragon egg hatches", 3800.0, 0.06)


## A short whistle: up, then a long tone falling.
func _pet_call() -> AudioFile:
	var s: Synth = Synth.new(527)
	var b: Synth.Bus = Synth.bus(0.46)
	s.line(b, 0, [Vector2(0, 700), Vector2(0.1, 1150)], [Vector2(0, 0), Vector2(0.03, 0.8), Vector2(0.11, 0)], Synth.SINE, 0.5, 0.04)
	s.line(b, Synth.samples(0.15), [Vector2(0, 1150), Vector2(0.06, 1250), Vector2(0.27, 900)],
			[Vector2(0, 0), Vector2(0.03, 1), Vector2(0.16, 0.8), Vector2(0.28, 0)], Synth.SINE, 0.5, 0.04)
	return _done("pet_call", s, b, UI, "whistling for a pet", 3000.0, 0.03)


func _mount() -> AudioFile:
	var s: Synth = Synth.new(528)
	var b: Synth.Bus = Synth.bus(0.4)
	s.line(b, 0, [Vector2(0, 150), Vector2(0.09, 230), Vector2(0.16, 190)], [Vector2(0, 0), Vector2(0.03, 0.5), Vector2(0.17, 0)],
			Synth.SAW, 0.3, 0.3)
	_thump(s, b, 0.17, 170.0, 85.0, 0.1, 0.8, 800.0, 0.4)
	_thump(s, b, 0.27, 260.0, 160.0, 0.04, 0.35, 900.0, 0.2)
	return _done("mount", s, b, SOFT, "getting into the saddle", 2200.0, 0.04)


func _dismount() -> AudioFile:
	var s: Synth = Synth.new(529)
	var b: Synth.Bus = Synth.bus(0.32)
	s.noise(b, 0, 0.05, 1100.0, 700.0, 0.8, _env(0.02, 0.07, 0.04), 0.35)
	_thump(s, b, 0.1, 190.0, 80.0, 0.09, 0.9, 900.0, 0.5)
	return _done("dismount", s, b, SOFT, "getting off a horse", 2200.0, 0.04)


func _milk() -> AudioFile:
	var s: Synth = Synth.new(530)
	var b: Synth.Bus = Synth.bus(0.58)
	for at: float in [0.0, 0.26]:
		s.noise(b, Synth.samples(at), 0.1, 1900.0, 2500.0, 1.2, _env(0.02, 0.14, 0.05), 0.4)
		s.tone(b, Synth.samples(at + 0.03), 0.09, 520.0, _voice(Synth.SINE, 0.01, 0.12, 0.04), 0.35, 780.0)
	return _done("milk", s, b, SOFT * 0.8, "milk into the bucket", 3200.0, 0.04)


func _shear() -> AudioFile:
	var s: Synth = Synth.new(531)
	var b: Synth.Bus = Synth.bus(0.5)
	for i: int in 3:
		var at: float = 0.15 * float(i)
		s.noise(b, Synth.samples(at), 0.03, 2000.0, 2700.0, 1.5, _env(0.012, 0.04, 0.02), 0.45)
		s.tone(b, Synth.samples(at + 0.05), 0.004, 1450.0, _voice(Synth.SINE, 0.001, 0.05, 0.03), 0.25)
		s.noise(b, Synth.samples(at + 0.05), 0.004, 2300.0, 1700.0, 1.2, _env(0.001, 0.02, 0.015), 0.4)
	return _done("shear", s, b, SOFT * 0.8, "shears through wool", 3600.0, 0.03)


# --- Fishing and digging ---

func _fish_cast() -> AudioFile:
	var s: Synth = Synth.new(541)
	var b: Synth.Bus = Synth.bus(0.46)
	s.noise(b, 0, 0.09, 900.0, 2300.0, 1.4, _env(0.05, 0.12, 0.06), 0.6)
	# The line runs off the reel: ticks getting slower.
	var at: float = 0.12
	for i: int in 9:
		s.noise(b, Synth.samples(at), 0.002, 2100.0, 1700.0, 2.0, _env(0.001, 0.012, 0.008), 0.35 - 0.03 * float(i))
		at += 0.022 + 0.004 * float(i)
	return _done("fish_cast", s, b, SOFT * 0.8, "the fishing line is thrown", 3400.0, 0.04)


func _fish_plop() -> AudioFile:
	var s: Synth = Synth.new(542)
	var b: Synth.Bus = Synth.bus(0.3)
	s.tone(b, 0, 0.05, 330.0, _voice(Synth.SINE, 0.003, 0.12, 0.05), 0.9, 760.0)
	s.noise(b, 0, 0.02, 1500.0, 900.0, 0.8, _env(0.004, 0.08, 0.05), 0.3)
	_drops(s, b, [[0.13, 900.0, 0.25], [0.19, 1100.0, 0.15]])
	return _done("fish_plop", s, b, SOFT * 0.7, "the bobber lands in the water", 3000.0, 0.04)


## Must be noticed at once: two bright knocks upwards, then a splash. Nothing else in the
## game sounds on these notes this short.
func _fish_bite() -> AudioFile:
	var s: Synth = Synth.new(543)
	var b: Synth.Bus = Synth.bus(0.5)
	var knock: Synth.Voice = _voice(Synth.SQUARE, 0.002, 0.13, 0.05)
	_notes(s, b, [[0.0, 0.05, "D5"], [0.0, 0.05, "D6"], [0.09, 0.05, "A5"], [0.09, 0.05, "A6"], [0.2, 0.05, "D5"], [0.2, 0.05, "D6"],
			[0.29, 0.09, "A5"], [0.29, 0.09, "A6"]], knock, 0.4)
	s.noise(b, 0, 0.12, 1300.0, 900.0, 0.7, _env(0.004, 0.2, 0.1), 0.4)
	return _done("fish_bite", s, b, STRONG, "a fish bites: press now", 4400.0, 0.05)


func _fish_reel() -> AudioFile:
	var s: Synth = Synth.new(544)
	var b: Synth.Bus = Synth.bus(0.42)
	for i: int in 13:
		s.noise(b, Synth.samples(0.028 * float(i)), 0.002, 1500.0 + 60.0 * float(i), 1300.0, 2.0, _env(0.001, 0.014, 0.008), 0.5)
		s.tone(b, Synth.samples(0.028 * float(i)), 0.003, 420.0 + 14.0 * float(i), _voice(Synth.TRIANGLE, 0.001, 0.014, 0.008), 0.3)
	return _done("fish_reel", s, b, SOFT * 0.7, "the line is wound in", 3000.0, 0.03)


func _fish_catch() -> AudioFile:
	var s: Synth = Synth.new(545)
	var b: Synth.Bus = Synth.bus(0.95)
	s.noise(b, 0, 0.14, 1700.0, 800.0, 0.6, _env(0.01, 0.25, 0.14), 0.5)
	_drops(s, b, [[0.1, 620.0, 0.3], [0.17, 860.0, 0.25], [0.26, 740.0, 0.2]])
	_notes(s, b, [[0.2, 0.08, "F5"], [0.3, 0.08, "A5"], [0.4, 0.25, "D6"]], _voice(Synth.TRIANGLE, 0.004, 0.35, 0.14), 0.5)
	_notes(s, b, [[0.4, 0.25, "D4"], [0.4, 0.25, "A4"]], _voice(Synth.TRIANGLE, 0.006, 0.4, 0.14), 0.3)
	return _done("fish_catch", s, b, WORLD, "a fish is caught", 3600.0, 0.08)


func _fish_escape() -> AudioFile:
	var s: Synth = Synth.new(546)
	var b: Synth.Bus = Synth.bus(0.5)
	s.tone(b, 0, 0.05, 620.0, _voice(Synth.SINE, 0.003, 0.14, 0.05), 0.7, 260.0)
	s.noise(b, 0, 0.05, 1100.0, 600.0, 0.7, _env(0.008, 0.12, 0.07), 0.4)
	_notes(s, b, [[0.16, 0.06, "A4"], [0.27, 0.1, "F4"]], _voice(Synth.TRIANGLE, 0.006, 0.16, 0.08), 0.4)
	return _done("fish_escape", s, b, SOFT * 0.9, "the fish got away", 2600.0, 0.05)


func _dig() -> AudioFile:
	var s: Synth = Synth.new(547)
	var b: Synth.Bus = Synth.bus(0.44)
	s.noise(b, 0, 0.05, 1500.0, 900.0, 0.8, _env(0.012, 0.08, 0.04), 0.6)
	_thump(s, b, 0.02, 150.0, 80.0, 0.07, 0.6, 700.0, 0.2)
	_grains(s, b, 547, 14, 0.14, 0.38, 1300.0, 0.5, 0.018)
	s.noise(b, Synth.samples(0.14), 0.08, 1100.0, 700.0, 0.6, _env(0.03, 0.12, 0.08), 0.35)
	return _done("dig", s, b, SOFT, "digging sand or a treasure", 2800.0, 0.05)


func _treasure() -> AudioFile:
	var s: Synth = Synth.new(548)
	var b: Synth.Bus = Synth.bus(1.45)
	_thump(s, b, 0.0, 210.0, 110.0, 0.08, 0.6, 900.0, 0.3)
	var bell: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.005, 0.45, 0.25, 0.2), 6.0, 0.0, 1.0)
	_notes(s, b, [[0.12, 0.1, "C5"], [0.22, 0.1, "E5"], [0.32, 0.1, "G5"], [0.42, 0.1, "B5"], [0.54, 0.5, "D6"]], bell, 0.45)
	_notes(s, b, [[0.12, 0.36, "C4"], [0.54, 0.5, "G3"], [0.54, 0.5, "B4"], [0.54, 0.5, "G4"]], bell, 0.32)
	# Coins under it.
	for i: int in 7:
		_clang(s, b, 0.5 + 0.07 * float(i) + 0.013 * float((i * 5) % 3), 1500.0 + 170.0 * float((i * 3) % 5), 0.1, 0.12)
	Synth.echo(b, 0.15, 0.25, 0.18)
	return _done("treasure", s, b, JINGLE, "a treasure is dug up", 3800.0, 0.14)


# --- Trees ---

## Creak, a rush of leaves, the trunk on the ground.
func _tree_fall() -> AudioFile:
	var s: Synth = Synth.new(551)
	var b: Synth.Bus = Synth.bus(1.35)
	var creak: Synth.Bus = Synth.bus(1.35)
	s.line(creak, 0, [Vector2(0, 95), Vector2(0.3, 150), Vector2(0.5, 120)], [Vector2(0, 0), Vector2(0.08, 0.7), Vector2(0.34, 1), Vector2(0.52, 0)],
			Synth.SAW, 0.6, 0.12)
	Synth.tremble(creak, 24.0, 0.8)
	Synth.mix(b, Synth.band(creak, 520.0, 900.0, 1.6), 0.9)
	s.noise(b, Synth.samples(0.3), 0.4, 1200.0, 2000.0, 0.6, Synth.Env.new(0.3, 0.3, 0.6, 0.2), 0.34)
	_thump(s, b, 0.76, 115.0, 46.0, 0.24, 1.2, 700.0, 0.7)
	_thump(s, b, 0.92, 95.0, 50.0, 0.12, 0.5, 600.0, 0.25)
	_grains(s, b, 551, 26, 0.72, 1.2, 1700.0, 0.4, 0.022)
	return _done("tree_fall", s, b, STRONG, "a tree falls", 2800.0, 0.12)


func _stump_break() -> AudioFile:
	var s: Synth = Synth.new(552)
	var b: Synth.Bus = Synth.bus(0.58)
	_thump(s, b, 0.0, 230.0, 90.0, 0.12, 1.0, 1200.0, 0.8)
	_grains(s, b, 552, 16, 0.01, 0.3, 1500.0, 0.6, 0.02)
	s.rumble(b, Synth.samples(0.06), 0.12, 700.0, 300.0, _env(0.03, 0.2, 0.14), 0.6)
	return _done("stump_break", s, b, WORLD, "a stump comes out of the ground", 3000.0, 0.06)


func _sapling() -> AudioFile:
	var s: Synth = Synth.new(553)
	var b: Synth.Bus = Synth.bus(0.52)
	s.noise(b, 0, 0.05, 1000.0, 600.0, 0.7, _env(0.015, 0.09, 0.05), 0.6)
	_thump(s, b, 0.12, 160.0, 90.0, 0.06, 0.6, 600.0, 0.3)
	_notes(s, b, [[0.22, 0.05, "D5"], [0.3, 0.1, "A5"]], _voice(Synth.TRIANGLE, 0.005, 0.16, 0.08), 0.35)
	return _done("sapling", s, b, SOFT, "a sapling is planted", 3000.0, 0.05)
