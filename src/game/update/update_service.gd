class_name UpdateService
extends Node
## The whole update, from "is there a newer version?" to starting it (SPEC 11.2). Lives in
## the main menu only (UpdateMenu), so nothing is offered or installed while a world runs;
## leaving the menu stops it. Views read `state`, `available`, `reason` and progress(), and
## call update_now(), cancel(), later() and dismiss_failure().
##
## On entering the tree, in a copy of the game that can update itself (UpdatePlatform):
## finishes an update that crashed halfway, deletes the leftovers of the last one (trying
## again while the old game closes), tells about an update that has just been done
## (`updated`), and asks for the newest release when the setting is on and 30 minutes have
## passed. The answer kept from last time is used at once. Anywhere else it does nothing.

signal changed
## First start after an update.
signal updated(version: String, notes: String)

## Nothing going on, or an update that is ready (`available`).
const IDLE: StringName = &"idle"
const DOWNLOADING: StringName = &"downloading"
const CHECKING_FILE: StringName = &"checking_file"
const INSTALLING: StringName = &"installing"
const FAILED: StringName = &"failed"
## Tries of a swap that something holds up, and of deleting the leftovers.
const INSTALL_TRIES: int = 24
const CLEAN_TRIES: int = 60
const TRY_SECONDS: float = 0.5
## After a request that reached nobody, wait this long before another menu asks again.
const UNREACHED_WAIT_MSEC: int = 60 * 1000
## Failures after which "Try again" asks for the newest release first: the kept answer may
## be about a file that has been replaced.
const ASK_AGAIN_AFTER: Array[StringName] = [
	UpdateDownloader.SERVER, UpdateDownloader.REDIRECT, UpdateDownloader.DAMAGED,
]

## Set before entering the tree (tests and dev scenes); the defaults are the real ones.
var source: UpdateSource = UpdateSource.new()
var platform: UpdatePlatform = null
var store: UpdateStore = UpdateStore.new()
var files: UpdateFiles = UpdateFiles.new()
var current_version: String = ""
var checks_on: bool = true
## Ends the game after the swap, and shows a text when even the way back failed.
var quit_game: Callable = Callable()
var alert: Callable = Callable()

var state: StringName = IDLE
## The newer release, or null.
var available: ReleaseInfo = null
## Why the last try failed (UpdateDownloader and UpdateInstaller constants).
var reason: StringName = &""
var checker: UpdateChecker = null
var downloader: UpdateDownloader = null

var _installer: UpdateInstaller = null
var _tries: int = 0
var _wait: float = 0.0
var _cleaning: bool = false
var _pending: UpdateStore.Pending = null
var _update_after_check: bool = false

## "Later" for this version, until the game is started again.
static var _put_off: String = ""
static var _unreached_msec: int = -UNREACHED_WAIT_MSEC


func _init() -> void:
	name = "UpdateService"
	current_version = str(ProjectSettings.get_setting("application/config/version", ""))
	quit_game = _quit
	alert = OS.alert
	checker = UpdateChecker.new()
	checker.finished.connect(_on_checked)
	add_child(checker)
	downloader = UpdateDownloader.new()
	downloader.succeeded.connect(_on_downloaded)
	downloader.failed.connect(_on_failed)
	add_child(downloader)


func _ready() -> void:
	if platform == null:
		platform = UpdatePlatform.current()
	if not is_supported():
		return
	_installer = UpdateInstaller.new(platform.exe_path, files)
	if _installer.needs_heal():
		# After the menu is built: nothing may be loaded once the exe has its new name.
		_heal.call_deferred()
	else:
		_open()


func _heal() -> void:
	if _installer.heal():
		_end_game()
	else:
		_open()


func _open() -> void:
	UpdateInstaller.hold_exe(platform.exe_path)
	_pending = store.pending_for(platform.exe_path)
	_start_cleaning()
	if _pending != null and _pending.to_version == current_version:
		# Told once, however long the leftovers take.
		store.clear_pending()
		updated.emit.call_deferred(_pending.to_version, _pending.notes)
	check()


func is_supported() -> bool:
	return platform != null and platform.is_supported()


## True when the banner should show.
func is_offered() -> bool:
	return available != null and state == IDLE and available.version != _put_off


## Downloading or installing.
func is_busy() -> bool:
	return state == DOWNLOADING or state == CHECKING_FILE or state == INSTALLING


## Uses the kept answer, and asks for a new one when it is time (class comment).
func check() -> void:
	if not is_supported() or is_busy():
		return
	if not checks_on:
		available = null
		changed.emit()
		return
	var kept: String = store.last_answer()
	# Without one (the file could not be written) what is known stays known.
	if not kept.is_empty():
		_consider(kept)
	if store.is_check_due(_now()) and Time.get_ticks_msec() - _unreached_msec >= UNREACHED_WAIT_MSEC:
		checker.start(source)


