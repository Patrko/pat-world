extends RefCounted
## Measurements and limits for the generated audio (docs/SPEC.md 10.1). Nobody listens to
## the files when they are generated, so everything that can be measured is: format,
## length, peak, clipping, DC offset, clicks at the ends or at the loop point, loudness
## and harshness. Used by tools/gen_audio.gd (always after writing, or alone with --check)
## and by tests/game/test_audio_files.gd.

const Synth := preload("res://tools/audio/synth.gd")
const Wav := preload("res://tools/audio/wav.gd")
const AudioModule := preload("res://tools/audio/audio_module.gd")

const MAX_PEAK: float = 0.9
## Samples at or over this count as full scale; CLIP_RUN of them in a row is clipping, and
## so is any run of FLAT_RUN equal samples at the file's own peak.
const FULL_SCALE: float = 0.899
const CLIP_RUN: int = 3
const FLAT_RUN: int = 6
const MAX_DC: float = 0.01
## First and last sample of a one-shot.
const MAX_EDGE: float = 0.003
const MUSIC_SECONDS: Vector2 = Vector2(30.0, 60.0)
const EFFECT_MAX_SECONDS: float = 0.6
const JINGLE_MAX_SECONDS: float = 1.5
const AMBIENCE_SECONDS: Vector2 = Vector2(1.5, 8.0)
## The beds of ambience/.
const BED_SECONDS: Vector2 = Vector2(6.0, 12.0)
## Allowed to be longer than EFFECT_MAX_SECONDS (up to JINGLE_MAX_SECONDS).
const JINGLES: Array[String] = ["faint", "level_up", "quest_started", "quest_complete", "sleep", "boss_roar",
	"voice_cow", "voice_sheep", "voice_horse", "hurt_horse", "animal_hearts", "egg_hatch", "fish_catch", "treasure", "tree_fall",
	"break_wood", "break_stone", "break_metal", "craft_furnace", "craft_fire", "craft_cauldron", "sprinkler", "bees", "cannon",
	"alarm_bell", "teleport", "explosion", "fire_burst", "staff_ice", "slam", "meteor_fall", "meteor_hit", "potion_start",
	"potion_end", "golem_smash", "golem_quake", "wraith_touch", "dragon_growl", "dragon_tail", "dragon_breath", "dragon_takeoff",
	"dragon_land", "fire_out", "fire_lit", "elite_near", "golden_away", "heat_warning", "gift_liked", "heart_gained", "job_done",
	"ping", "update_offered", "friend_joined", "friend_left"]
## The few that take their time: once a night, once a fight, or far away.
const LONG_MAX_SECONDS: float = 3.5
const LONG: Array[String] = ["thunder_near", "thunder_far", "star_shower", "blood_moon_coming", "horn", "blood_moon_survived",
	"dragon_roar", "dragon_death"]## Most the loudest and the quietest music track may differ.
const MUSIC_SPREAD_DB: float = 3.0
## Loudest 50 ms of an effect relative to the RMS of the music.
const EFFECT_DB: Vector2 = Vector2(-14.0, 6.0)
## Loudest 50 ms of a bed: under the music at any moment.
const BED_DB: Vector2 = Vector2(-14.0, -1.0)
## Magnitude-weighted mean frequency; above these a sound gets shrill.
const MUSIC_MAX_CENTROID_HZ: float = 2000.0
const EFFECT_MAX_CENTROID_HZ: float = 3200.0
## A sample-to-sample jump over this in the middle of a track would be a click.
const MUSIC_MAX_STEP: float = 0.25
## Everything together; version 2.0 may add about 12 MB to the 12 MB before it.
const MAX_TOTAL_BYTES: int = 24000000
const FFT_SIZE: int = 1024
## At most this many FFT windows per file, spread evenly.
const FFT_WINDOWS: int = 60


