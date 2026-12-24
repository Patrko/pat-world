extends "res://tools/audio/effect_module.gd"
## Sound effects of version 2.0, part 3 (SPEC 11.6, 11.7): the new weapons, skills, potions
## and status effects, the attacks of the enemies of the Ember Wastes, and the dragon.


func _init() -> void:
	jobs = [_explosion, _fire_burst, _staff_fire, _staff_ice, _staff_lightning, _boomerang_catch, _slam, _crossbow,
			_grapple_shot, _grapple_pull, _no_charge, _star_shot, _meteor_fall, _meteor_hit, _shadow_step, _drink,
			_potion_start, _potion_end, _catch_fire, _freeze, _poisoned, _stunned,
			_fire_hop, _imp_throw, _imp_blink, _scorpion_sting, _golem_smash, _golem_quake, _wraith_touch,
			_dragon_roar, _dragon_growl, _dragon_claw, _dragon_tail, _dragon_breath, _dragon_takeoff, _dragon_wing,
			_dragon_land, _dragon_death, _boomerang, _bomb_fuse, _whirlwind,
			_throw, _bomb_land, _boomerang_turn, _staff_reload, _giant_step]


# --- Blasts and weapons ---

func _explosion() -> AudioFile:
	var s: Synth = Synth.new(701)
	var b: Synth.Bus = Synth.bus(1.2)
	s.noise(b, 0, 0.012, 2100.0, 900.0, 0.6, _env(0.001, 0.07, 0.05), 0.9)
	_thump(s, b, 0.0, 140.0, 36.0, 0.34, 1.3, 900.0, 0.4)
	s.rumble(b, 0, 0.25, 1300.0, 160.0, _env(0.004, 0.6, 0.5), 1.1)
	_grains(s, b, 701, 16, 0.12, 0.8, 1100.0, 0.25, 0.024)
	return _done("explosion", s, b, STRONG * 1.05, "a bomb explodes", 2200.0, 0.2)


func _fire_burst() -> AudioFile:
	var s: Synth = Synth.new(702)
	var b: Synth.Bus = Synth.bus(0.75)
	s.rumble(b, 0, 0.12, 1700.0, 420.0, _env(0.01, 0.35, 0.3), 1.0)
	s.tone(b, 0, 0.03, 150.0, _voice(Synth.SINE, 0.003, 0.14, 0.06), 0.8, 60.0)
	_grains(s, b, 702, 14, 0.05, 0.6, 1500.0, 0.4, 0.014)
	return _done("fire_burst", s, b, STRONG * 0.9, "a fireball bursts", 2400.0, 0.12)


func _staff_fire() -> AudioFile:
	var s: Synth = Synth.new(703)
	var b: Synth.Bus = Synth.bus(0.56)
	s.noise(b, 0, 0.16, 500.0, 1500.0, 0.8, _env(0.05, 0.25, 0.16), 0.9)
	s.tone(b, 0, 0.12, 190.0, _voice(Synth.SAW, 0.02, 0.2, 0.1), 0.3, 420.0)
	_grains(s, b, 703, 8, 0.1, 0.45, 1700.0, 0.35, 0.012)
	return _done("staff_fire", s, b, WORLD, "the fire staff shoots", 2400.0, 0.08)


func _staff_ice() -> AudioFile:
	var s: Synth = Synth.new(704)
	var b: Synth.Bus = Synth.bus(0.62)
	for shard: Array in [[0.0, 1320.0], [0.05, 1568.0], [0.1, 1976.0], [0.15, 2349.0]]:
		for partial: Array in [[1.0, 0.4, 0.22], [2.76, 0.12, 0.1]]:
			s.tone(b, Synth.samples(float(shard[0])), 0.01, float(shard[1]) * float(partial[0]),
					_voice(Synth.SINE, 0.002, float(partial[2]), 0.12), float(partial[1]))
	s.noise(b, 0, 0.1, 2600.0, 1700.0, 1.0, _env(0.02, 0.16, 0.08), 0.35)
	return _done("staff_ice", s, b, WORLD * 0.85, "the ice staff shoots", 3600.0, 0.08)


