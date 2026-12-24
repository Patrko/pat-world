extends SceneTree
## Audio generator: composes every music loop and sound effect of the game with a small
## software synthesizer and writes them under res://assets/audio/ (music/, ambience/, sfx/) as 16-bit
## mono 22 050 Hz WAV, together with manifest.json.
##
## Usage (from the project root):
##   tools/godot.sh --headless --path . -s tools/gen_audio.gd             write and check
##   tools/godot.sh --headless --path . -s tools/gen_audio.gd -- --check  only check the files
## Then import: tools/godot.sh --headless --path . --import
##
## Deterministic: fixed noise seeds, no clock; two runs give byte-identical files. Each
## sound is rendered on a worker thread (about a minute in all). Prints a checklist with the
## measurements of every file (tools/audio/audio_check.gd holds the limits) and exits 0, or
## exits 1 if a module does not compile, a tune has a wrong note or bar, a file cannot
## be saved, any engine error was logged, or a file misses a limit.
##
## The melodies are written for this game (tools/audio/music.gd, music_lands.gd). Import
## settings: _import_settings() keeps the params that matter in each <file>.wav.import
## (loop mode, compression), which are committed; Godot fills in the rest.

const OUT_DIR: String = "res://assets/audio"
const MANIFEST: String = "manifest.json"

const Synth := preload("res://tools/audio/synth.gd")
const Wav := preload("res://tools/audio/wav.gd")
const AudioFile := preload("res://tools/audio/audio_file.gd")
const AudioModule := preload("res://tools/audio/audio_module.gd")
const AudioCheck := preload("res://tools/audio/audio_check.gd")
## Loaded at run time, so one that does not compile fails the run at once.
const MODULE_PATHS: Array[String] = [
	"res://tools/audio/music.gd", "res://tools/audio/effects.gd", "res://tools/audio/music_lands.gd",
	"res://tools/audio/effects_life.gd", "res://tools/audio/effects_build.gd", "res://tools/audio/effects_fight.gd",
	"res://tools/audio/effects_world.gd", "res://tools/audio/ambience.gd",
]

## ResourceImporterWAV values.
const LOOP_DISABLED: int = 1
const LOOP_FORWARD: int = 2
const COMPRESS_PCM: int = 0
const COMPRESS_QOA: int = 2

var _ok: bool = true
var _capture: ErrorCapture = ErrorCapture.new()
var _jobs: Array[Callable] = []
var _results: Array[AudioFile] = []


## Counts engine and script errors logged during the run (see gen_placeholder_art.gd).
class ErrorCapture extends Logger:
	var _mutex: Mutex = Mutex.new()
	var count: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		count += 1
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _init() -> void:
	OS.add_logger(_capture)
	var only_check: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--check":
			only_check = true
		else:
			_fail("unknown argument %s (supported: --check)" % arg)
	print("Audio generator -> %s%s" % [OUT_DIR, " (check only)" if only_check else ""])
	var paths: Array[String] = []
	if _ok:
		paths = _files_on_disk() if only_check else _generate()
	if _ok:
		_check(paths, not only_check)
	if _capture.count > 0:
		_fail("%d engine/script error(s) were logged (see above)" % _capture.count)
	OS.remove_logger(_capture)
	print("%d sounds, result: %s" % [paths.size(), "OK" if _ok else "FAILED"])
	quit(0 if _ok else 1)


func _fail(message: String) -> void:
	_ok = false
	printerr("ERROR: " + message)


## Renders and writes every sound; returns their paths relative to OUT_DIR.
func _generate() -> Array[String]:
	var modules: Array[AudioModule] = []
	for path: String in MODULE_PATHS:
		var script: GDScript = load(path) as GDScript
		if script == null or not script.can_instantiate():
			_fail("%s does not compile (see the errors above)" % path)
			continue
		var module: AudioModule = script.new() as AudioModule
		modules.append(module)
		_jobs.append_array(module.jobs)
	if not _ok:
		return []
	_results.resize(_jobs.size())
	var group: int = WorkerThreadPool.add_group_task(_run_job, _jobs.size(), -1, true, "audio")
	WorkerThreadPool.wait_for_group_task_completion(group)
	for module: AudioModule in modules:
		for e: String in module.errors:
			_fail(e)
	var paths: Array[String] = []
	for i: int in _results.size():
		var f: AudioFile = _results[i]
		if f == null:
			_fail("sound %d was not rendered" % i)
			continue
		if _save(f):
			paths.append(f.path)
	return paths


func _run_job(index: int) -> void:
	_results[index] = _jobs[index].call() as AudioFile


