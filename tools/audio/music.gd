extends "res://tools/audio/audio_module.gd"
## The five music loops (docs/SPEC.md 10.1), all written for this game. Each has its own
## key, metre and form:
## - menu:  D major, 4/4 at 80, 16 bars: A (4 + 4), B (4 + 4). Calm broken chords.
## - day:   G major, 4/4 at 100, 20 bars: A (8), B (8, relative minor), C (4, borrowed minor
##          chord, leads back).
## - night: A minor, 4/4 at 64, 12 bars: short questions with long rests, crickets.
## - snow:  D lydian colours, 3/4 at 72, 20 bars: glass bells over a slow pad and wind.
## - boss:  D minor, 4/4 at 148, 28 bars: riff (4), A (8), B (8), A again in two voices (8).
## Every part differs between sections (bass figure, arpeggio pattern, percussion), so a
## loop does not sound like a shorter one repeated.

const Track := preload("res://tools/audio/track.gd")


func _init() -> void:
	jobs = [_menu, _day, _night, _snow, _boss]


func _finish(track: Track, out: Synth.Bus, name: String, purpose: String, darkness_hz: float) -> AudioFile:
	Synth.lowpass(out, darkness_hz, 2)
	Synth.highpass(out, 35.0)
	Synth.scale(out, MUSIC_RMS / maxf(rms(out.data), 0.000001))
	# Only the rare tallest peaks are touched.
	Synth.soften(out, 0.5)
	report(name, track.synth)
	return AudioFile.new("music/%s.wav" % name, out.data, true, purpose)


# --- Menu ---

func _menu() -> AudioFile:
	var t: Track = Track.new(101, 80.0, 4, 16)
	var lead: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.02, 0.5, 0.6, 0.22), 4.0, 9.0, 0.94)
	var pluck: Synth.Voice = Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.006, 0.45, 0.0, 0.12), 0.0, 0.0, 0.9)
	var bass: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.012, 0.9, 0.55, 0.12), 0.0, 0.0, 0.9)
	var pad: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.5, 1.0, 0.8, 0.7), 6.0, 0.0, 0.95)
	# Bass note, then the tones the arpeggio climbs.
	var chords: Array[PackedStringArray] = [
		["D2", "D4 F#4 A4 D5"], ["B1", "D4 F#4 B4 D5"], ["G2", "D4 G4 B4 D5"], ["A1", "E4 A4 C#5 E5"],
		["F#2", "D4 F#4 A4 D5"], ["G2", "D4 G4 B4 D5"], ["E2", "E4 G4 B4 D5"], ["A1", "E4 G4 C#5 E5"],
		["B1", "D4 F#4 B4 D5"], ["F#2", "C#4 F#4 A4 C#5"], ["G2", "D4 G4 B4 D5"], ["F#2", "D4 F#4 A4 D5"],
		["E2", "E4 G4 B4 D5"], ["A1", "E4 A4 C#5 E5"], ["D2", "D4 F#4 A4 E5"], ["G2", "D4 G4 B4 E5"],
	]
	t.melody(&"lead", 0, 16, "A4:1.5 D5:.5 F#5:1 E5:1 | D5:2 r:1 B4:.5 C#5:.5 | D5:1 B4:1 G4:1.5 A4:.5 | A4:3 r:1"
			+ " | A4:1.5 D5:.5 F#5:1 A5:1 | G5:1.5 F#5:.5 D5:2 | E5:1 G5:.5 F#5:.5 E5:1 B4:1 | C#5:2.5 r:1.5"
			+ " | F#5:1.5 E5:.5 D5:1 B4:1 | C#5:1 A4:2 r:1 | B4:1 D5:1 G5:1.5 F#5:.5 | F#5:1 E5:.5 D5:.5 A4:2"
			+ " | G4:1 B4:1 E5:1.5 D5:.5 | C#5:1 D5:.5 E5:.5 A4:2 | D5:3 r:1 | r:4", lead, 0.5)
	# A quiet second voice answers in the B part.
	t.melody(&"lead", 8, 8, "r:2 F#4:2 | r:2 E4:1 F#4:1 | r:2 B4:2 | r:2 F#4:2 | r:2 G4:2 | r:2 G4:1 E4:1"
			+ " | F#4:3 r:1 | r:1 B4:1 A4:2", lead, 0.22)
	for bar: int in 16:
		var root: String = chords[bar][0]
		var tones: String = chords[bar][1]
		if bar < 8:
			t.arpeggio(&"pluck", bar, tones, [0, 1, 2, 3, 2, 1, 2, 1] if bar % 4 != 3 else [0, 2, 1, 2, 3, -1, 2, -1],
					0.5, pluck, 0.34)
			t.note(&"bass", bar, 0.0, 3.0, root, bass, 0.6)
			t.note(&"bass", bar, 3.0, 1.0, chords[(bar + 1) % 16][0], bass, 0.36)
		else:
			t.arpeggio(&"pluck", bar, tones, [3, 1, 2, 0, -1, 1, 2, -1], 0.5, pluck, 0.3)
			t.note(&"bass", bar, 0.0, 1.5, root, bass, 0.6)
			t.note(&"bass", bar, 1.5, 2.0, root, bass, 0.42)
			t.chord(&"pad", bar, 0.0, 4.0, " ".join(tones.split(" ").slice(0, 3)), pad, 0.12)
			for step: int in 4:
				t.synth.noise(t.part(&"shaker"), t.at(bar, float(step) + 0.5), 0.02, 5200.0, 4300.0, 0.9,
						Synth.Env.new(0.012, 0.04, 0.0, 0.03), 0.09 if step % 2 == 0 else 0.05)
	Synth.echo(t.part(&"lead"), t.seconds_per_beat * 0.75, 0.32, 0.26)
	Synth.echo(t.part(&"pluck"), t.seconds_per_beat * 1.5, 0.25, 0.2)
	return _finish(t, t.mixdown({&"lead": 0.9, &"pluck": 1.6, &"bass": 0.9, &"pad": 1.0, &"shaker": 5.0}),
			"menu", "title screen and menus", 3600.0)


