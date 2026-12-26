class_name MainMenu
extends Node
## Main menu (task 21, SPEC 4.12, 4.13; look: SPEC 9.3): the project's main scene. The title
## scene (MenuBackdrop) on the world canvas, and on a canvas layer above it one screen at a
## time. The main screen stands at the left edge, on a shade that fades out to the right:
## the big "PAT WORLD" logo (ui/logo_big.png) and the items under it. The other screens are
## centred under the small logo (ui/logo.png), on a dim over the whole scene:
## - main: MainMenuPanel (Continue = the newest loadable world, hidden with none; New
##   World; Load World; Join Game; What's New = the notes window of UpdateMenu; Settings;
##   Quit) and a warning line for a failed Continue
##   or the end of a co-op connection (show_notice_next());
## - new_world: NewWorldPanel; Create -> GameServer.new_game(name, seed, difficulty) -> the game;
## - load: LoadWorldPanel over SaveStore.list_worlds() (WorldListModel rows); Load ->
##   GameServer.load_world(slug) -> the game, or the error in the panel; Delete asks
##   (ConfirmDialog "Delete <name>? This cannot be undone.") -> SaveStore.delete_world;
## - join: JoinPanel (task 27b); Join -> GameServer.join(), its progress and failures in the
##   panel; `joined` -> the game (the world is only shown when it is complete); Cancel ->
##   GameServer.leave();
## - settings: SettingsPanel (GameSettings); it needs the room of the logo, which is hidden
##   while it shows.
## Over all of them UpdateMenu shows the version of the game and everything about updates.
## Esc (`pause`, or ui_cancel) answers the confirm dialog with no, else goes back to
## the main screen (a running join is cancelled first). Each screen focuses its first
## control, so the keyboard works too.
##
## Sets GameServer.autostart = false on entering the tree (before any child's _ready),
## so the dev auto-start never runs behind the menu, and calls GameServer.close_game(),
## so a game quit to the menu (the pause menu saved it first) is dropped; the menu never
## reads GameServer.state. Entering the game changes the scene to main.tscn,
## which builds its views from GameServer.state.

## Screen `which` (SCREEN_*) is shown now.
signal screen_changed(which: StringName)

const SCREEN_MAIN: StringName = &"main"
const SCREEN_NEW_WORLD: StringName = &"new_world"
const SCREEN_LOAD: StringName = &"load"
const SCREEN_JOIN: StringName = &"join"
const SCREEN_SETTINGS: StringName = &"settings"
const LOGO: Texture2D = preload("res://assets/placeholder/ui/logo.png")
const BIG_LOGO: Texture2D = preload("res://assets/placeholder/ui/logo_big.png")
## Where the big logo and the items of the main screen stand.
const BIG_LOGO_AT: Vector2i = Vector2i(22, 20)
const MAIN_AT: Vector2i = Vector2i(22, 78)
## Top of the small logo and of the screens below it.
const LOGO_TOP: int = 20
const SCREEN_TOP: int = 56
const UI_LAYER: int = 1
## Dim over the backdrop under the screens beside the main one (UI_EDGE, 55 %), and the
## shade at the left edge of the main one.
const DIM_COLOR: Color = Color(0.054901961, 0.039215686, 0.10980392, 0.55)
const SHADE_COLOR: Color = Color(0.054901961, 0.039215686, 0.10980392, 0.7)
const SHADE_WIDTH: int = 260
const STATUS_GAP: int = 3

var backdrop: MenuBackdrop = null
var ui: CanvasLayer = null
var root: Control = null
var dim: ColorRect = null
var shade: TextureRect = null
var logo: TextureRect = null
var big_logo: TextureRect = null
var main_panel: MainMenuPanel = null
var new_world_panel: NewWorldPanel = null
var load_panel: LoadWorldPanel = null
var join_panel: JoinPanel = null
var settings_panel: SettingsPanel = null
var confirm: ConfirmDialog = null
var updates: UpdateMenu = null
## Warning under the main screen (a failed Continue, a lost connection).
var status: HudMessage = null
## SaveStore.list_worlds() at the last refresh, and its rows.
var worlds: Array[Dictionary] = []
var rows: Array[Dictionary] = []
var screen: StringName = SCREEN_MAIN

