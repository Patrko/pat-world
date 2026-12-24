extends Node
## Dev scenes for the screenshots of the updater in the main menu (SPEC 11.2). Capture
## windowed with the capture tool, e.g.
##   tools/godot.sh --path . -s tools/capture_scene.gd -- --scene=res://src/game/dev/update_banner.tscn --out=update_banner.png --delay=1.0
## The update_*.tscn scenes only differ in `shot`. No network and no files: a made-up
## release is put into the updater, which does nothing in this Godot (UpdatePlatform).
## - banner, notes, progress, installing, failed, folder, updated: as named;
## - join: joining failed because the versions differ, with the Update button.

const MENU_SCENE: String = "res://src/game/menu/main_menu.tscn"
const FOLDER: String = "user://_update_preview"
const NOTES: String = """## New in this version
* **Ice fishing**: cut a hole in the ice and wait for a bite. Every lake has its own fish, and the biggest ones only bite at night.
* Two new [songs](https://example.org) for the Frozen North
* The trader remembers what you sold him

### Fixed
- Doors close behind animals again
- `Esc` closes the map
- The wolf no longer sleeps in the campfire

Your worlds work as before. Everyone who plays together needs this version."""

@export_enum("banner", "notes", "progress", "installing", "failed", "folder", "updated", "join") var shot: String = "banner"

var _store_before: SaveStore = null


func _enter_tree() -> void:
	GameServer.autostart = false
	_store_before = GameServer.store
	GameServer.store = SaveStore.new(FOLDER)


func _exit_tree() -> void:
	GameServer.store = _store_before


func _ready() -> void:
	var menu: MainMenu = (load(MENU_SCENE) as PackedScene).instantiate() as MainMenu
	add_child(menu)
	menu.main_panel.set_continue("Ashwood, Day 12")
	menu.main_panel.first_button().grab_focus()
	var service: UpdateService = menu.updates.service
	var release: ReleaseInfo = ReleaseInfo.new()
	release.version = "2.1.0"
	release.size = 113819384
	release.notes = ReleaseNotes.plain(NOTES)
	service.available = release
	service.changed.emit()
	match shot:
		"notes":
			menu.updates.banner.notes_button.pressed.emit()
		"progress":
			_state(service, UpdateService.DOWNLOADING)
			menu.updates.dialog.set_progress(0.38, UpdateTexts.progress(43210000, release.size))
		"installing":
			_state(service, UpdateService.DOWNLOADING)
			_state(service, UpdateService.INSTALLING)
		"failed":
			service.reason = UpdateDownloader.DAMAGED
			_state(service, UpdateService.FAILED)
		"folder":
			service.reason = UpdateDownloader.FOLDER
			_state(service, UpdateService.FAILED)
		"updated":
			service.available = null
			service.changed.emit()
			service.updated.emit(release.version, release.notes)
		"join":
			menu.show_screen(MainMenu.SCREEN_JOIN)
			menu.join_panel.name_field.text = "Ben"
			menu.join_panel.address_field.text = "192.168.1.20"
			GameServer.join_failed.emit(NetProtocol.REASON_VERSION)


func _state(service: UpdateService, state: StringName) -> void:
	service.state = state
	service.changed.emit()
