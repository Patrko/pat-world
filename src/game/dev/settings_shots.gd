extends Node
## Dev scene for the settings screen (SPEC 11.9): goes through its tabs in the main menu and
## the pause menu, waiting for a key, a question and a scrolled list, then the game with
## every camera zoom at noon and at night, brightness, the colour-blind markers and the big
## messages, and saves a picture of each. Run windowed:
##   tools/godot.sh --path . res://src/game/dev/settings_shots.tscn -- --out=<folder> [--only=<part of a name>]
## The pictures are at the size the game is drawn at: 480x270, or the window's at zoom 1.5.
## The settings go to a temporary file, the player's own are read again at the end; no world
## is saved. Prints one line per picture and quits.

const LightPreview: GDScript = preload("res://src/game/dev/light_preview.gd")
const MENU_SCENE: String = "res://src/game/menu/main_menu.tscn"
const PATH: String = "user://_settings_shots.cfg"
const SETTLE_FRAMES: int = 4

var _out: String = ""
var _only: String = ""
var _path_before: String = ""


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			_only = arg.trim_prefix("--only=")
	if _out.is_empty():
		push_error("settings_shots: --out=<folder> is missing")
		get_tree().quit(1)
		return
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	_path_before = GameSettings.path
	GameSettings.path = PATH
	GameSettings.update(SettingsModel.new())
	get_viewport().gui_disable_input = true
	await _game()
	await _menu()
	GameSettings.path = _path_before
	GameSettings.settings = SettingsModel.load_from(_path_before)
	GameSettings.apply()
	DirAccess.remove_absolute(PATH)
	get_tree().quit()


func _menu() -> void:
	var menu: MainMenu = (load(MENU_SCENE) as PackedScene).instantiate() as MainMenu
	add_child(menu)
	menu.show_screen(MainMenu.SCREEN_SETTINGS)
	await _tabs("menu", menu.settings_panel)
	menu.queue_free()


func _tabs(prefix: String, panel: SettingsPanel) -> void:
	for tab: StringName in SettingsTabs.TABS:
		panel.show_tab(tab)
		panel.focus_target().grab_focus()
		await _shot("%s_%s" % [prefix, tab])
	if prefix == "menu":
		return
	panel.show_tab(SettingsTabs.CONTROLS)
	panel.key_rows[&"interact"].key_buttons[0].grab_focus()
	panel.start_waiting(&"interact", 0)
	await _shot("%s_waiting" % prefix)
	_press(panel, KEY_Q)
	await _shot("%s_question" % prefix)
	panel.yes_button.pressed.emit()
	await _shot("%s_swapped" % prefix)
	panel.key_rows[&"build_menu"].key_buttons[0].grab_focus()
	await _shot("%s_controls_end" % prefix)
	panel.reset_button.pressed.emit()
	await _shot("%s_reset_question" % prefix)
	panel.yes_button.pressed.emit()
	panel.show_tab(SettingsTabs.GAME)
	panel.tab_buttons[SettingsTabs.GAME].grab_focus()
	await _shot("%s_tab_focus" % prefix)


func _press(panel: SettingsPanel, keycode: Key) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = keycode
	key.pressed = true
	panel.take_event(key)


func _game() -> void:
	var staged: Node = LightPreview.new()
	staged.set(&"clock_time", "12:00")
	staged.set(&"build_item", &"wall")
	add_child(staged)
	var game: Node = staged.find_child("Main", false, false)
	await _frames(20)
	for hour: int in [12, 23]:
		GameServer.state.clock.tick_in_day = ClockState.ticks_at(hour, 0)
		for zoom: float in SettingsModel.CAMERA_ZOOMS:
			await _with(func(s: SettingsModel) -> void: s.camera_zoom = zoom,
					"game_%s_%s" % ["night" if hour == 23 else "noon", SettingsModel.zoom_text(zoom)])
	await _with(func(s: SettingsModel) -> void: s.brightness = 1.5, "game_night_bright")
	await _with(func(s: SettingsModel) -> void: s.brightness = 0.5, "game_night_dark")
	GameServer.state.clock.tick_in_day = ClockState.ticks_at(12, 0)
	_add_friends()
	await _markers(game, false)
	await _markers(game, true)
	var hud: Hud = game.get(&"hud") as Hud
	for id: int in [2, 3, 4]:
		GameServer.state.players.erase(id)
	for big: bool in [false, true]:
		var s: SettingsModel = SettingsModel.new()
		s.big_messages = big
		GameSettings.update(s)
		hud.show_save_toast(true)
		hud.level_toast.advance(LevelToast.SECONDS)
		hud.level_toast.add_level_up(4, 3)
		hud.level_toast.add_skill("Spin Slash")
		hud.quest_ping.ping("A Hand for the Hermit: return to Hermit")
		hud.coop_news.player_joined(2, "Robin")
		await _shot("game_messages_big" if big else "game_messages")
	GameServer.state.players[1].fainted = true
	await _with(func(s: SettingsModel) -> void: s.big_messages = true, "game_fainted_big")
	GameServer.state.players[1].fainted = false
	GameSettings.update(SettingsModel.new())
	var pause: PauseMenu = game.get(&"pause_menu") as PauseMenu
	pause.pause()
	pause.show_screen(PauseMenu.SCREEN_SETTINGS)
	await _tabs("pause", pause.settings_panel)
	pause.resume()
	staged.queue_free()
	await _frames(2)


## The other players, the ghosts and the map, without and with the colour-blind markers.
func _markers(game: Node, on: bool) -> void:
	var s: SettingsModel = SettingsModel.new()
	s.colour_blind_markers = on
	GameSettings.update(s)
	for ghost: PlacementGhost in _ghosts(game):
		ghost.show_structure(ghost.structure_id, ghost.tile, ghost.valid)
	var suffix: String = "_shapes" if on else ""
	await _shot("markers" + suffix)
	var panels: PanelManager = game.get(&"panels") as PanelManager
	panels.open(PanelRules.MAP)
	await _shot("markers_map" + suffix)
	panels.close()


static func _ghosts(root: Node) -> Array[PlacementGhost]:
	var out: Array[PlacementGhost] = []
	for child: Node in root.get_children():
		if child is PlacementGhost:
			out.append(child)
		out.append_array(_ghosts(child))
	return out


func _add_friends() -> void:
	var state: GameState = GameServer.state
	for id: int in [2, 3, 4]:
		var friend: PlayerState = PlayerState.from_dict(state.players[1].to_dict())
		friend.id = id
		friend.name = ["Robin", "Sam", "Alex"][id - 2]
		friend.position += Vector2(-110 + 45 * (id - 2), 60)
		state.players[id] = friend


func _with(change: Callable, shot_name: String) -> void:
	var s: SettingsModel = SettingsModel.new()
	change.call(s)
	GameSettings.update(s)
	await _shot(shot_name)


func _shot(shot_name: String) -> void:
	if not _only.is_empty() and not shot_name.contains(_only):
		return
	await _frames(SETTLE_FRAMES)
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var file: String = _out.path_join(shot_name + ".png")
	var error: Error = image.save_png(file)
	print("settings_shots: %s %s %s" % [shot_name, SettingsModel.size_text(image.get_size()), error_string(error)])


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame
