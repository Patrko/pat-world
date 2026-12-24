extends TestCase
## The generated audio in assets/audio/ (tools/gen_audio.gd, task 25): every file within
## AudioCheck's limits, matching the manifest and the ids the game uses, and imported the
## way the game needs it (music loops exactly and is compressed, effects do not loop).

const AudioCheck := preload("res://tools/audio/audio_check.gd")
const AudioModule := preload("res://tools/audio/audio_module.gd")
const AudioFile := preload("res://tools/audio/audio_file.gd")
const Synth := preload("res://tools/audio/synth.gd")
const Wav := preload("res://tools/audio/wav.gd")
const ROOT: String = "res://assets/audio/"


static func _manifest() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "manifest.json"))
	return (parsed as Dictionary)["files"] if parsed is Dictionary else {}


func test_every_file_is_within_the_limits() -> void:
	var reports: Array[AudioCheck.Report] = []
	var files: Dictionary = _manifest()
	assert_true(files.size() >= 50, "%d files" % files.size())
	for path: String in files:
		var r: AudioCheck.Report = AudioCheck.measure(ROOT + path, path)
		assert_true(r.problems.is_empty(), "%s: %s" % [path, ", ".join(r.problems)])
		var entry: Dictionary = files[path]
		assert_almost_eq(r.seconds, float(entry["length_s"]), 0.001, path)
		assert_almost_eq(r.peak, float(entry["peak"]), 0.001, path)
		assert_eq(r.loop, entry["loop"], path)
		reports.append(r)
	for problem: String in AudioCheck.judge_all(reports):
		fail(problem)


## The ids in SoundBank and the files are the same set, both ways.
func test_the_game_and_the_files_agree() -> void:
	var used: Array[String] = []
	for track: StringName in SoundBank.TRACKS:
		used.append(SoundBank.track_path(track).trim_prefix(ROOT))
	for bed: StringName in SoundBank.BEDS:
		used.append("ambience/%s.wav" % bed)
	for effect: StringName in SoundBank.EFFECTS:
		for path: String in SoundBank.effect_paths(effect):
			used.append(path.trim_prefix(ROOT))
	var files: Dictionary = _manifest()
	for path: String in used:
		assert_true(files.has(path), "%s is generated" % path)
	for path: String in files:
		assert_true(used.has(path), "%s is used" % path)


func test_import_settings_are_applied() -> void:
	for track: StringName in SoundBank.TRACKS:
		var stream: AudioStreamWAV = SoundBank.track(track) as AudioStreamWAV
		if not assert_not_null(stream, String(track)):
			continue
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loops" % track)
		assert_eq(stream.format, AudioStreamWAV.FORMAT_QOA, "%s is compressed" % track)
		assert_false(stream.stereo)
	for bed: StringName in SoundBank.BEDS:
		var stream: AudioStreamWAV = SoundBank.bed(bed) as AudioStreamWAV
		assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loops" % bed)
		assert_eq(stream.format, AudioStreamWAV.FORMAT_QOA, "%s is compressed" % bed)
	for effect: StringName in SoundBank.EFFECTS:
		for stream: AudioStreamWAV in SoundBank.effect(effect):
			assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD if SoundBank.LOOPING.has(effect)
					else AudioStreamWAV.LOOP_DISABLED, String(effect))
			assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS, String(effect))


## The engine's own playback over the loop point: a lap is exactly the written length and
## nothing jumps.
func test_music_loops_without_a_seam() -> void:
	for track: StringName in SoundBank.TRACKS:
		var stream: AudioStreamWAV = SoundBank.track(track) as AudioStreamWAV
		var lap: float = float(stream.loop_end - stream.loop_begin) / float(stream.mix_rate)
		var around: PackedVector2Array = _mix(stream, lap - 0.5, 1.0)
		var start: PackedVector2Array = _mix(stream, 0.1, 0.3)
		var most: float = 0.0
		for i: int in range(1, around.size()):
			most = maxf(most, absf(around[i].x - around[i - 1].x))
		assert_true(most < AudioCheck.MUSIC_MAX_STEP, "%s: largest step at the seam %.3f" % [track, most])
		# 0.5 s before the end plus 0.6 s on is 0.1 s into the next lap.
		var offset: int = roundi(0.6 * AudioServer.get_mix_rate())
		var error: float = 0.0
		var power: float = 0.0
		for i: int in start.size():
			error += pow(around[offset + i].x - start[i].x, 2.0)
			power += pow(start[i].x, 2.0)
		assert_true(power > 0.0 and error / power < 0.05, "%s: the second lap starts like the first (%.4f)"
				% [track, error / maxf(power, 0.000001)])


## The generator makes the same bytes as the files hold, whenever it runs: three sounds of
## every module are made again.
func test_the_generator_repeats_itself() -> void:
	for name: String in ["effects", "effects_life", "effects_build", "effects_fight", "effects_world"]:
		var module: AudioModule = (load("res://tools/audio/%s.gd" % name) as GDScript).new()
		for i: int in [0, module.jobs.size() / 2, module.jobs.size() - 1]:
			var made: AudioFile = module.jobs[i].call()
			assert_true(FileAccess.get_file_as_bytes(ROOT + made.path) == Wav.encode(made.samples, Synth.RATE, made.loop),
					"%s is the same again" % made.path)


static func _mix(stream: AudioStream, from: float, seconds: float) -> PackedVector2Array:
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	playback.start(from)
	var out: PackedVector2Array = playback.mix_audio(1.0, roundi(seconds * AudioServer.get_mix_rate()))
	playback.stop()
	return out
