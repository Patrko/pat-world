extends "res://tests/run_tests.gd"
## Runs coop_scene_cases.gd and hud_scene_cases.gd, test cases that need nodes inside a real scene tree (run_tests.gd
## runs its cases before the tree has started). test_coop_scene.gd starts it, so the usual
## test run includes these cases; by hand:
##   tools/godot.sh --headless --path . -s tests/game/run_scene_cases.gd [-- --filter=<substring>]
## Output and exit code as run_tests.gd.

const CASES: Array[String] = ["res://tests/game/coop_scene_cases.gd", "res://tests/game/hud_scene_cases.gd"]


func _initialize() -> void:
	_run_in_tree.call_deferred()


func _run_in_tree() -> void:
	var filter: String = ""
	for arg: String in OS.get_cmdline_user_args():
		filter = arg.trim_prefix("--filter=")
	OS.add_logger(_capture)
	for path: String in CASES:
		_run_file(path, filter)
	OS.remove_logger(_capture)
	print("")
	print("%d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 and _passed > 0 else 1)
