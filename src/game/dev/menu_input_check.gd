extends Node
## Dev check (task 21): the main menu and the pause menu in the real game, driven by
## input events pushed into the viewport (mouse clicks on the buttons, typed keys,
## Esc), the way real input reaches them. Run from the project root:
##   tools/godot.sh --headless --path . res://src/game/dev/menu_input_check.tscn
## Saves go to a temporary SaveStore (one broken save planted in it) and the settings
## to a temporary file. The menu is made the current scene (this node stays under the
## root, so it survives the scene changes). Checks, in order:
## 1 the menu: no Continue (only a broken save); Settings (_check_settings()), Esc goes back;
## 2 New World: the default name "World 1", a typed seed, Create -> the game runs world
##   "World 1" with that seed;
## 3 in game: Tab opens the inventory and Esc closes it (no pause); Esc pauses (ticks
##   stop, controller blocked), Esc resumes (ticks run), walk a little; the camera zooms
##   (_check_zoom()); a save while
##   running (like the autosave) shows the HUD toast "Saved" left of the clock; Esc pauses; Settings again;
##   Save shows "Saved" (tick and player position noted); Save and quit to menu;
## 4 back in the menu: the game views are gone (GameServer signal connections back to
##   the count before the game), the game is closed (task 22: no state, no slot);
##   Continue shows "World 1, Day 1"; Load World lists World 1 and the broken save
##   (selecting it turns Load off, its error shown); Delete -> confirm -> the broken save is gone;
## 5 Load World 1 -> in game again with the saved tick and player position, unpaused,
##   with the same GameServer connection count as the first game (nothing stale).
## Prints one line per check; exit code 0 when all pass, 1 otherwise.

const MENU_SCENE: String = "res://src/game/menu/main_menu.tscn"
const ROOT: String = "user://_menu_check"
const TIMEOUT_MSEC: int = 90000
const TYPED_SEED: String = "4242"
const BROKEN_SLUG: String = "old-broken"

var _failures: int = 0
var _root_dir: String = ""
var _settings_path_before: String = ""
## [tick, position] captured on world_loaded (before any step of the loaded game).
var _loaded: Array = []


func _enter_tree() -> void:
	GameServer.autostart = false


func _ready() -> void:
	_root_dir = "%s/run_%d" % [ROOT, Time.get_ticks_usec()]
	GameServer.store = SaveStore.new(_root_dir.path_join("saves"))
	_settings_path_before = GameSettings.path
	GameSettings.path = _root_dir.path_join("settings.cfg")
	DirAccess.make_dir_recursive_absolute(GameServer.store.world_dir(BROKEN_SLUG))
	var junk: FileAccess = FileAccess.open(GameServer.store.world_dir(BROKEN_SLUG).path_join(SaveStore.SAVE_FILE),
			FileAccess.WRITE)
	junk.store_string("{this is not a save")
	junk.close()
	GameServer.world_loaded.connect(_on_world_loaded)
	_run.call_deferred()


