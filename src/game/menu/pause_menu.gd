class_name PauseMenu
extends CanvasLayer
## In-game pause menu (task 21, SPEC 4.13) on canvas layer LAYER (above the panels,
## below the debug overlay). Esc follows PauseRules: with no panel open it pauses (the
## panel manager closes an open panel first); while paused Esc resumes, or goes back
## from the settings screen.
##
## Paused: GameServer.paused (no simulation step, no time builds up), the panel manager
## `suspended`, pause_changed(true) (the main scene blocks the controller), a dim layer
## over the game that takes every click, and a centred panel: "Paused", the world name
## (muted), the menu items (MenuItemButton, SPEC 9.3) Resume, Save (off for an unsaved
## dev game), Settings (the shared SettingsPanel), "Save and quit to menu" ("Quit to
## menu" for an unsaved game), Quit game, and a status line: the result of Save
## ("Saved" / "Save failed: <reason>").
## The difficulty (SPEC 11.7) is a choice like those of the settings (SettingsRow: an arrow to
## each side of the value); SetDifficultyCommand is sent when the menu closes. A client only
## reads it, as a plain line.
## Co-op (task 27b), by GameServer.role: "Open to friends" (offline) or "Friends" (the
## FriendsPanel; host, client) sits between Save and Settings. While the world is open to
## friends or a friend's, it runs on behind the menu: the title is "Menu" with a muted line
## under it. A client has no Save and leaves without saving ("Leave game"). A host with
## friends inside is asked before quitting. Questions use `confirm` (Esc = no).
## Quitting saves first; when that save fails the status says so and a second press
## of the same button quits without saving. While open, every key the GUI leaves goes
## nowhere (_unhandled_input), so the controller never sees it.
##
## `server` (GameServer, a fresh instance in tests), `panel_manager` and `settings_node`
## (GameSettings) can be replaced; handle_escape() and the button handlers work off the
## tree (tests); scene changes and quitting need the tree.

signal pause_changed(paused: bool)
## Screen `which` (SCREEN_*) is shown now.
signal screen_changed(which: StringName)

const LAYER: int = 7
const MENU_SCENE: String = "res://src/game/menu/main_menu.tscn"
const TITLE: String = "Paused"
const TITLE_RUNNING: String = "Menu"
const RUNNING_TEXT: String = "The world keeps running"
const QUIT_QUESTION: String = "Your friends will be disconnected."
## Column (world name, status line) width, and each menu item's (MenuItemButton) minimum
## width: room for the arrows beside the widest item, "Save and quit to menu".
const BUTTON_WIDTH: int = 156
const ITEM_WIDTH: int = BUTTON_WIDTH - 2 * 8
## The status line wraps at this width (centred in the column).
const STATUS_WIDTH: int = 132
## The difficulty's name and value: with the arrows as wide as the items.
const DIFFICULTY_NAME_WIDTH: int = 54
const DIFFICULTY_VALUE_WIDTH: int = 52
const SCREEN_PAUSE: StringName = &"pause"
const SCREEN_FRIENDS: StringName = &"friends"
const SCREEN_SETTINGS: StringName = &"settings"
const ACTION_RESUME: StringName = &"resume"
const ACTION_SAVE: StringName = &"save"
const ACTION_FRIENDS: StringName = &"friends"
const ACTION_SETTINGS: StringName = &"settings"
const ACTION_DIFFICULTY: StringName = &"difficulty"
const ACTION_QUIT_TO_MENU: StringName = &"quit_to_menu"
const ACTION_QUIT_GAME: StringName = &"quit_game"
const ACTIONS: Array[StringName] = [ACTION_RESUME, ACTION_SAVE, ACTION_FRIENDS, ACTION_SETTINGS, ACTION_DIFFICULTY,
		ACTION_QUIT_TO_MENU, ACTION_QUIT_GAME]
const SAVED_TEXT: String = "Saved"
## Under the menu while another difficulty is chosen: it is sent when the menu closes.
const DIFFICULTY_TEXT: String = "Starts when you play on"
const UNSAVED_TEXT: String = "Unsaved game"
const AGAIN_TEXT: String = "Press again to quit without saving."

## The game server (GameServer autoload unless set).
var server: Node = null
var panel_manager: PanelManager = null
## Passed to the settings panel (GameSettings unless set).
var settings_node: Node = null
var root: Control = null
var dim: ColorRect = null
var panel: PanelContainer = null
var title_label: Label = null
var world_label: Label = null
## "The world keeps running", in co-op only.
var running_label: Label = null
var status_label: Label = null
var friends_panel: FriendsPanel = null
var settings_panel: SettingsPanel = null
var confirm: ConfirmDialog = null
var buttons: Dictionary[StringName, Button] = {}
var difficulty_row: SettingsRow = null
## The difficulty of a friend's world.
var difficulty_label: Label = null
var screen: StringName = SCREEN_PAUSE
## What the last finished action did (tests, the input check): ACTION_* or "".
var last_action: StringName = &""

