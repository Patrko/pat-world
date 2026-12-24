extends "res://tools/audio/effect_module.gd"
## Sound effects of version 2.0, part 2 (SPEC 11.5): building by material, damage and repair,
## doors, crafting stations, and what the working pieces do.


func _init() -> void:
	jobs = [_place_stone, _place_metal, _place_cloth, _place_roof, _damage_wood, _damage_stone, _damage_metal, _break_wood,
			_break_stone, _break_metal, _repair, _gate, _heavy_door, _craft_furnace, _craft_fire, _craft_cauldron, _sprinkler,
			_bees, _trap, _ballista, _cannon, _alarm_bell, _teleport]


# --- Placing ---

func _place_stone() -> AudioFile:
	var s: Synth = Synth.new(601)
	var b: Synth.Bus = Synth.bus(0.32)
	s.noise(b, 0, 0.05, 700.0, 1100.0, 1.0, _env(0.03, 0.05, 0.03), 0.4)
	_thump(s, b, 0.07, 150.0, 72.0, 0.1, 1.0, 1500.0, 0.5)
	s.tone(b, Synth.samples(0.07), 0.006, 640.0, _voice(Synth.TRIANGLE, 0.001, 0.035), 0.35, 430.0)
	return _done("place_stone", s, b, WORLD, "a stone or brick piece is placed", 2800.0, 0.04)


func _place_metal() -> AudioFile:
	var s: Synth = Synth.new(602)
	var b: Synth.Bus = Synth.bus(0.42)
	_thump(s, b, 0.0, 170.0, 82.0, 0.09, 0.8, 1300.0, 0.4)
	_clang(s, b, 0.0, 480.0, 0.26, 0.5)
	return _done("place_metal", s, b, WORLD, "an iron piece is placed", 3200.0, 0.06)


func _place_cloth() -> AudioFile:
	var s: Synth = Synth.new(603)
	var b: Synth.Bus = Synth.bus(0.34)
	s.noise(b, 0, 0.09, 900.0, 1500.0, 0.6, _env(0.05, 0.1, 0.06), 0.5)
	s.noise(b, Synth.samples(0.13), 0.04, 700.0, 450.0, 0.6, _env(0.01, 0.08, 0.06), 0.6)
	s.tone(b, Synth.samples(0.13), 0.02, 130.0, _voice(Synth.SINE, 0.004, 0.06), 0.35, 80.0)
	return _done("place_cloth", s, b, SOFT, "a carpet or banner is placed", 2400.0, 0.05)


func _place_roof() -> AudioFile:
	var s: Synth = Synth.new(604)
	var b: Synth.Bus = Synth.bus(0.4)
	for i: int in 3:
		var at: float = 0.09 * float(i)
		s.tone(b, Synth.samples(at), 0.008, 430.0 + 45.0 * float(i), _voice(Synth.TRIANGLE, 0.001, 0.045), 0.6, 280.0)
		s.noise(b, Synth.samples(at), 0.03, 1500.0, 1000.0, 0.8, _env(0.004, 0.05, 0.03), 0.45)
	return _done("place_roof", s, b, WORLD * 0.9, "a roof is laid", 3000.0, 0.05)


# --- Damage ---

func _damage_wood() -> AudioFile:
	var s: Synth = Synth.new(611)
	var b: Synth.Bus = Synth.bus(0.24)
	_thump(s, b, 0.0, 205.0, 95.0, 0.08, 1.0, 1200.0, 0.6)
	_grains(s, b, 611, 7, 0.01, 0.12, 1700.0, 0.45, 0.014)
	return _done("damage_wood", s, b, WORLD, "something wooden is hit", 2800.0, 0.04)


func _damage_stone() -> AudioFile:
	var s: Synth = Synth.new(612)
	var b: Synth.Bus = Synth.bus(0.26)
	_thump(s, b, 0.0, 165.0, 85.0, 0.07, 0.9, 1900.0, 0.7)
	_grains(s, b, 612, 9, 0.02, 0.18, 1500.0, 0.45, 0.016)
	return _done("damage_stone", s, b, WORLD, "stone or brick is hit", 3000.0, 0.04)


