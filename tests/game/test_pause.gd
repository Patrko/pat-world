extends TestCase
## Pausing (task 21): GameServer.paused stops the simulation without building up time,
## the Esc rules (PauseRules), and the PauseMenu off the tree with a PanelManager on a
## sample state and a fresh GameServer instance saving to a temporary folder.

const GameServerScript: GDScript = preload("res://src/game/autoload/game_server.gd")

var _root: String = ""
var _server: Node = null
var _manager: PanelManager = null
var _menu: PauseMenu = null
var _changes: Array[bool] = []


func before_each() -> void:
	_root = "user://_test_saves/pause_%d" % Time.get_ticks_usec()
	_server = GameServerScript.new()
	_server.set("store", SaveStore.new(_root))
	var state: GameState = MapFixture.grass_state(20, 20, 3)
	MapFixture.add_player(state, Vector2(168, 168))
	_manager = PanelManager.new()
	_manager.state_override = state
	_menu = PauseMenu.new()
	_menu.server = _server
	_menu.panel_manager = _manager
	_changes.clear()
	_menu.pause_changed.connect(func(p: bool) -> void: _changes.append(p))


func after_each() -> void:
	_menu.free()
	_manager.free()
	_server.free()
	_remove_tree(_root)
	DirAccess.remove_absolute(_root.get_base_dir()) # only when empty


static func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for dir_name: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(dir_name))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


func _tick() -> int:
	return (_server.get("state") as GameState).tick


func test_paused_server_does_not_step_or_build_up_time() -> void:
	_server.call("new_game", "", 1)
	var pre_steps: Array[int] = []
	_server.connect("pre_step", func() -> void: pre_steps.append(_tick()))
	_server.call("_process", 0.075)
	assert_eq(_tick(), 1)
	var fraction: float = _server.call("tick_fraction")
	assert_almost_eq(fraction, 0.5, 0.0001)
	_server.set("paused", true)
	for i: int in 50:
		_server.call("_process", 0.1)
	assert_eq(_tick(), 1, "no step while paused")
	assert_eq(pre_steps.size(), 1, "no pre_step while paused")
	assert_almost_eq(float(_server.call("tick_fraction")), fraction, 0.0001, "fraction holds still")
	_server.set("paused", false)
	_server.call("_process", 0.03)
	assert_eq(_tick(), 2, "resumes one step at a time: no burst of the paused time")
	_server.set("paused", true)
	_server.call("new_game", "", 2)
	assert_false(_server.get("paused"), "a new game starts unpaused")


func test_escape_rules() -> void:
	assert_eq(PauseRules.escape_action(false, true, false), PauseRules.CLOSE_PANEL)
	assert_eq(PauseRules.escape_action(false, false, false), PauseRules.PAUSE)
	assert_eq(PauseRules.escape_action(true, false, false), PauseRules.RESUME)
	assert_eq(PauseRules.escape_action(true, false, true), PauseRules.BACK)
	assert_eq(PauseRules.quit_to_menu_text(true), "Save and quit to menu")
	assert_eq(PauseRules.quit_to_menu_text(false), "Quit to menu")


func test_escape_closes_a_panel_then_pauses_then_resumes() -> void:
	_server.call("new_game", "", 1)
	_manager.open(PanelRules.INVENTORY)
	assert_eq(_menu.handle_escape(), PauseRules.CLOSE_PANEL)
	assert_eq(_manager.open_panel(), PanelRules.NONE, "panel open: Esc closes it")
	assert_false(_menu.is_open(), "and does not pause")
	assert_false(_server.get("paused"))
	assert_eq(_menu.handle_escape(), PauseRules.PAUSE)
	assert_true(_menu.is_open(), "nothing open: Esc pauses")
	assert_true(_server.get("paused"), "the simulation stops")
	assert_true(_manager.suspended, "the panels ignore input")
	_menu.handle_action(PauseMenu.ACTION_SETTINGS)
	assert_eq(_menu.screen, PauseMenu.SCREEN_SETTINGS)
	assert_eq(_menu.handle_escape(), PauseRules.BACK, "settings: Esc goes back")
	assert_eq(_menu.screen, PauseMenu.SCREEN_PAUSE)
	assert_true(_server.get("paused"), "still paused")
	assert_eq(_menu.handle_escape(), PauseRules.RESUME)
	assert_false(_menu.is_open())
	assert_false(_server.get("paused"), "Esc again resumes")
	assert_false(_manager.suspended)
	assert_eq(_changes, [true, false] as Array[bool])


