extends "res://tools/audio/audio_module.gd"
## The three music loops of version 2.0 (docs/SPEC.md 11.11), written for this game like those
## in music.gd and unlike them in key, metre and form:
## - ember:      E with a flat second (E F G# A B C D), 4/4 at 90 in 3+3+2, 16 bars: A (8) a
##               reed over a drone and a hand drum, B (8) higher, answered by a low voice.
## - dragon:     C minor, 6/8 with the eighth at 318, 36 bars: riff (4), A (8), B in E flat
##               major (8), a breakdown over rolling drums (8), A again in two voices (8).
## - blood_moon: B minor, 5/4 at 126, 18 bars: A (8) a wailing lead over a ticking figure,
##               B (6) in long steps, C (4) only heartbeat and bells.

const Track := preload("res://tools/audio/track.gd")


func _init() -> void:
	jobs = [_ember, _dragon, _blood_moon]


func _finish(track: Track, out: Synth.Bus, name: String, purpose: String, darkness_hz: float) -> AudioFile:
	Synth.lowpass(out, darkness_hz, 2)
	Synth.highpass(out, 35.0)
	Synth.scale(out, MUSIC_RMS / maxf(rms(out.data), 0.000001))
	Synth.soften(out, 0.5)
	report(name, track.synth)
	return AudioFile.new("music/%s.wav" % name, out.data, true, purpose)


# --- Ember ---

func _ember() -> AudioFile:
	var t: Track = Track.new(106, 90.0, 4, 16)
	var reed: Synth.Voice = Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.035, 0.5, 0.7, 0.14), 6.0, 16.0, 0.94)
	reed.vibrato_hz = 5.6
	var low: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.05, 0.6, 0.65, 0.2), 7.0, 8.0, 0.94)
	var pluck: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.004, 0.3, 0.0, 0.08), 5.0, 0.0, 0.8)
	var bass: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.01, 0.7, 0.45, 0.1), 0.0, 0.0, 0.9)
	var drone: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.8, 1.0, 0.85, 1.0), 8.0, 0.0, 1.0)
	t.melody(&"reed", 0, 8, "E4:1.5 F4:.5 G#4:1 A4:1 | B4:2 A4:.5 G#4:.5 F4:1 | G#4:1.5 A4:.5 B4:1 C5:1 | B4:3 r:1"
			+ " | C5:1.5 B4:.5 A4:1 G#4:1 | A4:1 B4:.5 C5:.5 D5:1 C5:1 | B4:1 G#4:.5 A4:.5 F4:1.5 G#4:.5 | E4:3 r:1", reed, 0.4)
	t.melody(&"reed", 8, 8, "r:1 E5:1 D5:.5 C5:.5 D5:1 | C5:1.5 B4:.5 A4:2 | r:1 D5:1 C5:.5 B4:.5 C5:1 | B4:1 A4:.5 G#4:.5 E4:2"
			+ " | F4:1 A4:1 C5:1.5 B4:.5 | A4:1 G#4:1 A4:.5 B4:.5 G#4:1 | F4:1.5 G#4:.5 A4:.5 G#4:.5 F4:1 | E4:2 r:2", reed, 0.4)
	# The low voice fills the pauses of the reed.
	t.melody(&"low", 8, 8, "A3:1 r:2 A3:1 | r:2 E4:1 D4:1 | D4:1 r:2 F4:1 | r:2 G#3:1 B3:1 | A3:2 F3:2 | E3:2 B3:2"
			+ " | C4:2 A3:1 F3:1 | G#3:1 A3:.5 B3:.5 G#3:1 F3:1", low, 0.4)
	# Bass, then the tones of the plucked figure.
	var chords: Array[PackedStringArray] = [
		["E2", "E3 B3 E4 G#4"], ["F2", "F3 C4 F4 A4"], ["E2", "E3 B3 E4 G#4"], ["E2", "E3 B3 D4 G#4"],
		["F2", "F3 C4 F4 A4"], ["D2", "D3 A3 D4 F4"], ["F2", "F3 C4 F4 A4"], ["E2", "E3 B3 E4 G#4"],
		["A1", "E3 A3 C4 E4"], ["A1", "E3 A3 C4 E4"], ["D2", "D3 A3 D4 F4"], ["E2", "E3 B3 D4 G#4"],
		["F2", "F3 C4 F4 A4"], ["E2", "E3 B3 E4 G#4"], ["F2", "F3 A3 D4 F4"], ["E2", "E3 B3 E4 G#4"],
	]
	var skin: Synth.Voice = Synth.Voice.new(Synth.SINE, Synth.Env.new(0.003, 0.2, 0.0, 0.08))
	for bar: int in 16:
		var second: bool = bar >= 8
		t.note(&"bass", bar, 0.0, 1.5, chords[bar][0], bass, 0.62)
		t.note(&"bass", bar, 1.5, 1.5, chords[bar][0], bass, 0.46)
		t.note(&"bass", bar, 3.0, 1.0, chords[bar][0], bass, 0.5)
		# 3 + 3 + 2 eighths; the figure turns over in the second half.
		t.arpeggio(&"pluck", bar, chords[bar][1], [0, 1, 2, 0, 1, 3, 2, 1] if not second else [3, 2, -1, 3, 1, -1, 2, 0], 0.5, pluck, 0.26)
		if bar % 4 == 0:
			t.note(&"drone", bar, 0.0, 8.0, "E3" if bar != 8 else "A2", drone, 0.13)
			t.note(&"drone", bar, 8.0, 8.0, "B2" if bar != 8 else "E3", drone, 0.13)
		var drum: Synth.Bus = t.part(&"drum")
		for hit: Array in [[0.0, 118.0, 0.7], [1.5, 118.0, 0.5], [3.0, 140.0, 0.42]]:
			t.synth.tone(drum, t.at(bar, float(hit[0])), 0.06, float(hit[1]), skin, float(hit[2]), float(hit[1]) * 0.52)
		for beat: float in ([1.0, 2.5, 3.5] if bar % 2 == 0 else [0.5, 1.0, 2.0, 2.5, 3.5, 3.75]):
			t.synth.tone(drum, t.at(bar, beat), 0.012, 330.0, skin, 0.13, 250.0)
			t.synth.noise(drum, t.at(bar, beat), 0.012, 1700.0, 1200.0, 0.9, Synth.Env.new(0.003, 0.05, 0.0, 0.03), 0.15)
		if second:
			for step: int in 8:
				t.synth.noise(t.part(&"shake"), t.at(bar, 0.5 * float(step)), 0.02, 4600.0, 3900.0, 0.8,
						Synth.Env.new(0.014, 0.04, 0.0, 0.03), 0.1 if step in [0, 3, 6] else 0.05)
	Synth.lowpass(t.part(&"reed"), 1900.0)
	Synth.lowpass(t.part(&"pluck"), 1400.0)
	Synth.lowpass(t.part(&"drone"), 500.0)
	Synth.echo(t.part(&"reed"), t.seconds_per_beat * 0.75, 0.32, 0.26)
	Synth.echo(t.part(&"pluck"), t.seconds_per_beat * 0.5, 0.2, 0.14)
	Synth.reverb(t.part(&"reed"), 1.4, 0.2)
	return _finish(t, t.mixdown({&"reed": 1.0, &"low": 0.8, &"pluck": 1.2, &"bass": 0.85, &"drone": 1.5, &"drum": 1.1, &"shake": 1.4}),
			"ember", "in the Ember Wastes", 3800.0)