## The quit action armed by a failed save (pressing it again quits unsaved).
var _armed: StringName = &""
var _leaving: bool = false
## The difficulty chosen in this menu.
var _difficulty: StringName = Difficulty.NORMAL
## What to do when the open question is answered with yes, and the control that asked.
var _on_yes: Callable = Callable()
var _asked_from: Control = null


func _init() -> void:
	name = "PauseMenu"
	layer = LAYER
	root = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	add_child(root)
	dim = ColorRect.new()
	dim.name = "Dim"
	dim.color = MenuUi.DIM_COLOR
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(panel)
	var column: VBoxContainer = MenuUi.vbox(3)
	column.name = "Column"
	panel.add_child(column)
	title_label = MenuUi.label(TITLE, &"LabelTitle")
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title_label)
	world_label = MenuUi.label("", &"LabelMuted")
	world_label.name = "World"
	world_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	world_label.custom_minimum_size = Vector2(BUTTON_WIDTH, 0)
	world_label.clip_text = true
	world_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	column.add_child(world_label)
	running_label = MenuUi.label(RUNNING_TEXT, &"LabelMuted")
	running_label.name = "Running"
	running_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	running_label.visible = false
	column.add_child(running_label)
	for action: StringName in ACTIONS:
		if action == ACTION_DIFFICULTY:
			_build_difficulty(column)
			continue
		var button: MenuItemButton = MenuItemButton.new("", ITEM_WIDTH)
		button.name = str(action).to_pascal_case()
		button.pressed.connect(handle_action.bind(action))
		column.add_child(button)
		buttons[action] = button
	buttons[ACTION_RESUME].text = "Resume"
	buttons[ACTION_SAVE].text = "Save"
	buttons[ACTION_SETTINGS].text = "Settings"
	buttons[ACTION_QUIT_GAME].text = "Quit game"
	status_label = MenuUi.label("", &"LabelMuted")
	status_label.name = "Status"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.custom_minimum_size = Vector2(STATUS_WIDTH, 0)
	column.add_child(status_label)
	friends_panel = FriendsPanel.new()
	friends_panel.visible = false
	friends_panel.back_requested.connect(show_screen.bind(SCREEN_PAUSE))
	friends_panel.ask_requested.connect(_ask)
	root.add_child(friends_panel)
	settings_panel = SettingsPanel.new()
	settings_panel.visible = false
	settings_panel.back_requested.connect(show_screen.bind(SCREEN_PAUSE))
	root.add_child(settings_panel)
	confirm = ConfirmDialog.new()
	confirm.confirmed.connect(_on_answered.bind(true))
	confirm.cancelled.connect(_on_answered.bind(false))
	root.add_child(confirm)


func _build_difficulty(column: VBoxContainer) -> void:
	difficulty_row = SettingsRow.new([ACTION_DIFFICULTY, "Difficulty", SettingsTabs.KIND_CHOICE, ""])
	difficulty_row.name_label.custom_minimum_size.x = DIFFICULTY_NAME_WIDTH
	difficulty_row.value_button.custom_minimum_size.x = DIFFICULTY_VALUE_WIDTH
	difficulty_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	difficulty_row.step_requested.connect(_on_difficulty_step)
	difficulty_row.noticed.connect(_on_difficulty_noticed)
	column.add_child(difficulty_row)
	buttons[ACTION_DIFFICULTY] = difficulty_row.value_button
	difficulty_label = MenuUi.label("")
	difficulty_label.name = "DifficultyLabel"
	difficulty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	difficulty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	difficulty_label.custom_minimum_size = Vector2(0, SettingsRow.HEIGHT)
	difficulty_label.visible = false
	column.add_child(difficulty_label)


func _enter_tree() -> void:
	var game: Node = _server()
	if game != null:
		game.connect(&"role_changed", _on_role_changed)
		game.connect(&"players_changed", _on_players_changed)


func _exit_tree() -> void:
	var game: Node = _server()
	if game != null and game.is_connected(&"role_changed", _on_role_changed):
		game.disconnect(&"role_changed", _on_role_changed)
		game.disconnect(&"players_changed", _on_players_changed)


func is_open() -> bool:
	return root.visible


## Opens the pause screen and stops the simulation.
func pause() -> void:
	var game: Node = _server()
	if game != null:
		game.set(&"paused", true)
	if panel_manager != null:
		panel_manager.suspended = true
	_armed = &""
	_difficulty = _world_difficulty()
	root.visible = true
	_refresh_buttons()
	_set_status("", false)
	show_screen(SCREEN_PAUSE)
	pause_changed.emit(true)