func _damage_metal() -> AudioFile:
	var s: Synth = Synth.new(613)
	var b: Synth.Bus = Synth.bus(0.44)
	_clang(s, b, 0.0, 390.0, 0.3, 0.6)
	_thump(s, b, 0.0, 180.0, 95.0, 0.06, 0.7, 1500.0, 0.4)
	return _done("damage_metal", s, b, WORLD, "iron is hit", 3000.0, 0.06)


func _break_wood() -> AudioFile:
	var s: Synth = Synth.new(614)
	var b: Synth.Bus = Synth.bus(0.8)
	_thump(s, b, 0.0, 190.0, 70.0, 0.16, 1.1, 1500.0, 0.9)
	_grains(s, b, 614, 24, 0.0, 0.5, 1600.0, 0.6, 0.02)
	for fall: Array in [[0.2, 260.0], [0.31, 210.0], [0.45, 235.0]]:
		_thump(s, b, float(fall[0]), float(fall[1]), float(fall[1]) * 0.6, 0.05, 0.45, 900.0, 0.2)
	return _done("break_wood", s, b, STRONG, "a wooden piece breaks", 2900.0, 0.08)


func _break_stone() -> AudioFile:
	var s: Synth = Synth.new(615)
	var b: Synth.Bus = Synth.bus(0.9)
	_thump(s, b, 0.0, 130.0, 48.0, 0.22, 1.2, 1100.0, 0.9)
	s.rumble(b, Synth.samples(0.05), 0.3, 700.0, 220.0, _env(0.04, 0.4, 0.3), 0.7)
	_grains(s, b, 615, 26, 0.03, 0.65, 1250.0, 0.55, 0.024)
	return _done("break_stone", s, b, STRONG, "a stone piece breaks", 2600.0, 0.1)


func _break_metal() -> AudioFile:
	var s: Synth = Synth.new(616)
	var b: Synth.Bus = Synth.bus(0.9)
	_thump(s, b, 0.0, 140.0, 55.0, 0.16, 1.0, 1300.0, 0.7)
	for hit: Array in [[0.0, 330.0, 0.6], [0.17, 470.0, 0.35], [0.29, 410.0, 0.28], [0.44, 540.0, 0.18]]:
		_clang(s, b, float(hit[0]), float(hit[1]), 0.3, float(hit[2]))
	return _done("break_metal", s, b, STRONG, "an iron piece breaks", 2800.0, 0.1)


func _repair() -> AudioFile:
	var s: Synth = Synth.new(617)
	var b: Synth.Bus = Synth.bus(0.46)
	for hit: Array in [[0.0, 1.0], [0.15, 1.12]]:
		_thump(s, b, float(hit[0]), 280.0 * float(hit[1]), 150.0, 0.05, 0.7, 1800.0, 0.4)
		_clang(s, b, float(hit[0]), 760.0 * float(hit[1]), 0.1, 0.25)
	_notes(s, b, [[0.27, 0.08, "B5"]], _voice(Synth.TRIANGLE, 0.004, 0.14, 0.06), 0.25)
	return _done("repair", s, b, WORLD * 0.9, "a damaged piece is repaired", 3400.0, 0.04)


# --- Doors and stations ---

func _gate() -> AudioFile:
	var s: Synth = Synth.new(621)
	var b: Synth.Bus = Synth.bus(0.32)
	s.line(b, 0, [Vector2(0, 260), Vector2(0.1, 340), Vector2(0.14, 300)], [Vector2(0, 0), Vector2(0.03, 0.6), Vector2(0.15, 0)], Synth.SAW, 0.2, 0.1)
	_thump(s, b, 0.14, 300.0, 170.0, 0.05, 0.8, 1300.0, 0.4)
	s.tone(b, Synth.samples(0.2), 0.004, 980.0, _voice(Synth.TRIANGLE, 0.001, 0.03), 0.3, 760.0)
	return _done("gate", s, b, SOFT, "a fence gate opens or closes", 2300.0, 0.04)


