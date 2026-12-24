extends RefCounted
## Tiny software synthesizer of the audio generator (tools/gen_audio.gd): band-limited
## wavetable oscillators, filtered noise, envelopes, echo, reverb and level tools on
## mono float buffers (`Bus`) at RATE. Deterministic: noise comes from a
## RandomNumberGenerator with a fixed seed per sound.
##
## A looping bus (`loop` true) is a ring: whatever runs past its end (release tails, echo,
## reverb, filter memory) wraps around to its start, so the loop point is a sample like
## any other. On a one-shot bus everything past the end is dropped.

const RATE: int = 22050
## Highest harmonic the oscillators produce (Hz): well under Nyquist and never shrill.
const MAX_HARMONIC_HZ: float = 7000.0
const TABLE_SIZE: int = 1024
## Harmonic limits of the wavetable versions, ascending.
const BANDS: Array[int] = [1, 2, 3, 4, 5, 7, 9, 13, 19, 27, 41]
## Samples between two envelope / pitch updates (the level is interpolated in between).
const BLOCK: int = 16

const SINE: StringName = &"sine"
const TRIANGLE: StringName = &"triangle"
const SQUARE: StringName = &"square"
## Pulse waves with a 25 % and a 12.5 % duty cycle.
const PULSE25: StringName = &"pulse25"
const PULSE12: StringName = &"pulse12"
const SAW: StringName = &"saw"
const WAVES: Array[StringName] = [SINE, TRIANGLE, SQUARE, PULSE25, PULSE12, SAW]

const NOTE_STEPS: Dictionary[String, int] = {
	"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11,
}


## One mono buffer.
class Bus:
	extends RefCounted
	var data: PackedFloat32Array = PackedFloat32Array()
	var loop: bool = false

	func _init(samples: int, p_loop: bool) -> void:
		data.resize(samples)
		loop = p_loop


## Level over time: attack, exponential-like decay to `sustain`, release after the note's
## length (seconds; sustain 0..1).
class Env:
	extends RefCounted
	var attack: float
	var decay: float
	var sustain: float
	var release: float

	func _init(p_attack: float, p_decay: float, p_sustain: float, p_release: float) -> void:
		attack = maxf(p_attack, 0.001)
		decay = maxf(p_decay, 0.001)
		sustain = p_sustain
		release = maxf(p_release, 0.004)

	## Level at `t` seconds while the note is held.
	func held(t: float) -> float:
		if t < attack:
			return t / attack
		return sustain + (1.0 - sustain) * exp(-4.0 * (t - attack) / decay)

	## Level at `t` seconds of a note `length` seconds long.
	func at(t: float, length: float) -> float:
		if t < length:
			return held(t)
		var r: float = 1.0 - (t - length) / release
		return held(length) * r * r if r > 0.0 else 0.0


## How a note sounds.
class Voice:
	extends RefCounted
	var wave: StringName = &"triangle"
	var env: Env = null
	## Second oscillator, this many cents sharp (0 = none), at the same level.
	var detune_cents: float = 0.0
	## Vibrato: depth in cents, rate in Hz, starting after a delay (s).
	var vibrato_cents: float = 0.0
	var vibrato_hz: float = 5.0
	var vibrato_delay: float = 0.25
	## Share of a note's written length that is held (staccato < 1).
	var gate: float = 0.92

	func _init(p_wave: StringName, p_env: Env, p_detune: float = 0.0, p_vibrato: float = 0.0,
			p_gate: float = 0.92) -> void:
		wave = p_wave
		env = p_env
		detune_cents = p_detune
		vibrato_cents = p_vibrato
		gate = p_gate


var errors: Array[String] = []

var _tables: Dictionary[StringName, Array] = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(noise_seed: int) -> void:
	_rng.seed = noise_seed


## Frequency (Hz) of a note name such as "F#4" (A4 = 440 Hz); 0 and an error when unknown.
func freq(note: String) -> float:
	var step: String = note.left(-1)
	var octave: String = note.right(1)
	if not NOTE_STEPS.has(step) or not octave.is_valid_int():
		errors.append("unknown note '%s'" % note)
		return 0.0
	var midi: int = NOTE_STEPS[step] + 12 * (octave.to_int() + 1)
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)


static func samples(seconds: float) -> int:
	return roundi(seconds * float(RATE))