# --- Dragon ---

func _dragon() -> AudioFile:
	var t: Track = Track.new(107, 318.0, 6, 36)
	var brass: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.02, 0.4, 0.75, 0.1), 9.0, 12.0, 0.92)
	brass.vibrato_delay = 0.3
	var horn: Synth.Voice = Synth.Voice.new(Synth.SQUARE, Synth.Env.new(0.03, 0.4, 0.7, 0.12), 6.0, 6.0, 0.92)
	var bass: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.006, 0.25, 0.55, 0.04), 7.0, 0.0, 0.82)
	var strings: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.004, 0.14, 0.0, 0.05), 11.0, 0.0, 0.6)
	var pad: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.12, 0.8, 0.75, 0.3), 12.0, 0.0, 0.96)
	var theme: String = ("C5:3 G4:2 C5:1 | D#5:3 D5:2 C5:1 | G#4:3 C5:2 D#5:1 | D5:4 r:2 | F5:3 D#5:2 D5:1 | D#5:2 D5:1 C5:3"
			+ " | G#4:2 A#4:1 C5:2 D5:1 | B4:3 G4:3")
	t.melody(&"brass", 4, 8, theme, brass, 0.4)
	t.melody(&"brass", 12, 8, "G5:3 F5:2 D#5:1 | A#4:3 D#5:3 | F5:3 D#5:2 D5:1 | A#4:4 r:2 | G#5:3 G5:2 F5:1 | G5:2 D#5:1 C5:3"
			+ " | D5:2 D#5:1 F5:2 D5:1 | G5:3 B4:3", brass, 0.38)
	# The breakdown creeps up in half steps, low.
	t.melody(&"horn", 20, 8, "C4:2 C#4:1 C4:3 | r:6 | D#4:2 E4:1 D#4:3 | r:6 | F4:2 F#4:1 F4:2 D#4:1 | G4:3 F#4:3"
			+ " | G4:1 G#4:1 G4:1 F4:1 D#4:1 D4:1 | G4:6", horn, 0.4)
	t.melody(&"brass", 28, 8, theme, brass, 0.4)
	t.melody(&"horn", 28, 8, "D#4:3 D#4:3 | G4:3 F4:2 D#4:1 | C4:3 G#4:3 | G4:4 F4:2 | G#4:3 G4:2 F4:1 | G4:3 D#4:3 | C4:3 G#4:3 | G4:3 D4:3",
			horn, 0.32)
	t.melody(&"horn", 12, 8, "D#4:6 | G4:3 F4:3 | D4:6 | F4:3 D4:3 | C4:6 | D#4:6 | A#3:3 D4:3 | D4:3 G4:3", horn, 0.26)
	var roots: Array[String] = [
		"C2", "C2", "G#1", "G1",
		"C2", "C2", "G#1", "G1", "F1", "C2", "G#1", "G1",
		"D#2", "D#2", "A#1", "A#1", "F1", "C2", "A#1", "G1",
		"C2", "C2", "C2", "C2", "F1", "D#2", "D2", "G1",
		"C2", "C2", "G#1", "G1", "F1", "C2", "G#1", "G1",
	]
	var triads: Dictionary[String, String] = {
		"C2": "G3 C4 D#4 G4", "G#1": "G#3 C4 D#4 G#4", "G1": "G3 B3 D4 G4", "F1": "G#3 C4 F4 G#4",
		"D#2": "G3 A#3 D#4 G4", "A#1": "F3 A#3 D4 F4", "D2": "A3 D4 F4 A4",
	}
	for bar: int in 36:
		var root: String = roots[bar]
		var quiet: bool = bar >= 20 and bar < 28
		var hz: float = t.synth.freq(root) * (2.0 if root in ["F1", "G1", "G#1", "A#1"] else 1.0)
		# The gallop: long, short, and a push into the next half.
		for hit: Array in ([[0, 2, 1.0], [2, 1, 1.0], [3, 1, 1.5], [4, 1, 1.189207], [5, 1, 1.0]] if not quiet else [[0, 1, 1.0], [3, 1, 1.0]]):
			t.synth.tone(t.part(&"bass"), t.at(bar, float(hit[0])), float(hit[1]) * t.seconds_per_beat * bass.gate, hz * float(hit[2]), bass,
					0.6 if int(hit[0]) % 3 == 0 else 0.44)
		if not quiet and bar >= 4:
			t.arpeggio(&"strings", bar, triads[root], [0, 1, 2, 3, 2, 1] if bar < 12 or bar >= 28 else [2, 0, 1, 3, 1, 2], 1.0, strings, 0.2)
			t.arpeggio(&"strings", bar, triads[root], [-1, 2, -1, 1, -1, 3] if bar % 2 == 0 else [-1, 3, -1, 2, -1, 0], 1.0, strings, 0.1)
		if (bar >= 12 and bar < 20) or bar >= 28:
			t.chord(&"pad", bar, 0.0, 6.0, " ".join(triads[root].split(" ").slice(0, 3)), pad, 0.12)
		_dragon_drums(t, bar, quiet)
	Synth.lowpass(t.part(&"brass"), 2100.0)
	Synth.lowpass(t.part(&"horn"), 1500.0)
	Synth.lowpass(t.part(&"bass"), 800.0)
	Synth.lowpass(t.part(&"pad"), 900.0)
	Synth.lowpass(t.part(&"strings"), 2400.0)
	Synth.reverb(t.part(&"brass"), 1.5, 0.28)
	Synth.reverb(t.part(&"horn"), 1.8, 0.35)
	return _finish(t, t.mixdown({&"brass": 1.05, &"horn": 1.1, &"bass": 1.0, &"strings": 1.7, &"pad": 1.2, &"drums": 1.0}),
			"dragon", "the fight with the dragon", 4000.0)