## One file measured.
class Report:
	extends RefCounted
	var path: String = ""
	var bytes: int = 0
	var seconds: float = 0.0
	var peak: float = 0.0
	var rms: float = 0.0
	## Loudest RMS over 50 ms.
	var loudness: float = 0.0
	var dc: float = 0.0
	var centroid_hz: float = 0.0
	var loop: bool = false
	var max_step: float = 0.0
	## Typical (RMS) step from one sample to the next, and the step over the loop point.
	var typical_step: float = 0.0
	var seam_step: float = 0.0
	var problems: Array[String] = []

	func is_music() -> bool:
		return path.begins_with("music/")

	func is_bed() -> bool:
		return path.begins_with("ambience/")

	func id() -> String:
		return path.get_file().get_basename()


## Measures the WAV file `full_path`; `path` is its name relative to the audio folder.
static func measure(full_path: String, path: String) -> Report:
	var r: Report = Report.new()
	r.path = path
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(full_path)
	r.bytes = bytes.size()
	if bytes.is_empty():
		r.problems.append("missing or empty")
		return r
	var wav: Wav.Decoded = Wav.decode(bytes)
	if not wav.error.is_empty():
		r.problems.append(wav.error)
		return r
	if wav.rate != Synth.RATE or wav.channels != 1 or wav.bits != 16:
		r.problems.append("format %d Hz, %d channel(s), %d bit" % [wav.rate, wav.channels, wav.bits])
	var data: PackedFloat32Array = wav.samples
	r.seconds = float(data.size()) / float(Synth.RATE)
	r.loop = wav.loop
	_levels(data, r)
	r.loudness = AudioModule.loudness(data)
	r.centroid_hz = centroid(data)
	_judge(data, r)
	return r


static func _levels(data: PackedFloat32Array, r: Report) -> void:
	var sum: float = 0.0
	var squares: float = 0.0
	var steps: float = 0.0
	var last: float = data[0]
	for v: float in data:
		sum += v
		squares += v * v
		r.peak = maxf(r.peak, absf(v))
		var step: float = v - last
		steps += step * step
		r.max_step = maxf(r.max_step, absf(step))
		last = v
	r.dc = sum / float(data.size())
	r.rms = sqrt(squares / float(data.size()))
	r.typical_step = sqrt(steps / float(data.size()))
	r.seam_step = absf(data[0] - data[data.size() - 1])


static func _judge(data: PackedFloat32Array, r: Report) -> void:
	if r.peak > MAX_PEAK:
		r.problems.append("peak %.3f" % r.peak)
	if r.peak < 0.02:
		r.problems.append("nearly silent (peak %.3f)" % r.peak)
	var run: int = 0
	var flat: int = 0
	var last: float = 0.0
	for v: float in data:
		run = run + 1 if absf(v) >= FULL_SCALE else 0
		flat = flat + 1 if v == last and absf(v) >= r.peak * 0.999 else 0
		last = v
		if run >= CLIP_RUN or flat >= FLAT_RUN:
			r.problems.append("clipped")
			break
	if absf(r.dc) >= MAX_DC:
		r.problems.append("DC offset %.4f" % r.dc)
	if r.is_music():
		_range(r, "length (s)", r.seconds, MUSIC_SECONDS.x, MUSIC_SECONDS.y)
		_range(r, "centroid (Hz)", r.centroid_hz, 0.0, MUSIC_MAX_CENTROID_HZ)
		_range(r, "largest step", r.max_step, 0.0, MUSIC_MAX_STEP)
		if not r.loop:
			r.problems.append("does not loop")
	else:
		_range(r, "centroid (Hz)", r.centroid_hz, 0.0, EFFECT_MAX_CENTROID_HZ)
		if r.loop:
			var seconds: Vector2 = BED_SECONDS if r.is_bed() else AMBIENCE_SECONDS
			_range(r, "length (s)", r.seconds, seconds.x, seconds.y)
		else:
			var most: float = LONG_MAX_SECONDS if LONG.has(r.id()) else JINGLE_MAX_SECONDS if JINGLES.has(r.id()) else EFFECT_MAX_SECONDS
			_range(r, "length (s)", r.seconds, 0.03, most)
			_range(r, "first sample", absf(data[0]), 0.0, MAX_EDGE)
			_range(r, "last sample", absf(data[data.size() - 1]), 0.0, MAX_EDGE)
	if r.loop:
		_range(r, "jump at the loop point", r.seam_step, 0.0, r.typical_step)


