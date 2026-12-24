extends TestCase
## GameServer worlds (task 20): new_game with a slot, save_now, load_world (and its
## failures), autosave at dawn and after sleeping, world_loaded / world_saved signals.
## Fresh GameServer instances (not the autoload) with a SaveStore on a temporary folder.

const GameServerScript: GDScript = preload("res://src/game/autoload/game_server.gd")

var _root: String = ""
var _servers: Array[Node] = []
var _signals: Array = []


func before_each() -> void:
	_root = "user://_test_saves/server_%d" % Time.get_ticks_usec()
	_signals = []


func after_each() -> void:
	for server: Node in _servers:
		server.free()
	_servers.clear()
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


func _server() -> Node:
	var server: Node = GameServerScript.new()
	server.set("store", SaveStore.new(_root))
	server.connect("world_loaded", func(slug: String) -> void: _signals.append(["world_loaded", slug]))
	server.connect("world_saved", func(ok: bool, reason: String) -> void: _signals.append(["world_saved", ok, reason]))
	_servers.append(server)
	return server


static func _state(server: Node) -> GameState:
	return server.get("state")


static func _store(server: Node) -> SaveStore:
	return server.get("store")


static func _text(state: GameState) -> String:
	return JSON.stringify(state.to_dict(), "", true, true)


func test_new_game_gets_a_slot_and_is_saved() -> void:
	var server: Node = _server()
	assert_true(server.call("new_game", "  My World ", 5))
	assert_eq(server.get("current_world_slug"), "my-world")
	assert_eq(server.get("current_world_name"), "My World")
	assert_eq(_signals, [["world_loaded", "my-world"], ["world_saved", true, ""]])
	var worlds: Array[Dictionary] = _store(server).list_worlds()
	assert_eq(worlds.size(), 1)
	assert_eq([worlds[0]["slug"], worlds[0]["world_name"], worlds[0]["seed"], worlds[0]["day"]],
			["my-world", "My World", 5, 1])
	assert_true(int(worlds[0]["created"]) > 0 and int(worlds[0]["saved"]) >= int(worlds[0]["created"]),
			"timestamps")
	var other: Node = _server()
	other.call("new_game", "My World", 6)
	assert_eq(other.get("current_world_slug"), "my-world-2", "a second world with the same name")


func test_unsaved_game_never_saves() -> void:
	var server: Node = _server()
	assert_true(server.call("new_game", "", 5))
	assert_eq(server.get("current_world_slug"), "")
	assert_false(server.call("save_now"), "no slot")
	assert_eq(_signals, [["world_loaded", ""], ["world_saved", false, "this game has no save slot"]])
	_signals.clear()
	_state(server).clock.tick_in_day = ClockState.TICKS_PER_DAY - 1
	server.call("_process", 0.05)
	assert_eq(_state(server).clock.phase(), ClockState.PHASE_DAWN)
	assert_eq(_signals, [], "no autosave without a slot")
	assert_false(DirAccess.dir_exists_absolute(_root), "nothing written")


func test_save_then_load_restores_the_game() -> void:
	var server: Node = _server()
	server.call("new_game", "Round Trip", 9)
	var state: GameState = _state(server)
	state.players[1].inventory.set_slot(3, ItemStack.new(&"wood", 17))
	for i: int in 30:
		server.call("_process", 0.05)
	assert_true(server.call("save_now"))
	var saved_text: String = _text(state)

	var loader: Node = _server()
	loader.call("new_game", "", 1)
	server.call("_process", 0.05) # the original moves on; the save does not
	_signals.clear()
	loader.call("_process", 0.03)
	assert_true(loader.call("tick_fraction") > 0.0)
	assert_true(loader.call("load_world", "round-trip"), str(loader.get("last_load_error")))
	assert_eq(_signals, [["world_loaded", "round-trip"]])
	assert_eq(loader.get("current_world_slug"), "round-trip")
	assert_eq(loader.get("current_world_name"), "Round Trip")
	assert_eq(loader.call("tick_fraction"), 0.0, "accumulator reset on load")
	assert_eq(_text(_state(loader)), saved_text, "the saved game")
	assert_eq(_state(loader).players[1].inventory.get_slot(3).count, 17)
	loader.call("_process", 0.05)
	assert_eq(_state(loader).tick, 31, "runs on from the save")


func test_load_failures_keep_the_current_game() -> void:
	var server: Node = _server()
	server.call("new_game", "", 3)
	var running: GameState = _state(server)
	var store: SaveStore = _store(server)
	assert_false(server.call("load_world", "missing"))
	assert_true(str(server.get("last_load_error")).contains("not found"))
	store.write("corrupt", "{\"version\": 2, \"world\": {")
	assert_false(server.call("load_world", "corrupt"))
	assert_true(str(server.get("last_load_error")).contains("corrupt"))
	var newer: Dictionary = SaveFormat.to_dict(GameState.create(3), SaveInfo.new())
	newer["version"] = GameState.VERSION + 1
	store.write("future", JSON.stringify(newer))
	assert_false(server.call("load_world", "future"))
	assert_true(str(server.get("last_load_error")).contains("newer version"))
	assert_true(_state(server) == running, "the running game is kept")
	assert_eq(server.get("current_world_slug"), "")
	assert_eq(_signals, [["world_loaded", ""]], "no world_loaded for a failed load")


