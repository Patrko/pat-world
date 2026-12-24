class_name UpdateTexts
extends RefCounted
## Every text about updates that a player sees (SPEC 11.2). Static and pure.

const UPDATE_NOW: String = "Update now"
const WHATS_NEW: String = "What's new"
const LATER: String = "Later"
const CANCEL: String = "Cancel"
const CLOSE: String = "Close"
const OK_TEXT: String = "OK"
const TRY_AGAIN: String = "Try again"
const OPEN_PAGE: String = "Download page"
const JOIN_UPDATE: String = "Update"
const FAILED_TITLE: String = "The update did not work"
const NO_NOTES: String = "Small fixes and improvements."
const CONNECTING: String = "Connecting..."
const CHECKING_FILE: String = "Checking the download..."
const INSTALLING: String = "Starting the new version..."
const BYTES_PER_MB: float = 1000000.0

const FAILURES: Dictionary[StringName, String] = {
	UpdateDownloader.OFFLINE: "The download could not be reached. Check your internet and try again.",
	UpdateDownloader.STOPPED: "The download stopped halfway. Check your internet and try again.",
	UpdateDownloader.SERVER: "The download is not there right now. Try again later.",
	UpdateDownloader.REDIRECT: "The download did not come from the right place, so it was not used.",
	UpdateDownloader.DAMAGED: "The download was damaged, so it was not used. Try again.",
	UpdateDownloader.FOLDER: "The game cannot save files in its own folder. Get the new version from the download page.",
	UpdateDownloader.DISK_FULL: "There is not enough room on this disk. Make some room and try again.",
	UpdateInstaller.AGAIN: "The file of the game is in use. Close other Pat World windows and try again.",
	UpdateInstaller.SWAP_FAILED: "Windows did not allow the change. Try again, or get the new version from the download page.",
	UpdateInstaller.START_FAILED: "Windows did not start the new version. Try again, or get it from the download page.",
}
const UNCHANGED: String = "Your game and worlds are unchanged."
const RESTART_BY_HAND: String = "The update is ready. Please start Pat World again."
const RESTART_STAGED: String = "The update is ready. Please start %s, in the folder of the game."
## Failures where the download page helps.
const PAGE_HELPS: Array[StringName] = [
	UpdateDownloader.SERVER, UpdateDownloader.REDIRECT, UpdateDownloader.FOLDER,
	UpdateInstaller.AGAIN, UpdateInstaller.SWAP_FAILED, UpdateInstaller.START_FAILED,
]


static func ready(version: String) -> String:
	return "Update %s is ready" % version


static func whats_new_title(version: String) -> String:
	return "What's new in %s" % version


static func updating(version: String) -> String:
	return "Updating to %s" % version


static func updated(version: String) -> String:
	return "Updated to %s" % version


## The version in the corner of the menu.
static func version_label(version: String) -> String:
	return "v" + version


## "43.2 of 113.8 MB".
static func progress(received: int, size: int) -> String:
	return "%.1f of %.1f MB" % [received / BYTES_PER_MB, size / BYTES_PER_MB]


static func failure(reason: StringName) -> String:
	return "%s %s" % [FAILURES.get(reason, FAILURES[UpdateInstaller.SWAP_FAILED]), UNCHANGED]


static func page_helps(reason: StringName) -> bool:
	return PAGE_HELPS.has(reason)