## Turns the setting on or off.
func set_checks_on(on: bool) -> void:
	if checks_on != on:
		checks_on = on
		check()


## "Later": no banner for this version until the next start of the game.
func later() -> void:
	if available != null:
		_put_off = available.version
	changed.emit()


## "Update now" and "Try again".
func update_now() -> void:
	if available == null or is_busy():
		return
	if state == FAILED and ASK_AGAIN_AFTER.has(reason) and checker.start(source):
		_update_after_check = true
		_set_state(DOWNLOADING)
		return
	_download()


## Stops the download. Not possible any more while the new version is put in place.
func cancel() -> void:
	if state != DOWNLOADING and state != CHECKING_FILE:
		return
	_update_after_check = false
	downloader.cancel()
	_set_state(IDLE)


## Closes the message about a failure; the update is offered again.
func dismiss_failure() -> void:
	if state == FAILED:
		_set_state(IDLE)


## Bytes received.
func progress() -> int:
	return downloader.received() if downloader.is_running() else 0


func _process(delta: float) -> void:
	if state == DOWNLOADING and downloader.is_checking_file():
		_set_state(CHECKING_FILE)
	if _installer == null or (state != INSTALLING and not _cleaning):
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = TRY_SECONDS
	if state == INSTALLING:
		_try_install()
	else:
		_try_cleaning()


func _exit_tree() -> void:
	if state == INSTALLING and _installer != null:
		_installer.abandon()
		store.clear_pending()


func _download() -> void:
	# The download and the swap remove old leftovers themselves.
	_cleaning = false
	reason = &""
	_set_state(DOWNLOADING)
	downloader.start(available, _installer.new_path(), source)


func _on_checked(reached: bool, answer: String) -> void:
	if reached:
		store.remember_check(_now(), answer)
	else:
		_unreached_msec = Time.get_ticks_msec()
	if _update_after_check:
		_update_after_check = false
		if answer.is_empty():
			_on_failed(UpdateDownloader.SERVER if reached else UpdateDownloader.OFFLINE)
			return
		_consider(answer)
		if available != null:
			_download()
		else:
			_set_state(IDLE)
	elif not answer.is_empty() and checks_on and not is_busy():
		_consider(answer)


## Offers the release in `answer` when it is right and newer than this game.
func _consider(answer: String) -> void:
	available = null
	if not answer.is_empty():
		var release: ReleaseInfo = ReleaseInfo.parse(answer, source)
		if release.is_valid() and VersionCompare.is_newer(release.version, current_version):
			available = release
	changed.emit()


func _on_downloaded() -> void:
	var pending: UpdateStore.Pending = UpdateStore.Pending.new()
	pending.exe_path = platform.exe_path
	pending.from_version = current_version
	pending.to_version = downloader.release.version
	pending.notes = downloader.release.notes
	store.set_pending(pending)
	_tries = 0
	# One frame shows "Starting the new version..." first.
	_wait = 0.1
	_set_state(INSTALLING)


func _try_install() -> void:
	UpdateInstaller.release_exe()
	var result: StringName = _installer.step()
	if result == UpdateInstaller.STARTED:
		_end_game()
		return
	if result == UpdateInstaller.RESTART_BY_HAND:
		alert.call(UpdateTexts.RESTART_BY_HAND, "Pat World")
		_end_game()
		return
	if result == UpdateInstaller.RESTART_STAGED:
		alert.call(UpdateTexts.RESTART_STAGED % _installer.staged_path().get_file(), "Pat World")
		_end_game()
		return
	UpdateInstaller.hold_exe(platform.exe_path)
	_tries += 1
	if result == UpdateInstaller.AGAIN and _tries < INSTALL_TRIES:
		return
	_installer.abandon()
	store.clear_pending()
	_on_failed(result)


## The swap is done: from here the files and the record belong to the game that starts next.
func _end_game() -> void:
	_installer = null
	quit_game.call()


func _on_failed(why: StringName) -> void:
	reason = why
	_set_state(FAILED)


func _start_cleaning() -> void:
	_cleaning = true
	_tries = 0
	_wait = 0.0


func _try_cleaning() -> void:
	_tries += 1
	if _installer.clean_up(_pending != null):
		_cleaning = false
		store.clear_pending()
	elif _tries >= CLEAN_TRIES:
		# Something keeps a file: the next start tries again.
		_cleaning = false


func _set_state(to: StringName) -> void:
	if state != to:
		state = to
		changed.emit()


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


## Quits, with every node asleep: nothing may be loaded after the swap (UpdateInstaller).
func _quit() -> void:
	set_process(false)
	get_tree().root.process_mode = PROCESS_MODE_DISABLED
	get_tree().quit()
