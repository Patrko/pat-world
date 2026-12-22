extends "res://tools/audio/audio_module.gd"
## The sound effects (docs/SPEC.md 10.1): short, soft, a little rounded. Every effect is
## finished by _done(): low-passed, freed of DC, faded at both ends and brought to its
## own loudness (loudest 50 ms, RMS) relative to the music (MUSIC_RMS = 0.1).
## Footsteps come in two versions each; the game alternates them.

## Loudness classes.
const STEP: float = 0.035
const UI: float = 0.05
const SOFT: float = 0.075
const WORLD: float = 0.1
const STRONG: float = 0.13
const JINGLE: float = 0.115
## Peaks above this are rounded off.
const PEAK_KNEE: float = 0.6



func _init() -> void:
	for version: int in [1, 2]:
		jobs.append(_step_grass.bind(version))
		jobs.append(_step_sand.bind(version))
		jobs.append(_step_stone.bind(version))
		jobs.append(_step_snow.bind(version))
		jobs.append(_step_wood.bind(version))
	jobs.append_array([
		_chop, _mine, _pluck, _node_depleted, _pickup, _inventory_move, _ui_focus, _ui_confirm, _ui_back, _ui_error,
		_craft, _eat, _place, _remove, _door, _chest, _till, _plant, _water, _harvest,
		_swing, _bow, _hit, _crit, _player_hurt, _block, _dodge, _skill, _enemy_death, _faint,
		_level_up, _quest_started, _quest_complete, _coin, _dialogue_blip, _sleep, _boss_roar, _campfire,
	])


func _done(name: String, synth: Synth, b: Synth.Bus, target: float, purpose: String, darkness_hz: float = 5000.0,
		tail_s: float = 0.02) -> AudioFile:
	Synth.lowpass(b, darkness_hz)
	Synth.highpass(b, 60.0)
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


# --- Footsteps ---

func _step_grass(version: int) -> AudioFile:
	var s: Synth = Synth.new(200 + version)
	var b: Synth.Bus = Synth.bus(0.13)
	s.noise(b, 0, 0.03, 1500.0 + 250.0 * version, 900.0, 0.7, _env(0.012, 0.07, 0.05), 0.5)
	s.noise(b, Synth.samples(0.028), 0.02, 2600.0, 1900.0, 0.9, _env(0.008, 0.05, 0.04), 0.22)
	s.tone(b, 0, 0.02, 105.0, _voice(Synth.SINE, 0.004, 0.05), 0.3, 70.0)
	return _done("step_grass_%d" % version, s, b, STEP, "footstep on grass and forest floor", 3200.0)


func _step_sand(version: int) -> AudioFile:
	var s: Synth = Synth.new(210 + version)
	var b: Synth.Bus = Synth.bus(0.15)
	s.noise(b, 0, 0.05, 1000.0 + 180.0 * version, 600.0, 0.6, _env(0.018, 0.1, 0.06), 0.6)
	s.tone(b, 0, 0.02, 90.0, _voice(Synth.SINE, 0.005, 0.05), 0.22, 62.0)
	return _done("step_sand_%d" % version, s, b, STEP, "footstep on sand, dirt and tilled soil", 2400.0)


func _step_stone(version: int) -> AudioFile:
	var s: Synth = Synth.new(220 + version)
	var b: Synth.Bus = Synth.bus(0.1)
	s.noise(b, 0, 0.004, 2300.0 + 200.0 * version, 1700.0, 1.6, _env(0.001, 0.025, 0.02), 0.5)
	s.tone(b, 0, 0.01, 330.0 - 30.0 * version, _voice(Synth.TRIANGLE, 0.001, 0.035), 0.5, 190.0)
	return _done("step_stone_%d" % version, s, b, STEP, "footstep on rocky ground", 3600.0)