## A bolt: buzzing pitch that jumps about, over a dry crack.
func _staff_lightning() -> AudioFile:
	var s: Synth = Synth.new(705)
	var b: Synth.Bus = Synth.bus(0.52)
	s.noise(b, 0, 0.01, 2700.0, 1600.0, 0.7, _env(0.001, 0.06, 0.04), 0.9)
	s.line(b, 0, [Vector2(0, 760), Vector2(0.03, 300), Vector2(0.05, 620), Vector2(0.09, 240), Vector2(0.12, 480), Vector2(0.2, 170),
			Vector2(0.4, 110)], [Vector2(0, 0), Vector2(0.004, 1), Vector2(0.12, 0.8), Vector2(0.4, 0)], Synth.SAW, 0.5, 0.35)
	s.tone(b, 0, 0.03, 160.0, _voice(Synth.SINE, 0.002, 0.12, 0.06), 0.6, 55.0)
	return _done("staff_lightning", s, b, WORLD, "the lightning staff strikes", 2800.0, 0.08)


func _boomerang_catch() -> AudioFile:
	var s: Synth = Synth.new(706)
	var b: Synth.Bus = Synth.bus(0.16)
	_thump(s, b, 0.0, 310.0, 190.0, 0.04, 0.8, 1300.0, 0.5)
	s.tone(b, 0, 0.004, 720.0, _voice(Synth.TRIANGLE, 0.001, 0.025), 0.3, 560.0)
	return _done("boomerang_catch", s, b, SOFT, "the boomerang is caught", 2800.0, 0.03)


## Heavier and rounder than the swing of a sword.
func _throw() -> AudioFile:
	var s: Synth = Synth.new(761)
	var b: Synth.Bus = Synth.bus(0.36)
	s.noise(b, 0, 0.12, 380.0, 950.0, 0.9, _env(0.05, 0.14, 0.1), 0.9)
	s.tone(b, 0, 0.1, 120.0, _voice(Synth.SINE, 0.03, 0.12, 0.08), 0.35, 210.0)
	return _done("throw", s, b, SOFT, "a bomb is thrown", 2000.0, 0.05)


func _bomb_land() -> AudioFile:
	var s: Synth = Synth.new(762)
	var b: Synth.Bus = Synth.bus(0.4)
	_thump(s, b, 0.0, 190.0, 80.0, 0.07, 1.0, 700.0, 0.45)
	_thump(s, b, 0.15, 230.0, 110.0, 0.05, 0.45, 800.0, 0.3)
	return _done("bomb_land", s, b, SOFT, "a bomb lands and lies there", 1800.0, 0.05)


func _boomerang_turn() -> AudioFile:
	var s: Synth = Synth.new(763)
	var b: Synth.Bus = Synth.bus(0.3)
	s.noise(b, 0, 0.09, 1500.0, 700.0, 1.4, _env(0.04, 0.09, 0.05), 0.8)
	s.noise(b, Synth.samples(0.1), 0.07, 800.0, 1700.0, 1.4, _env(0.04, 0.08, 0.05), 0.7)
	return _done("boomerang_turn", s, b, STEP * 1.3, "the boomerang turns round", 2600.0, 0.05)


## A crystal slides into the staff and starts to hum.
func _staff_reload() -> AudioFile:
	var s: Synth = Synth.new(764)
	var b: Synth.Bus = Synth.bus(0.6)
	_clang(s, b, 0.0, 1150.0, 0.05, 0.4)
	s.tone(b, Synth.samples(0.06), 0.1, s.freq("E5"), _voice(Synth.TRIANGLE, 0.02, 0.2, 0.16), 0.45, s.freq("B5"))
	s.tone(b, Synth.samples(0.14), 0.05, s.freq("E6"), _voice(Synth.SINE, 0.01, 0.2, 0.12), 0.2)
	return _done("staff_reload", s, b, SOFT * 0.8, "a new mana crystal goes into the staff", 3000.0, 0.1)


func _giant_step() -> AudioFile:
	var s: Synth = Synth.new(765)
	var b: Synth.Bus = Synth.bus(0.5)
	_thump(s, b, 0.0, 105.0, 42.0, 0.13, 1.2, 420.0, 0.5)
	s.rumble(b, 0, 0.05, 700.0, 180.0, _env(0.005, 0.16, 0.12), 0.5)
	return _done("giant_step", s, b, SOFT * 1.1, "a giant puts a foot down", 1400.0, 0.08)


