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
## Column (world name, status line) width, and each menu item's (MenuItemButton) minimum
## width: room for the arrows beside the widest item, "Save and quit to menu".
const BUTTON_WIDTH: int = 156
const ITEM_WIDTH: int = BUTTON_WIDTH - 2 * 8
## The status line wraps at this width (centred in the column).
const STATUS_WIDTH: int = 132
const SCREEN_PAUSE: StringName = &"pause"
const SCREEN_SETTINGS: StringName = &"settings"
const ACTION_RESUME: StringName = &"resume"
const ACTION_SAVE: StringName = &"save"
const ACTION_SETTINGS: StringName = &"settings"
const ACTION_QUIT_TO_MENU: StringName = &"quit_to_menu"
const ACTION_QUIT_GAME: StringName = &"quit_game"
const ACTIONS: Array[StringName] = [ACTION_RESUME, ACTION_SAVE, ACTION_SETTINGS, ACTION_QUIT_TO_MENU, ACTION_QUIT_GAME]
const SAVED_TEXT: String = "Saved"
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
var world_label: Label = null
var status_label: Label = null
var settings_panel: SettingsPanel = null
var buttons: Dictionary[StringName, Button] = {}
var screen: StringName = SCREEN_PAUSE
## What the last finished action did (tests, the input check): ACTION_* or "".
var last_action: StringName = &""

## The quit action armed by a failed save (pressing it again quits unsaved).
var _armed: StringName = &""
var _leaving: bool = false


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
	var title: Label = MenuUi.label(TITLE, &"LabelTitle")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	world_label = MenuUi.label("", &"LabelMuted")
	world_label.name = "World"
	world_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	world_label.custom_minimum_size = Vector2(BUTTON_WIDTH, 0)
	world_label.clip_text = true
	world_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	column.add_child(world_label)
	for action: StringName in ACTIONS:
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
	settings_panel = SettingsPanel.new()
	settings_panel.visible = false
	settings_panel.back_requested.connect(show_screen.bind(SCREEN_PAUSE))
	root.add_child(settings_panel)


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
	if panel_manager != null:
		panel_manager.suspended = false
	root.visible = false
	settings_panel.visible = false
	screen = SCREEN_PAUSE
	pause_changed.emit(false)


## Shows the pause screen or the settings (SCREEN_*).
func show_screen(which: StringName) -> void:
	screen = which
	panel.visible = which == SCREEN_PAUSE
	settings_panel.visible = which == SCREEN_SETTINGS
	if which == SCREEN_SETTINGS:
		settings_panel.settings_node = settings_node
		settings_panel.refresh()
	_layout()
	var focus: Control = settings_panel.focus_target() if which == SCREEN_SETTINGS else buttons[ACTION_RESUME]
	if focus.is_inside_tree() and focus.is_visible_in_tree():
		focus.grab_focus()
	screen_changed.emit(which)


## Does what Esc does now (PauseRules) and returns the PauseRules action.
func handle_escape() -> StringName:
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
		ACTION_SETTINGS:
			show_screen(SCREEN_SETTINGS)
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
		_layout()


func _server() -> Node:
	if server != null:
		return server
	return GameServer if is_instance_valid(GameServer) else null


func _has_slot() -> bool:
	var game: Node = _server()
	return game != null and not str(game.get(&"current_world_slug")).is_empty()


func _refresh_buttons() -> void:
	var has_slot: bool = _has_slot()
	var game: Node = _server()
	var world_name: String = "" if game == null else str(game.get(&"current_world_name"))
	world_label.text = world_name if has_slot and not world_name.is_empty() else UNSAVED_TEXT
	buttons[ACTION_SAVE].disabled = not has_slot
	buttons[ACTION_QUIT_TO_MENU].text = PauseRules.quit_to_menu_text(has_slot)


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
	var unsaved_ok: bool = _armed == action
	if _has_slot() and not unsaved_ok and not _save():
		_armed = action
		_set_status("%s %s" % [status_label.text, AGAIN_TEXT], true)
		return
	_armed = &""
	if not is_inside_tree():
		return
	_leaving = true
	if action == ACTION_QUIT_GAME:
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
	if settings_panel.visible:
		MenuUi.place(settings_panel, screen_size)

