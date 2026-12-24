extends "res://tools/audio/effect_module.gd"
## Sound effects of version 2.0, part 4 (SPEC 11.1, 11.2, 11.7, 11.8): storms, blood moon,
## elites and streaks, fires, the heat, people, friends and the messages on the screen.


func _init() -> void:
	jobs = [_thunder_near, _thunder_far, _strike_warning, _star_shower, _blood_moon_coming, _horn, _blood_moon_survived,
			_smoke, _fire_out, _fire_lit, _elite_near, _golden_away, _vampire_heal, _streak, _streak_end, _heat_warning,
			_bubble, _knock, _gift_liked, _gift_okay, _gift_disliked, _heart_gained, _job_taken, _job_ready, _job_done,
			_ping, _hint, _update_offered, _friend_joined, _friend_left]


# --- Weather and nights ---

func _thunder_near() -> AudioFile:
	var s: Synth = Synth.new(801)
	var b: Synth.Bus = Synth.bus(2.6)
	# The crack, torn into a few pieces, then the roll.
	for crack: Array in [[0.0, 1.0], [0.05, 0.7], [0.11, 0.85], [0.2, 0.45]]:
		s.noise(b, Synth.samples(float(crack[0])), 0.01, 2100.0, 700.0, 0.6, _env(0.001, 0.07, 0.06), 0.9 * float(crack[1]))
	s.rumble(b, 0, 0.7, 700.0, 150.0, _env(0.01, 1.2, 0.8), 1.1)
	for roll: Array in [[0.45, 210.0, 0.8], [0.95, 170.0, 0.7], [1.45, 140.0, 0.5]]:
		s.rumble(b, Synth.samples(float(roll[0])), 0.35, float(roll[1]), 90.0, _env(0.14, 0.4, 0.5), float(roll[2]) * 2.0)
	return _done("thunder_near", s, b, STRONG * 1.15, "thunder close by", 2400.0, 0.5)


func _thunder_far() -> AudioFile:
	var s: Synth = Synth.new(802)
	var b: Synth.Bus = Synth.bus(3.4)
	for roll: Array in [[0.0, 240.0, 0.7], [0.55, 200.0, 1.0], [1.25, 170.0, 0.8], [1.9, 140.0, 0.5]]:
		s.rumble(b, Synth.samples(float(roll[0])), 0.5, float(roll[1]), 90.0, _env(0.25, 0.6, 0.7), float(roll[2]) * 2.0)
	return _done("thunder_far", s, b, WORLD * 1.1, "thunder far away", 900.0, 0.7)


## A circle on the ground: something lands there in a second. Three quick rising pulses.
func _strike_warning() -> AudioFile:
	var s: Synth = Synth.new(803)
	var b: Synth.Bus = Synth.bus(0.6)
	for i: int in 3:
		var hz: float = [392.0, 466.2, 554.4][i]
		s.tone(b, Synth.samples(0.13 * float(i)), 0.06, hz, _voice(Synth.PULSE25, 0.006, 0.14, 0.05), 0.4)
		s.tone(b, Synth.samples(0.13 * float(i)), 0.06, hz * 2.0, _voice(Synth.TRIANGLE, 0.006, 0.12, 0.05), 0.2)
	return _done("strike_warning", s, b, WORLD * 1.1, "something will land in the marked circle", 2600.0, 0.06)


func _star_shower() -> AudioFile:
	var s: Synth = Synth.new(804)
	var b: Synth.Bus = Synth.bus(2.2)
	var bell: Synth.Voice = _voice(Synth.SINE, 0.006, 0.6, 0.3)
	_notes(s, b, [[0.0, 0.1, "B5"], [0.16, 0.1, "F#5"], [0.32, 0.1, "C#6"], [0.52, 0.1, "E5"], [0.74, 0.1, "A5"], [1.0, 0.3, "B4"]], bell, 0.4)
	_notes(s, b, [[0.0, 0.8, "E3"], [0.0, 0.8, "B3"]], Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.3, 0.8, 0.6, 0.6)), 0.25)
	s.noise(b, 0, 0.9, 2200.0, 700.0, 1.6, _env(0.4, 0.7, 0.4), 0.14)
	Synth.echo(b, 0.24, 0.4, 0.35)
	return _done("star_shower", s, b, JINGLE * 0.8, "meteors will fall tonight", 3600.0, 0.3)