static func bus(seconds: float, loop: bool = false) -> Bus:
	return Bus.new(samples(seconds), loop)


# --- Sources ---

## Adds a note of `voice` at `start` (samples), held for `length` seconds, plus its release.
## `end_hz` > 0 slides the pitch there over the whole note (exponentially).
func tone(out: Bus, start: int, length: float, hz: float, voice: Voice, amp: float, end_hz: float = 0.0) -> void:
	_oscillator(out, start, length, hz, voice, amp, end_hz)
	if voice.detune_cents != 0.0:
		var ratio: float = pow(2.0, voice.detune_cents / 1200.0)
		_oscillator(out, start, length, hz * ratio, voice, amp * 0.7, end_hz * ratio)


func _oscillator(out: Bus, start: int, length: float, hz: float, voice: Voice, amp: float, end_hz: float) -> void:
	if hz <= 0.0:
		return
	var table: PackedFloat32Array = _table(voice.wave, maxf(hz, end_hz))
	var data: PackedFloat32Array = out.data
	var size: int = data.size()
	var count: int = samples(length + voice.env.release)
	if not out.loop:
		count = mini(count, size - start)
	var total: float = length + voice.env.release
	var slide: float = log(end_hz / hz) if end_hz > 0.0 else 0.0
	var phase: float = 0.0
	var level: float = 0.0
	var i: int = 0
	while i < count:
		var t: float = float(i) / float(RATE)
		var f: float = hz
		if slide != 0.0:
			f = hz * exp(slide * minf(t / total, 1.0))
		if voice.vibrato_cents > 0.0 and t > voice.vibrato_delay:
			var depth: float = voice.vibrato_cents * minf((t - voice.vibrato_delay) * 4.0, 1.0)
			f *= pow(2.0, depth * sin(TAU * voice.vibrato_hz * t) / 1200.0)
		var step: float = f * float(TABLE_SIZE) / float(RATE)
		var target: float = amp * voice.env.at(t + float(BLOCK) / float(RATE), length)
		var level_step: float = (target - level) / float(BLOCK)
		for j: int in mini(BLOCK, count - i):
			var index: int = int(phase)
			var a: float = table[index]
			level += level_step
			data[(start + i + j) % size] += level * (a + (table[index + 1] - a) * (phase - float(index)))
			phase += step
			if phase >= float(TABLE_SIZE):
				phase -= float(TABLE_SIZE)
		i += BLOCK
	out.data = data


## Adds noise through a resonant band-pass (`q` ~0.5 wide .. 4 narrow) whose centre slides
## from `hz` to `end_hz` over the note.
func noise(out: Bus, start: int, length: float, hz: float, end_hz: float, q: float, env: Env, amp: float) -> void:
	_noise(out, start, length, hz, end_hz, q, env, amp, false)


## The same through a low-pass at `hz` -> `end_hz`.
func rumble(out: Bus, start: int, length: float, hz: float, end_hz: float, env: Env, amp: float) -> void:
	_noise(out, start, length, hz, end_hz, 0.7, env, amp, true)


func _noise(out: Bus, start: int, length: float, hz: float, end_hz: float, q: float, env: Env, amp: float,
		low: bool) -> void:
	var data: PackedFloat32Array = out.data
	var size: int = data.size()
	var count: int = samples(length + env.release)
	if not out.loop:
		count = mini(count, size - start)
	var slide: float = log(end_hz / hz)
	var k: float = 1.0 / q
	var s1: float = 0.0
	var s2: float = 0.0
	var level: float = 0.0
	var i: int = 0
	while i < count:
		var t: float = float(i) / float(RATE)
		var f: float = hz * exp(slide * float(i) / float(count))
		# State-variable filter (trapezoidal), stable at any cutoff below Nyquist.
		var g: float = tan(PI * f / float(RATE))
		var a1: float = 1.0 / (1.0 + g * (g + k))
		var a2: float = g * a1
		var a3: float = g * a2
		var target: float = amp * env.at(t + float(BLOCK) / float(RATE), length)
		var level_step: float = (target - level) / float(BLOCK)
		for j: int in mini(BLOCK, count - i):
			var v3: float = _rng.randf_range(-1.0, 1.0) - s2
			var v1: float = a1 * s1 + a2 * v3
			var v2: float = s2 + a2 * s1 + a3 * v3
			s1 = 2.0 * v1 - s1
			s2 = 2.0 * v2 - s2
			level += level_step
			data[(start + i + j) % size] += level * (v2 if low else v1 * k)
		i += BLOCK
	out.data = data