## The "Autosave every" setting: minutes of play since the last save, whoever made it.
func test_autosave_after_some_minutes_of_play() -> void:
	var server: Node = _server()
	server.call("new_game", "Timer", 4)
	server.set("autosave_minutes", 5)
	var steps: int = 5 * 60 * ClockState.TICKS_PER_SECOND
	_signals.clear()
	server.set("_steps_since_save", steps - 2)
	server.call("_process", 0.05)
	assert_eq(_signals, [], "a step too early")
	server.set("paused", true)
	for i: int in 5:
		server.call("_process", 0.05)
	assert_eq(_signals, [], "a paused game does not count")
	server.set("paused", false)
	server.call("_process", 0.05)
	assert_eq(_signals, [["world_saved", true, ""]])
	assert_eq(SaveFormat.decode(_store(server).read("timer")).state.tick, _state(server).tick, "after the step")
	server.call("_process", 0.05)
	assert_eq(_signals.size(), 1, "the time starts again")
	server.set("_steps_since_save", steps - 1)
	server.call("save_now")
	server.call("_process", 0.05)
	assert_eq(_signals.size(), 2, "saving by hand starts it again too")
	var unsaved: Node = _server()
	unsaved.call("new_game", "", 4)
	unsaved.set("_steps_since_save", steps * 2)
	_signals.clear()
	unsaved.call("_process", 0.05)
	assert_eq(_signals, [], "a game without a slot is never saved")


func test_autosave_at_dawn_after_the_step() -> void:
	var server: Node = _server()
	server.call("new_game", "Dawn", 4)
	_signals.clear()
	var state: GameState = _state(server)
	state.clock.tick_in_day = ClockState.TICKS_PER_DAY - 2
	var seen: Array = []
	server.connect("phase_changed", func(phase: StringName) -> void:
		seen.append(["phase_changed", phase, _signals.size()]))
	server.call("_process", 0.05)
	assert_eq(_signals, [], "not dawn yet")
	server.call("_process", 0.05)
	assert_eq(_signals, [["world_saved", true, ""]], "saved at dawn")
	assert_eq(seen, [["phase_changed", ClockState.PHASE_DAWN, 0]], "after the step's events")
	var saved: SaveFormat.LoadResult = SaveFormat.decode(_store(server).read("dawn"))
	assert_eq(saved.state.tick, state.tick, "the save holds the finished step")
	assert_eq(saved.state.clock.day, 2)
	server.call("_process", 0.05)
	assert_eq(_signals.size(), 1, "once per dawn")


func test_autosave_after_sleeping() -> void:
	var server: Node = _server()
	server.call("new_game", "Sleepy", 4)
	_signals.clear()
	var slept: Array[GameEvent] = [GameEvent.new(&"slept", {"day": 2}, 1)]
	server.call("_dispatch", slept)
	assert_eq(_signals, [], "waits for the end of a step")
	server.call("_process", 0.05)
	assert_eq(_signals, [["world_saved", true, ""]])


func test_load_reports_dropped_content() -> void:
	var server: Node = _server()
	server.call("new_game", "Old Content", 2)
	_state(server).players[1].inventory.set_slot(5, ItemStack.new(&"removed_item", 3))
	server.call("save_now")
	var loader: Node = _server()
	var events: Array = []
	loader.connect("event", func(e: GameEvent) -> void: events.append([e.type, e.data.get("id")]))
	_signals.clear()
	assert_true(loader.call("load_world", "old-content"))
	assert_eq(_signals, [["world_loaded", "old-content"]])
	assert_eq(events, [[SaveSanitizer.EVENT, "removed_item"]], "warning on `event`")
	var warnings: Array[GameEvent] = loader.get("load_warnings")
	assert_eq(warnings.size(), 1)
	assert_null(_state(loader).players[1].inventory.get_slot(5))


# --- closing (task 22) -------------------------------------------------------------------

func test_close_game_drops_the_game() -> void:
	var server: Node = _server()
	server.call("new_game", "Closed", 4)
	server.set("paused", true)
	assert_true(server.call("needs_save_on_quit"), "a saved world runs")
	server.call("close_game")
	assert_null(_state(server), "no state")
	assert_eq([server.get("current_world_slug"), server.get("current_world_name"), server.get("paused")],
			["", "", false])
	assert_false(server.call("needs_save_on_quit"))
	_signals.clear()
	server.call("_process", 1.0)
	assert_false(server.call("save_now"), "nothing to save")
	assert_eq(_signals, [["world_saved", false, "no game running"]])
	server.call("close_game") # no game: nothing happens
	assert_true(server.call("load_world", "closed"), "the world is still on disk")
	assert_eq(_state(server).world.seed, 4)


func test_window_close_saves_a_world_with_a_slot() -> void:
	var server: Node = _server()
	server.call("new_game", "Closing", 8)
	for i: int in 25:
		server.call("_process", 0.05)
	_signals.clear()
	server.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(_signals, [["world_saved", true, ""]], "saved on window close")
	var text: String = _store(server).read("closing")
	assert_eq(SaveFormat.decode(text).state.tick, 25, "with the latest tick")


func test_window_close_without_a_slot_saves_nothing() -> void:
	var server: Node = _server()
	server.call("new_game", "", 8)
	assert_false(server.call("needs_save_on_quit"), "dev runs quit the normal way")
	_signals.clear()
	server.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(_signals, [], "no save attempt")
	assert_false(DirAccess.dir_exists_absolute(_root), "nothing written")