## Dusk of the blood moon: a low bell, twice, with a second against it.
func _blood_moon_coming() -> AudioFile:
	var s: Synth = Synth.new(805)
	var b: Synth.Bus = Synth.bus(3.4)
	for toll: Array in [[0.0, 1.0], [1.2, 0.85]]:
		for partial: Array in [[1.0, 0.6, 1.5], [2.0, 0.4, 1.1], [2.4, 0.3, 0.9], [3.0, 0.2, 0.7], [4.5, 0.1, 0.4]]:
			s.tone(b, Synth.samples(float(toll[0])), 0.05, 123.5 * float(partial[0]), _voice(Synth.SINE, 0.004, float(partial[2]) * 1.4, 0.4),
					float(partial[1]) * float(toll[1]))
		s.noise(b, Synth.samples(float(toll[0])), 0.01, 900.0, 600.0, 1.0, _env(0.002, 0.05, 0.04), 0.3)
	_notes(s, b, [[1.2, 0.9, "B2"], [1.2, 0.9, "C3"]], Synth.Voice.new(Synth.SAW, Synth.Env.new(0.4, 1.0, 0.7, 0.6), 8.0), 0.14)
	Synth.reverb(b, 2.2, 0.35)
	return _done("blood_moon_coming", s, b, JINGLE, "a blood moon rises tonight", 1800.0, 0.5)


## The signature sound of the night: a long low horn that swells, opens and sinks a little.
func _horn() -> AudioFile:
	var s: Synth = Synth.new(806)
	var seconds: float = 3.0
	var raw: Synth.Bus = Synth.bus(seconds)
	var swell: Array = [Vector2(0, 0), Vector2(0.22, 0.55), Vector2(1.1, 1.0), Vector2(1.9, 0.85), Vector2(2.6, 0)]
	for part: Array in [[87.3, 1.0], [87.9, 0.8], [130.8, 0.55], [174.6, 0.4]]:
		var hz: float = float(part[0])
		s.line(raw, 0, [Vector2(0, hz * 0.9), Vector2(0.24, hz), Vector2(1.9, hz), Vector2(2.6, hz * 0.94)], swell, Synth.SAW, float(part[1]), 0.03)
	# The bell of the horn opens with the breath.
	var b: Synth.Bus = Synth.bus(seconds)
	Synth.mix(b, raw, 0.1)
	Synth.mix(b, Synth.band(raw, 260.0, 380.0, 1.2), 1.0)
	Synth.mix(b, Synth.band(raw, 520.0, 700.0, 1.8), 0.7)
	Synth.mix(b, Synth.band(raw, 1100.0, 1000.0, 2.5), 0.25)
	Synth.reverb(b, 2.0, 0.4)
	return _done("horn", s, b, STRONG * 1.25, "the horn of a blood moon wave", 1900.0, 0.4)


func _blood_moon_survived() -> AudioFile:
	var s: Synth = Synth.new(807)
	var b: Synth.Bus = Synth.bus(2.6)
	var warm: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.02, 0.6, 0.55, 0.3), 5.0, 8.0, 1.0)
	_notes(s, b, [[0.0, 0.22, "F#4"], [0.24, 0.22, "B4"], [0.48, 0.22, "D#5"], [0.72, 0.34, "F#5"], [1.1, 0.16, "E5"], [1.28, 0.8, "D#5"]], warm, 0.5)
	_notes(s, b, [[0.0, 0.7, "B3"], [0.72, 0.5, "E4"], [1.28, 0.8, "F#4"], [1.28, 0.8, "B3"]], warm, 0.32)
	_notes(s, b, [[0.0, 0.7, "B2"], [0.72, 0.5, "E3"], [1.28, 0.8, "B2"]], warm, 0.4)
	Synth.echo(b, 0.24, 0.3, 0.22)
	return _done("blood_moon_survived", s, b, JINGLE, "the player lived through a blood moon", 3000.0, 0.3)


# --- Things that happen ---

func _smoke() -> AudioFile:
	var s: Synth = Synth.new(811)
	var b: Synth.Bus = Synth.bus(0.5)
	s.noise(b, 0, 0.08, 1300.0, 480.0, 0.6, _env(0.02, 0.2, 0.16), 0.9)
	s.tone(b, 0, 0.05, 240.0, _voice(Synth.SINE, 0.006, 0.12, 0.05), 0.4, 110.0)
	return _done("smoke", s, b, SOFT * 0.8, "an enemy goes up in smoke", 2000.0, 0.1)


func _fire_out() -> AudioFile:
	var s: Synth = Synth.new(812)
	var b: Synth.Bus = Synth.bus(0.95)
	s.noise(b, 0, 0.35, 2100.0, 1000.0, 0.7, _env(0.008, 0.5, 0.35), 0.7)
	_grains(s, b, 812, 8, 0.0, 0.4, 1300.0, 0.4, 0.012)
	return _done("fire_out", s, b, SOFT, "rain puts out a campfire", 2600.0, 0.2)