## Adds one gliding voice: `pitch` and `level` are lists of points (seconds, Hz) and (seconds,
## 0..1), ascending in time; between two points the pitch slides evenly in octaves and the
## level in a straight line. `breath` 0..1 = how much of it is noise instead of `wave`. The
## line ends with the last level point (make it 0).
func line(out: Bus, start: int, pitch: Array, level: Array, wave: StringName, amp: float, breath: float = 0.0) -> void:
	var data: PackedFloat32Array = out.data
	var size: int = data.size()
	var top: float = 1.0
	for point: Vector2 in pitch:
		top = maxf(top, point.y)
	var table: PackedFloat32Array = _table(wave, top)
	var last: Vector2 = level[-1]
	var count: int = samples(last.x)
	if not out.loop:
		count = mini(count, size - start)
	var phase: float = 0.0
	var now: float = 0.0
	var i: int = 0
	while i < count:
		var t: float = float(i + BLOCK) / float(RATE)
		var step: float = _point_at(pitch, t, true) * float(TABLE_SIZE) / float(RATE)
		var level_step: float = (amp * _point_at(level, t, false) - now) / float(BLOCK)
		for j: int in mini(BLOCK, count - i):
			var index: int = int(phase)
			var a: float = table[index]
			var v: float = a + (table[index + 1] - a) * (phase - float(index))
			if breath > 0.0:
				v += (_rng.randf_range(-1.0, 1.0) - v) * breath
			now += level_step
			data[(start + i + j) % size] += now * v
			phase += step
			if phase >= float(TABLE_SIZE):
				phase -= float(TABLE_SIZE)
		i += BLOCK
	out.data = data


static func _point_at(points: Array, t: float, octaves: bool) -> float:
	var before: Vector2 = points[0]
	for point: Vector2 in points:
		if point.x >= t:
			if point.x <= before.x:
				return point.y
			var way: float = (t - before.x) / (point.x - before.x)
			if octaves:
				return before.y * pow(point.y / before.y, way)
			return lerpf(before.y, point.y, way)
		before = point
	return before.y


## Adds steady noise over a whole looping bus, without any seam: the filter runs one lap to
## settle and is written on the next. Band-pass at `hz`, or low-pass with `low`. `swell` and
## `sweep` = waves of the level and of the filter's pitch, each [whole cycles per loop,
## depth, phase in turns].
func hiss(out: Bus, hz: float, q: float, amp: float, low: bool = false, swell: Array[Array] = [],
		sweep: Array[Array] = []) -> void:
	var data: PackedFloat32Array = out.data
	var size: int = data.size()
	var white: PackedFloat32Array = PackedFloat32Array()
	white.resize(size)
	for i: int in size:
		white[i] = _rng.randf_range(-1.0, 1.0)
	var k: float = 1.0 / q
	var s1: float = 0.0
	var s2: float = 0.0
	for lap: int in 2:
		var i: int = 0
		while i < size:
			var way: float = float(i) / float(size)
			var g: float = tan(PI * hz * _waves(sweep, way) / float(RATE))
			var a1: float = 1.0 / (1.0 + g * (g + k))
			var a2: float = g * a1
			var a3: float = g * a2
			var level: float = amp * _waves(swell, way)
			var end: int = mini(i + BLOCK, size)
			var level_step: float = (amp * _waves(swell, float(end) / float(size)) - level) / float(end - i)
			for j: int in range(i, end):
				var v3: float = white[j] - s2
				var v1: float = a1 * s1 + a2 * v3
				var v2: float = s2 + a2 * s1 + a3 * v3
				s1 = 2.0 * v1 - s1
				s2 = 2.0 * v2 - s2
				if lap == 1:
					data[j] += level * (v2 if low else v1 * k)
				level += level_step
			i = end
	out.data = data


static func _waves(list: Array[Array], way: float) -> float:
	var out: float = 1.0
	for w: Array in list:
		out += float(w[1]) * sin(TAU * (float(w[0]) * way + float(w[2])))
	return maxf(out, 0.0)