func test_difficulty_is_sent_when_the_menu_closes() -> void:
	_server.call("new_game", "", 1, Difficulty.HARD)
	var state: GameState = _server.get("state")
	assert_eq(state.world.events.difficulty, Difficulty.HARD, "chosen for the new world")
	_menu.pause()
	var button: Button = _menu.buttons[PauseMenu.ACTION_DIFFICULTY]
	assert_eq(button.text, "Hard")
	_menu.handle_action(PauseMenu.ACTION_DIFFICULTY)
	assert_eq([button.text, _menu.status_label.text], ["Crazy", PauseMenu.DIFFICULTY_TEXT])
	assert_true(_menu.difficulty_row.after_button.disabled, "nothing after Crazy")
	_menu.difficulty_row.before_button.pressed.emit()
	assert_eq([button.text, _menu.status_label.visible], ["Hard", false], "the arrows go both ways")
	assert_false(_menu.difficulty_row.after_button.disabled)
	_menu.difficulty_row.after_button.pressed.emit()
	assert_eq(button.text, "Crazy")
	_menu.resume()
	_server.call("_process", 0.06)
	assert_eq(state.world.events.difficulty, Difficulty.CRAZY)
	_menu.pause()
	for i: int in Difficulty.IDS.size():
		_menu.handle_action(PauseMenu.ACTION_DIFFICULTY)
	assert_false(_menu.status_label.visible, "once around: nothing changes")
	_menu.resume()


func test_save_shows_the_result() -> void:
	assert_true(_server.call("new_game", "Pause Test", 4))
	_menu.pause()
	assert_eq(_menu.world_label.text, "Pause Test")
	assert_false(_menu.buttons[PauseMenu.ACTION_SAVE].disabled)
	assert_eq(_menu.buttons[PauseMenu.ACTION_QUIT_TO_MENU].text, "Save and quit to menu")
	var before: int = (_server.get("store") as SaveStore).list_worlds()[0]["saved"]
	_menu.handle_action(PauseMenu.ACTION_SAVE)
	assert_eq(_menu.status_label.text, PauseMenu.SAVED_TEXT)
	assert_eq(_menu.status_label.theme_type_variation, &"LabelMuted")
	assert_true(int((_server.get("store") as SaveStore).list_worlds()[0]["saved"]) >= before)
	# Make the next save fail: a file where the world folder should be.
	var store: SaveStore = _server.get("store")
	store.delete_world("pause-test")
	var blocker: FileAccess = FileAccess.open(store.world_dir("pause-test"), FileAccess.WRITE)
	blocker.store_string("x")
	blocker.close()
	_menu.handle_action(PauseMenu.ACTION_SAVE)
	assert_true(_menu.status_label.text.begins_with("Save failed: "), _menu.status_label.text)
	assert_eq(_menu.status_label.theme_type_variation, &"LabelWarning")
	_menu.handle_action(PauseMenu.ACTION_QUIT_TO_MENU)
	assert_true(_menu.status_label.text.contains("Press again"), "failed save before quitting: asks again")
	assert_true(_menu.is_open(), "still in the pause menu")
	DirAccess.remove_absolute(store.world_dir("pause-test"))


func test_unsaved_game_cannot_save() -> void:
	_server.call("new_game", "", 1)
	_menu.pause()
	assert_true(_menu.buttons[PauseMenu.ACTION_SAVE].disabled, "no slot: Save off")
	assert_eq(_menu.world_label.text, PauseMenu.UNSAVED_TEXT)
	assert_eq(_menu.buttons[PauseMenu.ACTION_QUIT_TO_MENU].text, "Quit to menu")