func _step_snow(version: int) -> AudioFile:
	var s: Synth = Synth.new(230 + version)
	var b: Synth.Bus = Synth.bus(0.2)
	# A crunch: many tiny grains, denser at first, over a soft press.
	for i: int in 11:
		var at: float = 0.004 + 0.011 * float(i) + 0.003 * float((i * 5 + version) % 3)
		s.noise(b, Synth.samples(at), 0.003, 1900.0 - 60.0 * float(i), 1500.0, 2.0, _env(0.002, 0.014, 0.012),
				0.5 * (1.0 - 0.06 * float(i)))
	s.noise(b, 0, 0.09, 700.0, 480.0, 0.8, _env(0.03, 0.12, 0.05), 0.5)
	return _done("step_snow_%d" % version, s, b, STEP, "footstep in snow", 3000.0)


func _step_wood(version: int) -> AudioFile:
	var s: Synth = Synth.new(240 + version)
	var b: Synth.Bus = Synth.bus(0.12)
	s.tone(b, 0, 0.015, 215.0 - 22.0 * version, _voice(Synth.TRIANGLE, 0.002, 0.06), 0.7, 130.0)
	s.tone(b, 0, 0.01, 520.0, _voice(Synth.SINE, 0.001, 0.025), 0.2, 430.0)
	s.noise(b, 0, 0.004, 1300.0, 900.0, 1.0, _env(0.001, 0.02, 0.02), 0.2)
	return _done("step_wood_%d" % version, s, b, STEP, "footstep on a wooden floor", 2800.0)


# --- Gathering ---

func _chop() -> AudioFile:
	var s: Synth = Synth.new(301)
	var b: Synth.Bus = Synth.bus(0.2)
	s.tone(b, 0, 0.02, 260.0, _voice(Synth.TRIANGLE, 0.001, 0.09, 0.05), 0.8, 110.0)
	s.tone(b, 0, 0.01, 640.0, _voice(Synth.TRIANGLE, 0.001, 0.035), 0.3, 420.0)
	s.noise(b, 0, 0.008, 1700.0, 900.0, 0.9, _env(0.001, 0.045, 0.03), 0.6)
	return _done("chop", s, b, WORLD, "axe hit on a tree", 4200.0)


func _mine() -> AudioFile:
	var s: Synth = Synth.new(302)
	var b: Synth.Bus = Synth.bus(0.24)
	for partial: Array in [[1180.0, 0.35, 0.1], [1790.0, 0.22, 0.08], [2650.0, 0.1, 0.05]]:
		s.tone(b, 0, 0.02, float(partial[0]), _voice(Synth.SINE, 0.001, float(partial[2]) * 2.0, 0.08), float(partial[1]))
	s.tone(b, 0, 0.01, 190.0, _voice(Synth.TRIANGLE, 0.001, 0.06), 0.6, 95.0)
	s.noise(b, 0, 0.006, 2600.0, 1500.0, 1.0, _env(0.001, 0.03, 0.03), 0.4)
	return _done("mine", s, b, WORLD, "pickaxe hit on a rock", 4600.0)


func _pluck() -> AudioFile:
	var s: Synth = Synth.new(303)
	var b: Synth.Bus = Synth.bus(0.2)
	s.noise(b, 0, 0.03, 2400.0, 1500.0, 0.8, _env(0.01, 0.07, 0.04), 0.35)
	s.noise(b, Synth.samples(0.05), 0.02, 3000.0, 2100.0, 0.9, _env(0.006, 0.05, 0.04), 0.25)
	s.tone(b, Synth.samples(0.045), 0.03, 420.0, _voice(Synth.TRIANGLE, 0.003, 0.08), 0.5, 700.0)
	return _done("pluck", s, b, SOFT, "picking a bush, grass or other plant by hand", 4200.0)


func _node_depleted() -> AudioFile:
	var s: Synth = Synth.new(304)
	var b: Synth.Bus = Synth.bus(0.5)
	s.rumble(b, 0, 0.16, 900.0, 260.0, _env(0.02, 0.35, 0.2), 0.8)
	s.tone(b, Synth.samples(0.12), 0.05, 120.0, _voice(Synth.TRIANGLE, 0.003, 0.18, 0.1), 0.9, 52.0)
	for i: int in 6:
		s.noise(b, Synth.samples(0.05 + 0.045 * float(i)), 0.004, 1700.0 - 130.0 * float(i), 1100.0, 1.6,
				_env(0.001, 0.02, 0.02), 0.45 - 0.05 * float(i))
	return _done("node_depleted", s, b, STRONG, "a tree falls, a rock crumbles", 3200.0, 0.06)