func _heavy_door() -> AudioFile:
	var s: Synth = Synth.new(622)
	var b: Synth.Bus = Synth.bus(0.56)
	s.rumble(b, 0, 0.26, 520.0, 380.0, Synth.Env.new(0.06, 0.4, 0.8, 0.06), 0.9)
	s.noise(b, 0, 0.26, 900.0, 650.0, 1.6, Synth.Env.new(0.06, 0.4, 0.7, 0.05), 0.2)
	_thump(s, b, 0.32, 120.0, 52.0, 0.14, 1.1, 900.0, 0.4)
	return _done("heavy_door", s, b, SOFT * 1.1, "a stone or iron door opens or closes", 2000.0, 0.06)


func _craft_furnace() -> AudioFile:
	var s: Synth = Synth.new(623)
	var b: Synth.Bus = Synth.bus(0.8)
	s.rumble(b, 0, 0.3, 380.0, 760.0, Synth.Env.new(0.12, 0.4, 0.6, 0.2), 0.9)
	for hit: Array in [[0.24, 1.0], [0.42, 1.08]]:
		_clang(s, b, float(hit[0]), 620.0 * float(hit[1]), 0.16, 0.45)
		_thump(s, b, float(hit[0]), 230.0, 120.0, 0.05, 0.5, 1700.0, 0.3)
	return _done("craft_furnace", s, b, WORLD, "the furnace melts something", 3200.0, 0.08)


func _craft_fire() -> AudioFile:
	var s: Synth = Synth.new(624)
	var b: Synth.Bus = Synth.bus(0.8)
	s.noise(b, 0, 0.45, 2300.0, 1700.0, 0.6, Synth.Env.new(0.03, 0.5, 0.45, 0.25), 0.3)
	_grains(s, b, 624, 22, 0.02, 0.65, 1800.0, 0.6, 0.012)
	s.tone(b, 0, 0.02, 190.0, _voice(Synth.TRIANGLE, 0.002, 0.07), 0.6, 110.0)
	return _done("craft_fire", s, b, SOFT, "food sizzles on the campfire", 2700.0, 0.1)


func _craft_cauldron() -> AudioFile:
	var s: Synth = Synth.new(625)
	var b: Synth.Bus = Synth.bus(0.95)
	for i: int in 11:
		var at: float = 0.05 * float(i) + 0.017 * float((i * 7) % 4)
		var hz: float = 170.0 + 38.0 * float((i * 5) % 6)
		s.tone(b, Synth.samples(at), 0.035, hz, _voice(Synth.SINE, 0.006, 0.08, 0.03), 0.6, hz * 2.1)
	_notes(s, b, [[0.5, 0.06, "E5"], [0.57, 0.06, "G#5"], [0.64, 0.14, "B5"]], _voice(Synth.TRIANGLE, 0.005, 0.25, 0.12), 0.3)
	Synth.echo(b, 0.12, 0.3, 0.2)
	return _done("craft_cauldron", s, b, WORLD * 0.9, "a potion is brewed", 2800.0, 0.1)


# --- Working pieces ---

func _sprinkler() -> AudioFile:
	var s: Synth = Synth.new(631)
	var b: Synth.Bus = Synth.bus(1.1)
	for i: int in 7:
		s.noise(b, Synth.samples(0.14 * float(i)), 0.05, 2300.0, 1800.0, 0.8, _env(0.02, 0.07, 0.03), 0.4 - 0.03 * float(i))
	s.noise(b, 0, 0.75, 1500.0, 1300.0, 0.5, Synth.Env.new(0.08, 0.8, 0.5, 0.25), 0.16)
	return _done("sprinkler", s, b, SOFT * 0.7, "a sprinkler waters the field", 3200.0, 0.12)