func _slam() -> AudioFile:
	var s: Synth = Synth.new(707)
	var b: Synth.Bus = Synth.bus(0.95)
	_thump(s, b, 0.0, 120.0, 38.0, 0.3, 1.4, 900.0, 0.8)
	s.rumble(b, 0, 0.2, 600.0, 180.0, _env(0.01, 0.4, 0.3), 0.9)
	_grains(s, b, 707, 18, 0.05, 0.6, 1100.0, 0.45, 0.02)
	return _done("slam", s, b, STRONG, "the war hammer hits the ground", 2200.0, 0.15)


func _crossbow() -> AudioFile:
	var s: Synth = Synth.new(708)
	var b: Synth.Bus = Synth.bus(0.32)
	_thump(s, b, 0.0, 330.0, 150.0, 0.045, 0.9, 1900.0, 0.6)
	s.tone(b, 0, 0.03, 262.0, _voice(Synth.PULSE25, 0.001, 0.1, 0.05), 0.35, 215.0)
	s.noise(b, Synth.samples(0.01), 0.04, 2500.0, 1300.0, 1.4, _env(0.01, 0.08, 0.06), 0.4)
	return _done("crossbow", s, b, WORLD * 0.9, "the crossbow shoots", 3200.0, 0.04)


func _grapple_shot() -> AudioFile:
	var s: Synth = Synth.new(709)
	var b: Synth.Bus = Synth.bus(0.36)
	s.noise(b, 0, 0.08, 1000.0, 2400.0, 1.5, _env(0.03, 0.12, 0.06), 0.6)
	for i: int in 6:
		_clang(s, b, 0.03 + 0.035 * float(i), 1250.0 + 90.0 * float(i % 3), 0.04, 0.14)
	return _done("grapple_shot", s, b, SOFT, "the grapple hook flies", 3600.0, 0.04)


func _grapple_pull() -> AudioFile:
	var s: Synth = Synth.new(710)
	var b: Synth.Bus = Synth.bus(0.5)
	_clang(s, b, 0.0, 690.0, 0.14, 0.45)
	_thump(s, b, 0.0, 220.0, 120.0, 0.05, 0.6, 1500.0, 0.4)
	s.line(b, Synth.samples(0.06), [Vector2(0, 180), Vector2(0.34, 420)], [Vector2(0, 0), Vector2(0.05, 0.5), Vector2(0.25, 0.4), Vector2(0.36, 0)],
			Synth.SAW, 0.22, 0.3)
	s.noise(b, Synth.samples(0.06), 0.24, 700.0, 1700.0, 1.1, _env(0.1, 0.2, 0.08), 0.4)
	return _done("grapple_pull", s, b, WORLD * 0.9, "the grapple hook pulls", 2800.0, 0.05)


func _no_charge() -> AudioFile:
	var s: Synth = Synth.new(711)
	var b: Synth.Bus = Synth.bus(0.28)
	s.tone(b, 0, 0.004, 520.0, _voice(Synth.TRIANGLE, 0.001, 0.03), 0.6, 380.0)
	s.noise(b, Synth.samples(0.05), 0.06, 1500.0, 600.0, 1.0, _env(0.008, 0.1, 0.05), 0.35)
	s.tone(b, Synth.samples(0.05), 0.05, 300.0, _voice(Synth.TRIANGLE, 0.004, 0.12, 0.05), 0.35, 150.0)
	return _done("no_charge", s, b, UI * 1.2, "a staff without a charge", 2400.0, 0.04)


func _star_shot() -> AudioFile:
	var s: Synth = Synth.new(712)
	var b: Synth.Bus = Synth.bus(0.42)
	s.tone(b, 0, 0.1, 1480.0, _voice(Synth.SINE, 0.003, 0.2, 0.08), 0.4, 740.0)
	_notes(s, b, [[0.03, 0.04, "E6"], [0.08, 0.04, "B5"], [0.13, 0.08, "F#6"]], _voice(Synth.SINE, 0.003, 0.18, 0.08), 0.25)
	return _done("star_shot", s, b, SOFT, "the star sword sends a star", 3800.0, 0.06)


