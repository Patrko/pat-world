extends TestCase
## Runs update_flow_cases.gd in a Godot of its own (run_update_flow.gd): the cases need
## frames and a scene tree. Reports each one that failed.

const RUNNER: String = "tests/update/run_update_flow.gd"


func test_the_update_against_a_local_server() -> void:
	var log_path: String = OS.get_temp_dir().path_join("pat_update_flow_%d.log" % OS.get_process_id())
	var code: int = OS.execute(OS.get_executable_path(), ["--headless", "--path",
			ProjectSettings.globalize_path("res://"), "--log-file", log_path, "-s", RUNNER])
	var text: String = FileAccess.get_file_as_string(log_path)
	DirAccess.remove_absolute(log_path)
	for line: String in text.split("\n"):
		if line.begins_with("FAIL ") or line.contains("SCRIPT ERROR"):
			fail(line.strip_edges())
	assert_true(text.contains(" passed, 0 failed"), "the cases ran to the end")
	assert_eq(code, 0)
