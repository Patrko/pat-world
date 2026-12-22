extends RefCounted
## A small score writer for one looping music track: bars and beats to samples, melodies
## and chords written as text, one ring buffer (Synth.Bus) per part so each part gets its
## own echo or filter before mixdown().
##
## Melody text: bars separated by "|", each a list of "<note>:<beats>" with "r" for a
## rest, e.g. "A4:1.5 D5:.5 r:2". Every bar must fill exactly `beats_per_bar` beats and the
## number of bars must match what the caller says, else an error is recorded (the
## generator then fails), so a typo cannot shift the rest of a tune.

const Synth := preload("res://tools/audio/synth.gd")

var synth: Synth = null
var bars: int = 0
var beats_per_bar: int = 4
var seconds_per_beat: float = 0.5
## Length of the loop in samples.
var length: int = 0
var parts: Dictionary[StringName, Synth.Bus] = {}


func _init(noise_seed: int, bpm: float, p_beats_per_bar: int, p_bars: int) -> void:
	synth = Synth.new(noise_seed)
	seconds_per_beat = 60.0 / bpm
	beats_per_bar = p_beats_per_bar
	bars = p_bars
	length = roundi(float(bars * beats_per_bar) * seconds_per_beat * float(Synth.RATE))


## The buffer of part `name`, created on first use.
func part(name: StringName) -> Synth.Bus:
	if not parts.has(name):
		parts[name] = Synth.Bus.new(length, true)
	return parts[name]


## Sample position of `beat` (0-based, fractions allowed) in bar `bar` (0-based).
func at(bar: int, beat: float) -> int:
	return posmod(roundi((float(bar * beats_per_bar) + beat) * seconds_per_beat * float(Synth.RATE)), length)


## One note: `beats` long at `bar` / `beat`.
func note(name: StringName, bar: int, beat: float, beats: float, pitch: String, voice: Synth.Voice, amp: float) -> void:
	synth.tone(part(name), at(bar, beat), beats * seconds_per_beat * voice.gate, synth.freq(pitch), voice, amp)


## A melody of `bar_count` bars from `first_bar` (format: class comment), transposed by
## `semitones`. Notes on the first beat of a bar are a little louder.
func melody(name: StringName, first_bar: int, bar_count: int, text: String, voice: Synth.Voice, amp: float,
		semitones: int = 0) -> void:
	var ratio: float = pow(2.0, float(semitones) / 12.0)
	var written: PackedStringArray = text.split("|")
	if written.size() != bar_count:
		synth.errors.append("%s from bar %d: %d bars written, %d expected" % [name, first_bar + 1, written.size(), bar_count])
		return
	for b: int in written.size():
		var beat: float = 0.0
		for token: String in written[b].strip_edges().split(" ", false):
			var fields: PackedStringArray = token.split(":")
			if fields.size() != 2 or not fields[1].is_valid_float():
				synth.errors.append("%s bar %d: bad note '%s'" % [name, first_bar + b + 1, token])
				return
			var beats: float = fields[1].to_float()
			if fields[0] != "r":
				var accent: float = 1.0 if beat == 0.0 else (0.94 if fmod(beat, 1.0) == 0.0 else 0.86)
				synth.tone(part(name), at(first_bar + b, beat), beats * seconds_per_beat * voice.gate,
						synth.freq(fields[0]) * ratio, voice, amp * accent)
			beat += beats
		if not is_equal_approx(beat, float(beats_per_bar)):
			synth.errors.append("%s bar %d: %s beats, not %d" % [name, first_bar + b + 1, beat, beats_per_bar])


## Plays the tones of `chord` ("D4 F#4 A4 D5", low to high) one after another:
## `pattern` gives per step (`step` beats) the index of the tone, -1 = rest.
func arpeggio(name: StringName, bar: int, chord: String, pattern: Array, step: float, voice: Synth.Voice,
		amp: float) -> void:
	var tones: PackedStringArray = chord.split(" ", false)
	for i: int in pattern.size():
		var tone: int = pattern[i]
		if tone < 0:
			continue
		if tone >= tones.size():
			synth.errors.append("%s bar %d: chord '%s' has no tone %d" % [name, bar + 1, chord, tone])
			return
		note(name, bar, float(i) * step, step, tones[tone], voice, amp * (1.0 if i % 4 == 0 else 0.82))


## All tones of `chord` together for `beats`, the upper ones a few milliseconds late.
func chord(name: StringName, bar: int, beat: float, beats: float, tones: String, voice: Synth.Voice, amp: float) -> void:
	var list: PackedStringArray = tones.split(" ", false)
	for i: int in list.size():
		note(name, bar, beat + 0.02 * float(i), beats, list[i], voice, amp)


## The parts added up with the gains given; every part must have a gain.
func mixdown(gains: Dictionary[StringName, float]) -> Synth.Bus:
	var out: Synth.Bus = Synth.Bus.new(length, true)
	for name: StringName in parts:
		if not gains.has(name):
			synth.errors.append("no gain for part '%s'" % name)
			continue
		Synth.mix(out, parts[name], gains[name])
	return out