# --- Day ---

func _day() -> AudioFile:
	var t: Track = Track.new(102, 100.0, 4, 20)
	var lead: Synth.Voice = Synth.Voice.new(Synth.SQUARE, Synth.Env.new(0.012, 0.35, 0.5, 0.12), 5.0, 10.0, 0.88)
	var soft: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.02, 0.5, 0.65, 0.16), 5.0, 8.0, 0.92)
	var pluck: Synth.Voice = Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.005, 0.28, 0.0, 0.08), 0.0, 0.0, 0.7)
	var bass: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.008, 0.6, 0.5, 0.08), 0.0, 0.0, 0.85)
	# Bass root, its fifth (or third), arpeggio tones.
	var chords: Array[PackedStringArray] = [
		["G2", "D3", "G4 B4 D5 G5"], ["F#2", "D3", "F#4 A4 D5 F#5"], ["E2", "B2", "G4 B4 E5 G5"], ["C2", "G2", "E4 G4 C5 E5"],
		["G2", "D3", "G4 B4 D5 G5"], ["B1", "F#2", "F#4 B4 D5 F#5"], ["C2", "G2", "E4 G4 C5 E5"], ["D2", "A2", "F#4 A4 C5 D5"],
		["E2", "B2", "G4 B4 E5 G5"], ["B1", "F#2", "F#4 B4 D5 F#5"], ["C2", "G2", "E4 G4 C5 E5"], ["B1", "G2", "D4 G4 B4 D5"],
		["A1", "E2", "E4 A4 C5 E5"], ["C2", "G2", "E4 G4 C5 E5"], ["D2", "A2", "F#4 A4 D5 E5"], ["D2", "A2", "F#4 A4 C5 D5"],
		["C2", "G2", "E4 G4 C5 E5"], ["C2", "G2", "D#4 G4 C5 D#5"], ["G2", "D3", "D4 G4 B4 D5"], ["D2", "A2", "F#4 A4 C5 D5"],
	]
	t.melody(&"lead", 0, 8, "B4:.5 D5:.5 G5:1 F#5:.5 D5:1.5 | A4:1 D5:.5 E5:.5 F#5:1 r:1"
			+ " | E5:.5 G5:.5 B5:1 A5:.5 G5:.5 E5:1 | G5:1.5 E5:.5 C5:1 r:1 | B4:.5 D5:.5 G5:1 A5:.5 B5:1.5"
			+ " | A5:.5 F#5:.5 D5:1 B4:1 r:1 | C5:.5 E5:.5 G5:1 E5:.5 D5:.5 C5:1 | D5:2.5 r:.5 D5:.5 E5:.5", lead, 0.34)
	t.melody(&"soft", 8, 8, "G5:1 F#5:.5 E5:1 B4:1.5 | D5:1 B4:.5 F#4:1.5 r:1 | E4:.5 G4:.5 C5:1 B4:.5 C5:.5 E5:1"
			+ " | D5:2 r:1 B4:.5 C5:.5 | C5:1 E5:.5 A5:1 G5:.5 E5:1 | G5:1 E5:1 D5:.5 C5:.5 E5:1"
			+ " | F#5:1.5 E5:.5 D5:1 A4:1 | r:1 A4:.5 D5:.5 F#5:.5 A5:1.5", soft, 0.6)
	t.melody(&"lead", 16, 4, "G5:1.5 E5:.5 G5:1 C6:1 | G5:1.5 D#5:.5 C5:2 | B4:1 D5:1 G5:1.5 r:.5"
			+ " | F#5:.5 E5:.5 D5:.5 C5:.5 A4:1 r:1", lead, 0.32)
	# Second voice: thirds and held notes under the second half of A and in C.
	t.melody(&"soft", 4, 4, "r:1 B4:1 D5:.5 G5:1.5 | F#5:.5 D5:.5 B4:1 F#4:1 r:1 | r:1 E5:1 C5:.5 B4:.5 G4:1 | A4:2.5 r:1.5",
			soft, 0.3)
	t.melody(&"soft", 16, 4, "E4:2 G4:2 | D#4:2 G4:2 | D4:2 B4:1 r:1 | A4:2 F#4:1 r:1", soft, 0.34)
	var kick_env: Synth.Env = Synth.Env.new(0.002, 0.12, 0.0, 0.05)
	var kick: Synth.Voice = Synth.Voice.new(Synth.SINE, kick_env)
	for bar: int in 20:
		var chord: PackedStringArray = chords[bar]
		if bar < 8:
			# A: root and fifth, a walking step into the next chord every other bar.
			t.note(&"bass", bar, 0.0, 1.5, chord[0], bass, 0.62)
			t.note(&"bass", bar, 2.0, 1.0 if bar % 2 == 1 else 1.5, chord[1], bass, 0.5)
			if bar % 2 == 1:
				t.note(&"bass", bar, 3.0, 1.0, chord[0], bass, 0.42)
			t.arpeggio(&"pluck", bar, chord[2], [-1, 0, 2, 1, -1, 1, 3, 2], 0.5, pluck, 0.26)
		elif bar < 16:
			# B: syncopated bass, higher, sparser plucks.
			t.note(&"bass", bar, 0.0, 1.0, chord[0], bass, 0.62)
			t.note(&"bass", bar, 1.5, 0.5, chord[1], bass, 0.44)
			t.note(&"bass", bar, 2.0, 1.0, chord[0], bass, 0.5)
			t.note(&"bass", bar, 3.5, 0.5, chord[1], bass, 0.4)
			t.arpeggio(&"pluck", bar, chord[2], [3, -1, 2, -1, 1, 2, -1, 0], 0.5, pluck, 0.24)
		else:
			t.note(&"bass", bar, 0.0, 3.5, chord[0], bass, 0.6)
			t.arpeggio(&"pluck", bar, chord[2], [0, 1, 2, 3, 2, 1, 0, 1], 0.5, pluck, 0.26)
		if bar < 16:
			t.synth.tone(t.part(&"drums"), t.at(bar, 0.0), 0.06, 130.0, kick, 0.5, 48.0)
			t.synth.tone(t.part(&"drums"), t.at(bar, 2.5 if bar >= 8 else 2.0), 0.06, 120.0, kick, 0.36, 48.0)
		for step: int in 8:
			var open: bool = step % 2 == 1
			if bar >= 16 and not open:
				continue
			t.synth.noise(t.part(&"drums"), t.at(bar, 0.5 * float(step)), 0.012, 5600.0, 4800.0, 0.8,
					Synth.Env.new(0.004, 0.03, 0.0, 0.025), 0.1 if open else 0.05)
		if bar >= 8 and bar < 16:
			for beat: float in ([1.0, 3.0] if bar % 4 != 3 else [1.0, 3.0, 3.5]):
				t.synth.noise(t.part(&"drums"), t.at(bar, beat), 0.03, 1900.0, 1300.0, 0.7,
						Synth.Env.new(0.004, 0.09, 0.0, 0.05), 0.17)
	Synth.lowpass(t.part(&"lead"), 2400.0)
	Synth.echo(t.part(&"lead"), t.seconds_per_beat * 0.75, 0.25, 0.2)
	Synth.echo(t.part(&"soft"), t.seconds_per_beat * 0.75, 0.25, 0.2)
	return _finish(t, t.mixdown({&"lead": 1.0, &"soft": 0.75, &"pluck": 1.9, &"bass": 0.9, &"drums": 1.4}),
			"day", "the world from dawn to dusk", 4200.0)