## The wavetable of `wave` for notes up to `hz`: as many harmonics as fit under
## MAX_HARMONIC_HZ, each faded a little towards it (soft edges instead of ringing).
func _table(wave: StringName, hz: float) -> PackedFloat32Array:
	if not _tables.has(wave):
		_tables[wave] = _build_tables(wave)
	var limit: int = maxi(floori(MAX_HARMONIC_HZ / hz), 1)
	var best: int = 0
	for i: int in BANDS.size():
		if BANDS[i] <= limit:
			best = i
	return _tables[wave][best]


static func _build_tables(wave: StringName) -> Array:
	var out: Array = []
	for harmonics: int in BANDS:
		var table: PackedFloat32Array = PackedFloat32Array()
		table.resize(TABLE_SIZE + 1)
		var top: float = 0.0
		var weights: PackedFloat32Array = PackedFloat32Array()
		for h: int in range(1, harmonics + 1):
			weights.append(_harmonic(wave, h) * cos(0.5 * PI * float(h - 1) / float(harmonics + 1)))
		for i: int in TABLE_SIZE:
			var v: float = 0.0
			for h: int in weights.size():
				if weights[h] != 0.0:
					v += weights[h] * sin(TAU * float((h + 1) * i) / float(TABLE_SIZE))
			table[i] = v
			top = maxf(top, absf(v))
		for i: int in TABLE_SIZE:
			table[i] /= top
		table[TABLE_SIZE] = table[0]
		out.append(table)
	return out


static func _harmonic(wave: StringName, h: int) -> float:
	match wave:
		TRIANGLE:
			return 0.0 if h % 2 == 0 else (1.0 if h % 4 == 1 else -1.0) / float(h * h)
		SQUARE:
			return 0.0 if h % 2 == 0 else 1.0 / float(h)
		PULSE25:
			return sin(PI * 0.25 * float(h)) / float(h)
		PULSE12:
			return sin(PI * 0.125 * float(h)) / float(h)
		SAW:
			return 1.0 / float(h)
	return 1.0 if h == 1 else 0.0


# --- Processing ---

## Adds `source` times `gain` into `out` (same length).
static func mix(out: Bus, source: Bus, gain: float) -> void:
	var data: PackedFloat32Array = out.data
	var from: PackedFloat32Array = source.data
	for i: int in mini(data.size(), from.size()):
		data[i] += from[i] * gain
	out.data = data


## Echoes every `seconds`, each `feedback` times the last and darker; the first at `wet`.
static func echo(b: Bus, seconds: float, feedback: float, wet: float) -> void:
	var data: PackedFloat32Array = b.data
	var size: int = data.size()
	var delay: int = clampi(samples(seconds), 1, size - 1)
	var line: PackedFloat32Array = PackedFloat32Array()
	line.resize(size)
	var dark: float = 0.0
	# A ring needs its echoes from the end of the loop at the start: run it once to fill the
	# line, then again for the steady state.
	for lap: int in (3 if b.loop else 1):
		for i: int in size:
			var past: float = 0.0
			if i >= delay:
				past = line[i - delay]
			elif b.loop:
				past = line[size + i - delay]
			dark += (past - dark) * 0.55
			line[i] = data[i] + dark * feedback
	dark = 0.0
	for i: int in size:
		var j: int = i - delay
		if j < 0:
			if not b.loop:
				continue
			j += size
		data[i] += line[j] * wet
	b.data = data


## Soft room: four damped feedback delays, then two all-passes; `wet` added to the dry sound.
static func reverb(b: Bus, seconds: float, wet: float) -> void:
	var size: int = b.data.size()
	var sum: PackedFloat32Array = PackedFloat32Array()
	sum.resize(size)
	var dry: PackedFloat32Array = b.data
	for delay: int in [673, 797, 919, 1031]:
		var gain: float = pow(10.0, -3.0 * float(delay) / float(RATE) / seconds)
		var line: PackedFloat32Array = PackedFloat32Array()
		line.resize(delay)
		var dark: float = 0.0
		var at: int = 0
		for lap: int in (2 if b.loop else 1):
			var last: bool = lap == (1 if b.loop else 0)
			for i: int in size:
				var past: float = line[at]
				dark += (past - dark) * 0.45
				line[at] = dry[i] + dark * gain
				at += 1
				if at == delay:
					at = 0
				if last:
					sum[i] += past * 0.25
	for delay: int in [241, 83]:
		var line: PackedFloat32Array = PackedFloat32Array()
		line.resize(delay)
		var at: int = 0
		var source: PackedFloat32Array = sum.duplicate()
		for lap: int in (2 if b.loop else 1):
			for i: int in size:
				var past: float = line[at]
				var fed: float = source[i] + past * 0.6
				line[at] = fed
				sum[i] = past - fed * 0.6
				at += 1
				if at == delay:
					at = 0
	for i: int in size:
		dry[i] += sum[i] * wet
	b.data = dry