func _fire_lit() -> AudioFile:
	var s: Synth = Synth.new(813)
	var b: Synth.Bus = Synth.bus(0.8)
	for strike: float in [0.0, 0.12]:
		s.noise(b, Synth.samples(strike), 0.02, 2300.0, 2700.0, 1.4, _env(0.006, 0.03, 0.02), 0.5)
	s.rumble(b, Synth.samples(0.2), 0.16, 420.0, 1000.0, _env(0.1, 0.3, 0.22), 1.0)
	_grains(s, b, 813, 12, 0.25, 0.7, 1500.0, 0.5, 0.014)
	return _done("fire_lit", s, b, SOFT, "a campfire is lit", 2900.0, 0.12)


func _elite_near() -> AudioFile:
	var s: Synth = Synth.new(814)
	var b: Synth.Bus = Synth.bus(1.2)
	_notes(s, b, [[0.0, 0.6, "D3"], [0.0, 0.6, "G#3"], [0.12, 0.5, "D#4"]],
			Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.06, 0.6, 0.5, 0.3), 14.0, 20.0, 1.0), 0.3)
	_thump(s, b, 0.0, 110.0, 52.0, 0.16, 0.8, 600.0, 0.2)
	_thump(s, b, 0.26, 105.0, 50.0, 0.14, 0.6, 600.0, 0.15)
	return _done("elite_near", s, b, WORLD * 0.9, "a special enemy is near", 1500.0, 0.2)


func _golden_away() -> AudioFile:
	var s: Synth = Synth.new(815)
	var b: Synth.Bus = Synth.bus(0.85)
	for i: int in 6:
		_clang(s, b, 0.05 * float(i), 1650.0 - 110.0 * float(i), 0.1, 0.25 - 0.03 * float(i))
	_notes(s, b, [[0.3, 0.08, "E5"], [0.4, 0.08, "C5"], [0.5, 0.14, "A4"]], _voice(Synth.TRIANGLE, 0.005, 0.2, 0.1), 0.45)
	return _done("golden_away", s, b, SOFT, "the golden enemy got away", 3400.0, 0.1)


func _vampire_heal() -> AudioFile:
	var s: Synth = Synth.new(816)
	var b: Synth.Bus = Synth.bus(0.55)
	s.line(b, 0, [Vector2(0, 150), Vector2(0.4, 300)], [Vector2(0, 0), Vector2(0.2, 1), Vector2(0.45, 0)], Synth.TRIANGLE, 0.6, 0.15)
	s.line(b, 0, [Vector2(0, 159), Vector2(0.4, 318)], [Vector2(0, 0), Vector2(0.2, 0.7), Vector2(0.45, 0)], Synth.TRIANGLE, 0.6, 0.15)
	return _done("vampire_heal", s, b, SOFT * 0.8, "an enemy heals itself", 1700.0, 0.08)


## One step of the kill streak; the game plays it higher with every step.
func _streak() -> AudioFile:
	var s: Synth = Synth.new(817)
	var b: Synth.Bus = Synth.bus(0.42)
	_notes(s, b, [[0.0, 0.04, "G4"], [0.055, 0.12, "D5"]], _voice(Synth.SQUARE, 0.003, 0.2, 0.09), 0.36)
	_notes(s, b, [[0.055, 0.12, "G5"]], _voice(Synth.TRIANGLE, 0.003, 0.24, 0.1), 0.3)
	_thump(s, b, 0.0, 180.0, 90.0, 0.05, 0.5, 900.0, 0.2)
	return _done("streak", s, b, SOFT, "the kill streak goes up", 3000.0, 0.05)


func _streak_end() -> AudioFile:
	var s: Synth = Synth.new(818)
	var b: Synth.Bus = Synth.bus(0.5)
	_notes(s, b, [[0.0, 0.07, "D5"], [0.09, 0.07, "A#4"], [0.18, 0.14, "G4"]], _voice(Synth.TRIANGLE, 0.005, 0.2, 0.1), 0.5)
	return _done("streak_end", s, b, UI * 1.1, "the kill streak is over", 2400.0, 0.08)


func _heat_warning() -> AudioFile:
	var s: Synth = Synth.new(819)
	var b: Synth.Bus = Synth.bus(1.0)
	s.noise(b, 0, 0.5, 1500.0, 900.0, 0.8, Synth.Env.new(0.12, 0.6, 0.5, 0.3), 0.35)
	_notes(s, b, [[0.0, 0.18, "F4"], [0.24, 0.36, "E4"]], Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.02, 0.4, 0.5, 0.2), 9.0, 16.0, 1.0), 0.35)
	return _done("heat_warning", s, b, SOFT, "it is too hot here", 1900.0, 0.15)