## Comes down for a second; AudioDirector starts it so that it ends when the rock lands.
func _meteor_fall() -> AudioFile:
	var s: Synth = Synth.new(713)
	var b: Synth.Bus = Synth.bus(1.0)
	s.line(b, 0, [Vector2(0, 980), Vector2(0.98, 190)], [Vector2(0, 0), Vector2(0.3, 0.3), Vector2(0.92, 1), Vector2(0.98, 0)], Synth.TRIANGLE, 0.35, 0.1)
	s.noise(b, 0, 0.9, 1900.0, 420.0, 1.0, _env(0.8, 0.3, 0.06), 0.8)
	return _done("meteor_fall", s, b, WORLD * 0.9, "a meteor or fireball comes down", 2400.0, 0.03)


func _meteor_hit() -> AudioFile:
	var s: Synth = Synth.new(714)
	var b: Synth.Bus = Synth.bus(1.45)
	_thump(s, b, 0.0, 110.0, 30.0, 0.45, 1.5, 1000.0, 0.8)
	s.rumble(b, 0, 0.35, 900.0, 130.0, _env(0.005, 0.7, 0.6), 1.2)
	_grains(s, b, 714, 24, 0.08, 1.0, 1200.0, 0.4, 0.024)
	s.tone(b, Synth.samples(0.02), 0.05, 990.0, _voice(Synth.SINE, 0.004, 0.6, 0.3), 0.1, 960.0)
	return _done("meteor_hit", s, b, STRONG * 1.1, "a meteor hits the ground", 2000.0, 0.25)


func _shadow_step() -> AudioFile:
	var s: Synth = Synth.new(715)
	var b: Synth.Bus = Synth.bus(0.56)
	s.noise(b, 0, 0.12, 2000.0, 420.0, 1.6, _env(0.02, 0.14, 0.04), 0.7)
	s.tone(b, 0, 0.12, 330.0, _voice(Synth.TRIANGLE, 0.01, 0.16, 0.04), 0.35, 82.0)
	s.noise(b, Synth.samples(0.2), 0.12, 420.0, 1700.0, 1.6, _env(0.1, 0.06, 0.05), 0.7)
	s.tone(b, Synth.samples(0.33), 0.02, 200.0, _voice(Synth.SINE, 0.002, 0.1, 0.05), 0.5, 90.0)
	return _done("shadow_step", s, b, WORLD * 0.9, "shadow step", 2300.0, 0.06)


# --- Potions and status effects ---

func _drink() -> AudioFile:
	var s: Synth = Synth.new(721)
	var b: Synth.Bus = Synth.bus(0.56)
	s.tone(b, 0, 0.01, 480.0, _voice(Synth.SINE, 0.002, 0.04), 0.5, 900.0)
	for i: int in 3:
		var at: int = Synth.samples(0.1 + 0.14 * float(i))
		s.tone(b, at, 0.04, 210.0 + 25.0 * float(i), _voice(Synth.SINE, 0.008, 0.07, 0.03), 0.8, 380.0 + 40.0 * float(i))
		s.noise(b, at, 0.02, 900.0, 600.0, 1.0, _env(0.006, 0.04, 0.03), 0.25)
	return _done("drink", s, b, SOFT, "drinking a potion or milk", 2200.0, 0.04)


func _potion_start() -> AudioFile:
	var s: Synth = Synth.new(722)
	var b: Synth.Bus = Synth.bus(0.85)
	_notes(s, b, [[0.0, 0.06, "D5"], [0.07, 0.06, "F#5"], [0.14, 0.06, "A5"], [0.21, 0.06, "C#6"], [0.28, 0.2, "E6"]],
			_voice(Synth.TRIANGLE, 0.004, 0.3, 0.14), 0.4)
	s.noise(b, 0, 0.3, 900.0, 2600.0, 1.6, _env(0.2, 0.2, 0.12), 0.25)
	Synth.echo(b, 0.11, 0.3, 0.22)
	return _done("potion_start", s, b, SOFT * 0.95, "a potion or good food starts to work", 3600.0, 0.1)


func _potion_end() -> AudioFile:
	var s: Synth = Synth.new(723)
	var b: Synth.Bus = Synth.bus(0.75)
	_notes(s, b, [[0.0, 0.08, "C#6"], [0.1, 0.08, "A5"], [0.2, 0.08, "F#5"], [0.3, 0.18, "D5"]], _voice(Synth.TRIANGLE, 0.006, 0.26, 0.14), 0.4)
	return _done("potion_end", s, b, SOFT * 0.8, "a potion stops working", 2600.0, 0.1)


