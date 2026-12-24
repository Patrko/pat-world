extends SceneTree
## Runs every case_* method of update_flow_cases.gd one after the other, each on a fresh
## instance and in real frames (they may await). test_update_flow.gd starts it; by hand:
##   tools/godot.sh --headless --path . -s tests/update/run_update_flow.gd [-- --filter=<substring>]
## Output and exit code as run_tests.gd.

const CASES: String = "res://tests/update/update_flow_cases.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var filter: String = ""
	for arg: String in OS.get_cmdline_user_args():
		filter = arg.trim_prefix("--filter=")
	var script: GDScript = load(CASES) as GDScript
	var passed: int = 0
	var failed: int = 0
	for method: Dictionary in script.get_script_method_list():
		var method_name: String = method["name"]
		if not method_name.begins_with("case_") or not (filter.is_empty() or method_name.contains(filter)):
			continue
		var cases: TestCase = script.new()
		cases.before_each()
		@warning_ignore("redundant_await")
		await cases.call(method_name)
		cases.after_each()
		await process_frame
		if cases.has_failed():
			failed += 1
			print("FAIL %s - %s" % [method_name, "; ".join(cases.get_failures())])
		else:
			passed += 1
			print("PASS %s" % method_name)
	print("")
	print("%d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 and passed > 0 else 1)