func _pickup() -> AudioFile:
	var s: Synth = Synth.new(305)
	var b: Synth.Bus = Synth.bus(0.18)
	var v: Synth.Voice = _voice(Synth.TRIANGLE, 0.003, 0.12, 0.05)
	s.tone(b, 0, 0.03, s.freq("G5"), v, 0.6)
	s.tone(b, Synth.samples(0.05), 0.05, s.freq("D6"), v, 0.6)
	return _done("pickup", s, b, SOFT, "an item is picked up from the ground", 4000.0)


func _harvest() -> AudioFile:
	var s: Synth = Synth.new(306)
	var b: Synth.Bus = Synth.bus(0.36)
	s.noise(b, 0, 0.03, 2200.0, 1300.0, 0.8, _env(0.008, 0.07, 0.05), 0.4)
	_notes(s, b, [[0.04, 0.05, "D5"], [0.1, 0.05, "G5"], [0.16, 0.09, "B5"]], _voice(Synth.TRIANGLE, 0.003, 0.18, 0.08), 0.55)
	return _done("harvest", s, b, SOFT, "a ripe crop is harvested", 4000.0)


# --- Interface ---

func _inventory_move() -> AudioFile:
	var s: Synth = Synth.new(311)
	var b: Synth.Bus = Synth.bus(0.08)
	s.tone(b, 0, 0.01, 380.0, _voice(Synth.TRIANGLE, 0.002, 0.04), 0.6, 300.0)
	s.noise(b, 0, 0.006, 1800.0, 1200.0, 0.8, _env(0.002, 0.025, 0.02), 0.25)
	return _done("inventory_move", s, b, UI, "a stack moves in a panel", 3600.0)


func _ui_focus() -> AudioFile:
	var s: Synth = Synth.new(312)
	var b: Synth.Bus = Synth.bus(0.06)
	s.tone(b, 0, 0.012, s.freq("E5"), _voice(Synth.TRIANGLE, 0.002, 0.035, 0.03), 0.5)
	return _done("ui_focus", s, b, UI * 0.7, "the focus moves to another button", 3000.0)


func _ui_confirm() -> AudioFile:
	var s: Synth = Synth.new(313)
	var b: Synth.Bus = Synth.bus(0.18)
	_notes(s, b, [[0.0, 0.03, "A4"], [0.05, 0.05, "E5"]], _voice(Synth.TRIANGLE, 0.003, 0.12, 0.06), 0.6)
	return _done("ui_confirm", s, b, UI, "a button is pressed, a panel opens", 3600.0)


func _ui_back() -> AudioFile:
	var s: Synth = Synth.new(314)
	var b: Synth.Bus = Synth.bus(0.17)
	_notes(s, b, [[0.0, 0.03, "D5"], [0.05, 0.04, "A4"]], _voice(Synth.TRIANGLE, 0.003, 0.1, 0.06), 0.6)
	return _done("ui_back", s, b, UI, "back, cancel, a panel closes", 3400.0)


func _ui_error() -> AudioFile:
	var s: Synth = Synth.new(315)
	var b: Synth.Bus = Synth.bus(0.22)
	_notes(s, b, [[0.0, 0.05, "D#4"], [0.09, 0.07, "D4"]], _voice(Synth.PULSE25, 0.004, 0.14, 0.05), 0.5)
	return _done("ui_error", s, b, UI, "that does not work", 1800.0)


func _dialogue_blip() -> AudioFile:
	var s: Synth = Synth.new(316)
	var b: Synth.Bus = Synth.bus(0.055)
	s.tone(b, 0, 0.018, 470.0, _voice(Synth.TRIANGLE, 0.003, 0.05, 0.025), 0.5, 440.0)
	return _done("dialogue_blip", s, b, UI * 0.6, "dialogue text typing out", 2600.0)


