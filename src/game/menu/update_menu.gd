class_name UpdateMenu
extends Control
## Everything the main menu shows about versions and updates (SPEC 11.2): the version of the
## game small in the bottom right corner on every screen, the banner on the main screen, the
## update window (UpdateDialog), and an "Update" button beside Join when joining failed
## because the versions differ and an update is known. Reads UpdateService and calls it.
## MainMenu only adds it: UpdateMenu.new(self) as the last child of its `root`.

const MARGIN: int = 4

var service: UpdateService = null
var banner: UpdateBanner = null
var dialog: UpdateDialog = null
var version_label: Label = null
## "Update" on the Join Game screen.
var join_button: Button = null
## Opens an address in the browser (tests set their own).
var open_page: Callable = OS.shell_open

var _menu: MainMenu = null
var _wants_join_button: bool = false
## Who had the keyboard before the window opened.
var _focus_before: Control = null


func _init(menu: MainMenu, p_service: UpdateService = null) -> void:
	name = "UpdateMenu"
	_menu = menu
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	version_label = MenuUi.label("", &"LabelOutlinedMuted")
	version_label.name = "Version"
	add_child(version_label)
	banner = UpdateBanner.new()
	banner.visible = false
	add_child(banner)
	dialog = UpdateDialog.new()
	add_child(dialog)
	service = p_service if p_service != null else UpdateService.new()
	service.checks_on = GameSettings.settings.check_for_updates
	add_child(service)
	version_label.text = UpdateTexts.version_label(service.current_version)
	_build_join_button()
	banner.update_pressed.connect(service.update_now)
	banner.notes_pressed.connect(_on_notes)
	banner.later_pressed.connect(_on_later)
	dialog.chosen.connect(_on_chosen)
	service.changed.connect(_refresh)
	service.updated.connect(_on_updated)
	menu.screen_changed.connect(_on_screen_changed)


func _enter_tree() -> void:
	GameServer.join_failed.connect(_on_join_failed)
	GameServer.joining.connect(_on_joining)
	GameSettings.changed.connect(_on_settings_changed)


func _exit_tree() -> void:
	GameServer.join_failed.disconnect(_on_join_failed)
	GameServer.joining.disconnect(_on_joining)
	GameSettings.changed.disconnect(_on_settings_changed)


func _ready() -> void:
	_refresh()


func _process(_delta: float) -> void:
	if service.is_busy():
		_show_progress()
	_layout()


func _build_join_button() -> void:
	join_button = MenuUi.button(UpdateTexts.JOIN_UPDATE, JoinPanel.BUTTON_WIDTH)
	join_button.name = "UpdateGame"
	join_button.visible = false
	join_button.pressed.connect(service.update_now)
	var row: Node = _menu.join_panel.join_button.get_parent()
	row.add_child(join_button)
	row.move_child(join_button, 0)


func _refresh() -> void:
	if service.available != null:
		banner.set_version(service.available.version)
	banner.visible = service.is_offered() and _menu.screen == MainMenu.SCREEN_MAIN
	join_button.visible = _wants_join_button and service.available != null
	match service.state:
		UpdateService.DOWNLOADING:
			if not dialog.visible or not dialog.bar.visible:
				_open_window(dialog.show_progress.bind(service.available.version))
		UpdateService.FAILED:
			_open_window(dialog.show_failure.bind(UpdateTexts.failure(service.reason),
					UpdateTexts.page_helps(service.reason)))
		UpdateService.IDLE:
			# Cancelled, or the update is gone after another look.
			if dialog.visible and dialog.bar.visible:
				_close_window()
	_layout()


func _show_progress() -> void:
	if not dialog.visible:
		return
	match service.state:
		UpdateService.DOWNLOADING:
			var received: int = service.progress()
			var size_total: int = service.available.size if service.available != null else 0
			if received > 0 and size_total > 0:
				dialog.set_progress(float(received) / size_total, UpdateTexts.progress(received, size_total))
		UpdateService.CHECKING_FILE:
			dialog.set_progress(1.0, UpdateTexts.CHECKING_FILE)
		UpdateService.INSTALLING:
			dialog.set_progress(1.0, UpdateTexts.INSTALLING, false)


## Opens a page of the window with `show_page`; the menu under it gets no keys.
func _open_window(show_page: Callable) -> void:
	if not dialog.visible:
		_focus_before = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	_set_menu_focus(false)
	show_page.call()


func _close_window() -> void:
	dialog.hide()
	_set_menu_focus(true)
	var focus: Control = _focus_before
	_focus_before = null
	if not is_instance_valid(focus) or not focus.is_visible_in_tree():
		focus = _menu.main_panel.first_button() if _menu.screen == MainMenu.SCREEN_MAIN \
				else _menu.current_panel().find_next_valid_focus()
	if focus != null and focus.is_inside_tree():
		focus.grab_focus()


func _set_menu_focus(on: bool) -> void:
	var behavior: Control.FocusBehaviorRecursive = Control.FOCUS_BEHAVIOR_INHERITED if on \
			else Control.FOCUS_BEHAVIOR_DISABLED
	banner.focus_behavior_recursive = behavior
	for child: Node in _menu.root.get_children():
		if child is Control and child != self:
			(child as Control).focus_behavior_recursive = behavior


func _layout() -> void:
	var screen: Vector2i = MenuUi.screen_of(self)
	var fitted: Vector2i = MenuUi.fit(version_label)
	version_label.position = Vector2(screen - fitted - Vector2i(MARGIN, MARGIN))
	if banner.visible:
		MenuUi.place(banner, screen, screen.y)


## "What's New" of the main screen: the notes that came with this version.
func show_whats_new() -> void:
	_open_window(dialog.show_about.bind(WhatsNew.version(), WhatsNew.text()))


func _on_notes() -> void:
	if service.available != null:
		_open_window(dialog.show_notes.bind(service.available.version, service.available.notes))


func _on_later() -> void:
	service.later()
	var first: Button = _menu.main_panel.first_button()
	if first != null and first.is_inside_tree():
		first.grab_focus()


func _on_updated(version: String, notes: String) -> void:
	_open_window(dialog.show_updated.bind(version, notes))


func _on_chosen(action: StringName) -> void:
	match action:
		UpdateDialog.UPDATE:
			service.update_now()
		UpdateDialog.CANCEL:
			service.cancel()
		UpdateDialog.PAGE:
			open_page.call(service.source.page_url())
		UpdateDialog.CLOSE:
			_close_window()
			service.dismiss_failure()


func _on_screen_changed(_which: StringName) -> void:
	_wants_join_button = false
	_refresh()


func _on_joining(_stage: StringName, _progress: float) -> void:
	_wants_join_button = false
	_refresh()


func _on_join_failed(why: StringName) -> void:
	_wants_join_button = why == NetProtocol.REASON_VERSION
	if _wants_join_button:
		service.check()
	_refresh()


func _on_settings_changed(settings: SettingsModel) -> void:
	service.set_checks_on(settings.check_for_updates)