func _catch_fire() -> AudioFile:
	var s: Synth = Synth.new(724)
	var b: Synth.Bus = Synth.bus(0.55)
	s.noise(b, 0, 0.12, 600.0, 1300.0, 0.7, _env(0.05, 0.2, 0.14), 0.8)
	_grains(s, b, 724, 10, 0.06, 0.45, 1600.0, 0.5, 0.012)
	return _done("catch_fire", s, b, SOFT * 0.8, "somebody starts to burn", 2600.0, 0.08)


func _freeze() -> AudioFile:
	var s: Synth = Synth.new(725)
	var b: Synth.Bus = Synth.bus(0.58)
	_grains(s, b, 725, 16, 0.0, 0.25, 2400.0, 0.5, 0.01)
	for tone: Array in [[0.05, 1760.0, 0.3], [0.12, 2217.0, 0.2], [0.2, 1480.0, 0.25]]:
		s.tone(b, Synth.samples(float(tone[0])), 0.02, float(tone[1]), _voice(Synth.SINE, 0.003, 0.25, 0.12), float(tone[2]))
	s.tone(b, 0, 0.04, 260.0, _voice(Synth.TRIANGLE, 0.003, 0.1), 0.35, 180.0)
	return _done("freeze", s, b, SOFT * 0.8, "somebody freezes", 3400.0, 0.08)


func _poisoned() -> AudioFile:
	var s: Synth = Synth.new(726)
	var b: Synth.Bus = Synth.bus(0.58)
	for i: int in 5:
		var hz: float = 250.0 - 24.0 * float(i)
		s.tone(b, Synth.samples(0.075 * float(i)), 0.04, hz, _voice(Synth.SINE, 0.006, 0.09, 0.03), 0.7, hz * (1.7 if i % 2 == 0 else 1.35))
	s.tone(b, 0, 0.3, 185.0, Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.03, 0.4, 0.4, 0.15), 30.0, 60.0, 1.0), 0.14, 139.0)
	return _done("poisoned", s, b, SOFT * 0.8, "somebody is poisoned", 1900.0, 0.08)


func _stunned() -> AudioFile:
	var s: Synth = Synth.new(727)
	var b: Synth.Bus = Synth.bus(0.6)
	_thump(s, b, 0.0, 240.0, 130.0, 0.05, 0.6, 1100.0, 0.3)
	for i: int in 4:
		s.tone(b, Synth.samples(0.05 + 0.11 * float(i)), 0.05, 1180.0 if i % 2 == 0 else 990.0, _voice(Synth.SINE, 0.006, 0.12, 0.05),
				0.4 - 0.07 * float(i), 1080.0)
	return _done("stunned", s, b, SOFT * 0.8, "somebody is stunned", 2800.0, 0.08)


# --- Enemies of the wastes ---

func _fire_hop() -> AudioFile:
	var s: Synth = Synth.new(731)
	var b: Synth.Bus = Synth.bus(0.34)
	s.tone(b, 0, 0.05, 190.0, _voice(Synth.SINE, 0.005, 0.1, 0.04), 0.8, 330.0)
	s.noise(b, Synth.samples(0.03), 0.06, 1300.0, 700.0, 0.8, _env(0.02, 0.12, 0.08), 0.6)
	return _done("fire_hop", s, b, SOFT * 0.9, "a fire slime jumps at somebody", 2300.0, 0.05)


func _imp_throw() -> AudioFile:
	var s: Synth = Synth.new(732)
	var b: Synth.Bus = Synth.bus(0.44)
	s.line(b, 0, [Vector2(0, 420), Vector2(0.05, 640), Vector2(0.1, 520), Vector2(0.16, 690)], [Vector2(0, 0), Vector2(0.02, 0.9), Vector2(0.17, 0)],
			Synth.PULSE25, 0.3, 0.1)
	s.noise(b, Synth.samples(0.12), 0.08, 700.0, 1500.0, 0.8, _env(0.03, 0.15, 0.1), 0.8)
	return _done("imp_throw", s, b, SOFT, "an ember imp throws fire", 2500.0, 0.05)