## Menu music and interface sounds (task 25).
var audio: MenuAudio = null

## Text for the status line of the next menu that opens.
static var _notice: String = ""

var _delete_slug: String = ""
var _entering: bool = false


## The next main menu opens with `text` in its status line (why a connection ended).
static func show_notice_next(text: String) -> void:
	_notice = text


func _enter_tree() -> void:
	GameServer.autostart = false
	# Back from a game (quit to menu): the menu does not keep it running behind it.
	GameServer.close_game()
	GameServer.joining.connect(_on_joining)
	GameServer.joined.connect(_on_joined)
	GameServer.join_failed.connect(_on_join_failed)


func _exit_tree() -> void:
	GameSceneLoader.finish()
	if GameServer.joining.is_connected(_on_joining):
		GameServer.joining.disconnect(_on_joining)
		GameServer.joined.disconnect(_on_joined)
		GameServer.join_failed.disconnect(_on_join_failed)


func _ready() -> void:
	backdrop = MenuBackdrop.new()
	add_child(backdrop)
	ui = CanvasLayer.new()
	ui.name = "UI"
	ui.layer = UI_LAYER
	add_child(ui)
	root = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	_build_logo()
	main_panel = MainMenuPanel.new()
	main_panel.action_pressed.connect(_on_main_action)
	root.add_child(main_panel)
	status = HudMessage.new()
	status.name = "Status"
	status.label.theme_type_variation = &"LabelWarning"
	status.visible = false
	root.add_child(status)
	new_world_panel = NewWorldPanel.new()
	new_world_panel.create_requested.connect(_on_create)
	new_world_panel.back_requested.connect(show_screen.bind(SCREEN_MAIN))
	root.add_child(new_world_panel)
	load_panel = LoadWorldPanel.new()
	load_panel.load_requested.connect(_on_load)
	load_panel.delete_requested.connect(_on_delete)
	load_panel.back_requested.connect(show_screen.bind(SCREEN_MAIN))
	root.add_child(load_panel)
	join_panel = JoinPanel.new()
	join_panel.join_requested.connect(_on_join)
	join_panel.cancel_requested.connect(_on_join_cancelled)
	join_panel.back_requested.connect(show_screen.bind(SCREEN_MAIN))
	root.add_child(join_panel)
	settings_panel = SettingsPanel.new()
	settings_panel.back_requested.connect(show_screen.bind(SCREEN_MAIN))
	root.add_child(settings_panel)
	confirm = ConfirmDialog.new()
	confirm.confirmed.connect(_on_delete_confirmed)
	confirm.cancelled.connect(_on_delete_cancelled)
	root.add_child(confirm)
	updates = UpdateMenu.new(self)
	root.add_child(updates)
	refresh_worlds()
	show_screen(SCREEN_MAIN)
	if not _notice.is_empty():
		_show_status(_notice)
		_notice = ""
	# After the first screen: opening the menu makes no interface sound.
	audio = MenuAudio.new()
	audio.setup(self)
	add_child(audio)
	_load_game_ahead()


## Once the menu is on screen, the game scene is loaded behind it.
func _load_game_ahead() -> void:
	var tree: SceneTree = get_tree()
	for i: int in 2:
		await tree.process_frame
	if is_inside_tree() and tree.current_scene == self:
		GameSceneLoader.request()


## Re-reads the saved worlds and updates Continue and the Load list.
func refresh_worlds() -> void:
	worlds = GameServer.store.list_worlds()
	rows = WorldListModel.rows(worlds, WorldListModel.local_bias_minutes())
	main_panel.set_continue(continue_caption(WorldListModel.continue_row(rows)))
	load_panel.set_rows(rows)


## "<name>, Day N" for a Continue row; "" for none.
static func continue_caption(row: Dictionary) -> String:
	if row.is_empty():
		return ""
	return "%s, %s" % [row["name"], row["day"]]