static func _range(r: Report, what: String, value: float, low: float, high: float) -> void:
	if value < low or value > high:
		r.problems.append("%s %.4f outside %.4f..%.4f" % [what, value, low, high])


## Problems of the set as a whole: music tracks against each other, effects against the
## music, the total size.
static func judge_all(reports: Array[Report]) -> Array[String]:
	var out: Array[String] = []
	var total: int = 0
	var low: float = INF
	var high: float = 0.0
	for r: Report in reports:
		total += r.bytes
		if r.is_music():
			low = minf(low, r.rms)
			high = maxf(high, r.rms)
	if total > MAX_TOTAL_BYTES:
		out.append("%d bytes in total, more than %d" % [total, MAX_TOTAL_BYTES])
	if high <= 0.0:
		out.append("no music")
		return out
	if linear_to_db(high / low) > MUSIC_SPREAD_DB:
		out.append("music tracks differ by %.1f dB" % linear_to_db(high / low))
	var music: float = sqrt(low * high)
	for r: Report in reports:
		if r.is_music() or r.loudness <= 0.0:
			continue
		var db: float = linear_to_db(r.loudness / music)
		var limits: Vector2 = BED_DB if r.is_bed() else EFFECT_DB
		if db < limits.x or db > limits.y:
			out.append("%s is %.1f dB against the music" % [r.path, db])
	return out


## Magnitude-weighted mean frequency (Hz) over up to FFT_WINDOWS Hann windows.
static func centroid(data: PackedFloat32Array) -> float:
	var hop: int = maxi(ceili(float(data.size()) / float(FFT_WINDOWS)), FFT_SIZE >> 1)
	var weighted: float = 0.0
	var total: float = 0.0
	var start: int = 0
	while start < data.size():
		var re: PackedFloat32Array = PackedFloat32Array()
		var im: PackedFloat32Array = PackedFloat32Array()
		re.resize(FFT_SIZE)
		im.resize(FFT_SIZE)
		for i: int in mini(FFT_SIZE, data.size() - start):
			re[i] = data[start + i] * (0.5 - 0.5 * cos(TAU * float(i) / float(FFT_SIZE)))
		_fft(re, im)
		for i: int in range(1, FFT_SIZE >> 1):
			var magnitude: float = sqrt(re[i] * re[i] + im[i] * im[i])
			weighted += magnitude * float(i) * float(Synth.RATE) / float(FFT_SIZE)
			total += magnitude
		start += hop
	return weighted / total if total > 0.0 else 0.0


## In-place radix-2 FFT.
static func _fft(re: PackedFloat32Array, im: PackedFloat32Array) -> void:
	var n: int = re.size()
	var j: int = 0
	for i: int in range(1, n):
		var bit: int = n >> 1
		while j & bit:
			j ^= bit
			bit >>= 1
		j ^= bit
		if i < j:
			var t: float = re[i]
			re[i] = re[j]
			re[j] = t
	var size: int = 2
	while size <= n:
		var half: int = size >> 1
		for k: int in half:
			var wr: float = cos(-TAU * float(k) / float(size))
			var wi: float = sin(-TAU * float(k) / float(size))
			for a: int in range(k, n, size):
				var b: int = a + half
				var tr: float = re[b] * wr - im[b] * wi
				var ti: float = re[b] * wi + im[b] * wr
				re[b] = re[a] - tr
				im[b] = im[a] - ti
				re[a] += tr
				im[a] += ti
		size <<= 1
