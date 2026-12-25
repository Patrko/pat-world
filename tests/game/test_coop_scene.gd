extends TestCase
## Runs the cases of coop_scene_cases.gd (the game scene as a co-op client's screen) and
## hud_scene_cases.gd in a
## Godot of their own, because they need a running scene tree (run_scene_cases.gd), and
## reports each one that failed.

const RUNNER: String = "tests/game/run_scene_cases.gd"


func test_the_game_scene_of_a_client() -> void:
	var log_path: String = OS.get_temp_dir().path_join("pat_scene_cases_%d.log" % OS.get_process_id())
	var code: int = OS.execute(OS.get_executable_path(), ["--headless", "--path",
			ProjectSettings.globalize_path("res://"), "--log-file", log_path, "-s", RUNNER])
	var text: String = FileAccess.get_file_as_string(log_path)
	DirAccess.remove_absolute(log_path)
	for line: String in text.split("\n"):
		if line.begins_with("FAIL "):
			fail(line.strip_edges())
	assert_true(text.contains(" passed, 0 failed"), "the cases ran to the end")
	assert_eq(code, 0)