func _run() -> void:
	var started: int = Time.get_ticks_msec()
	var menu: MainMenu = (load(MENU_SCENE) as PackedScene).instantiate() as MainMenu
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	await _frames(3)
	var baseline: int = _connection_count()

	# 1: the menu.
	_check(not menu.main_panel.buttons[MainMenuPanel.ACTION_CONTINUE].visible, "no Continue with only a broken save")
	_click_control(menu.main_panel.buttons[MainMenuPanel.ACTION_SETTINGS])
	await _frames(2)
	_check(menu.screen == MainMenu.SCREEN_SETTINGS and menu.settings_panel.visible, "Settings opens")
	await _check_settings(menu.settings_panel, func() -> bool: return menu.screen == MainMenu.SCREEN_SETTINGS)
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(menu.screen == MainMenu.SCREEN_MAIN and menu.main_panel.visible, "Esc goes back to the main screen")

	# 2: New World.
	_click_control(menu.main_panel.buttons[MainMenuPanel.ACTION_NEW_WORLD])
	await _frames(2)
	var panel: NewWorldPanel = menu.new_world_panel
	_check(menu.screen == MainMenu.SCREEN_NEW_WORLD and panel.name_field.text == "World 1",
			"New World: default name World 1 (%s)" % panel.name_field.text)
	_check(panel.name_field.has_focus(), "name field focused")
	_click_control(panel.seed_field)
	await _frames(1)
	_type(TYPED_SEED)
	await _frames(2)
	_check(panel.seed_field.text == TYPED_SEED and panel.seed_label.text == "Seed " + TYPED_SEED,
			"typed seed shown (%s / %s)" % [panel.seed_field.text, panel.seed_label.text])
	_click_control(panel.create_button)
	var game: Node = await _wait_game(started)
	if game == null:
		_finish()
		return
	_check(GameServer.current_world_name == "World 1" and GameServer.current_world_slug == "world-1",
			"in game: world World 1 (%s)" % GameServer.current_world_slug)
	_check(GameServer.state.world.seed == TYPED_SEED.to_int(), "world seed %d" % GameServer.state.world.seed)
	_check(not get_tree().auto_accept_quit, "a saved world runs: closing the window saves it first")
	var first_game_connections: int = _connection_count()

	# 3: Esc rules, pause, save, quit to menu.
	var panels: PanelManager = game.get("panels") as PanelManager
	var pause: PauseMenu = game.get("pause_menu") as PauseMenu
	var controller: PlayerController = game.get("controller") as PlayerController
	_key(KEY_TAB)
	await _frames(2)
	_check(panels.open_panel() == PanelRules.INVENTORY, "Tab opens the inventory")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(panels.open_panel() == PanelRules.NONE and not pause.is_open() and not GameServer.paused,
			"Esc closes the panel without pausing")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(pause.is_open() and GameServer.paused and controller.actions_blocked, "Esc pauses (actions blocked)")
	var frozen: int = GameServer.state.tick
	await _frames(20)
	_check(GameServer.state.tick == frozen, "no ticks while paused (%d -> %d)" % [frozen, GameServer.state.tick])
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not pause.is_open() and not GameServer.paused and not controller.actions_blocked, "Esc resumes")
	Input.action_press(&"move_right")
	await _ticks(12)
	Input.action_release(&"move_right")
	await _ticks(2)
	_check(GameServer.state.tick > frozen, "ticks run again (%d)" % GameServer.state.tick)
	await _check_zoom(game, controller)
	# A save while running (as the autosave does): the HUD toast left of the clock.
	var hud: Hud = game.get_node_or_null(^"Hud") as Hud
	GameServer.save_now()
	await _frames(2)
	_check(hud != null and hud.save_toast.visible and hud.save_toast.text() == Hud.SAVED_TEXT
			and int(hud.save_toast.position.y) == Hud.MARGIN
			and int(hud.save_toast.position.x + hud.save_toast.size.x) == int(hud.clock.position.x) - Hud.GAP,
			"running save: HUD toast \"Saved\" left of the clock")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(pause.is_open() and GameServer.paused, "Esc pauses again")
	_click_control(pause.buttons[PauseMenu.ACTION_SETTINGS])
	await _frames(2)
	await _check_settings(pause.settings_panel, func() -> bool: return pause.is_open())
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(pause.is_open() and not pause.settings_panel.visible, "Esc goes from Settings to the pause menu")
	_click_control(pause.buttons[PauseMenu.ACTION_SAVE])
	await _frames(2)
	_check(pause.status_label.text == PauseMenu.SAVED_TEXT, "Save: \"%s\"" % pause.status_label.text)
	var saved_tick: int = GameServer.state.tick
	var saved_position: Vector2 = GameServer.state.players[1].position
	_click_control(pause.buttons[PauseMenu.ACTION_QUIT_TO_MENU])
	menu = await _wait_menu(started)
	if menu == null:
		_finish()
		return

	# 4: back in the menu.
	await _frames(2)
	_check(not is_instance_valid(game), "the game scene is freed")
	_check(GameServer.state == null and GameServer.current_world_slug.is_empty() and get_tree().auto_accept_quit,
			"the game is closed (no state, no slot, window close quits normally)")
	_check(_connection_count() == baseline,
			"GameServer connections back to the menu's (%d, was %d)" % [_connection_count(), baseline])
	_check(menu.main_panel.buttons[MainMenuPanel.ACTION_CONTINUE].visible
			and menu.main_panel.continue_caption.text == "World 1, Day 1",
			"Continue: \"%s\"" % menu.main_panel.continue_caption.text)
	_click_control(menu.main_panel.buttons[MainMenuPanel.ACTION_LOAD])
	await _frames(2)
	var load_panel: LoadWorldPanel = menu.load_panel
	var world_row: WorldRow = load_panel.row_button("world-1")
	var broken_row: WorldRow = load_panel.row_button(BROKEN_SLUG)
	_check(menu.screen == MainMenu.SCREEN_LOAD and load_panel.rows.size() == 2 and world_row != null
			and broken_row != null, "Load World lists World 1 and the broken save")
	if world_row == null or broken_row == null:
		_finish()
		return
	_check(load_panel.selected_slug == "world-1" and not load_panel.load_button.disabled,
			"the loadable world is selected")
	_check(broken_row.is_broken() and not broken_row.detail_label.text.is_empty()
			and broken_row.detail_label.theme_type_variation == &"LabelWarning",
			"broken save shows its error (%s)" % broken_row.detail_label.text.replace("\n", " "))
	_click_control(broken_row)
	await _frames(2)
	_check(load_panel.selected_slug == BROKEN_SLUG and load_panel.load_button.disabled
			and not load_panel.delete_button.disabled, "broken save selected: Load off, Delete on")
	_click_control(load_panel.delete_button)
	await _frames(2)
	_check(menu.confirm.is_asking() and menu.confirm.text_label.text.replace("\n", " ")
			== "Delete %s? This cannot be undone." % BROKEN_SLUG, "Delete asks first")
	_click_control(menu.confirm.confirm_button)
	await _frames(2)
	_check(not menu.confirm.is_asking() and load_panel.rows.size() == 1
			and not GameServer.store.exists(BROKEN_SLUG), "confirmed: the broken save is deleted")

	# 5: load World 1.
	_loaded = []
	world_row = load_panel.row_button("world-1")
	_click_control(world_row)
	await _frames(1)
	_click_control(load_panel.load_button)
	game = await _wait_game(started)
	if game == null:
		_finish()
		return
	_check(_loaded.size() == 2 and _loaded[0] == saved_tick,
			"loaded tick %s = saved %d" % [str(_loaded[0]) if not _loaded.is_empty() else "?", saved_tick])
	_check(_loaded.size() == 2 and _loaded[1] == saved_position,
			"loaded position %s = saved %s" % [str(_loaded[1]) if _loaded.size() == 2 else "?", saved_position])
	_check(not GameServer.paused and not (game.get("pause_menu") as PauseMenu).is_open(), "loaded game runs")
	await _frames(3)
	_check(_connection_count() == first_game_connections,
			"GameServer connections as in the first game (%d, was %d)" % [_connection_count(), first_game_connections])
	_finish()