func _coin() -> AudioFile:
	var s: Synth = Synth.new(317)
	var b: Synth.Bus = Synth.bus(0.32)
	# Two coins knocking together: inharmonic metal partials, no melody.
	for hit: Array in [[0.0, 1.0, 0.8], [0.07, 1.09, 0.6]]:
		for partial: Array in [[1560.0, 0.4, 0.2], [2370.0, 0.3, 0.14], [3480.0, 0.12, 0.08]]:
			s.tone(b, Synth.samples(float(hit[0])), 0.02, float(partial[0]) * float(hit[1]),
					_voice(Synth.SINE, 0.001, float(partial[2]), 0.18), float(partial[1]) * float(hit[2]))
	return _done("coin", s, b, SOFT * 0.8, "bought or sold", 5000.0, 0.04)


# --- Making things ---

func _craft() -> AudioFile:
	var s: Synth = Synth.new(321)
	var b: Synth.Bus = Synth.bus(0.5)
	for hit: Array in [[0.0, 1.0], [0.13, 1.06], [0.26, 1.12]]:
		var at: int = Synth.samples(float(hit[0]))
		s.tone(b, at, 0.01, 300.0 * float(hit[1]), _voice(Synth.TRIANGLE, 0.001, 0.05), 0.6, 170.0)
		s.tone(b, at, 0.015, 1250.0 * float(hit[1]), _voice(Synth.SINE, 0.001, 0.08, 0.05), 0.2)
		s.noise(b, at, 0.004, 1900.0, 1200.0, 1.0, _env(0.001, 0.025, 0.02), 0.35)
	_notes(s, b, [[0.3, 0.05, "E5"], [0.34, 0.09, "A5"]], _voice(Synth.TRIANGLE, 0.003, 0.18, 0.06), 0.35)
	return _done("craft", s, b, WORLD, "something was crafted", 4200.0, 0.04)


func _eat() -> AudioFile:
	var s: Synth = Synth.new(322)
	var b: Synth.Bus = Synth.bus(0.42)
	for i: int in 3:
		var at: float = 0.13 * float(i)
		for k: int in 4:
			s.noise(b, Synth.samples(at + 0.012 * float(k)), 0.006, 1250.0 - 120.0 * float(k), 800.0, 1.2,
					_env(0.002, 0.025, 0.02), 0.5 - 0.08 * float(i))
		s.tone(b, Synth.samples(at), 0.02, 170.0, _voice(Synth.SINE, 0.004, 0.05), 0.35, 120.0)
	return _done("eat", s, b, SOFT, "food or medicine is used", 3000.0)


func _place() -> AudioFile:
	var s: Synth = Synth.new(323)
	var b: Synth.Bus = Synth.bus(0.24)
	s.tone(b, 0, 0.03, 180.0, _voice(Synth.TRIANGLE, 0.002, 0.1, 0.06), 0.9, 88.0)
	s.tone(b, Synth.samples(0.045), 0.015, 330.0, _voice(Synth.TRIANGLE, 0.001, 0.05), 0.35, 240.0)
	s.noise(b, 0, 0.03, 900.0, 500.0, 0.7, _env(0.004, 0.09, 0.05), 0.4)
	return _done("place", s, b, WORLD, "a structure is placed", 3000.0)


func _remove() -> AudioFile:
	var s: Synth = Synth.new(324)
	var b: Synth.Bus = Synth.bus(0.26)
	s.noise(b, 0, 0.004, 1600.0, 1100.0, 1.0, _env(0.001, 0.03, 0.02), 0.5)
	s.tone(b, 0, 0.05, 150.0, _voice(Synth.TRIANGLE, 0.002, 0.12, 0.08), 0.8, 320.0)
	s.noise(b, Synth.samples(0.06), 0.05, 700.0, 1100.0, 0.7, _env(0.02, 0.09, 0.06), 0.25)
	return _done("remove", s, b, WORLD * 0.9, "a structure is taken away", 3200.0)


