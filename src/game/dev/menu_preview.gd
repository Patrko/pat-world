extends Node
## Dev scenes for the task 21 screenshots of the main menu and the pause menu. Capture
## windowed with the capture tool, e.g.
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/menu_main.tscn --out=docs/screenshots/task21_menu.png --delay=1.0
## menu_main / menu_new_world / menu_load / menu_settings / menu_pause /
## menu_pause_settings.tscn only differ in `shot`. Saves go to a temporary SaveStore (removed again when the scene exits),
## so the real saves are never touched; the settings shown are the real ones (nothing
## is changed).
## - main, new_world, load, settings: three sample saves (two worlds and a broken one)
##   written from one generated world, then the main menu (as a child) on that screen;
##   the load screen selects the broken save, so its disabled Load shows.
## - pause: a new named world in the temporary store, the game scene, the pause menu
##   opened and Save pressed ("Saved").
## - pause_settings: the same, on the pause menu's Settings screen.

const MENU_SCENE: String = "res://src/game/menu/main_menu.tscn"
const GAME_SCENE: String = "res://main.tscn"
const ROOT: String = "user://_menu_preview"
## Sample saves: [world name, seed, day, played minutes, saved hours ago].
const SAMPLES: Array[Array] = [
	["Ashwood", 11, 12, 187, 2],
	["Riverside Camp", 23, 4, 46, 30],
]
const BROKEN_SLUG: String = "old-world"
const BROKEN_TEXT: String = "{\"version\": 99, \"world\": {}}"
const PAUSE_WORLD: String = "Ashwood"

@export_enum("main", "new_world", "load", "settings", "whats_new", "pause", "pause_settings") var shot: String = "main"

var _root_dir: String = ""
var _store_before: SaveStore = null


func _enter_tree() -> void:
	GameServer.autostart = false


func _ready() -> void:
	_root_dir = "%s/run_%d" % [ROOT, Time.get_ticks_usec()]
	_store_before = GameServer.store
	GameServer.store = SaveStore.new(_root_dir)
	if shot.begins_with("pause"):
		_pause_shot()
		return
	_write_samples()
	var menu: MainMenu = (load(MENU_SCENE) as PackedScene).instantiate() as MainMenu
	add_child(menu)
	match shot:
		"new_world":
			menu.show_screen(MainMenu.SCREEN_NEW_WORLD)
		"load":
			menu.show_screen(MainMenu.SCREEN_LOAD)
			menu.load_panel.select(BROKEN_SLUG)
			menu.load_panel.focus_target().grab_focus()
		"settings":
			menu.show_screen(MainMenu.SCREEN_SETTINGS)
		"whats_new":
			menu.main_panel.buttons[MainMenuPanel.ACTION_NEWS].pressed.emit()


func _exit_tree() -> void:
	var store: SaveStore = GameServer.store
	for entry: Dictionary in store.list_worlds():
		store.delete_world(str(entry["slug"]))
	DirAccess.remove_absolute(_root_dir)
	DirAccess.remove_absolute(ROOT)
	if _store_before != null:
		GameServer.store = _store_before


func _write_samples() -> void:
	var state: GameState = Simulation.new_game(SAMPLES[0][1]).state
	var now: int = int(Time.get_unix_time_from_system())
	for sample: Array in SAMPLES:
		var info: SaveInfo = SaveInfo.new()
		info.world_name = sample[0]
		state.world.seed = sample[1]
		state.clock.day = sample[2]
		# The play time saved is the state's tick.
		state.tick = int(sample[3]) * 60 * ClockState.TICKS_PER_SECOND
		info.saved_unix = now - int(sample[4]) * 3600
		info.created_unix = info.saved_unix - 86400
		var reason: String = GameServer.store.write(GameServer.store.unique_slug(info.world_name),
				SaveFormat.encode(state, info))
		if not reason.is_empty():
			push_error("menu_preview: %s" % reason)
	DirAccess.make_dir_recursive_absolute(GameServer.store.world_dir(BROKEN_SLUG))
	var file: FileAccess = FileAccess.open(GameServer.store.world_dir(BROKEN_SLUG).path_join(SaveStore.SAVE_FILE),
			FileAccess.WRITE)
	file.store_string(BROKEN_TEXT)
	file.close()


func _pause_shot() -> void:
	GameServer.new_game(PAUSE_WORLD, SAMPLES[0][1])
	var game: Node = (load(GAME_SCENE) as PackedScene).instantiate()
	add_child(game)
	var pause: PauseMenu = game.get("pause_menu") as PauseMenu
	pause.pause()
	if shot == "pause_settings":
		pause.show_screen(PauseMenu.SCREEN_SETTINGS)
	else:
		pause.handle_action(PauseMenu.ACTION_SAVE)