## The settings screen by mouse and keyboard, as it is open now: a click on a row, on a tab,
## Q and E, the arrow keys, a new key for an action, Esc while it waits for one. Leaves
## everything as it was. `is_open` = the menu around it still shows it.
func _check_settings(panel: SettingsPanel, is_open: Callable) -> void:
	_check(panel.tab == SettingsTabs.GAME and panel.rows[&"camera_zoom"].control.has_focus(),
			"settings: the first row has the focus")
	_key(KEY_RIGHT)
	await _frames(2)
	_check(GameSettings.settings.camera_zoom == 1.5, "settings: right arrow = zoom 1.5x")
	_key(KEY_LEFT)
	_key(KEY_DOWN)
	_key(KEY_LEFT)
	await _frames(2)
	_check(GameSettings.settings.camera_zoom == 1.0 and is_equal_approx(GameSettings.settings.screen_shake, 0.9),
			"settings: down and left = shake 90 %%, zoom back (%s, %s)" % [GameSettings.settings.screen_shake,
			GameSettings.settings.camera_zoom])
	_click_control(panel.reset_button)
	await _frames(2)
	_check(GameSettings.settings.screen_shake == 1.0, "settings: Reset this tab")
	_click_control(panel.rows[&"damage_numbers"].value_button)
	await _frames(1)
	_check(not GameSettings.settings.damage_numbers, "settings: a click turns damage numbers off")
	_click_control(panel.rows[&"damage_numbers"].value_button)
	_key(KEY_E)
	await _frames(2)
	_check(panel.tab == SettingsTabs.DISPLAY and GameSettings.settings.damage_numbers, "settings: E = next tab")
	_click_control(panel.tab_buttons[SettingsTabs.CONTROLS])
	await _frames(2)
	_check(panel.tab == SettingsTabs.CONTROLS, "settings: a click opens Controls")
	_click_control(panel.key_rows[&"move_up"].key_buttons[1])
	await _frames(1)
	_check(panel.is_waiting(), "settings: a click on a key waits for the new one")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not panel.is_waiting() and is_open.call() and panel.is_visible_in_tree(),
			"settings: Esc only cancels the waiting")
	_click_control(panel.key_rows[&"move_up"].key_buttons[1])
	await _frames(1)
	_key(KEY_TAB)
	await _frames(2)
	_check(panel.is_asking(), "settings: Tab belongs to the inventory: asks")
	_key(KEY_ENTER)
	await _frames(2)
	_check(KeyNames.name_of(KeyBindings.current_codes(&"move_up")[1]) == "Tab"
			and KeyNames.of(&"inventory") == "Arrow up", "settings: Enter swaps the two")
	_click_control(panel.reset_button)
	await _frames(1)
	_click_control(panel.yes_button)
	await _frames(2)
	_check(GameSettings.settings.key_bindings.is_empty() and KeyNames.of(&"inventory") == "Tab",
			"settings: all keys back")
	_key(KEY_Q)
	_key(KEY_Q)
	_key(KEY_Q)
	await _frames(2)
	_check(panel.tab == SettingsTabs.GAME and GameSettings.settings.equals(SettingsModel.new()),
			"settings: Q goes back; nothing is left changed")