## Big low drums on both halves of the bar; in the breakdown they roll up to the theme.
func _dragon_drums(t: Track, bar: int, quiet: bool) -> void:
	var drums: Synth.Bus = t.part(&"drums")
	var big: Synth.Voice = Synth.Voice.new(Synth.SINE, Synth.Env.new(0.002, 0.24, 0.0, 0.1))
	var tom: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.003, 0.17, 0.0, 0.07))
	if quiet:
		var step: int = bar - 20
		t.synth.tone(drums, t.at(bar, 0.0), 0.08, 105.0, big, 0.8, 40.0)
		for i: int in 6:
			if i * 2 <= step + 2:
				t.synth.tone(drums, t.at(bar, 5.0 - float(i) * 0.5 if step < 6 else float(i)), 0.05, 150.0 - 8.0 * float(i % 3), tom,
						0.14 + 0.035 * float(step), 90.0)
		if step == 7:
			for i: int in 12:
				t.synth.tone(drums, t.at(bar, 0.5 * float(i)), 0.04, 130.0 + 7.0 * float(i), tom, 0.2 + 0.03 * float(i), 80.0)
		return
	t.synth.tone(drums, t.at(bar, 0.0), 0.08, 120.0, big, 0.85, 40.0)
	t.synth.tone(drums, t.at(bar, 3.0), 0.07, 135.0, big, 0.6, 46.0)
	if bar % 2 == 1:
		t.synth.tone(drums, t.at(bar, 5.0), 0.06, 150.0, tom, 0.4, 85.0)
	if bar < 4:
		return
	t.synth.noise(drums, t.at(bar, 3.0), 0.05, 1700.0, 1000.0, 0.6, Synth.Env.new(0.002, 0.15, 0.0, 0.07), 0.42)
	for i: int in 6:
		t.synth.noise(drums, t.at(bar, float(i)), 0.01, 5200.0, 4500.0, 0.8, Synth.Env.new(0.002, 0.03, 0.0, 0.02), 0.11 if i % 3 == 0 else 0.06)
	if bar in [11, 19, 35]:
		for i: int in 6:
			t.synth.tone(drums, t.at(bar, 3.0 + 0.5 * float(i)), 0.05, 200.0 - 18.0 * float(i), tom, 0.4, 110.0 - 9.0 * float(i))


