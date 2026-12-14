extends SceneTree
## Headless test runner.
##
## Usage (from the project root):
##   tools/godot.sh --headless --path . -s tests/run_tests.gd
##   tools/godot.sh --headless --path . -s tests/run_tests.gd -- --filter=<substring>
##
## Finds res://tests/**/test_*.gd, runs every method named test_* on a fresh instance
## of its script (which must extend TestCase), prints one line per test and a summary,
## and quits with exit code 0 when everything passed, 1 otherwise.
## The filter keeps tests whose id "<path>::<method>" contains the substring; test files
## that fail to load are always reported, whatever the filter.
## A test also fails when an engine or script error is logged while it runs.
## Test files use `extends TestCase`, which needs the global class cache in .godot/:
## on a fresh clone run `tools/godot.sh --headless --path . --import` once first.

const TESTS_ROOT: String = "res://tests"
const CLASS_CACHE_PATH: String = "res://.godot/global_script_class_cache.cfg"
const TestCaseScript: GDScript = preload("res://tests/test_case.gd")


## Collects errors logged by the engine (script errors, push_error, engine errors)
## so the runner can attribute them to the test or file being loaded.
class ErrorCapture extends Logger:
	var _mutex: Mutex = Mutex.new()
	var _errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var text: String = rationale if not rationale.is_empty() else code
		_mutex.lock()
		_errors.append("%s (%s:%d)" % [text, file, line])
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func clear() -> void:
		_mutex.lock()
		_errors.clear()
		_mutex.unlock()

	## Returns the errors logged since the last take()/clear() and clears them.
	func take() -> Array[String]:
		_mutex.lock()
		var result: Array[String] = _errors.duplicate()
		_errors.clear()
		_mutex.unlock()
		return result


var _capture: ErrorCapture = ErrorCapture.new()
var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	quit(_run())


func _run() -> int:
	var filter: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			filter = arg.trim_prefix("--filter=")
		else:
			printerr("Unknown argument: %s (supported: --filter=<substring>)" % arg)
			return 1

	if not FileAccess.file_exists(CLASS_CACHE_PATH):
		printerr("Global class cache missing (%s). Run `tools/godot.sh --headless --path . --import` first." % CLASS_CACHE_PATH)
		return 1

	var files: Array[String] = []
	_find_test_files(TESTS_ROOT, files)
	files.sort()

	OS.add_logger(_capture)
	for path: String in files:
		_run_file(path, filter)
	OS.remove_logger(_capture)

	print("")
	print("%d passed, %d failed" % [_passed, _failed])
	if _passed + _failed == 0:
		print("No tests ran%s." % ("" if filter.is_empty() else " (filter \"%s\" matched nothing)" % filter))
	return 0 if _failed == 0 else 1


func _find_test_files(dir_path: String, out: Array[String]) -> void:
	for file_name: String in DirAccess.get_files_at(dir_path):
		var path: String = dir_path.path_join(file_name)
		if file_name.begins_with("test_") and file_name.get_extension() == "gd" \
				and path != TestCaseScript.resource_path:
			out.append(path)
	for sub_dir: String in DirAccess.get_directories_at(dir_path):
		if not sub_dir.begins_with("."):
			_find_test_files(dir_path.path_join(sub_dir), out)


func _run_file(path: String, filter: String) -> void:
	var shown_path: String = path.trim_prefix("res://")
	_capture.clear()
	var resource: Resource = load(path)
	var load_errors: Array[String] = _capture.take()
	var script: GDScript = resource as GDScript
	if script == null or not script.can_instantiate():
		_report_file_failure(shown_path, "failed to load/compile", load_errors)
		return
	if not _extends_test_case(script):
		_report_file_failure(shown_path, "does not extend TestCase", load_errors)
		return

	var seen: Dictionary[String, bool] = {}
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		if not method_name.begins_with("test_") or seen.has(method_name):
			continue
		seen[method_name] = true
		var test_id: String = "%s::%s" % [shown_path, method_name]
		if not filter.is_empty() and not test_id.contains(filter):
			continue
		var args: Array = method["args"]
		if not args.is_empty():
			_report(test_id, ["test methods must take no arguments"])
			continue
		_report(test_id, _run_test(script, method_name))


## Runs one test method on a fresh instance and returns its failure messages.
func _run_test(script: GDScript, method_name: String) -> Array[String]:
	_capture.clear()
	var instance: TestCaseScript = script.new()
	var problems: Array[String] = []

	instance.before_each()
	problems.append_array(_errors_as_failures(_capture.take()))
	if problems.is_empty() and not instance.has_failed():
		var result: Variant = instance.call(method_name)
		if typeof(result) == TYPE_OBJECT and result != null:
			var returned: Object = result
			if returned.get_class() == "GDScriptFunctionState":
				instance.fail("test used await; tests must be synchronous")
		problems.append_array(_errors_as_failures(_capture.take()))
	instance.after_each()
	problems.append_array(_errors_as_failures(_capture.take()))

	var failures: Array[String] = instance.get_failures().duplicate()
	failures.append_array(problems)
	return failures


func _extends_test_case(script: Script) -> bool:
	var current: Script = script
	while current != null:
		if current == TestCaseScript:
			return true
		current = current.get_base_script()
	return false


func _errors_as_failures(errors: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for error: String in errors:
		result.append("error logged: %s" % error)
	return result


func _report(test_id: String, failures: Array[String]) -> void:
	if failures.is_empty():
		_passed += 1
		print("PASS %s" % test_id)
	else:
		_failed += 1
		print("FAIL %s - %s" % [test_id, "; ".join(failures)])


func _report_file_failure(shown_path: String, reason: String, errors: Array[String]) -> void:
	_failed += 1
	var detail: String = reason
	if not errors.is_empty():
		detail += ": " + errors[0]
	print("FAIL %s - %s" % [shown_path, detail])