# --- People, friends and messages ---

func _bubble() -> AudioFile:
	var s: Synth = Synth.new(821)
	var b: Synth.Bus = Synth.bus(0.12)
	s.tone(b, 0, 0.03, 360.0, _voice(Synth.SINE, 0.004, 0.05, 0.03), 0.7, 660.0)
	return _done("bubble", s, b, UI * 0.8, "a remark pops up over somebody", 2400.0, 0.03)


func _knock() -> AudioFile:
	var s: Synth = Synth.new(822)
	var b: Synth.Bus = Synth.bus(0.56)
	for at: float in [0.0, 0.15, 0.3]:
		_thump(s, b, at, 290.0, 170.0, 0.05, 0.9, 1100.0, 0.35)
	return _done("knock", s, b, SOFT, "knocking on a door", 2000.0, 0.05)


func _gift_liked() -> AudioFile:
	var s: Synth = Synth.new(823)
	var b: Synth.Bus = Synth.bus(1.1)
	_notes(s, b, [[0.0, 0.1, "G4"], [0.11, 0.1, "C5"], [0.22, 0.1, "E5"], [0.33, 0.12, "G5"], [0.47, 0.3, "E5"]],
			Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.006, 0.4, 0.35, 0.18), 5.0, 6.0, 1.0), 0.5)
	_notes(s, b, [[0.0, 0.4, "C4"], [0.47, 0.3, "C4"], [0.47, 0.3, "G4"]], _voice(Synth.TRIANGLE, 0.008, 0.5, 0.2), 0.32)
	Synth.echo(b, 0.13, 0.28, 0.2)
	return _done("gift_liked", s, b, JINGLE * 0.75, "the gift was just right", 3200.0, 0.12)


func _gift_okay() -> AudioFile:
	var s: Synth = Synth.new(824)
	var b: Synth.Bus = Synth.bus(0.5)
	_notes(s, b, [[0.0, 0.08, "C5"], [0.11, 0.18, "E5"]], _voice(Synth.TRIANGLE, 0.006, 0.26, 0.12), 0.5)
	return _done("gift_okay", s, b, SOFT * 0.85, "a gift was given", 3000.0, 0.08)


func _gift_disliked() -> AudioFile:
	var s: Synth = Synth.new(825)
	var b: Synth.Bus = Synth.bus(0.58)
	_notes(s, b, [[0.0, 0.1, "E4"], [0.14, 0.2, "D#4"]], Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.01, 0.3, 0.3, 0.12), 0.0, 14.0, 1.0), 0.45)
	return _done("gift_disliked", s, b, SOFT * 0.7, "the gift was not liked", 1700.0, 0.08)


func _heart_gained() -> AudioFile:
	var s: Synth = Synth.new(826)
	var b: Synth.Bus = Synth.bus(1.15)
	# Two soft beats of a heart, then the bell.
	_thump(s, b, 0.0, 120.0, 66.0, 0.08, 0.7, 500.0, 0.1)
	_thump(s, b, 0.14, 130.0, 70.0, 0.08, 0.6, 500.0, 0.1)
	_notes(s, b, [[0.3, 0.1, "A5"], [0.4, 0.1, "C#6"], [0.5, 0.3, "E6"]], _voice(Synth.TRIANGLE, 0.005, 0.4, 0.18), 0.4)
	_notes(s, b, [[0.3, 0.5, "A4"], [0.3, 0.5, "E4"]], _voice(Synth.TRIANGLE, 0.01, 0.6, 0.2), 0.3)
	return _done("heart_gained", s, b, JINGLE * 0.8, "a friendship grew by a heart", 3400.0, 0.14)


func _job_taken() -> AudioFile:
	var s: Synth = Synth.new(827)
	var b: Synth.Bus = Synth.bus(0.56)
	s.noise(b, 0, 0.05, 1700.0, 2300.0, 0.9, _env(0.02, 0.06, 0.04), 0.3)
	_notes(s, b, [[0.08, 0.08, "A4"], [0.2, 0.16, "D5"]], _voice(Synth.TRIANGLE, 0.006, 0.26, 0.12), 0.55)
	return _done("job_taken", s, b, SOFT, "a job was taken", 3000.0, 0.08)