func _imp_blink() -> AudioFile:
	var s: Synth = Synth.new(733)
	var b: Synth.Bus = Synth.bus(0.32)
	s.tone(b, 0, 0.04, 300.0, _voice(Synth.TRIANGLE, 0.003, 0.08), 0.5, 1100.0)
	s.noise(b, Synth.samples(0.04), 0.03, 1700.0, 700.0, 0.9, _env(0.004, 0.09, 0.06), 0.6)
	return _done("imp_blink", s, b, SOFT * 0.8, "an ember imp jumps through smoke", 2600.0, 0.05)


func _scorpion_sting() -> AudioFile:
	var s: Synth = Synth.new(734)
	var b: Synth.Bus = Synth.bus(0.34)
	for i: int in 3:
		s.tone(b, Synth.samples(0.028 * float(i)), 0.003, 900.0 + 120.0 * float(i), _voice(Synth.TRIANGLE, 0.001, 0.016, 0.01), 0.4, 700.0)
	s.noise(b, Synth.samples(0.1), 0.03, 1100.0, 2300.0, 1.8, _env(0.015, 0.05, 0.03), 0.7)
	_thump(s, b, 0.15, 280.0, 140.0, 0.045, 0.7, 1200.0, 0.4)
	return _done("scorpion_sting", s, b, SOFT, "a scorpion stings", 3000.0, 0.04)


func _golem_smash() -> AudioFile:
	var s: Synth = Synth.new(735)
	var b: Synth.Bus = Synth.bus(0.7)
	s.rumble(b, 0, 0.05, 500.0, 300.0, _env(0.03, 0.08, 0.04), 0.5)
	_thump(s, b, 0.05, 125.0, 44.0, 0.2, 1.2, 1000.0, 0.7)
	_grains(s, b, 735, 12, 0.08, 0.45, 1000.0, 0.45, 0.02)
	return _done("golem_smash", s, b, WORLD * 1.1, "a lava golem smashes", 2100.0, 0.1)


func _golem_quake() -> AudioFile:
	var s: Synth = Synth.new(736)
	var b: Synth.Bus = Synth.bus(1.1)
	s.rumble(b, 0, 0.7, 260.0, 190.0, Synth.Env.new(0.04, 0.8, 0.7, 0.3), 1.2)
	Synth.tremble(b, 14.0, 0.6)
	_thump(s, b, 0.0, 105.0, 36.0, 0.3, 1.2, 800.0, 0.5)
	_grains(s, b, 736, 20, 0.1, 0.9, 900.0, 0.4, 0.022)
	return _done("golem_quake", s, b, STRONG, "a lava golem shakes the ground", 1900.0, 0.18)


func _wraith_touch() -> AudioFile:
	var s: Synth = Synth.new(737)
	var b: Synth.Bus = _creature(s, 0.72, [[0.0, [Vector2(0, 240), Vector2(0.25, 330), Vector2(0.68, 170)],
			[Vector2(0, 0), Vector2(0.18, 1), Vector2(0.4, 0.7), Vector2(0.7, 0)]]], [[520, 780, 3.0, 1.0], [1300, 1000, 4.0, 0.4]], 0.45, [6.0, 0.4], Synth.TRIANGLE)
	Synth.reverb(b, 0.9, 0.35)
	return _done("wraith_touch", s, b, SOFT, "an ash wraith reaches out", 2000.0, 0.1)


# --- The dragon ---

## Deeper and longer than the other bosses' roar: rises, holds, falls apart into a growl.
func _dragon_roar() -> AudioFile:
	var s: Synth = Synth.new(741)
	var b: Synth.Bus = _creature(s, 2.4, [
			[0.0, [Vector2(0, 62), Vector2(0.5, 118), Vector2(1.1, 104), Vector2(2.1, 44)], [Vector2(0, 0), Vector2(0.35, 0.8), Vector2(0.7, 1), Vector2(1.3, 0.8), Vector2(2.2, 0)]],
			[0.05, [Vector2(0, 66), Vector2(0.5, 124), Vector2(1.1, 107), Vector2(2.1, 47)], [Vector2(0, 0), Vector2(0.4, 0.7), Vector2(0.8, 0.9), Vector2(1.3, 0.7), Vector2(2.15, 0)]],
			], [[340, 420, 1.6, 1.0], [760, 620, 2.0, 0.8], [1500, 1000, 2.2, 0.35]], 0.35, [26.0, 0.55])
	s.rumble(b, 0, 1.4, 300.0, 140.0, Synth.Env.new(0.4, 1.2, 0.6, 0.6), 0.35)
	Synth.reverb(b, 1.6, 0.35)
	return _done("dragon_roar", s, b, STRONG * 1.2, "the dragon roars", 1900.0, 0.3)