# --- Blood moon ---

func _blood_moon() -> AudioFile:
	var t: Track = Track.new(108, 126.0, 5, 18)
	var wail: Synth.Voice = Synth.Voice.new(Synth.SINE, Synth.Env.new(0.09, 0.7, 0.75, 0.3), 7.0, 30.0, 0.98)
	wail.vibrato_hz = 5.2
	var body: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.07, 0.7, 0.7, 0.25), 9.0, 26.0, 0.98)
	body.vibrato_hz = 5.2
	var tick: Synth.Voice = Synth.Voice.new(Synth.PULSE12, Synth.Env.new(0.003, 0.16, 0.0, 0.05), 0.0, 0.0, 0.6)
	var bass: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.02, 1.2, 0.5, 0.2), 0.0, 0.0, 0.95)
	var choir: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.5, 1.2, 0.8, 0.7), 13.0, 10.0, 0.96)
	var bell: Synth.Voice = Synth.Voice.new(Synth.SINE, Synth.Env.new(0.004, 2.2, 0.0, 0.6), 0.0, 0.0, 1.0)
	var tune: String = ("F#4:3 G4:2 | F#4:3 D4:2 | E4:2 F#4:1 G4:2 | F#4:4 r:1 | B4:3 A#4:2 | B4:2 C#5:1 D5:2 | C#5:2 A#4:1 G4:2"
			+ " | F#4:4 r:1 | D5:2 C#5:1 B4:2 | G4:3 B4:2 | C#5:2 B4:1 A#4:2 | F#4:3 A#4:2 | E5:2 D5:1 B4:2 | C#5:3 A#4:2 | r:5 | r:5 | r:5 | r:5")
	t.melody(&"lead", 0, 18, tune, wail, 0.4)
	t.melody(&"lead", 0, 18, tune, body, 0.26)
	# Under B a second voice walks down.
	t.melody(&"low", 8, 6, "B3:3 A3:2 | G3:3 F#3:2 | E3:3 G3:2 | F#3:3 C#4:2 | G3:3 E3:2 | F#3:5", body, 0.34)
	var chords: Array[PackedStringArray] = [
		["B1", "B2 F#3 B3 D4", "D4 F#4"], ["B1", "B2 F#3 B3 D4", "D4 F#4"], ["E2", "E3 B3 E4 G4", "E4 G4"], ["F#1", "F#2 C#3 F#3 A#3", "C#4 F#4"],
		["B1", "B2 F#3 B3 D4", "D4 F#4"], ["G1", "G2 D3 G3 B3", "D4 G4"], ["F#1", "F#2 C#3 F#3 A#3", "C#4 E4"], ["F#1", "F#2 C#3 F#3 A#3", "C#4 F#4"],
		["G1", "G2 D3 G3 B3", "B3 D4"], ["E2", "E3 B3 E4 G4", "B3 E4"], ["F#1", "F#2 C#3 G3 A#3", "C#4 E4"], ["F#1", "F#2 C#3 F#3 A#3", "A#3 C#4"],
		["E2", "E3 B3 E4 G4", "B3 G4"], ["F#1", "F#2 C#3 F#3 A#3", "A#3 E4"],
		["B1", "B2 F#3 C4 B3", ""], ["G1", "G2 D3 G3 B3", ""], ["B1", "B2 F#3 C4 B3", ""], ["F#1", "F#2 C#3 G3 F#3", ""],
	]
	var heart: Synth.Voice = Synth.Voice.new(Synth.SINE, Synth.Env.new(0.004, 0.18, 0.0, 0.08))
	for bar: int in 18:
		var low_hz: float = t.synth.freq(chords[bar][0])
		t.synth.tone(t.part(&"bass"), t.at(bar, 0.0), 2.6 * t.seconds_per_beat, low_hz * (2.0 if low_hz < 60.0 else 1.0), bass, 0.6)
		t.synth.tone(t.part(&"bass"), t.at(bar, 3.0), 1.8 * t.seconds_per_beat, low_hz * (2.0 if low_hz < 60.0 else 1.0), bass, 0.44)
		# The ticking figure: ten eighths, 3 + 3 + 2 + 2.
		var figure: Array = [0, 1, 2, 0, 1, 3, 0, 2, 1, 2] if bar < 8 else ([3, 1, 2, 3, 0, 2, 3, 1, 2, 0] if bar < 14 else [0, -1, 2, 0, -1, 2, 0, -1, 3, -1])
		t.arpeggio(&"tick", bar, chords[bar][1], figure, 0.5, tick, 0.3)
		if not chords[bar][2].is_empty():
			t.chord(&"choir", bar, 0.0, 5.0, chords[bar][2], choir, 0.13)
		# Heartbeat: two thumps, a rest.
		for hit: Array in [[0.0, 0.8], [0.5, 0.5], [3.0, 0.7], [3.5, 0.42]]:
			t.synth.tone(t.part(&"heart"), t.at(bar, float(hit[0])), 0.06, 92.0, heart, float(hit[1]), 44.0)
		if bar >= 8 and bar < 14:
			for beat: float in [2.0, 4.5]:
				t.synth.noise(t.part(&"rattle"), t.at(bar, beat), 0.05, 2300.0, 1500.0, 1.2, Synth.Env.new(0.02, 0.09, 0.0, 0.05), 0.2)
	# C: bells against the figure.
	for toll: Array in [[14, 0.0, "F#4"], [14, 3.0, "C5"], [15, 2.0, "G4"], [16, 0.0, "F#4"], [16, 3.0, "C5"], [17, 1.0, "A#4"], [17, 3.0, "G4"]]:
		var hz: float = t.synth.freq(str(toll[2]))
		for partial: Array in [[1.0, 0.4], [2.4, 0.16], [3.0, 0.1], [4.6, 0.05]]:
			t.synth.tone(t.part(&"bell"), t.at(int(toll[0]), float(toll[1])), 0.1, hz * float(partial[0]), bell, float(partial[1]))
	Synth.lowpass(t.part(&"choir"), 800.0)
	Synth.lowpass(t.part(&"tick"), 2000.0)
	Synth.echo(t.part(&"tick"), t.seconds_per_beat * 1.5, 0.3, 0.22)
	Synth.echo(t.part(&"lead"), t.seconds_per_beat * 1.0, 0.35, 0.24)
	Synth.reverb(t.part(&"lead"), 2.4, 0.35)
	Synth.reverb(t.part(&"bell"), 2.6, 0.45)
	Synth.reverb(t.part(&"choir"), 2.0, 0.3)
	return _finish(t, t.mixdown({&"lead": 0.8, &"low": 0.8, &"bass": 0.8, &"tick": 1.8, &"choir": 1.5, &"heart": 1.0, &"rattle": 1.0, &"bell": 1.0}),
			"blood_moon", "the night of a blood moon", 3600.0)