## Shows screen `which` (SCREEN_*), hides the others and focuses its first control.
func show_screen(which: StringName) -> void:
	screen = which
	confirm.hide()
	if which != SCREEN_MAIN:
		status.hide()
	main_panel.visible = which == SCREEN_MAIN
	new_world_panel.visible = which == SCREEN_NEW_WORLD
	load_panel.visible = which == SCREEN_LOAD
	join_panel.visible = which == SCREEN_JOIN
	settings_panel.visible = which == SCREEN_SETTINGS
	logo.visible = which != SCREEN_SETTINGS and which != SCREEN_MAIN
	big_logo.visible = which == SCREEN_MAIN
	shade.visible = which == SCREEN_MAIN
	dim.visible = which != SCREEN_MAIN
	match which:
		SCREEN_NEW_WORLD:
			new_world_panel.open(worlds, NewWorldModel.roll_seed())
		SCREEN_LOAD:
			load_panel.set_error("")
			refresh_worlds()
		SCREEN_JOIN:
			join_panel.open(GameSettings.settings.coop_name, GameSettings.settings.coop_address)
		SCREEN_SETTINGS:
			settings_panel.refresh()
	_layout()
	var focus: Control = _focus_target()
	if focus != null and focus.is_inside_tree():
		focus.grab_focus()
	if which == SCREEN_NEW_WORLD:
		new_world_panel.focus_name()
	screen_changed.emit(which)


## The panel of the shown screen.
func current_panel() -> Control:
	match screen:
		SCREEN_NEW_WORLD:
			return new_world_panel
		SCREEN_LOAD:
			return load_panel
		SCREEN_JOIN:
			return join_panel
		SCREEN_SETTINGS:
			return settings_panel
	return main_panel