func _door() -> AudioFile:
	var s: Synth = Synth.new(325)
	var b: Synth.Bus = Synth.bus(0.34)
	var creak: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.03, 0.2, 0.5, 0.05), 11.0, 60.0, 1.0)
	creak.vibrato_hz = 17.0
	creak.vibrato_delay = 0.0
	s.tone(b, 0, 0.15, 165.0, creak, 0.22, 235.0)
	s.tone(b, Synth.samples(0.18), 0.02, 145.0, _voice(Synth.TRIANGLE, 0.001, 0.09, 0.05), 0.9, 80.0)
	s.noise(b, Synth.samples(0.18), 0.006, 1200.0, 700.0, 0.9, _env(0.001, 0.04, 0.03), 0.4)
	return _done("door", s, b, SOFT, "a door opens or closes", 1900.0)


func _chest() -> AudioFile:
	var s: Synth = Synth.new(326)
	var b: Synth.Bus = Synth.bus(0.38)
	s.noise(b, 0, 0.004, 2300.0, 1600.0, 1.4, _env(0.001, 0.03, 0.02), 0.4)
	s.tone(b, 0, 0.008, 760.0, _voice(Synth.TRIANGLE, 0.001, 0.03), 0.3, 600.0)
	var creak: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.03, 0.2, 0.5, 0.06), 9.0, 45.0, 1.0)
	creak.vibrato_hz = 21.0
	creak.vibrato_delay = 0.0
	s.tone(b, Synth.samples(0.05), 0.13, 235.0, creak, 0.16, 370.0)
	s.tone(b, Synth.samples(0.21), 0.02, 200.0, _voice(Synth.TRIANGLE, 0.002, 0.09, 0.06), 0.7, 130.0)
	return _done("chest", s, b, SOFT, "a chest opens", 2200.0)


# --- Farming ---

func _till() -> AudioFile:
	var s: Synth = Synth.new(331)
	var b: Synth.Bus = Synth.bus(0.3)
	s.tone(b, 0, 0.02, 140.0, _voice(Synth.TRIANGLE, 0.002, 0.07), 0.7, 80.0)
	s.noise(b, Synth.samples(0.01), 0.12, 1300.0, 520.0, 0.7, _env(0.02, 0.2, 0.08), 0.6)
	return _done("till", s, b, SOFT, "the hoe turns the soil", 2600.0)


func _plant() -> AudioFile:
	var s: Synth = Synth.new(332)
	var b: Synth.Bus = Synth.bus(0.2)
	s.tone(b, 0, 0.03, 260.0, _voice(Synth.SINE, 0.003, 0.07), 0.7, 420.0)
	s.noise(b, Synth.samples(0.06), 0.03, 1100.0, 700.0, 0.8, _env(0.01, 0.07, 0.04), 0.4)
	return _done("plant", s, b, SOFT, "a seed goes into the ground", 2800.0)


func _water() -> AudioFile:
	var s: Synth = Synth.new(333)
	var b: Synth.Bus = Synth.bus(0.5)
	s.noise(b, 0, 0.28, 1500.0, 1100.0, 0.6, Synth.Env.new(0.05, 0.4, 0.5, 0.14), 0.3)
	# Drops: short rising blips at uneven times and pitches.
	for i: int in 9:
		var at: float = 0.02 + 0.043 * float(i) + 0.012 * float((i * 7) % 3)
		var hz: float = 620.0 + 110.0 * float((i * 5) % 7)
		s.tone(b, Synth.samples(at), 0.02, hz, _voice(Synth.SINE, 0.003, 0.05, 0.02), 0.3, hz * 1.5)
	return _done("water", s, b, SOFT * 0.9, "watering a crop, filling the can", 3200.0, 0.05)


# --- Combat ---

func _swing() -> AudioFile:
	var s: Synth = Synth.new(341)
	var b: Synth.Bus = Synth.bus(0.17)
	s.noise(b, 0, 0.06, 700.0, 2100.0, 1.3, _env(0.04, 0.1, 0.06), 0.7)
	return _done("swing", s, b, SOFT * 0.8, "a melee swing", 3600.0)


func _bow() -> AudioFile:
	var s: Synth = Synth.new(342)
	var b: Synth.Bus = Synth.bus(0.3)
	var string_voice: Synth.Voice = Synth.Voice.new(Synth.PULSE25, _env(0.001, 0.16, 0.08), 0.0, 30.0, 1.0)
	string_voice.vibrato_hz = 28.0
	string_voice.vibrato_delay = 0.0
	s.tone(b, 0, 0.06, 196.0, string_voice, 0.5, 165.0)
	s.noise(b, Synth.samples(0.01), 0.05, 2300.0, 1100.0, 1.2, _env(0.02, 0.1, 0.08), 0.4)
	return _done("bow", s, b, SOFT, "an arrow or a spear flies", 3200.0)


