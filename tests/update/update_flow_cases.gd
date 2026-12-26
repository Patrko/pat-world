extends TestCase
## Not run by run_tests.gd itself: see test_update_flow.gd and run_update_flow.gd.
## The whole update against ReleaseServer on 127.0.0.1, with small files standing in for the
## exe in a temporary folder: checking, downloading, every kind of failure, cancelling,
## swapping, the next start, and the main menu around it.

const MENU: PackedScene = preload("res://src/game/menu/main_menu.tscn")
const SIZE: int = 3 * 1024 * 1024
## Longer than UpdateChecker.TIMEOUT_SECONDS.
const WAIT_SECONDS: float = 20.0


class FlowFiles extends UpdateFiles:
	var started: Array[String] = []
	var start_works: bool = true

	func start(path: String) -> bool:
		if start_works:
			started.append(path)
		return start_works

	func wait(_milliseconds: int) -> void:
		pass


var _server: ReleaseServer = null
var _dir: String = ""
var _exe: String = ""
var _files: FlowFiles = null
var _old: PackedByteArray = PackedByteArray()
var _new: PackedByteArray = PackedByteArray()
var _nodes: Array[Node] = []
var _quits: int = 0
var _alerts: Array[String] = []
var _store_before: SaveStore = null


func before_each() -> void:
	_dir = OS.get_temp_dir().replace("\\", "/").path_join("pat update flow %d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_dir)
	_exe = _dir.path_join("PatWorld.exe")
	_old = _program(1)
	_new = _program(2)
	_write(_exe, _old)
	_files = FlowFiles.new()
	_server = ReleaseServer.new()
	assert_true(_server.start())
	_server.offer("9.1.0", _new)
	UpdateService._put_off = ""
	UpdateService._unreached_msec = -UpdateService.UNREACHED_WAIT_MSEC
	_store_before = GameServer.store
	GameServer.store = SaveStore.new(_dir.path_join("worlds"))


func after_each() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	UpdateInstaller.release_exe()
	MusicDeck.silence()
	_server.stop()
	GameServer.store = _store_before
	for file: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(file))
	DirAccess.remove_absolute(_dir)