## Closes the menu and lets the simulation run again.
func resume() -> void:
	var game: Node = _server()
	if game != null:
		game.set(&"paused", false)
		if is_open() and _difficulty != _world_difficulty() and _role() != GameServer.ROLE_CLIENT:
			game.call(&"submit", SetDifficultyCommand.new(_difficulty))
	if panel_manager != null:
		panel_manager.suspended = false
	root.visible = false
	friends_panel.visible = false
	settings_panel.visible = false
	confirm.hide()
	screen = SCREEN_PAUSE
	pause_changed.emit(false)


## Shows the pause screen, the friends or the settings (SCREEN_*).
func show_screen(which: StringName) -> void:
	screen = which
	confirm.hide()
	panel.visible = which == SCREEN_PAUSE
	friends_panel.visible = which == SCREEN_FRIENDS
	settings_panel.visible = which == SCREEN_SETTINGS
	var focus: Control = buttons[ACTION_RESUME]
	match which:
		SCREEN_PAUSE:
			_refresh_buttons()
		SCREEN_FRIENDS:
			friends_panel.server = server
			friends_panel.settings_node = settings_node
			friends_panel.open()
			focus = friends_panel.focus_target()
		SCREEN_SETTINGS:
			settings_panel.settings_node = settings_node
			settings_panel.refresh()
			focus = settings_panel.focus_target()
	_layout()
	if focus.is_inside_tree() and focus.is_visible_in_tree():
		focus.grab_focus()
	screen_changed.emit(which)


## Does what Esc does now (PauseRules) and returns the PauseRules action.
func handle_escape() -> StringName:
	if confirm.is_asking():
		confirm.answer(false)
		return PauseRules.BACK
	if settings_panel.visible and settings_panel.stop_waiting():
		return PauseRules.BACK
	var open_panel: bool = panel_manager != null and panel_manager.open_panel() != PanelRules.NONE
	var action: StringName = PauseRules.escape_action(is_open(), open_panel, screen != SCREEN_PAUSE)
	match action:
		PauseRules.CLOSE_PANEL:
			panel_manager.close()
		PauseRules.PAUSE:
			pause()
		PauseRules.RESUME:
			resume()
		PauseRules.BACK:
			show_screen(SCREEN_PAUSE)
	return action


## Runs a pause-screen button (ACTION_*).
func handle_action(action: StringName) -> void:
	if action != ACTION_QUIT_TO_MENU and action != ACTION_QUIT_GAME:
		_armed = &""
	match action:
		ACTION_RESUME:
			resume()
		ACTION_SAVE:
			_save()
		ACTION_FRIENDS:
			show_screen(SCREEN_FRIENDS)
		ACTION_SETTINGS:
			show_screen(SCREEN_SETTINGS)
		ACTION_DIFFICULTY:
			_choose_difficulty(Difficulty.next(_difficulty))
		ACTION_QUIT_TO_MENU, ACTION_QUIT_GAME:
			_quit(action)
	last_action = action


func _input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed(&"pause"):
		handle_escape()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if is_open():
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"pause"):
		handle_escape()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if is_open():
		if difficulty_label.visible:
			_show_difficulty()
		_layout()


func _on_difficulty_step(_id: StringName, step: int, wrap: bool) -> void:
	if wrap:
		handle_action(ACTION_DIFFICULTY)
		return
	_armed = &""
	_choose_difficulty(Difficulty.IDS[clampi(Difficulty.IDS.find(_difficulty) + step, 0, Difficulty.IDS.size() - 1)])
	last_action = ACTION_DIFFICULTY


## The mouse moves the focus here, as on the other items.
func _on_difficulty_noticed(_row: Control) -> void:
	var value: Button = buttons[ACTION_DIFFICULTY]
	if value.is_visible_in_tree() and not value.has_focus():
		value.grab_focus()


## Only who runs the world chooses.
func _choose_difficulty(id: StringName) -> void:
	if _role() == GameServer.ROLE_CLIENT:
		return
	_difficulty = id
	_refresh_buttons()
	_set_status("" if _difficulty == _world_difficulty() else DIFFICULTY_TEXT, false)


func _show_difficulty() -> void:
	var is_client: bool = _role() == GameServer.ROLE_CLIENT
	difficulty_row.visible = not is_client
	difficulty_label.visible = is_client
	difficulty_row.show_choice(Difficulty.title(_difficulty), Difficulty.IDS.find(_difficulty), Difficulty.IDS.size())
	difficulty_label.text = "Difficulty: %s" % Difficulty.title(_world_difficulty())


func _server() -> Node:
	if server != null:
		return server
	return GameServer if is_instance_valid(GameServer) else null


## The difficulty of the running world.
func _world_difficulty() -> StringName:
	var game: Node = _server()
	var state: GameState = null if game == null else game.get(&"state") as GameState
	return Difficulty.NORMAL if state == null else Difficulty.of(state)


