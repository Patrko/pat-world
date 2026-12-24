extends TestCase
## Which copies of the game may update themselves, what is kept between starts, and the
## texts (SPEC 11.2): UpdatePlatform, UpdateStore, UpdateTexts, the setting.

var _path: String = ""


func before_each() -> void:
	_path = "user://_test_updates_%d.json" % Time.get_ticks_usec()


func after_each() -> void:
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)


func test_only_the_exported_windows_game() -> void:
	const EXE: String = "C:/Games/PatWorld.exe"
	assert_eq(UpdatePlatform.reason_for("Windows", false, true, true, EXE), &"")
	assert_eq(UpdatePlatform.reason_for("Windows", false, true, true, "C:/My Games/Pat World (1).EXE"), &"")
	assert_eq(UpdatePlatform.reason_for("Linux", false, true, true, EXE), UpdatePlatform.NOT_WINDOWS)
	assert_eq(UpdatePlatform.reason_for("macOS", false, true, true, EXE), UpdatePlatform.NOT_WINDOWS)
	assert_eq(UpdatePlatform.reason_for("Windows", true, true, true, EXE), UpdatePlatform.EDITOR)
	assert_eq(UpdatePlatform.reason_for("Windows", false, false, true, EXE), UpdatePlatform.NOT_RELEASE)
	assert_eq(UpdatePlatform.reason_for("Windows", false, true, false, EXE), UpdatePlatform.WRONG_PROCESSOR)
	for path: String in ["C:/x/Godot_v4.7.2-stable_win64.exe", "C:/x/godot.exe", "C:/x/PatWorld.console.exe",
			"C:/x/Godot_console.exe", "C:/x/PatWorld", "C:/x/PatWorld.com"]:
		assert_eq(UpdatePlatform.reason_for("Windows", false, true, true, path), UpdatePlatform.GODOT_PROGRAM, path)


func test_this_godot_is_not_supported() -> void:
	var platform: UpdatePlatform = UpdatePlatform.current()
	assert_false(platform.is_supported())
	assert_false(platform.reason.is_empty())
	assert_false(UpdatePlatform.has_pack(platform.exe_path), "Godot has no game inside")


func test_asks_every_30_minutes_at_most() -> void:
	var store: UpdateStore = UpdateStore.new(_path)
	const NOW: int = 1800000000
	assert_true(store.is_check_due(NOW), "never asked")
	store.remember_check(NOW, "{\"a\": \"1\"}")
	store = UpdateStore.new(_path)
	assert_false(store.is_check_due(NOW))
	assert_false(store.is_check_due(NOW + 30 * 60 - 1))
	assert_true(store.is_check_due(NOW + 30 * 60))
	assert_true(store.is_check_due(NOW - 1), "the clock was put back")
	assert_eq(store.last_answer(), "{\"a\": \"1\"}")
	store.remember_check(NOW + 1800, "")
	assert_eq(store.last_answer(), "{\"a\": \"1\"}", "a refusal keeps the last answer")
	assert_false(store.is_check_due(NOW + 1801), "but counts")


func test_the_pending_update() -> void:
	var store: UpdateStore = UpdateStore.new(_path)
	const EXE: String = "C:/Spiele/J\u00f6rg's/PatWorld (1).exe"
	assert_null(store.pending_for(EXE))
	var pending: UpdateStore.Pending = UpdateStore.Pending.new()
	pending.exe_path = EXE
	pending.from_version = "2.0.0"
	pending.to_version = "2.1.0"
	pending.notes = "New\n- \"Fishing\""
	store.remember_check(5, "x")
	assert_true(store.set_pending(pending))
	store = UpdateStore.new(_path)
	assert_null(store.pending_for("C:/Other/PatWorld.exe"), "another copy of the game")
	var read: UpdateStore.Pending = store.pending_for(EXE.to_upper())
	if assert_not_null(read, "capitals do not matter in a Windows path"):
		assert_eq([read.exe_path, read.from_version, read.to_version, read.notes], [EXE, "2.0.0", "2.1.0", "New\n- \"Fishing\""])
	store.clear_pending()
	assert_null(store.pending_for(EXE))
	assert_eq(store.last_answer(), "x", "the rest stays")


func test_broken_files_are_empty_ones() -> void:
	for text: String in ["", "{", "[]", "7", "{\"checked\": \"soon\", \"answer\": 5, \"pending\": []}", "{\"pending\": {\"exe\": 1}}"]:
		var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var store: UpdateStore = UpdateStore.new(_path)
		assert_true(store.is_check_due(1800000000), text)
		assert_eq(store.last_answer(), "", text)
		assert_null(store.pending_for("C:/PatWorld.exe"), text)


func test_the_setting() -> void:
	var s: SettingsModel = SettingsModel.new()
	assert_true(s.check_for_updates, "on by default")
	s.check_for_updates = false
	assert_false(s.copy().check_for_updates)
	assert_false(s.equals(SettingsModel.new()))
	assert_eq(s.save(_path), OK)
	assert_false(SettingsModel.load_from(_path).check_for_updates)
	assert_true(SettingsModel.load_from(_path).equals(s))
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(SettingsModel.SECTION_UPDATES, "check_for_updates", "no")
	assert_true(SettingsModel.from_config(cfg).check_for_updates, "not a bool: default")


func test_texts() -> void:
	assert_eq(UpdateTexts.ready("2.1.0"), "Update 2.1.0 is ready")
	assert_eq(UpdateTexts.progress(43210000, 113819384), "43.2 of 113.8 MB")
	for reason: StringName in [UpdateDownloader.OFFLINE, UpdateDownloader.STOPPED, UpdateDownloader.SERVER, UpdateDownloader.REDIRECT,
			UpdateDownloader.DAMAGED, UpdateDownloader.FOLDER, UpdateDownloader.DISK_FULL, UpdateInstaller.AGAIN,
			UpdateInstaller.SWAP_FAILED, UpdateInstaller.START_FAILED]:
		assert_true(UpdateTexts.FAILURES.has(reason), String(reason))
	assert_true(UpdateTexts.page_helps(UpdateDownloader.FOLDER))


func test_the_address_in_a_redirect() -> void:
	assert_eq(UpdateDownloader.location_of(["Server: x", "LOCATION:  https://a/b "]), "https://a/b")
	assert_eq(UpdateDownloader.location_of(["Server: x"]), "")
	assert_eq(UpdateDownloader.location_of(["Location: https://a/b", "location: https://c/d"]), "", "two are none")


func test_splitting_an_address() -> void:
	assert_eq(UpdateDownloader.split_url("https://github.com/a/b?c=%2Fd#e"), [true, "github.com", 443, "/a/b?c=%2Fd"])
	assert_eq(UpdateDownloader.split_url("http://127.0.0.1:8080/a"), [false, "127.0.0.1", 8080, "/a"])
	for bad: String in ["", "/a", "https://", "https:///a", "ftp://x/a", "https://x"]:
		assert_eq(UpdateDownloader.split_url(bad), [], bad)