func _dragon_growl() -> AudioFile:
	var s: Synth = Synth.new(742)
	var b: Synth.Bus = _creature(s, 0.75, [[0.0, [Vector2(0, 70), Vector2(0.3, 88), Vector2(0.7, 64)],
			[Vector2(0, 0), Vector2(0.12, 0.9), Vector2(0.45, 1), Vector2(0.73, 0)]]], [[380, 520, 1.8, 1.0], [950, 850, 2.5, 0.45]], 0.3, [23.0, 0.7])
	return _done("dragon_growl", s, b, WORLD, "the dragon prepares an attack", 1700.0, 0.08)


func _dragon_claw() -> AudioFile:
	var s: Synth = Synth.new(743)
	var b: Synth.Bus = Synth.bus(0.5)
	for cut: Array in [[0.0, 1.0], [0.05, 0.8], [0.1, 0.6]]:
		s.noise(b, Synth.samples(float(cut[0])), 0.06, 600.0, 1900.0, 1.5, _env(0.035, 0.08, 0.05), 0.8 * float(cut[1]))
	_thump(s, b, 0.1, 150.0, 60.0, 0.12, 0.8, 900.0, 0.4)
	return _done("dragon_claw", s, b, WORLD * 1.1, "the dragon's claws", 2500.0, 0.06)


func _dragon_tail() -> AudioFile:
	var s: Synth = Synth.new(744)
	var b: Synth.Bus = Synth.bus(0.66)
	s.noise(b, 0, 0.24, 280.0, 1000.0, 1.3, _env(0.16, 0.14, 0.08), 1.0)
	_thump(s, b, 0.27, 125.0, 46.0, 0.17, 1.0, 900.0, 0.6)
	return _done("dragon_tail", s, b, WORLD * 1.1, "the dragon's tail sweeps round", 2000.0, 0.08)


func _dragon_breath() -> AudioFile:
	var s: Synth = Synth.new(745)
	var b: Synth.Bus = Synth.bus(1.4)
	s.rumble(b, 0, 0.8, 1100.0, 700.0, Synth.Env.new(0.08, 1.2, 0.75, 0.45), 1.0)
	s.noise(b, 0, 0.75, 1500.0, 900.0, 0.6, Synth.Env.new(0.1, 1.0, 0.7, 0.45), 0.45)
	Synth.tremble(b, 17.0, 0.35)
	_grains(s, b, 745, 22, 0.1, 1.2, 1500.0, 0.45, 0.016)
	return _done("dragon_breath", s, b, STRONG, "the dragon breathes fire", 2200.0, 0.25)


func _wing(s: Synth, b: Synth.Bus, at: float, amp: float) -> void:
	s.rumble(b, Synth.samples(at), 0.1, 260.0, 620.0, _env(0.09, 0.1, 0.1), 1.0 * amp)
	s.noise(b, Synth.samples(at + 0.08), 0.06, 900.0, 420.0, 0.8, _env(0.03, 0.1, 0.1), 0.45 * amp)
	s.tone(b, Synth.samples(at + 0.08), 0.03, 95.0, _voice(Synth.SINE, 0.01, 0.12, 0.06), 0.7 * amp, 58.0)


func _dragon_wing() -> AudioFile:
	var s: Synth = Synth.new(746)
	var b: Synth.Bus = Synth.bus(0.42)
	_wing(s, b, 0.0, 1.0)
	return _done("dragon_wing", s, b, WORLD * 0.9, "one beat of the dragon's wings", 1700.0, 0.08)


func _dragon_takeoff() -> AudioFile:
	var s: Synth = Synth.new(747)
	var b: Synth.Bus = Synth.bus(1.4)
	for beat: Array in [[0.0, 0.7], [0.36, 0.9], [0.68, 1.0], [0.96, 0.8]]:
		_wing(s, b, float(beat[0]), float(beat[1]))
	s.noise(b, 0, 0.9, 500.0, 1300.0, 0.7, _env(0.7, 0.4, 0.3), 0.35)
	return _done("dragon_takeoff", s, b, STRONG, "the dragon takes off", 1900.0, 0.2)


