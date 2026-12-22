extends Node
## Autoload `GameSettings` (task 21, SPEC 4.13): the player's settings (SettingsModel),
## loaded from user://settings.cfg and applied at startup, before the first scene, so
## the menu and the game scene (also run directly) start with them. The settings panel
## changes them with update(): applied and saved at once.
##
## apply(): window mode (windowed / exclusive fullscreen / borderless fullscreen
## window; skipped on the headless display server), integer scaling (the root window's
## content_scale_stretch), the master, music and effects volumes (buses Master, Music and
## SFX of default_bus_layout.tres; 0 mutes) and the FPS counter: "60 FPS" (outlined
## label, refreshed every FPS_REFRESH_SECONDS) in the bottom-left corner on its own
## canvas layer above everything, in the menu and in the game. View/app settings only: never touches game state.

signal changed(settings: SettingsModel)

const DEFAULT_PATH: String = "user://settings.cfg"
## Above the HUD (5), panels (6), pause menu (7) and debug overlay (10).
const FPS_LAYER: int = 20
const MARGIN: int = 4
const FPS_REFRESH_SECONDS: float = 0.5

## Where the settings are stored; tests and dev checks point it at a temporary file.
var path: String = DEFAULT_PATH
## The current settings (read only: change them with update()).
var settings: SettingsModel = SettingsModel.new()
## Error of the last save (OK when it worked).
var last_save_error: Error = OK
var fps_layer: CanvasLayer = null
var fps_label: Label = null

var _fps_left: float = 0.0


func _init() -> void:
	# Task 23d: the rename to Pat World moved user://; copy the old worlds and settings
	# in once, before anything reads them (only copies; UserDataMigration).
	UserDataMigration.run_at_startup()
	fps_layer = CanvasLayer.new()
	fps_layer.name = "FpsLayer"
	fps_layer.layer = FPS_LAYER
	add_child(fps_layer)
	fps_label = Label.new()
	fps_label.name = "Fps"
	fps_label.theme_type_variation = &"LabelOutlined"
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.visible = false
	fps_layer.add_child(fps_label)


func _ready() -> void:
	settings = SettingsModel.load_from(path)
	apply()


## Replaces the settings with a copy of `new_settings`, applies and saves them; emits
## changed. Returns false when the file could not be written (last_save_error).
func update(new_settings: SettingsModel) -> bool:
	settings = new_settings.copy()
	apply()
	last_save_error = settings.save(path)
	if last_save_error != OK:
		push_warning("GameSettings: cannot save %s (%s)" % [path, error_string(last_save_error)])
	changed.emit(settings)
	return last_save_error == OK


## Keeps the co-op name and address for next time (task 27b); empty or impossible ones
## leave the stored value alone. Only saves: nothing to apply. Returns false when the file
## could not be written.
func remember_coop(player_name: String, address: String) -> bool:
	var changed_settings: SettingsModel = settings.copy()
	var clean_name: String = SettingsModel.valid_name(player_name)
	var clean_address: String = SettingsModel.valid_address(address)
	if not clean_name.is_empty():
		changed_settings.coop_name = clean_name
	if not clean_address.is_empty():
		changed_settings.coop_address = clean_address
	if changed_settings.equals(settings):
		return true
	settings = changed_settings
	last_save_error = settings.save(path)
	if last_save_error != OK:
		push_warning("GameSettings: cannot save %s (%s)" % [path, error_string(last_save_error)])
	return last_save_error == OK


## Applies the current settings (class comment).
func apply() -> void:
	_apply_window()
	_apply_volumes()
	fps_label.visible = settings.show_fps
	_fps_left = 0.0
	_refresh_fps()


func _process(delta: float) -> void:
	if not fps_label.visible:
		return
	_fps_left -= delta
	if _fps_left <= 0.0:
		_refresh_fps()


func _refresh_fps() -> void:
	_fps_left = FPS_REFRESH_SECONDS
	if not fps_label.visible:
		return
	fps_label.text = fps_text(Engine.get_frames_per_second())
	var fitted: Vector2i = Vector2i(fps_label.get_combined_minimum_size())
	fps_label.size = Vector2(fitted)
	var screen: Vector2i = _screen_size()
	fps_label.position = Vector2(MARGIN, screen.y - MARGIN - fitted.y)


## "60 FPS".
static func fps_text(fps: float) -> String:
	return "%d FPS" % roundi(fps)


## Window.mode for a SettingsModel window mode.
static func window_mode_of(mode: StringName) -> Window.Mode:
	match mode:
		SettingsModel.FULLSCREEN:
			return Window.MODE_EXCLUSIVE_FULLSCREEN
		SettingsModel.BORDERLESS:
			return Window.MODE_FULLSCREEN
	return Window.MODE_WINDOWED


func _apply_window() -> void:
	if not is_inside_tree():
		return
	var window: Window = get_tree().root
	window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER if settings.integer_scale \
			else Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	if DisplayServer.get_name() == "headless":
		return
	var mode: Window.Mode = window_mode_of(settings.window_mode)
	if window.mode != mode:
		window.mode = mode


func _apply_volumes() -> void:
	_set_bus_volume(SoundBank.BUS_MASTER, settings.master_volume)
	_set_bus_volume(SoundBank.BUS_MUSIC, settings.music_volume)
	_set_bus_volume(SoundBank.BUS_SFX, settings.effects_volume)


static func _set_bus_volume(bus_name: StringName, volume: float) -> void:
	var bus: int = AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return
	AudioServer.set_bus_mute(bus, volume <= 0.0)
	if volume > 0.0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(volume))


func _screen_size() -> Vector2i:
	if fps_label.is_inside_tree():
		return Vector2i(fps_label.get_viewport_rect().size)
	return Vector2i(480, 270)