func _save(f: AudioFile) -> bool:
	var full: String = OUT_DIR.path_join(f.path)
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	var file: FileAccess = FileAccess.open(full, FileAccess.WRITE)
	if file == null:
		_fail("cannot save %s (%s)" % [full, error_string(FileAccess.get_open_error())])
		return false
	file.store_buffer(Wav.encode(f.samples, Synth.RATE, f.loop))
	file.close()
	return _import_settings(full + ".import", f)


## Makes the .import file ask for what the game needs: music and beds loop and are stored QOA
## compressed in memory (about a fifth of the PCM size), effects stay plain PCM. An
## existing file is only touched when a value differs, so Godot's own entries stay.
func _import_settings(path: String, f: AudioFile) -> bool:
	var wanted: Dictionary[String, Variant] = {
		"force/8_bit": false,
		"force/mono": false,
		"force/max_rate": false,
		"edit/trim": false,
		"edit/normalize": false,
		"edit/loop_mode": LOOP_FORWARD if f.loop else LOOP_DISABLED,
		"edit/loop_begin": 0,
		"edit/loop_end": -1,
		"compress/mode": COMPRESS_QOA if f.is_long() else COMPRESS_PCM,
	}
	var cfg: ConfigFile = ConfigFile.new()
	var changed: bool = false
	if FileAccess.file_exists(path):
		cfg.load(path)
	else:
		changed = true
		cfg.set_value("remap", "importer", "wav")
		cfg.set_value("remap", "type", "AudioStreamWAV")
	for key: String in wanted:
		if not cfg.has_section_key("params", key) or cfg.get_value("params", key) != wanted[key]:
			cfg.set_value("params", key, wanted[key])
			changed = true
	if changed and cfg.save(path) != OK:
		_fail("cannot save %s" % path)
		return false
	return true


static func _files_on_disk() -> Array[String]:
	var out: Array[String] = []
	for folder: String in ["music", "ambience", "sfx"]:
		for file: String in DirAccess.get_files_at(OUT_DIR.path_join(folder)):
			if file.get_extension() == "wav":
				out.append(folder.path_join(file))
	return out


## Measures every file, prints the checklist and (after generating) writes the manifest.
func _check(paths: Array[String], write_manifest: bool) -> void:
	var reports: Array[AudioCheck.Report] = []
	reports.resize(paths.size())
	var group: int = WorkerThreadPool.add_group_task(func(i: int) -> void:
		reports[i] = AudioCheck.measure(OUT_DIR.path_join(paths[i]), paths[i]), paths.size(), -1, true, "measure")
	WorkerThreadPool.wait_for_group_task_completion(group)
	print("      %-26s %7s %6s %7s %7s %8s %8s %9s" % ["file", "s", "peak", "rms dB", "loud dB", "dc", "centroid", "seam/step"])
	var total: int = 0
	for r: AudioCheck.Report in reports:
		total += r.bytes
		var seam: String = "%.4f/%.4f" % [r.seam_step, r.typical_step] if r.loop else "-"
		print("  [%s] %-26s %7.2f %6.3f %7.1f %7.1f %8.5f %5d Hz  %s" % ["x" if r.problems.is_empty() else "!", r.path,
				r.seconds, r.peak, linear_to_db(r.rms), linear_to_db(r.loudness), r.dc, roundi(r.centroid_hz), seam])
		for problem: String in r.problems:
			_fail("%s: %s" % [r.path, problem])
	for problem: String in AudioCheck.judge_all(reports):
		_fail(problem)
	print("  total %.2f MB of %.0f MB" % [float(total) / 1000000.0, float(AudioCheck.MAX_TOTAL_BYTES) / 1000000.0])
	if write_manifest:
		_write_manifest(reports)


func _write_manifest(reports: Array[AudioCheck.Report]) -> void:
	var files: Dictionary = {}
	for i: int in reports.size():
		var r: AudioCheck.Report = reports[i]
		files[r.path] = {
			"length_s": snappedf(r.seconds, 0.001),
			"peak": snappedf(r.peak, 0.001),
			"rms": snappedf(r.rms, 0.0001),
			"loop": r.loop,
			"purpose": _results[i].purpose,
		}
	var data: Dictionary = {
		"generator": "tools/gen_audio.gd",
		"root": OUT_DIR,
		"format": "WAV, 16-bit PCM, mono, %d Hz" % Synth.RATE,
		"files": files,
	}
	var file: FileAccess = FileAccess.open(OUT_DIR.path_join(MANIFEST), FileAccess.WRITE)
	if file == null:
		_fail("cannot save %s" % MANIFEST)
		return
	file.store_string(JSON.stringify(data, "  ", true) + "\n")
	file.close()
	print("  [x] %s" % MANIFEST)