func _role() -> StringName:
	var game: Node = _server()
	return GameServer.ROLE_OFFLINE if game == null else StringName(game.get(&"role"))


## Opened or closed the world, or the connection ended, while the menu may be open.
func _on_role_changed(_new_role: StringName) -> void:
	if is_open():
		_refresh_buttons()


func _on_players_changed() -> void:
	if friends_panel.visible:
		friends_panel.refresh()


## Asks `text`; `on_yes` runs when the answer is yes. The focus goes back to the control
## that had it, unless the answer moved it.
func _ask(text: String, confirm_text: String, on_yes: Callable) -> void:
	_on_yes = on_yes
	_asked_from = root.get_viewport().gui_get_focus_owner() if root.is_inside_tree() else null
	confirm.ask(text, confirm_text)


func _on_answered(yes: bool) -> void:
	var on_yes: Callable = _on_yes
	_on_yes = Callable()
	if is_instance_valid(_asked_from) and _asked_from.is_visible_in_tree():
		_asked_from.grab_focus()
	elif screen == SCREEN_FRIENDS and friends_panel.is_visible_in_tree():
		friends_panel.focus_target().grab_focus()
	_asked_from = null
	if yes and on_yes.is_valid():
		on_yes.call()


func _has_slot() -> bool:
	var game: Node = _server()
	return game != null and not str(game.get(&"current_world_slug")).is_empty()


## Texts and items for the role and the save slot now (class comment).
func _refresh_buttons() -> void:
	var has_slot: bool = _has_slot()
	var role: StringName = _role()
	var running: bool = role != GameServer.ROLE_OFFLINE
	title_label.text = TITLE_RUNNING if running else TITLE
	running_label.visible = running
	world_label.visible = role != GameServer.ROLE_CLIENT
	buttons[ACTION_SAVE].visible = PauseRules.can_save(role)
	_show_difficulty()
	buttons[ACTION_FRIENDS].text = PauseRules.friends_text(role)
	var game: Node = _server()
	var world_name: String = "" if game == null else str(game.get(&"current_world_name"))
	world_label.text = world_name if has_slot and not world_name.is_empty() else UNSAVED_TEXT
	buttons[ACTION_SAVE].disabled = not has_slot
	buttons[ACTION_QUIT_TO_MENU].text = PauseRules.quit_to_menu_text(has_slot, role)
	panel.reset_size()
	_layout()


## Saves now; true when it worked (the status line shows the result).
func _save() -> bool:
	var game: Node = _server()
	if game == null or not _has_slot():
		return false
	# Listen only during the call: world_saved carries the failure reason.
	var reasons: Array[String] = []
	var listener: Callable = func(_ok: bool, reason: String) -> void: reasons.append(reason)
	game.connect(&"world_saved", listener)
	var ok: bool = bool(game.call(&"save_now"))
	game.disconnect(&"world_saved", listener)
	if ok:
		_set_status(SAVED_TEXT, false)
	else:
		_set_status("Save failed: %s" % (reasons[-1] if not reasons.is_empty() else "unknown error"), true)
	return ok


func _quit(action: StringName) -> void:
	if _leaving:
		return
	if _armed != action and FriendsPanel.friend_count(_server()) > 0:
		_ask(QUIT_QUESTION, "Quit", _quit_now.bind(action))
		return
	_quit_now(action)


func _quit_now(action: StringName) -> void:
	var unsaved_ok: bool = _armed == action
	if _has_slot() and not unsaved_ok and not _save():
		_armed = action
		_set_status("%s %s" % [status_label.text, AGAIN_TEXT], true)
		return
	_armed = &""
	if not is_inside_tree():
		return
	_leaving = true
	if action == ACTION_QUIT_GAME and _role() != GameServer.ROLE_OFFLINE:
		# Like closing the window: GameServer says goodbye to the others first.
		_server().notification(NOTIFICATION_WM_CLOSE_REQUEST)
	elif action == ACTION_QUIT_GAME:
		get_tree().quit()
	else:
		get_tree().change_scene_to_file(MENU_SCENE)


func _set_status(text: String, warning: bool) -> void:
	status_label.theme_type_variation = &"LabelWarning" if warning else &"LabelMuted"
	status_label.text = TextWrap.wrap(text, TextWrap.theme_font(), TextWrap.theme_font_size(), STATUS_WIDTH)
	status_label.visible = not text.is_empty()
	_layout()


func _layout() -> void:
	var screen_size: Vector2i = MenuUi.screen_of(root)
	if panel.visible:
		MenuUi.place(panel, screen_size)
	if friends_panel.visible:
		MenuUi.place(friends_panel, screen_size)
	if settings_panel.visible:
		MenuUi.place(settings_panel, screen_size)