func _hit() -> AudioFile:
	var s: Synth = Synth.new(343)
	var b: Synth.Bus = Synth.bus(0.17)
	s.tone(b, 0, 0.02, 230.0, _voice(Synth.SQUARE, 0.001, 0.07, 0.04), 0.5, 85.0)
	s.noise(b, 0, 0.012, 1500.0, 700.0, 0.7, _env(0.001, 0.06, 0.04), 0.7)
	return _done("hit", s, b, WORLD, "an enemy is hit", 3200.0)


func _crit() -> AudioFile:
	var s: Synth = Synth.new(344)
	var b: Synth.Bus = Synth.bus(0.32)
	s.tone(b, 0, 0.02, 270.0, _voice(Synth.SQUARE, 0.001, 0.09, 0.05), 0.55, 75.0)
	s.noise(b, 0, 0.015, 1900.0, 800.0, 0.7, _env(0.001, 0.08, 0.05), 0.7)
	s.tone(b, Synth.samples(0.015), 0.04, s.freq("B5"), _voice(Synth.TRIANGLE, 0.002, 0.2, 0.12), 0.35)
	s.tone(b, Synth.samples(0.015), 0.04, s.freq("F#6"), _voice(Synth.SINE, 0.002, 0.16, 0.12), 0.18)
	return _done("crit", s, b, STRONG, "a critical hit", 4200.0)


func _player_hurt() -> AudioFile:
	var s: Synth = Synth.new(345)
	var b: Synth.Bus = Synth.bus(0.26)
	s.tone(b, 0, 0.09, 390.0, _voice(Synth.PULSE25, 0.002, 0.22, 0.07), 0.55, 150.0)
	s.noise(b, 0, 0.015, 1100.0, 600.0, 0.7, _env(0.001, 0.07, 0.04), 0.5)
	return _done("player_hurt", s, b, STRONG, "the player takes damage", 2600.0)


func _block() -> AudioFile:
	var s: Synth = Synth.new(346)
	var b: Synth.Bus = Synth.bus(0.3)
	for partial: Array in [[520.0, 0.4, 0.22], [815.0, 0.3, 0.18], [1330.0, 0.18, 0.12], [2090.0, 0.08, 0.07]]:
		s.tone(b, 0, 0.02, float(partial[0]), _voice(Synth.SINE, 0.001, float(partial[2]), 0.12), float(partial[1]))
	s.tone(b, 0, 0.015, 170.0, _voice(Synth.TRIANGLE, 0.001, 0.07), 0.6, 90.0)
	s.noise(b, 0, 0.006, 1800.0, 1200.0, 0.9, _env(0.001, 0.03, 0.02), 0.4)
	return _done("block", s, b, WORLD, "the shield takes a hit", 3600.0, 0.04)


func _dodge() -> AudioFile:
	var s: Synth = Synth.new(347)
	var b: Synth.Bus = Synth.bus(0.24)
	s.noise(b, 0, 0.1, 1500.0, 480.0, 1.0, _env(0.03, 0.16, 0.09), 0.7)
	s.tone(b, 0, 0.03, 210.0, _voice(Synth.SINE, 0.006, 0.07), 0.3, 120.0)
	return _done("dodge", s, b, SOFT * 0.9, "a dodge dash", 2800.0)


func _skill() -> AudioFile:
	var s: Synth = Synth.new(348)
	var b: Synth.Bus = Synth.bus(0.46)
	var sweep: Synth.Voice = Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.02, 0.3, 0.3, 0.12), 12.0, 0.0, 1.0)
	s.tone(b, 0, 0.16, 294.0, sweep, 0.4, 880.0)
	s.noise(b, 0, 0.14, 800.0, 2400.0, 1.0, _env(0.08, 0.2, 0.12), 0.35)
	_notes(s, b, [[0.14, 0.05, "A5"], [0.18, 0.08, "E6"]], _voice(Synth.SINE, 0.003, 0.22, 0.14), 0.3)
	return _done("skill", s, b, WORLD, "a skill is used", 3400.0, 0.05)


func _enemy_death() -> AudioFile:
	var s: Synth = Synth.new(349)
	var b: Synth.Bus = Synth.bus(0.42)
	s.tone(b, 0, 0.13, 440.0, _voice(Synth.SQUARE, 0.002, 0.3, 0.12), 0.4, 80.0)
	s.noise(b, Synth.samples(0.05), 0.08, 1500.0, 450.0, 0.7, _env(0.02, 0.2, 0.16), 0.55)
	return _done("enemy_death", s, b, WORLD, "an enemy is defeated", 2800.0, 0.05)


# --- Jingles (up to 1.5 s) ---

func _faint() -> AudioFile:
	var s: Synth = Synth.new(361)
	var b: Synth.Bus = Synth.bus(1.35)
	_notes(s, b, [[0.0, 0.2, "E5"], [0.22, 0.2, "C5"], [0.44, 0.2, "A4"], [0.66, 0.4, "F4"]],
			Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.01, 0.5, 0.4, 0.2), 6.0, 14.0, 1.0), 0.5)
	_notes(s, b, [[0.0, 0.4, "A3"], [0.44, 0.7, "D3"]], Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.01, 0.6, 0.4, 0.2)), 0.4)
	Synth.echo(b, 0.16, 0.3, 0.2)
	return _done("faint", s, b, JINGLE, "the player faints", 2600.0, 0.15)


func _level_up() -> AudioFile:
	var s: Synth = Synth.new(362)
	var b: Synth.Bus = Synth.bus(1.3)
	var lead: Synth.Voice = Synth.Voice.new(Synth.SQUARE, Synth.Env.new(0.004, 0.3, 0.45, 0.16), 6.0, 10.0, 1.0)
	_notes(s, b, [[0.0, 0.08, "D5"], [0.1, 0.08, "A5"], [0.2, 0.08, "F#5"], [0.3, 0.16, "B5"], [0.5, 0.45, "A5"]], lead, 0.34)
	_notes(s, b, [[0.3, 0.16, "G4"], [0.5, 0.45, "F#4"], [0.5, 0.45, "D5"]],
			Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.006, 0.4, 0.5, 0.18)), 0.4)
	_notes(s, b, [[0.0, 0.24, "D3"], [0.3, 0.16, "G3"], [0.5, 0.45, "D3"]],
			Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.006, 0.4, 0.5, 0.18)), 0.5)
	Synth.echo(b, 0.15, 0.25, 0.18)
	return _done("level_up", s, b, JINGLE, "a new level", 3600.0, 0.12)


func _quest_started() -> AudioFile:
	var s: Synth = Synth.new(363)
	var b: Synth.Bus = Synth.bus(0.85)
	_notes(s, b, [[0.0, 0.12, "G4"], [0.14, 0.12, "C5"], [0.28, 0.3, "D5"]],
			Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.006, 0.35, 0.5, 0.16), 5.0, 8.0, 1.0), 0.55)
	_notes(s, b, [[0.28, 0.3, "G3"], [0.28, 0.3, "G4"]], Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.01, 0.4, 0.5, 0.18)), 0.35)
	Synth.echo(b, 0.14, 0.25, 0.2)
	return _done("quest_started", s, b, JINGLE * 0.85, "a quest was accepted", 3200.0, 0.1)