func _input(event: InputEvent) -> void:
	if not (event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel")):
		return
	if confirm.is_asking():
		confirm.answer(false)
	elif settings_panel.visible and settings_panel.stop_waiting():
		pass
	elif join_panel.visible and join_panel.is_joining():
		_on_join_cancelled()
	elif screen != SCREEN_MAIN:
		show_screen(SCREEN_MAIN)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	# Panels change size with their contents (errors, rows): keep them placed.
	_layout()


func _layout() -> void:
	var screen_size: Vector2i = MenuUi.screen_of(root)
	if logo != null:
		logo.size = LOGO.get_size()
		logo.position = Vector2(floori((screen_size.x - LOGO.get_width()) / 2.0), LOGO_TOP)
	var panel: Control = current_panel()
	if panel == main_panel:
		_layout_main()
		return
	MenuUi.place(panel, screen_size, -1 if panel == settings_panel else SCREEN_TOP)


## The main screen; the first time it opens the logo comes down and the items follow.
func _layout_main() -> void:
	var left: float = backdrop.rise_left()
	var fade: float = clampf(1.0 - left, 0.0, 1.0)
	big_logo.position = Vector2(BIG_LOGO_AT) - Vector2(0, roundi(left * 70.0))
	MenuUi.fit(main_panel)
	main_panel.position = Vector2(MAIN_AT) - Vector2(roundi(left * 60.0), 0)
	main_panel.modulate.a = fade
	if status.visible:
		MenuUi.fit(status)
		status.position = Vector2(MAIN_AT.x, int(main_panel.position.y + main_panel.size.y) + STATUS_GAP)


func _build_logo() -> void:
	dim = ColorRect.new()
	dim.name = "Dim"
	dim.color = DIM_COLOR
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	shade = TextureRect.new()
	shade.name = "Shade"
	shade.texture = _shade_texture()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = SHADE_WIDTH
	root.add_child(shade)
	logo = TextureRect.new()
	logo.name = "Logo"
	logo.texture = LOGO
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(logo)
	big_logo = TextureRect.new()
	big_logo.name = "BigLogo"
	big_logo.texture = BIG_LOGO
	big_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(big_logo)


static func _shade_texture() -> GradientTexture2D:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	gradient.colors = PackedColorArray([SHADE_COLOR, Color(SHADE_COLOR, SHADE_COLOR.a * 0.75), Color(SHADE_COLOR, 0.0)])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = SHADE_WIDTH
	texture.height = 1
	return texture


func _focus_target() -> Control:
	match screen:
		SCREEN_LOAD:
			return load_panel.focus_target()
		SCREEN_JOIN:
			return join_panel.focus_target()
		SCREEN_SETTINGS:
			return settings_panel.focus_target()
		SCREEN_NEW_WORLD:
			return new_world_panel.name_field
	return main_panel.first_button()


func _show_status(text: String) -> void:
	status.set_text(text)
	status.show()
	_layout()


func _on_main_action(action: StringName) -> void:
	match action:
		MainMenuPanel.ACTION_CONTINUE:
			var row: Dictionary = WorldListModel.continue_row(rows)
			if not row.is_empty():
				_load_world(str(row["slug"]), str(row["name"]))
		MainMenuPanel.ACTION_NEW_WORLD:
			show_screen(SCREEN_NEW_WORLD)
		MainMenuPanel.ACTION_LOAD:
			show_screen(SCREEN_LOAD)
		MainMenuPanel.ACTION_JOIN:
			show_screen(SCREEN_JOIN)
		MainMenuPanel.ACTION_NEWS:
			updates.show_whats_new()
		MainMenuPanel.ACTION_SETTINGS:
			show_screen(SCREEN_SETTINGS)
		MainMenuPanel.ACTION_QUIT:
			get_tree().quit()


func _on_create(world_name: String, world_seed: int, difficulty: StringName) -> void:
	if _entering:
		return
	if GameServer.new_game(world_name, world_seed, difficulty):
		_enter_game()
		return
	new_world_panel.set_error("Could not save the new world")
	refresh_worlds()


func _on_load(slug: String) -> void:
	var row_name: String = slug
	var row: WorldRow = load_panel.row_button(slug)
	if row != null:
		row_name = str(row.row["name"])
	_load_world(slug, row_name)


func _load_world(slug: String, world_name: String) -> void:
	if _entering:
		return
	if GameServer.load_world(slug):
		_enter_game()
		return
	var text: String = "Cannot load %s: %s" % [world_name, GameServer.last_load_error]
	if screen == SCREEN_LOAD:
		load_panel.set_error(text)
	else:
		_show_status(text)
	refresh_worlds()


func _on_join(player_name: String, address: String) -> void:
	if _entering or join_panel.is_joining():
		return
	# A code is a secret and only good for one evening.
	GameSettings.remember_coop(player_name, "" if not FriendCode.parse(address).is_empty() else address)
	join_panel.set_joining(true)
	join_panel.set_progress(&"connecting", 0.0)
	# May answer at once (join_failed) before it returns.
	GameServer.join(address, NetProtocol.DEFAULT_PORT, player_name)


func _on_join_cancelled() -> void:
	GameServer.leave()
	join_panel.set_joining(false)
	join_panel.clear_status()
	_focus_join()


func _on_joining(stage: StringName, progress: float) -> void:
	if join_panel != null and join_panel.is_joining():
		join_panel.set_progress(stage, progress)


func _on_joined(_player_id: int) -> void:
	if not _entering:
		_enter_game()


func _on_join_failed(reason: StringName) -> void:
	if join_panel == null:
		return
	join_panel.set_error(CoopTexts.join_failed_text(reason, join_panel.address_field.text))
	_focus_join()


## Join again is one Enter away after a failure or a cancelled try.
func _focus_join() -> void:
	if join_panel.join_button.is_inside_tree() and join_panel.is_visible_in_tree():
		join_panel.join_button.grab_focus()


func _enter_game() -> void:
	_entering = true
	get_tree().change_scene_to_packed(GameSceneLoader.scene())


func _on_delete(slug: String, world_name: String) -> void:
	_delete_slug = slug
	confirm.ask("Delete %s? This cannot be undone." % world_name, "Delete")


func _on_delete_confirmed() -> void:
	var slug: String = _delete_slug
	_delete_slug = ""
	if not GameServer.store.delete_world(slug):
		load_panel.set_error("Could not delete the world")
	else:
		load_panel.set_error("")
	refresh_worlds()
	var focus: Control = load_panel.focus_target()
	if focus.is_inside_tree():
		focus.grab_focus()


func _on_delete_cancelled() -> void:
	_delete_slug = ""
	var row: WorldRow = load_panel.row_button(load_panel.selected_slug)
	if row != null and row.is_inside_tree():
		row.grab_focus()