# --- Night ---

func _night() -> AudioFile:
	var t: Track = Track.new(103, 64.0, 4, 12)
	var lead: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.05, 0.9, 0.6, 0.5), 7.0, 12.0, 0.95)
	var pad: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.9, 1.5, 0.85, 1.4), 9.0, 0.0, 0.92)
	var bass: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.05, 1.6, 0.5, 0.5), 0.0, 0.0, 0.9)
	var drop: Synth.Voice = Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.008, 0.7, 0.0, 0.3), 0.0, 0.0, 0.9)
	t.melody(&"lead", 0, 12, "r:1 A4:1 E5:2 | D5:.5 C5:.5 B4:1 r:2 | r:1 A4:1 C5:1 E5:1 | B4:3 r:1"
			+ " | r:1 E5:1 A5:1.5 G5:.5 | F5:1 D5:1 A4:2 | r:2 C5:1 A4:1 | G#4:2 B4:1 r:1"
			+ " | r:1 F5:1 E5:1 C5:1 | D5:2 r:1 B4:1 | C5:.5 B4:.5 A4:3 | r:4", lead, 0.5)
	var chords: Array[PackedStringArray] = [
		["A1", "A3 C4 E4"], ["G2", "G3 C4 E4"], ["F2", "A3 C4 E4"], ["E2", "G3 B3 E4"],
		["A1", "A3 C4 E4"], ["D2", "A3 D4 F4"], ["F2", "A3 C4 E4"], ["E2", "G#3 B3 E4"],
		["F2", "A3 C4 F4"], ["G2", "G3 B3 D4"], ["A1", "A3 C4 E4"], ["A1", "A3 B3 E4"],
	]
	for bar: int in 12:
		t.chord(&"pad", bar, 0.0, 4.0, chords[bar][1], pad, 0.2)
		t.note(&"bass", bar, 0.0, 3.0 if bar % 2 == 0 else 2.0, chords[bar][0], bass, 0.55)
		if bar % 2 == 1:
			t.note(&"bass", bar, 2.5, 1.0, chords[bar][0], bass, 0.32)
	# A few high drops where the melody rests.
	t.melody(&"drop", 0, 12, "r:4 | r:2.5 E6:.5 B5:1 | r:4 | r:3 G5:.5 B5:.5 | r:4 | r:4 | C6:.5 E6:1.5 r:2 | r:3.5 D6:.5"
			+ " | r:4 | r:2 G5:.5 D6:1.5 | r:4 | E5:.5 A5:.5 B5:1 E6:2", drop, 0.16)
	# Crickets: two short trills in some bars, far away.
	var chirp: Synth.Voice = Synth.Voice.new(Synth.SINE, Synth.Env.new(0.006, 0.05, 0.3, 0.012))
	for call: Array in [[0, 2.2], [1, 0.6], [3, 1.4], [4, 3.1], [6, 0.3], [6, 3.4], [8, 2.6], [9, 3.2], [11, 0.9]]:
		var first: int = t.at(int(call[0]), float(call[1]))
		for k: int in 5:
			t.synth.tone(t.part(&"crickets"), (first + k * Synth.samples(0.052)) % t.length, 0.02, 3650.0, chirp, 0.05)
	Synth.echo(t.part(&"lead"), t.seconds_per_beat * 0.75, 0.42, 0.34)
	Synth.echo(t.part(&"drop"), t.seconds_per_beat * 1.0, 0.5, 0.5)
	Synth.lowpass(t.part(&"pad"), 900.0)
	Synth.reverb(t.part(&"lead"), 2.2, 0.35)
	Synth.reverb(t.part(&"crickets"), 1.6, 0.8)
	return _finish(t, t.mixdown({&"lead": 0.9, &"pad": 0.85, &"bass": 0.8, &"drop": 2.4, &"crickets": 2.0}),
			"night", "the world from dusk to dawn", 3400.0)