func _job_ready() -> AudioFile:
	var s: Synth = Synth.new(828)
	var b: Synth.Bus = Synth.bus(0.55)
	_notes(s, b, [[0.0, 0.06, "D5"], [0.08, 0.06, "D5"], [0.18, 0.16, "A5"]], _voice(Synth.TRIANGLE, 0.005, 0.22, 0.12), 0.5)
	return _done("job_ready", s, b, SOFT, "a job can be handed in", 3200.0, 0.08)


func _job_done() -> AudioFile:
	var s: Synth = Synth.new(829)
	var b: Synth.Bus = Synth.bus(1.2)
	var lead: Synth.Voice = Synth.Voice.new(Synth.SQUARE, Synth.Env.new(0.004, 0.3, 0.4, 0.16), 6.0, 8.0, 1.0)
	_notes(s, b, [[0.0, 0.1, "A4"], [0.12, 0.1, "D5"], [0.24, 0.1, "E5"], [0.38, 0.36, "F#5"]], lead, 0.3)
	_notes(s, b, [[0.0, 0.34, "F#4"], [0.38, 0.36, "A4"], [0.38, 0.36, "D4"], [0.38, 0.36, "D3"]], _voice(Synth.TRIANGLE, 0.006, 0.5, 0.2), 0.4)
	for i: int in 3:
		_clang(s, b, 0.42 + 0.08 * float(i), 1600.0 + 140.0 * float(i), 0.1, 0.12)
	Synth.echo(b, 0.14, 0.25, 0.18)
	return _done("job_done", s, b, JINGLE * 0.85, "a job is finished and paid", 3400.0, 0.12)


func _ping() -> AudioFile:
	var s: Synth = Synth.new(831)
	var b: Synth.Bus = Synth.bus(0.7)
	for hit: Array in [[0.0, 1.0], [0.16, 0.7]]:
		s.tone(b, Synth.samples(float(hit[0])), 0.02, 880.0, _voice(Synth.SINE, 0.003, 0.35, 0.16), 0.6 * float(hit[1]))
		s.tone(b, Synth.samples(float(hit[0])), 0.02, 1320.0, _voice(Synth.SINE, 0.003, 0.24, 0.12), 0.25 * float(hit[1]))
	return _done("ping", s, b, WORLD * 0.9, "somebody marks a place for friends", 3400.0, 0.1)


func _hint() -> AudioFile:
	var s: Synth = Synth.new(832)
	var b: Synth.Bus = Synth.bus(0.5)
	_notes(s, b, [[0.0, 0.07, "F#5"], [0.1, 0.14, "B5"]], _voice(Synth.SINE, 0.008, 0.26, 0.14), 0.5)
	return _done("hint", s, b, UI, "a tip is shown", 3000.0, 0.1)


func _update_offered() -> AudioFile:
	var s: Synth = Synth.new(833)
	var b: Synth.Bus = Synth.bus(1.0)
	_notes(s, b, [[0.0, 0.1, "D5"], [0.13, 0.1, "F#5"], [0.26, 0.1, "A5"], [0.42, 0.24, "B5"]], _voice(Synth.TRIANGLE, 0.006, 0.36, 0.18), 0.45)
	_notes(s, b, [[0.0, 0.36, "D4"], [0.42, 0.24, "G4"]], _voice(Synth.TRIANGLE, 0.01, 0.5, 0.2), 0.3)
	return _done("update_offered", s, b, SOFT * 0.85, "a new version can be installed", 3200.0, 0.14)


func _friend_joined() -> AudioFile:
	var s: Synth = Synth.new(834)
	var b: Synth.Bus = Synth.bus(0.9)
	_notes(s, b, [[0.0, 0.1, "C5"], [0.13, 0.1, "G5"], [0.26, 0.26, "E5"]],
			Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.006, 0.36, 0.4, 0.16), 5.0, 0.0, 1.0), 0.5)
	_notes(s, b, [[0.0, 0.24, "E4"], [0.26, 0.26, "C4"]], _voice(Synth.TRIANGLE, 0.008, 0.4, 0.16), 0.35)
	return _done("friend_joined", s, b, SOFT, "a friend joined the game", 3200.0, 0.12)


func _friend_left() -> AudioFile:
	var s: Synth = Synth.new(835)
	var b: Synth.Bus = Synth.bus(0.9)
	_notes(s, b, [[0.0, 0.1, "E5"], [0.13, 0.1, "C5"], [0.26, 0.26, "G4"]],
			Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.006, 0.36, 0.4, 0.16), 5.0, 0.0, 1.0), 0.5)
	return _done("friend_left", s, b, SOFT * 0.85, "a friend left the game", 2600.0, 0.12)