static func _program(fill: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(SIZE)
	out.fill(fill)
	out[0] = 0x4d
	out[1] = 0x5a
	return out


static func _write(path: String, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


## The updater of a game 9.0.0 (or `version`) at _exe.
func _service(version: String = "9.0.0") -> UpdateService:
	var service: UpdateService = UpdateService.new()
	service.source = LocalUpdateSource.new(_server.port)
	service.platform = UpdatePlatform.new()
	service.platform.exe_path = _exe
	service.platform.reason = &""
	service.store = UpdateStore.new(_dir.path_join("updates.json"))
	service.files = _files
	service.current_version = version
	service.quit_game = func() -> void: _quits += 1
	service.alert = func(text: String, _title: String) -> void: _alerts.append(text)
	return service


func _added(service: UpdateService) -> UpdateService:
	_tree().root.add_child(service)
	_nodes.append(service)
	return service


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## Lets frames pass until `condition` holds; false (and a failure) after WAIT_SECONDS.
func _until(condition: Callable, what: String) -> bool:
	var end: int = Time.get_ticks_msec() + int(WAIT_SECONDS * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > end:
			fail("waited too long for " + what)
			return false
		await _tree().process_frame
	return true


func _seconds(count: float) -> void:
	await _tree().create_timer(count).timeout


## The files beside the exe, without the updater's own notes.
func _names() -> Array[String]:
	var out: Array[String] = []
	for file: String in DirAccess.get_files_at(_dir):
		if file != "updates.json":
			out.append(file)
	return out


func _offered(service: UpdateService) -> bool:
	return await _until(service.is_offered, "the offer")


func _failure(mode: StringName, expected: StringName, stall: float = UpdateDownloader.STALL_SECONDS) -> UpdateService:
	var service: UpdateService = _added(_service())
	service.downloader.stall_seconds = stall
	await _offered(service)
	_server.set_mode(mode)
	service.update_now()
	await _until(func() -> bool: return service.state == UpdateService.FAILED, "the failure %s" % mode)
	assert_eq(service.reason, expected, mode)
	assert_eq(_names(), ["PatWorld.exe"], "%s: only the old game" % mode)
	assert_true(FileAccess.get_file_as_bytes(_exe) == _old, "%s: unchanged" % mode)
	assert_eq([_quits, _files.started.size()], [0, 0], mode)
	return service


func case_an_update_from_the_offer_to_the_next_start() -> void:
	var service: UpdateService = _added(_service())
	assert_false(service.is_offered(), "nothing before the answer")
	if not await _offered(service):
		return
	assert_eq(_server.take_log(), ["/latest PatWorld"], "one request, a generic name")
	assert_eq([service.available.version, service.available.notes], ["9.1.0", "New\n- Something"])
	service.update_now()
	await _until(func() -> bool: return _quits > 0, "the end of the old game")
	assert_eq(_files.started, [_exe])
	assert_eq(_names(), ["PatWorld.exe", "PatWorld.exe.old"])
	assert_true(FileAccess.get_file_as_bytes(_exe) == _new)
	assert_true(FileAccess.get_file_as_bytes(_exe + ".old") == _old)
	assert_eq(_server.take_log(), ["/download/v9.1.0/PatWorld.exe PatWorld", "/file?sig=a%2Fb PatWorld"])
	service.free()
	# The new game starts while the old one still has its file open.
	var closing: FileAccess = FileAccess.open(_exe + ".old", FileAccess.READ)
	var told: Array = []
	var next: UpdateService = _service("9.1.0")
	next.updated.connect(func(version: String, notes: String) -> void: told.append([version, notes]))
	_added(next)
	await _seconds(0.8)
	assert_eq(told, [["9.1.0", "New\n- Something"]])
	assert_eq(_names(), ["PatWorld.exe", "PatWorld.exe.old"], "still open")
	closing.close()
	await _until(func() -> bool: return _names() == ["PatWorld.exe"], "the old exe to go")
	assert_false(next.is_offered(), "already the newest")
	assert_eq(_server.take_log(), [], "asked less than 30 minutes ago")
	next.free()
	told.clear()
	next = _service("9.1.0")
	next.updated.connect(func(version: String, _notes: String) -> void: told.append(version))
	_added(next)
	await _seconds(0.3)
	assert_eq(told, [], "told once")


## A game that needs longer to start than a check may take still asks: only the time since the
## question counts.
func case_a_slow_start_does_not_use_up_the_time() -> void:
	var service: UpdateService = _service()
	service.checker.timeout_seconds = 5.0
	OS.delay_msec(5500)
	_added(service)
	await _offered(service)


func case_a_silent_server_is_left_after_a_while() -> void:
	_server.set_mode(ReleaseServer.SILENT)
	var service: UpdateService = _service()
	service.checker.timeout_seconds = 1.0
	_added(service)
	assert_true(service.checker.is_checking(), "asks")
	await _until(func() -> bool: return not service.checker.is_checking(), "the end of the check")
	assert_eq([service.state, service.available], [UpdateService.IDLE, null], "quiet")
	assert_true(service.store.is_check_due(int(Time.get_unix_time_from_system())), "nobody answered: it does not count")


func case_a_kept_answer_is_used_without_asking() -> void:
	var service: UpdateService = _added(_service())
	await _offered(service)
	service.free()
	_server.take_log()
	service = _added(_service())
	assert_true(service.is_offered(), "at once")
	await _seconds(0.3)
	assert_eq(_server.take_log(), [])
	service.store.remember_check(int(Time.get_unix_time_from_system()) - 1801, "")
	service.free()
	service = _added(_service())
	await _until(func() -> bool: return _server.take_log().size() == 1, "asking again after 30 minutes")


func case_no_offer_for_the_same_or_an_older_release() -> void:
	for version: String in ["9.1.0", "9.2.0", "9.10.0", "10.0.0"]:
		var service: UpdateService = _added(_service(version))
		service.store.remember_check(0, "")
		service.check()
		await _until(func() -> bool: return not service.checker.is_checking() and not service.store.is_check_due(
				int(Time.get_unix_time_from_system())), "the answer")
		assert_null(service.available, version)
		service.free()


func case_the_setting_turns_it_off() -> void:
	var service: UpdateService = _service()
	service.checks_on = false
	_added(service)
	await _seconds(0.3)
	assert_eq(_server.take_log(), [])
	assert_false(service.is_offered())
	service.set_checks_on(true)
	await _offered(service)
	service.set_checks_on(false)
	assert_false(service.is_offered())


func case_an_unsupported_copy_does_nothing() -> void:
	_write(_exe + ".old", _old)
	var service: UpdateService = _service()
	service.platform.reason = UpdatePlatform.EDITOR
	_added(service)
	await _seconds(0.5)
	service.check()
	service.update_now()
	assert_eq(_server.take_log(), [])
	assert_eq([service.state, service.available], [UpdateService.IDLE, null])
	assert_eq(_names().size(), 2, "no file is touched")


func case_later() -> void:
	var service: UpdateService = _added(_service())
	await _offered(service)
	service.later()
	assert_false(service.is_offered())
	assert_not_null(service.available, "still known, for the join screen")
	service.free()
	service = _added(_service())
	assert_false(service.is_offered(), "back in the menu in the same session")
	service.free()
	_server.offer("9.2.0", _new)
	service = _service()
	service.store.remember_check(0, "")
	_added(service)
	await _offered(service)
	assert_eq(service.available.version, "9.2.0", "a newer one is offered again")


func case_offline_and_refused_checks_are_quiet() -> void:
	_server.set_mode(ReleaseServer.LIMITED)
	var service: UpdateService = _added(_service())
	await _until(func() -> bool: return not service.checker.is_checking(), "the refusal")
	assert_eq([service.state, service.is_offered()], [UpdateService.IDLE, false])
	assert_false(service.store.is_check_due(int(Time.get_unix_time_from_system())), "it answered: wait 30 minutes")
	service.free()
	service = _service()
	service.store.remember_check(0, "")
	(service.source as LocalUpdateSource).base = "http://127.0.0.1:1"
	_added(service)
	await _until(func() -> bool: return not service.checker.is_checking(), "the failure")
	assert_eq([service.state, service.is_offered()], [UpdateService.IDLE, false])
	assert_true(service.store.is_check_due(int(Time.get_unix_time_from_system())), "nobody answered: ask again soon")


func case_a_damaged_download() -> void:
	var service: UpdateService = await _failure(ReleaseServer.DAMAGED, UpdateDownloader.DAMAGED)
	# "Try again" asks for the release first, then works.
	_server.set_mode(ReleaseServer.GOOD)
	_server.take_log()
	service.update_now()
	await _until(func() -> bool: return _quits > 0, "the second try")
	assert_eq(_server.take_log()[0], "/latest PatWorld")
	assert_true(FileAccess.get_file_as_bytes(_exe) == _new)


func case_a_cut_download() -> void:
	await _failure(ReleaseServer.CUT, UpdateDownloader.STOPPED)


func case_a_download_that_hangs() -> void:
	await _failure(ReleaseServer.HANG, UpdateDownloader.STOPPED, 1.0)


func case_a_file_that_is_too_short() -> void:
	await _failure(ReleaseServer.SHORT, UpdateDownloader.DAMAGED)


func case_a_file_that_is_too_long() -> void:
	await _failure(ReleaseServer.LONG, UpdateDownloader.DAMAGED)


func case_a_missing_file() -> void:
	await _failure(ReleaseServer.NOT_FOUND, UpdateDownloader.SERVER)


func case_a_redirect_to_another_place() -> void:
	await _failure(ReleaseServer.AWAY, UpdateDownloader.REDIRECT)
	assert_false(_server.take_log().has("/file PatWorld"), "never asked")


func case_redirects_in_a_circle() -> void:
	await _failure(ReleaseServer.CIRCLE, UpdateDownloader.REDIRECT)


func case_a_file_that_is_no_program() -> void:
	var text: PackedByteArray = _new.duplicate()
	text[0] = 0x3c
	_server.offer("9.1.0", text)
	await _failure(ReleaseServer.GOOD, UpdateDownloader.DAMAGED)


func case_the_connection_is_gone() -> void:
	var service: UpdateService = _added(_service())
	await _offered(service)
	_server.stop()
	service.update_now()
	await _until(func() -> bool: return service.state == UpdateService.FAILED, "the failure")
	assert_eq(service.reason, UpdateDownloader.OFFLINE)
	assert_eq(_names(), ["PatWorld.exe"])
	_server = ReleaseServer.new()
	_server.start()


func case_a_folder_that_cannot_be_written() -> void:
	var service: UpdateService = _added(_service())
	await _offered(service)
	# A folder has the name of the file: opening it for writing fails, as without permission.
	DirAccess.make_dir_absolute(_exe + ".new")
	service.update_now()
	await _until(func() -> bool: return service.state == UpdateService.FAILED, "the failure")
	assert_eq(service.reason, UpdateDownloader.FOLDER)
	DirAccess.remove_absolute(_exe + ".new")
	service.dismiss_failure()
	assert_true(service.is_offered(), "offered again")


func case_cancel_in_the_middle() -> void:
	var service: UpdateService = _added(_service())
	await _offered(service)
	_server.set_mode(ReleaseServer.SLOW)
	service.update_now()
	await _until(func() -> bool: return service.progress() > 100000, "some progress")
	assert_true(FileAccess.file_exists(_exe + ".new"))
	assert_true(service.progress() < SIZE)
	service.cancel()
	assert_eq(service.state, UpdateService.IDLE)
	assert_true(service.is_offered())
	assert_eq(_names(), ["PatWorld.exe"], "nothing left over")
	await _seconds(0.3)
	assert_eq([service.state, _quits], [UpdateService.IDLE, 0], "nothing comes after it")
	_server.set_mode(ReleaseServer.GOOD)
	service.update_now()
	await _until(func() -> bool: return _quits > 0, "a new try")


func case_leaving_the_menu_stops_the_download() -> void:
	var service: UpdateService = _added(_service())
	await _offered(service)
	_server.set_mode(ReleaseServer.SLOW)
	service.update_now()
	await _until(func() -> bool: return service.progress() > 0, "some progress")
	service.free()
	assert_eq(_names(), ["PatWorld.exe"])


func case_another_window_holds_the_exe() -> void:
	var service: UpdateService = _added(_service())
	await _offered(service)
	var other: FileAccess = FileAccess.open(_exe, FileAccess.READ)
	service.update_now()
	await _until(func() -> bool: return service.state == UpdateService.INSTALLING, "the swap")
	await _seconds(1.2)
	assert_eq([service.state, _quits], [UpdateService.INSTALLING, 0], "waits for it")
	assert_true(FileAccess.get_file_as_bytes(_exe) == _old)
	service.cancel()
	assert_eq(service.state, UpdateService.INSTALLING, "too late to cancel")
	service._tries = UpdateService.INSTALL_TRIES
	await _until(func() -> bool: return service.state == UpdateService.FAILED, "giving up")
	assert_eq(service.reason, UpdateInstaller.AGAIN)
	assert_eq(_names(), ["PatWorld.exe"])
	assert_null(service.store.pending_for(_exe))
	other.close()
	service.update_now()
	await _until(func() -> bool: return _quits > 0, "a new try")


func case_the_new_game_does_not_start() -> void:
	var service: UpdateService = _added(_service())
	_files.start_works = false
	await _offered(service)
	service.update_now()
	await _until(func() -> bool: return service.state == UpdateService.FAILED, "the failure")
	assert_eq(service.reason, UpdateInstaller.START_FAILED)
	assert_eq(_names(), ["PatWorld.exe"])
	assert_true(FileAccess.get_file_as_bytes(_exe) == _old)
	assert_null(service.store.pending_for(_exe))
	assert_eq(_quits, 0)


## The computer went off after the first rename: an unfinished update of this exe.
func case_the_next_start_after_a_crash() -> void:
	var service: UpdateService = _service()
	var pending: UpdateStore.Pending = UpdateStore.Pending.new()
	pending.exe_path = _exe
	pending.to_version = "9.1.0"
	service.store.set_pending(pending)
	_write(_dir.path_join("PatWorld-update.exe"), _new)
	_write(_exe + ".new", _new.slice(0, 5000))
	var told: Array = []
	service.updated.connect(func(version: String, _notes: String) -> void: told.append(version))
	_added(service)
	await _until(func() -> bool: return _names() == ["PatWorld.exe"], "the leftovers to go")
	assert_eq(told, [], "it was not updated")
	assert_null(service.store.pending_for(_exe))
	await _offered(service)


## The computer went off between the two renames, and the player starts the "-update" exe.
func case_a_start_as_the_waiting_update() -> void:
	DirAccess.remove_absolute(_exe)
	_write(_exe + ".old", _old)
	var staged: String = _dir.path_join("PatWorld-update.exe")
	_write(staged, _new)
	var service: UpdateService = _service("9.1.0")
	service.platform.exe_path = staged
	_added(service)
	await _until(func() -> bool: return _quits > 0, "the right name")
	assert_eq(_files.started, [_exe])
	assert_eq(_names(), ["PatWorld.exe", "PatWorld.exe.old"])
	assert_true(FileAccess.get_file_as_bytes(_exe) == _new)


# --- the main menu ---------------------------------------------------------------------

## The main menu with an updater that asks the local server.
func _menu(version: String = "9.0.0") -> MainMenu:
	var menu: MainMenu = MENU.instantiate() as MainMenu
	_tree().root.add_child(menu)
	_nodes.append(menu)
	menu.updates.join_button.free()
	menu.updates.free()
	menu.updates = UpdateMenu.new(menu, _service(version))
	menu.root.add_child(menu.updates)
	return menu


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventAction = InputEventAction.new()
		event.action = action
		event.pressed = pressed
		_tree().root.push_input(event)
	await _tree().process_frame


func _focused() -> Control:
	return _tree().root.gui_get_focus_owner()


func case_menu_without_updates_shows_only_the_version() -> void:
	var menu: MainMenu = MENU.instantiate() as MainMenu
	_tree().root.add_child(menu)
	_nodes.append(menu)
	await _seconds(0.2)
	assert_false(menu.updates.service.is_supported())
	assert_false(menu.updates.banner.visible or menu.updates.dialog.visible or menu.updates.join_button.visible)
	assert_eq(menu.updates.version_label.text, "v" + str(ProjectSettings.get_setting("application/config/version")))
	assert_eq(_server.take_log(), [])


func case_menu_whats_new_needs_no_internet() -> void:
	var menu: MainMenu = MENU.instantiate() as MainMenu
	_tree().root.add_child(menu)
	_nodes.append(menu)
	await _seconds(0.2)
	var item: Button = menu.main_panel.buttons[MainMenuPanel.ACTION_NEWS]
	item.grab_focus()
	await _press(&"ui_accept")
	var dialog: UpdateDialog = menu.updates.dialog
	assert_true(dialog.visible and dialog.well.visible)
	assert_eq(dialog.title_label.text, "What's new in " + str(ProjectSettings.get_setting("application/config/version")))
	assert_eq(_focused(), dialog.close_button)
	await _press(&"ui_page_down")
	assert_true(dialog.scroll.scroll_vertical > 0, "the earlier versions are further down")
	await _press(&"ui_cancel")
	assert_false(dialog.visible)
	assert_eq(_focused(), item, "back where it was")
	item.pressed.emit()
	assert_true(dialog.visible and dialog.scroll.scroll_vertical == 0, "opens at the top again")
	await _press(&"ui_accept")
	assert_false(dialog.visible, "Enter closes it")
	assert_eq(_server.take_log(), [])


func case_menu_banner_notes_and_later() -> void:
	var menu: MainMenu = _menu()
	var updates: UpdateMenu = menu.updates
	await _until(func() -> bool: return updates.banner.visible, "the banner")
	await _tree().process_frame
	assert_eq(updates.banner.text_label.text, "Update 9.1.0 is ready")
	var screen: Rect2 = Rect2(0, 0, 480, 270)
	assert_true(screen.encloses(updates.banner.get_global_rect()))
	assert_false(updates.banner.get_global_rect().intersects(menu.main_panel.get_global_rect()))
	assert_false(updates.banner.get_global_rect().intersects(updates.version_label.get_global_rect()))
	menu.show_screen(MainMenu.SCREEN_SETTINGS)
	assert_false(updates.banner.visible, "only on the main screen")
	menu.show_screen(MainMenu.SCREEN_MAIN)
	assert_true(updates.banner.visible)
	# By keyboard: down from Quit to the banner, over to What's new, Enter.
	menu.main_panel.buttons[MainMenuPanel.ACTION_QUIT].grab_focus()
	await _press(&"ui_down")
	assert_true(updates.banner.is_ancestor_of(_focused()), "reached with the arrow keys")
	updates.banner.notes_button.grab_focus()
	await _press(&"ui_accept")
	assert_true(updates.dialog.visible and updates.dialog.well.visible)
	assert_eq(updates.dialog.title_label.text, "What's new in 9.1.0")
	for direction: StringName in [&"ui_left", &"ui_left", &"ui_right", &"ui_down", &"ui_down", &"ui_focus_next", &"ui_focus_next"]:
		await _press(direction)
		assert_true(updates.dialog.is_ancestor_of(_focused()), "the keys stay in the window: %s" % direction)
	await _press(&"ui_cancel")
	assert_false(updates.dialog.visible)
	assert_eq(menu.screen, MainMenu.SCREEN_MAIN)
	assert_eq(_focused(), updates.banner.notes_button, "back where it was")
	updates.banner.later_button.pressed.emit()
	assert_false(updates.banner.visible)
	assert_true(menu.main_panel.is_ancestor_of(_focused()))


func case_menu_progress_cancel_and_update() -> void:
	var menu: MainMenu = _menu()
	var updates: UpdateMenu = menu.updates
	await _until(func() -> bool: return updates.banner.visible, "the banner")
	_server.set_mode(ReleaseServer.SLOW)
	updates.banner.update_button.grab_focus()
	await _press(&"ui_accept")
	assert_true(updates.dialog.visible and updates.dialog.bar.visible)
	await _until(func() -> bool: return updates.dialog.bar.value > 0.05, "the bar")
	assert_true(updates.dialog.text_label.text.ends_with(" of 3.1 MB"), updates.dialog.text_label.text)
	assert_eq(_focused(), updates.dialog.close_button)
	await _press(&"ui_cancel")
	assert_false(updates.dialog.visible, "Esc cancels")
	assert_eq(updates.service.state, UpdateService.IDLE)
	assert_eq(_names(), ["PatWorld.exe"])
	_server.set_mode(ReleaseServer.GOOD)
	updates.banner.update_button.pressed.emit()
	await _until(func() -> bool: return _quits > 0, "the update")
	assert_true(updates.dialog.close_button.disabled, "too late to cancel")


func case_menu_failure() -> void:
	var menu: MainMenu = _menu()
	var updates: UpdateMenu = menu.updates
	var opened: Array[String] = []
	updates.open_page = func(url: String) -> void: opened.append(url)
	await _until(func() -> bool: return updates.banner.visible, "the banner")
	DirAccess.make_dir_absolute(_exe + ".new")
	updates.banner.update_button.pressed.emit()
	await _until(func() -> bool: return updates.service.state == UpdateService.FAILED, "the failure")
	DirAccess.remove_absolute(_exe + ".new")
	assert_true(updates.dialog.visible and updates.dialog.page_button.visible)
	assert_true(updates.dialog.text_label.text.replace("\n", " ").contains("cannot save files in its own folder"))
	assert_eq(_focused(), updates.dialog.page_button)
	await _press(&"ui_accept")
	assert_eq(opened, [updates.service.source.page_url()])
	await _press(&"ui_cancel")
	assert_false(updates.dialog.visible)
	assert_true(updates.banner.visible, "offered again")


func case_menu_says_that_it_was_updated() -> void:
	var service: UpdateService = _service("9.1.0")
	var pending: UpdateStore.Pending = UpdateStore.Pending.new()
	pending.exe_path = _exe
	pending.from_version = "9.0.0"
	pending.to_version = "9.1.0"
	pending.notes = "New\n- Something"
	service.store.set_pending(pending)
	service.free()
	var menu: MainMenu = _menu("9.1.0")
	await _until(func() -> bool: return menu.updates.dialog.visible, "the window")
	assert_eq(menu.updates.dialog.title_label.text, "Updated to 9.1.0")
	assert_eq(menu.updates.dialog.notes_label.text, "New\n- Something")
	await _press(&"ui_accept")
	assert_false(menu.updates.dialog.visible)
	assert_eq(_focused(), menu.main_panel.first_button())


func case_menu_update_button_when_joining_fails() -> void:
	var menu: MainMenu = _menu()
	var updates: UpdateMenu = menu.updates
	await _until(func() -> bool: return updates.banner.visible, "the banner")
	menu.show_screen(MainMenu.SCREEN_JOIN)
	GameServer.join_failed.emit(NetProtocol.REASON_FULL)
	assert_false(updates.join_button.visible, "another reason")
	GameServer.join_failed.emit(NetProtocol.REASON_VERSION)
	await _tree().process_frame
	assert_true(updates.join_button.is_visible_in_tree())
	assert_true(Rect2(0, 0, 480, 270).encloses(updates.join_button.get_global_rect()))
	GameServer.joining.emit(&"connecting", 0.0)
	assert_false(updates.join_button.visible)
	GameServer.join_failed.emit(NetProtocol.REASON_VERSION)
	_server.set_mode(ReleaseServer.SLOW)
	updates.join_button.grab_focus()
	await _press(&"ui_accept")
	assert_true(updates.dialog.visible and updates.dialog.bar.visible)
	await _press(&"ui_cancel")
	assert_eq(menu.screen, MainMenu.SCREEN_JOIN, "Esc only cancels the download")
	assert_eq(_focused(), updates.join_button)
	menu.show_screen(MainMenu.SCREEN_MAIN)
	menu.show_screen(MainMenu.SCREEN_JOIN)
	assert_false(updates.join_button.visible, "gone with the message")