# --- Snow ---

func _snow() -> AudioFile:
	var t: Track = Track.new(104, 72.0, 3, 20)
	var pad: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.7, 1.2, 0.8, 1.2), 10.0, 0.0, 0.95)
	var bass: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.06, 1.8, 0.4, 0.6), 0.0, 0.0, 0.92)
	var tune: String = ("F#5:1 A5:2 | C#6:1.5 B5:.5 A5:1 | D6:2 B5:1 | F#5:3 | r:1 B5:1 A5:1 | D5:2 E5:1"
			+ " | E5:1 B5:1 A5:1 | C#5:2 r:1 | A5:1.5 C#6:.5 F#5:1 | E5:2 r:1 | G5:1 B5:1 D6:1 | C#6:.5 B5:.5 D5:2"
			+ " | r:1 G5:1 F#5:1 | E5:1 B4:2 | D5:1 E5:1 A5:1 | C#6:2 B5:1 | A5:3 | r:3 | F#5:1 E5:1 A4:1 | D5:2 r:1")
	# A bell is a sine plus inharmonic partials that die faster.
	for partial: Array in [[1.0, 1.5, 0.5], [2.0, 0.9, 0.12], [2.76, 0.6, 0.14], [4.07, 0.25, 0.05]]:
		var decay: float = partial[1]
		var bell: Synth.Voice = Synth.Voice.new(Synth.SINE, Synth.Env.new(0.004, decay * 1.6, 0.0, 0.25), 3.0, 0.0, 1.0)
		var semitones: float = 12.0 * log(float(partial[0])) / log(2.0)
		_bells(t, tune, bell, float(partial[2]), semitones)
	var chords: Array[PackedStringArray] = [
		["D2", "F#3 A3 C#4"], ["D2", "F#3 A3 E4"], ["B1", "F#3 A3 D4"], ["B1", "F#3 B3 C#4"],
		["G2", "F#3 B3 D4"], ["G2", "G3 B3 D4"], ["A1", "E3 A3 D4"], ["A1", "E3 A3 C#4"],
		["F#2", "F#3 A3 C#4"], ["F#2", "E3 A3 C#4"], ["G2", "F#3 B3 D4"], ["G2", "G3 B3 D4"],
		["E2", "G3 B3 F#4"], ["E2", "G3 B3 E4"], ["A1", "E3 B3 D4"], ["A1", "E3 A3 C#4"],
		["D2", "F#3 A3 E4"], ["D2", "G#3 B3 E4"], ["D2", "F#3 A3 E4"], ["D2", "F#3 A3 D4"],
	]
	var glint: Synth.Voice = Synth.Voice.new(Synth.SINE, Synth.Env.new(0.004, 0.5, 0.0, 0.2), 0.0, 0.0, 1.0)
	for bar: int in 20:
		var tones: String = chords[bar][1]
		if bar % 2 == 0:
			t.note(&"bass", bar, 0.0, 5.0, chords[bar][0], bass, 0.5)
		t.chord(&"pad", bar, 0.0, 3.0, tones, pad, 0.17)
		# Glints an octave up; the pattern thins out and changes every four bars.
		var patterns: Array[Array] = [[0, -1, 1, -1, 2, -1], [-1, 2, -1, 1, -1, -1], [-1, 0, 1, 2, -1, -1],
				[2, -1, -1, 1, -1, 0], [-1, -1, 2, -1, -1, 1]]
		@warning_ignore("integer_division")
		var pattern: Array = patterns[bar / 4]
		var list: PackedStringArray = tones.split(" ")
		for i: int in pattern.size():
			var index: int = pattern[i]
			if index >= 0:
				t.synth.tone(t.part(&"glint"), t.at(bar, 0.5 * float(i)), 0.4, t.synth.freq(list[index]) * 4.0, glint, 0.1)
	# Wind: slow swells of filtered noise.
	for swell: Array in [[1, 520.0, 760.0], [6, 640.0, 430.0], [11, 460.0, 820.0], [16, 700.0, 500.0]]:
		t.synth.noise(t.part(&"wind"), t.at(int(swell[0]), 0.0), 4.0, float(swell[1]), float(swell[2]), 1.6,
				Synth.Env.new(3.4, 4.0, 0.9, 4.0), 0.16)
	Synth.echo(t.part(&"bells"), t.seconds_per_beat * 1.5, 0.4, 0.3)
	Synth.echo(t.part(&"glint"), t.seconds_per_beat * 1.0, 0.5, 0.45)
	Synth.reverb(t.part(&"bells"), 2.8, 0.4)
	Synth.reverb(t.part(&"glint"), 2.8, 0.5)
	return _finish(t, t.mixdown({&"bells": 0.85, &"pad": 0.85, &"bass": 0.8, &"glint": 2.0, &"wind": 1.8}),
			"snow", "while the player stands in the snow", 5200.0)