## Every camera zoom in the running game: the mouse aims at the point of the world drawn
## under it, and at the corner of the map the camera still shows only the map.
func _check_zoom(game: Node, controller: PlayerController) -> void:
	var camera: Camera2D = game.get("camera") as Camera2D
	var feedback: WorldFeedback = game.get("feedback") as WorldFeedback
	var player: PlayerState = GameServer.state.players[1]
	var home: Vector2 = player.position
	var map: Rect2 = Rect2(Vector2.ZERO, Vector2(GameServer.state.world.map.width, GameServer.state.world.map.height)
			* WorldMap.TILE_SIZE)
	for zoom: float in SettingsModel.CAMERA_ZOOMS:
		var changed: SettingsModel = GameSettings.settings.copy()
		changed.camera_zoom = zoom
		GameSettings.update(changed)
		await _frames(3)
		var text: String = SettingsModel.zoom_text(zoom)
		var off: float = 0.0
		for at: Vector2 in [Vector2(240, 135), Vector2(12, 20), Vector2(470, 260), Vector2(100, 200)]:
			# Through Input, which is where the mouse position comes from; in window pixels.
			var motion: InputEventMouseMotion = InputEventMouseMotion.new()
			motion.position = get_viewport().get_screen_transform() * at
			motion.global_position = motion.position
			Input.parse_input_event(motion)
			Input.flush_buffered_events()
			var under: Vector2 = camera.get_screen_center_position() + (at - Vector2(240, 135)) / zoom
			var input: PlayerController.TickInput = controller.call(&"_read_input")
			off = maxf(off, input.aim_point.distance_to(under))
		_check(off < 1.0, "zoom %s: the mouse aims where it points (%.2f px off)" % [text, off])
		player.position = Vector2(20, 24)
		controller.sync_from_state()
		await _frames(3)
		var view: Rect2 = feedback.view_rect()
		_check(map.encloses(view) and view.position.length() < 1.0 and view.size.is_equal_approx(Vector2(480, 270) / zoom),
				"zoom %s: nothing beyond the edge of the map %s" % [text, view])
		player.position = home
		controller.sync_from_state()
		await _frames(3)
	GameSettings.update(SettingsModel.new())
	await _frames(2)


func _on_world_loaded(_slug: String) -> void:
	_loaded = [GameServer.state.tick, GameServer.state.players[1].position]


## Every connection to every GameServer signal (views connect in _ready and must
## disconnect in _exit_tree).
func _connection_count() -> int:
	var total: int = 0
	for info: Dictionary in GameServer.get_signal_list():
		total += GameServer.get_signal_connection_list(StringName(info["name"])).size()
	return total


func _wait_game(started: int) -> Node:
	while Time.get_ticks_msec() - started < TIMEOUT_MSEC:
		await get_tree().process_frame
		var scene: Node = get_tree().current_scene
		if scene != null and scene.get("pause_menu") != null:
			await _frames(2)
			return scene
	_check(false, "the game scene starts")
	return null


func _wait_menu(started: int) -> MainMenu:
	while Time.get_ticks_msec() - started < TIMEOUT_MSEC:
		await get_tree().process_frame
		var scene: MainMenu = get_tree().current_scene as MainMenu
		if scene != null and scene.main_panel != null:
			return scene
	_check(false, "back to the main menu")
	return null


func _finish() -> void:
	GameServer.world_loaded.disconnect(_on_world_loaded)
	GameSettings.path = _settings_path_before
	var store: SaveStore = GameServer.store
	for entry: Dictionary in store.list_worlds():
		store.delete_world(str(entry["slug"]))
	DirAccess.remove_absolute(store.root)
	DirAccess.remove_absolute(_root_dir.path_join("settings.cfg"))
	DirAccess.remove_absolute(_root_dir)
	DirAccess.remove_absolute(ROOT)
	print("menu_input_check: %s (%d failed)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_failures += 1


func _click_control(control: Control) -> void:
	if control == null or not control.is_visible_in_tree():
		_check(false, "click target %s visible" % ("null" if control == null else str(control.name)))
		return
	var rect: Rect2 = control.get_global_rect()
	_click((rect.position + rect.size / 2.0).floor())


func _click(at: Vector2) -> void:
	_motion(at)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		get_viewport().push_input(event, true)


func _motion(at: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)


func _key(keycode: Key, unicode: int = 0) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.unicode = unicode if pressed else 0
		event.pressed = pressed
		get_viewport().push_input(event, true)


## Types `text` (digits and letters) into the focused control.
func _type(text: String) -> void:
	for c: String in text:
		var code: int = c.unicode_at(0)
		_key(OS.find_keycode_from_string(c.to_upper()), code)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _ticks(count: int) -> void:
	var target: int = GameServer.state.tick + count
	while GameServer.state.tick < target:
		await get_tree().process_frame