## A copy of `b` through a resonant band-pass that slides from `hz` to `end_hz`.
static func band(b: Bus, hz: float, end_hz: float, q: float) -> Bus:
	var size: int = b.data.size()
	var out: Bus = Bus.new(size, b.loop)
	var data: PackedFloat32Array = out.data
	var from: PackedFloat32Array = b.data
	var slide: float = log(end_hz / hz)
	var k: float = 1.0 / q
	var s1: float = 0.0
	var s2: float = 0.0
	var i: int = 0
	while i < size:
		var g: float = tan(PI * hz * exp(slide * float(i) / float(size)) / float(RATE))
		var a1: float = 1.0 / (1.0 + g * (g + k))
		var a2: float = g * a1
		var a3: float = g * a2
		for j: int in range(i, mini(i + BLOCK, size)):
			var v3: float = from[j] - s2
			var v1: float = a1 * s1 + a2 * v3
			var v2: float = s2 + a2 * s1 + a3 * v3
			s1 = 2.0 * v1 - s1
			s2 = 2.0 * v2 - s2
			data[j] = v1 * k
		i += BLOCK
	out.data = data
	return out


## Shakes the level `hz` times a second by `depth` (0..1).
static func tremble(b: Bus, hz: float, depth: float) -> void:
	var data: PackedFloat32Array = b.data
	for i: int in data.size():
		data[i] *= 1.0 - depth * (0.5 - 0.5 * cos(TAU * hz * float(i) / float(RATE)))
	b.data = data


## One-pole low-pass at `hz` (`poles` times).
static func lowpass(b: Bus, hz: float, poles: int = 1) -> void:
	var data: PackedFloat32Array = b.data
	var k: float = 1.0 - exp(-TAU * hz / float(RATE))
	for pole: int in poles:
		var y: float = 0.0
		if b.loop:
			for i: int in range(maxi(data.size() - RATE, 0), data.size()):
				y += (data[i] - y) * k
		for i: int in data.size():
			y += (data[i] - y) * k
			data[i] = y
	b.data = data


## Removes everything below about `hz`, the DC offset included.
static func highpass(b: Bus, hz: float) -> void:
	var data: PackedFloat32Array = b.data
	var k: float = 1.0 - exp(-TAU * hz / float(RATE))
	var y: float = 0.0
	if b.loop:
		for i: int in range(maxi(data.size() - RATE, 0), data.size()):
			y += (data[i] - y) * k
	for i: int in data.size():
		y += (data[i] - y) * k
		data[i] -= y
	b.data = data


## Rounds peaks over about `knee` off smoothly (never above 1).
static func soften(b: Bus, knee: float) -> void:
	var data: PackedFloat32Array = b.data
	for i: int in data.size():
		var v: float = data[i]
		var over: float = absf(v) - knee
		if over > 0.0:
			data[i] = signf(v) * (knee + (1.0 - knee) * tanh(over / (1.0 - knee)))
	b.data = data


## Fades a one-shot in over `in_s` and out over `out_s`, so it starts and ends at zero.
static func fade(b: Bus, in_s: float, out_s: float) -> void:
	var data: PackedFloat32Array = b.data
	var size: int = data.size()
	var n_in: int = maxi(samples(in_s), 1)
	var n_out: int = maxi(samples(out_s), 1)
	for i: int in mini(n_in, size):
		data[i] *= float(i) / float(n_in)
	for i: int in mini(n_out, size):
		data[size - 1 - i] *= float(i) / float(n_out)
	b.data = data


static func scale(b: Bus, gain: float) -> void:
	var data: PackedFloat32Array = b.data
	for i: int in data.size():
		data[i] *= gain
	b.data = data