func _dragon_land() -> AudioFile:
	var s: Synth = Synth.new(748)
	var b: Synth.Bus = Synth.bus(1.45)
	_thump(s, b, 0.0, 100.0, 28.0, 0.5, 1.6, 700.0, 0.7)
	s.rumble(b, 0, 0.4, 500.0, 120.0, _env(0.008, 0.8, 0.6), 1.2)
	s.noise(b, Synth.samples(0.04), 0.4, 400.0, 1200.0, 0.7, _env(0.2, 0.4, 0.3), 0.35)
	_grains(s, b, 748, 24, 0.05, 1.0, 950.0, 0.4, 0.024)
	return _done("dragon_land", s, b, STRONG * 1.15, "the dragon lands with a shock wave", 1800.0, 0.25)


func _dragon_death() -> AudioFile:
	var s: Synth = Synth.new(749)
	var b: Synth.Bus = _creature(s, 3.2, [
			[0.0, [Vector2(0, 110), Vector2(0.3, 150), Vector2(0.9, 96), Vector2(1.3, 116), Vector2(2.6, 36)],
				[Vector2(0, 0), Vector2(0.1, 1), Vector2(0.9, 0.7), Vector2(1.3, 0.8), Vector2(2.6, 0)]],
			[0.0, [Vector2(0, 114), Vector2(0.3, 157), Vector2(0.9, 99), Vector2(1.3, 121), Vector2(2.6, 38)],
				[Vector2(0, 0), Vector2(0.1, 0.8), Vector2(0.9, 0.6), Vector2(1.3, 0.6), Vector2(2.5, 0)]],
			], [[620, 260, 1.8, 1.0], [1250, 520, 2.2, 0.6]], 0.3, [21.0, 0.5])
	_thump(s, b, 2.1, 95.0, 28.0, 0.5, 1.6, 600.0, 0.5)
	_grains(s, b, 749, 22, 2.12, 3.0, 900.0, 0.4, 0.024)
	Synth.reverb(b, 1.8, 0.4)
	return _done("dragon_death", s, b, STRONG * 1.15, "the dragon is defeated", 1700.0, 0.5)


# --- Loops that follow a thing ---

## Four turns of the wood a second.
func _boomerang() -> AudioFile:
	var s: Synth = Synth.new(751)
	var b: Synth.Bus = Synth.bus(1.5, true)
	for i: int in 12:
		s.noise(b, Synth.samples(0.125 * float(i)), 0.03, 620.0 + 60.0 * float(i % 3), 1250.0, 1.6, _env(0.035, 0.06, 0.04), 0.7 - 0.12 * float(i % 2))
	s.hiss(b, 700.0, 0.8, 0.05)
	return _done_loop("boomerang", s, b, SOFT * 0.7, "a boomerang in the air (loop)", 2400.0)


func _bomb_fuse() -> AudioFile:
	var s: Synth = Synth.new(752)
	var b: Synth.Bus = Synth.bus(1.5, true)
	s.hiss(b, 2300.0, 1.0, 0.3, false, [[4, 0.25, 0.1], [7, 0.2, 0.6]])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7520
	for i: int in 30:
		s.noise(b, rng.randi_range(0, b.data.size() - 1), 0.002, rng.randf_range(1500.0, 2700.0), 1500.0, 1.5, _env(0.001, 0.01, 0.01),
				rng.randf_range(0.3, 1.0))
	return _done_loop("bomb_fuse", s, b, SOFT * 0.6, "the fuse of a bomb (loop)", 2500.0)


func _whirlwind() -> AudioFile:
	var s: Synth = Synth.new(753)
	var b: Synth.Bus = Synth.bus(1.5, true)
	s.hiss(b, 900.0, 1.2, 0.8, false, [[5, 0.6, 0.0]], [[5, 0.45, 0.2]])
	s.hiss(b, 300.0, 0.7, 0.5, true, [[5, 0.4, 0.1]])
	return _done_loop("whirlwind", s, b, SOFT, "a whirling player (loop)", 2300.0)