## The bell melody once more, `semitones` (not whole) higher.
func _bells(t: Track, tune: String, bell: Synth.Voice, amp: float, semitones: float) -> void:
	var ratio: float = pow(2.0, semitones / 12.0)
	var written: PackedStringArray = tune.split("|")
	if written.size() != t.bars:
		t.synth.errors.append("bells: %d bars" % written.size())
	for bar: int in written.size():
		var beat: float = 0.0
		for token: String in written[bar].strip_edges().split(" ", false):
			var beats: float = token.get_slice(":", 1).to_float()
			var pitch: String = token.get_slice(":", 0)
			if pitch != "r":
				t.synth.tone(t.part(&"bells"), t.at(bar, beat), beats * t.seconds_per_beat,
						t.synth.freq(pitch) * ratio, bell, amp)
			beat += beats
		if not is_equal_approx(beat, 3.0):
			t.synth.errors.append("bells bar %d: %s beats" % [bar + 1, beat])


# --- Boss ---

func _boss() -> AudioFile:
	var t: Track = Track.new(105, 148.0, 4, 28)
	var lead: Synth.Voice = Synth.Voice.new(Synth.SQUARE, Synth.Env.new(0.006, 0.25, 0.6, 0.07), 8.0, 14.0, 0.86)
	lead.vibrato_delay = 0.16
	var low: Synth.Voice = Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.008, 0.25, 0.55, 0.07), 6.0, 8.0, 0.86)
	var bass: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.004, 0.2, 0.55, 0.03), 0.0, 0.0, 0.7)
	var growl: Synth.Voice = Synth.Voice.new(Synth.SAW, Synth.Env.new(0.004, 0.16, 0.35, 0.03), 9.0, 0.0, 0.6)
	var stab: Synth.Voice = Synth.Voice.new(Synth.PULSE25, Synth.Env.new(0.004, 0.16, 0.0, 0.05), 7.0, 0.0, 0.5)
	var a_tune: String = ("D5:1 r:.5 F5:.5 E5:.5 D5:.5 A4:1 | C5:.5 D5:1 F5:.5 A5:1.5 r:.5 | A#5:1 A5:.5 F5:.5 D5:1 F5:1"
			+ " | G5:1.5 E5:.5 C5:1 E5:1 | D5:1 r:.5 F5:.5 E5:.5 D5:.5 A4:1 | D5:.5 E5:.5 F5:.5 G5:.5 A5:1 D6:1"
			+ " | A#5:1 G5:.5 A5:.5 A#5:.5 A5:.5 G5:1 | A5:1 E5:.5 C#5:.5 E5:1 r:1")
	t.melody(&"lead", 4, 8, a_tune, lead, 0.34)
	t.melody(&"lead", 12, 8, "F5:2 D5:1 A#4:1 | G5:2 E5:1 C5:1 | A5:1.5 G5:.5 F5:1 E5:1 | F5:.5 E5:.5 D5:2 r:1"
			+ " | D5:.5 F5:.5 A#5:1.5 A5:.5 G5:1 | E5:.5 G5:.5 C6:1.5 A#5:.5 G5:1 | A5:1 C#5:1 E5:1 G5:1"
			+ " | A5:.5 G5:.5 F5:.5 E5:.5 C#5:1 r:1", lead, 0.34)
	t.melody(&"lead", 20, 8, a_tune, lead, 0.34)
	# A': a second voice below, moving against the tune.
	t.melody(&"low", 20, 8, "A4:1.5 A4:.5 G4:1 F4:1 | F4:1 A4:1 D5:1.5 r:.5 | D5:2 A#4:2 | E5:1.5 C5:.5 G4:2"
			+ " | A4:1.5 A4:.5 G4:1 F4:1 | F4:1 A4:1 F5:2 | D5:1 D5:1 G4:2 | C#5:1 A4:1 C#5:1 r:1", low, 0.3)
	# B: long low notes answer.
	t.melody(&"low", 12, 8, "D4:3 F4:1 | E4:3 G4:1 | F4:3 A4:1 | A4:1 F4:1 D4:2 | F4:2 D5:2 | G4:2 E5:2 | E4:2 G4:2 | C#5:2 A4:2",
			low, 0.24)
	var roots: Array[String] = [
		"D2", "D2", "A#1", "C2",
		"D2", "D2", "A#1", "C2", "D2", "D2", "G1", "A1",
		"A#1", "C2", "D2", "D2", "A#1", "C2", "A1", "A1",
		"D2", "D2", "A#1", "C2", "D2", "D2", "G1", "A1",
	]
	var triads: Dictionary[String, String] = {
		"D2": "D4 F4 A4", "A#1": "D4 F4 A#4", "C2": "E4 G4 C5", "G1": "D4 G4 A#4", "A1": "E4 G4 C#5",
	}
	# Riff: the opening four bars, then under every other section bar.
	t.melody(&"growl", 0, 4, "D3:.5 D3:.5 F3:.5 D3:.5 G3:.5 F3:.5 D3:.5 C3:.5 | D3:.5 D3:.5 F3:.5 D3:.5 G#3:.5 G3:.5 F3:1"
			+ " | A#2:.5 A#2:.5 D3:.5 A#2:.5 F3:.5 D3:.5 A#2:1 | C3:.5 C3:.5 E3:.5 G3:.5 A#3:.5 G3:.5 E3:.5 C3:.5", growl, 0.36)
	for bar: int in 28:
		var root: String = roots[bar]
		var hz: float = t.synth.freq(root)
		for step: int in 8:
			# Driving eighths; the octave jumps change with the section.
			var up: bool = step in ([3, 6] if bar < 12 else ([2, 5, 7] if bar < 20 else [1, 3, 6]))
			t.synth.tone(t.part(&"bass"), t.at(bar, 0.5 * float(step)), 0.5 * t.seconds_per_beat * bass.gate,
					hz * (2.0 if up else 1.0), bass, 0.62 if step % 4 == 0 else 0.5)
			if bar >= 4:
				t.synth.tone(t.part(&"growl"), t.at(bar, 0.5 * float(step)), 0.5 * t.seconds_per_beat * growl.gate,
						hz * 2.0, growl, 0.12)
		if bar >= 4 and (bar < 12 or bar >= 20):
			for beat: float in ([1.5, 3.5] if bar % 2 == 0 else [0.5, 1.5, 3.0]):
				t.chord(&"stab", bar, beat, 0.5, triads[root], stab, 0.13)
		elif bar >= 12:
			t.arpeggio(&"stab", bar, triads[root], [0, 1, 2, 1, 0, 2, 1, 2], 0.5, stab, 0.17)
		_boss_drums(t, bar)
	Synth.lowpass(t.part(&"lead"), 2600.0)
	Synth.lowpass(t.part(&"growl"), 1100.0)
	Synth.echo(t.part(&"lead"), t.seconds_per_beat * 0.75, 0.22, 0.16)
	Synth.echo(t.part(&"low"), t.seconds_per_beat * 0.5, 0.2, 0.14)
	return _finish(t, t.mixdown({&"lead": 0.95, &"low": 1.5, &"bass": 0.85, &"growl": 1.1, &"stab": 1.9, &"drums": 1.1}),
			"boss", "while a boss bar shows", 4400.0)