func _quest_complete() -> AudioFile:
	var s: Synth = Synth.new(364)
	var b: Synth.Bus = Synth.bus(1.5)
	var lead: Synth.Voice = Synth.Voice.new(Synth.SQUARE, Synth.Env.new(0.004, 0.3, 0.5, 0.18), 6.0, 10.0, 1.0)
	_notes(s, b, [[0.0, 0.14, "C5"], [0.16, 0.06, "D5"], [0.24, 0.14, "F5"], [0.4, 0.14, "E5"], [0.56, 0.14, "G5"],
			[0.72, 0.5, "F5"]], lead, 0.32)
	var warm: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.006, 0.5, 0.55, 0.2))
	_notes(s, b, [[0.0, 0.2, "A4"], [0.24, 0.14, "A4"], [0.4, 0.28, "A#4"], [0.72, 0.5, "A4"], [0.72, 0.5, "C5"]], warm, 0.36)
	_notes(s, b, [[0.0, 0.2, "F3"], [0.24, 0.14, "D3"], [0.4, 0.28, "C3"], [0.72, 0.5, "F3"]], warm, 0.5)
	Synth.echo(b, 0.16, 0.25, 0.18)
	return _done("quest_complete", s, b, JINGLE, "a quest was turned in", 3600.0, 0.14)


func _sleep() -> AudioFile:
	var s: Synth = Synth.new(365)
	var b: Synth.Bus = Synth.bus(1.5)
	_notes(s, b, [[0.0, 0.3, "B4"], [0.3, 0.3, "G4"], [0.6, 0.55, "D4"]],
			Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.03, 0.6, 0.5, 0.3), 4.0, 6.0, 1.0), 0.5)
	_notes(s, b, [[0.0, 0.55, "G3"], [0.6, 0.55, "G2"]],
			Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.05, 0.7, 0.5, 0.3)), 0.4)
	Synth.echo(b, 0.22, 0.3, 0.25)
	return _done("sleep", s, b, JINGLE * 0.8, "the player slept until morning", 2200.0, 0.2)


func _boss_roar() -> AudioFile:
	var s: Synth = Synth.new(366)
	var b: Synth.Bus = Synth.bus(1.4)
	# A throat: two low saws beating against each other, shaken fast, through breath noise
	# in two formant bands.
	var throat: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.12, 1.2, 0.55, 0.4), 45.0, 90.0, 1.0)
	throat.vibrato_hz = 23.0
	throat.vibrato_delay = 0.0
	s.tone(b, 0, 0.4, 82.0, throat, 0.5, 128.0)
	s.tone(b, Synth.samples(0.36), 0.55, 128.0, throat, 0.6, 58.0)
	s.noise(b, 0, 0.8, 420.0, 560.0, 1.8, Synth.Env.new(0.16, 1.0, 0.6, 0.45), 0.5)
	s.noise(b, Synth.samples(0.1), 0.6, 1250.0, 800.0, 1.8, Synth.Env.new(0.16, 0.8, 0.5, 0.4), 0.28)
	var data: PackedFloat32Array = b.data
	for i: int in data.size():
		data[i] *= 0.72 + 0.28 * sin(TAU * 31.0 * float(i) / float(Synth.RATE))
	b.data = data
	Synth.reverb(b, 1.2, 0.3)
	return _done("boss_roar", s, b, STRONG * 1.1, "a lair boss notices the player", 1800.0, 0.2)


# --- Ambience ---

func _campfire() -> AudioFile:
	var s: Synth = Synth.new(371)
	var b: Synth.Bus = Synth.bus(5.0, true)
	# A steady low breath (its level drifts over the loop) and irregular crackles.
	var breath: Synth.Bus = Synth.bus(5.0, true)
	for i: int in 5:
		s.rumble(breath, Synth.samples(float(i)), 1.0, 420.0, 340.0 + 40.0 * float((i * 3) % 4),
				Synth.Env.new(1.0, 2.0, 0.9, 1.0), 0.5)
	Synth.mix(b, breath, 0.5)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 372
	for i: int in 46:
		var at: int = rng.randi_range(0, b.data.size() - 1)
		var size: float = rng.randf()
		size = size * size * size
		s.noise(b, at, 0.002 + 0.006 * size, rng.randf_range(1100.0, 2600.0), 900.0, 1.4,
				_env(0.001, 0.012 + 0.03 * size, 0.015), 0.12 + 0.75 * size)
	Synth.lowpass(b, 3400.0)
	Synth.highpass(b, 60.0)
	Synth.scale(b, UI / maxf(loudness(b.data, 0.4), 0.000001))
	Synth.soften(b, PEAK_KNEE)
	report("campfire", s)
	return AudioFile.new("sfx/campfire.wav", b.data, true, "a burning campfire nearby (loop)")