func _bees() -> AudioFile:
	var s: Synth = Synth.new(632)
	var b: Synth.Bus = Synth.bus(1.0)
	for bee: Array in [[0.0, 205.0, 235.0], [0.12, 248.0, 222.0], [0.3, 190.0, 214.0]]:
		s.line(b, Synth.samples(float(bee[0])), [Vector2(0, float(bee[1])), Vector2(0.3, float(bee[2])), Vector2(0.62, float(bee[1]))],
				[Vector2(0, 0), Vector2(0.15, 0.7), Vector2(0.4, 0.5), Vector2(0.62, 0)], Synth.PULSE25, 0.3, 0.05)
	return _done("bees", s, b, UI, "a beehive filled with honey", 1500.0, 0.12)


func _trap() -> AudioFile:
	var s: Synth = Synth.new(633)
	var b: Synth.Bus = Synth.bus(0.3)
	s.noise(b, 0, 0.012, 1700.0, 2600.0, 1.6, _env(0.004, 0.03, 0.02), 0.6)
	_clang(s, b, 0.02, 900.0, 0.1, 0.4)
	_thump(s, b, 0.02, 240.0, 120.0, 0.06, 0.8, 1400.0, 0.5)
	return _done("trap", s, b, WORLD * 0.9, "a spike trap springs up", 3400.0, 0.04)


func _ballista() -> AudioFile:
	var s: Synth = Synth.new(634)
	var b: Synth.Bus = Synth.bus(0.46)
	var string_voice: Synth.Voice = Synth.Voice.new(Synth.PULSE25, _env(0.001, 0.22, 0.1), 0.0, 40.0, 1.0)
	string_voice.vibrato_hz = 24.0
	string_voice.vibrato_delay = 0.0
	s.tone(b, 0, 0.08, 118.0, string_voice, 0.6, 96.0)
	_thump(s, b, 0.0, 210.0, 90.0, 0.08, 0.9, 1100.0, 0.5)
	s.noise(b, Synth.samples(0.02), 0.08, 1900.0, 900.0, 1.1, _env(0.02, 0.14, 0.08), 0.4)
	return _done("ballista", s, b, WORLD, "a ballista shoots", 2600.0, 0.06)


func _cannon() -> AudioFile:
	var s: Synth = Synth.new(635)
	var b: Synth.Bus = Synth.bus(0.95)
	_thump(s, b, 0.0, 170.0, 38.0, 0.26, 1.4, 1300.0, 0.9)
	s.rumble(b, 0, 0.12, 1500.0, 260.0, _env(0.003, 0.35, 0.4), 1.0)
	Synth.reverb(b, 0.8, 0.25)
	return _done("cannon", s, b, STRONG, "a cannon fires", 2000.0, 0.15)


func _alarm_bell() -> AudioFile:
	var s: Synth = Synth.new(636)
	var b: Synth.Bus = Synth.bus(1.45)
	for i: int in 5:
		_clang(s, b, 0.2 * float(i), 700.0 if i % 2 == 0 else 760.0, 0.42, 0.5 if i % 2 == 0 else 0.42)
		s.noise(b, Synth.samples(0.2 * float(i)), 0.003, 1900.0, 1500.0, 1.2, _env(0.001, 0.02, 0.02), 0.2)
	return _done("alarm_bell", s, b, STRONG * 0.95, "the alarm bell rings", 3200.0, 0.2)


func _teleport() -> AudioFile:
	var s: Synth = Synth.new(637)
	var b: Synth.Bus = Synth.bus(1.0)
	s.line(b, 0, [Vector2(0, 160), Vector2(0.4, 980), Vector2(0.62, 620)], [Vector2(0, 0), Vector2(0.3, 0.7), Vector2(0.42, 1), Vector2(0.64, 0)],
			Synth.TRIANGLE, 0.45, 0.06)
	s.noise(b, 0, 0.35, 600.0, 2400.0, 1.4, _env(0.25, 0.15, 0.12), 0.4)
	_notes(s, b, [[0.42, 0.06, "C6"], [0.48, 0.06, "G5"], [0.54, 0.2, "E6"]], _voice(Synth.SINE, 0.003, 0.3, 0.16), 0.3)
	Synth.reverb(b, 1.2, 0.35)
	return _done("teleport", s, b, WORLD, "a teleporter moves somebody", 3400.0, 0.15)