func _boss_drums(t: Track, bar: int) -> void:
	var drums: Synth.Bus = t.part(&"drums")
	var kick: Synth.Voice = Synth.Voice.new(Synth.SINE, Synth.Env.new(0.002, 0.14, 0.0, 0.05))
	var tom: Synth.Voice = Synth.Voice.new(Synth.TRIANGLE, Synth.Env.new(0.003, 0.16, 0.0, 0.06))
	var fill: bool = bar in [3, 11, 19, 27]
	for beat: float in ([0.0, 1.5, 2.0] if bar % 2 == 0 else [0.0, 2.0, 2.5]):
		t.synth.tone(drums, t.at(bar, beat), 0.07, 150.0, kick, 0.7, 46.0)
	if fill:
		var pitches: Array[float] = [210.0, 210.0, 170.0, 170.0, 130.0, 130.0, 100.0, 100.0]
		for i: int in 8:
			t.synth.tone(drums, t.at(bar, 2.0 + 0.25 * float(i)), 0.05, pitches[i], tom, 0.42, pitches[i] * 0.6)
	for beat: float in ([1.0] if fill else [1.0, 3.0]):
		t.synth.noise(drums, t.at(bar, beat), 0.05, 2100.0, 1300.0, 0.6, Synth.Env.new(0.002, 0.13, 0.0, 0.05), 0.4)
		t.synth.tone(drums, t.at(bar, beat), 0.04, 210.0, tom, 0.3, 140.0)
	for step: int in 8:
		t.synth.noise(drums, t.at(bar, 0.5 * float(step)), 0.01, 6000.0, 5200.0, 0.8,
				Synth.Env.new(0.002, 0.03, 0.0, 0.02), 0.13 if step % 2 == 0 else 0.08)
