extends Node
## Autoload `GameSettings` (task 21, SPEC 4.13): the player's settings (SettingsModel),
## loaded from user://settings.cfg and applied at startup, before the first scene, so
## the menu and the game scene (also run directly) start with them. The settings panel
## changes them with update(): applied and saved at once.
##
## apply():
## - the window (skipped on the headless display server): its mode (windowed / exclusive
##   fullscreen / borderless fullscreen window), its size (never bigger than the monitor
##   has room for), V-Sync and the frame limit. V-Sync, limit and size are only set when they
##   change, and the size not on start with an option like --resolution, so the engine
##   options of the checks keep working;
## - integer scaling (the root window's content_scale_stretch) and, for a camera zoom that
##   is not a whole number, drawing at the window's resolution (content_scale_mode): at
##   1.5x a pixel of the world is then 6 screen pixels in a 4x window instead of one or two
##   of the 480x270 picture. Sizes and positions stay 480x270 either way;
## - the volumes of the buses Master, Music, SFX and Ambience of default_bus_layout.tres;
##   0 mutes, and with mute_in_background another window in front does too;
## - brightness: a full-screen shader (brightness.gdshader) above everything, only there
##   while it is not 100 %;
## - the keys (KeyBindings, into the InputMap), AccessOptions, GameServer.autosave_minutes;
## - the FPS counter: "60 FPS" (outlined label, refreshed every FPS_REFRESH_SECONDS) in the
##   bottom-left corner on its own canvas layer, in the menu and in the game.
## The rest (camera zoom, screen shake, damage numbers, text speed, sprinting) is read by
## the main scene, which listens to `changed`. View/app settings only: never touches game
## state.

signal changed(settings: SettingsModel)

const DEFAULT_PATH: String = "user://settings.cfg"
## Above the HUD (5), panels (6), pause menu (7) and debug overlay (10).
const FPS_LAYER: int = 20
## Above the FPS counter.
const BRIGHTNESS_LAYER: int = 30
const BRIGHTNESS_SHADER: Shader = preload("res://src/game/ui/brightness.gdshader")
const MARGIN: int = 4
const FPS_REFRESH_SECONDS: float = 0.5
## Until a real window said how much it is.
const DECORATION: Vector2i = Vector2i(16, 39)

## Where the settings are stored; tests and dev checks point it at a temporary file.
var path: String = DEFAULT_PATH
## The current settings (read only: change them with update()).
var settings: SettingsModel = SettingsModel.new()
## Error of the last save (OK when it worked).
var last_save_error: Error = OK
var fps_layer: CanvasLayer = null
var fps_label: Label = null
var brightness_layer: CanvasLayer = null
var brightness_rect: ColorRect = null

var _fps_left: float = 0.0
## Another window is in front.
var _in_background: bool = false
## What the engine has now (project.godot's values until the player changes them).
var _vsync: bool = true
var _frame_limit: int = 0
var _window_size: Vector2i = Vector2i.ZERO
## The title bar and borders around a window.
var _decoration: Vector2i = DECORATION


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
	brightness_layer = CanvasLayer.new()
	brightness_layer.name = "BrightnessLayer"
	brightness_layer.layer = BRIGHTNESS_LAYER
	brightness_layer.visible = false
	add_child(brightness_layer)
	brightness_rect = ColorRect.new()
	brightness_rect.name = "Brightness"
	brightness_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	brightness_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: ShaderMaterial = ShaderMaterial.new()
	shader.shader = BRIGHTNESS_SHADER
	brightness_rect.material = shader
	brightness_layer.add_child(brightness_rect)


func _ready() -> void:
	settings = SettingsModel.load_from(path)
	apply()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_in_background = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		_apply_volumes()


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
	_apply_brightness()
	KeyBindings.apply(settings.key_bindings)
	AccessOptions.take(settings)
	if is_inside_tree():
		GameServer.autosave_minutes = settings.autosave_minutes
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
	window.content_scale_mode = content_mode_of(settings.camera_zoom)
	if DisplayServer.get_name() == "headless":
		return
	var mode: Window.Mode = window_mode_of(settings.window_mode)
	# A window the player maximized is still "windowed".
	if window.mode != mode and not (mode == Window.MODE_WINDOWED and window.mode == Window.MODE_MAXIMIZED):
		window.mode = mode
	if settings.window_mode == SettingsModel.WINDOWED:
		_apply_window_size(window)
	if settings.vsync != _vsync:
		_vsync = settings.vsync
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _vsync else DisplayServer.VSYNC_DISABLED)
	if settings.frame_limit != _frame_limit:
		_frame_limit = settings.frame_limit
		Engine.max_fps = _frame_limit


## Gives a window the size of the settings, in the middle of the free part of the monitor.
## Only when that size changed (and once on start), so a window the player dragged to
## another size stays as it is.
func _apply_window_size(window: Window) -> void:
	if settings.window_size == _window_size:
		return
	var starting: bool = _window_size == Vector2i.ZERO
	_window_size = settings.window_size
	_decoration = window.get_size_with_decorations() - window.size
	if starting and (window.mode == Window.MODE_MAXIMIZED or size_was_given(window.size, screen_size())):
		return
	window.mode = Window.MODE_WINDOWED
	window.size = SettingsModel.fitting_size(settings.window_size, screen_size())
	var free: Rect2i = DisplayServer.screen_get_usable_rect(window.current_screen)
	var whole: Vector2i = window.get_size_with_decorations()
	@warning_ignore("integer_division")
	window.position = free.position + (free.size - whole) / 2 + window.position - window.get_position_with_decorations()


## True when a window that starts with `size` got it from an engine option (--resolution)
## and not from project.godot: the engine keeps such options to itself. `room` =
## screen_size(); on a small monitor Windows makes the usual window smaller, down to that.
static func size_was_given(size: Vector2i, room: Vector2i) -> bool:
	var usual: Vector2i = SettingsModel.DEFAULT_WINDOW_SIZE
	return size.x > usual.x or size.y > usual.y or size.x < mini(usual.x, room.x) or size.y < mini(usual.y, room.y)


## The biggest window the monitor has room for, beside the task bar and with its title bar.
func screen_size() -> Vector2i:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return SettingsModel.DEFAULT_WINDOW_SIZE
	return DisplayServer.screen_get_usable_rect(get_tree().root.current_screen).size - _decoration


## Window.content_scale_mode for a camera zoom (class comment).
static func content_mode_of(zoom: float) -> Window.ContentScaleMode:
	return Window.CONTENT_SCALE_MODE_VIEWPORT if is_equal_approx(zoom, roundf(zoom)) \
			else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS


func _apply_brightness() -> void:
	brightness_layer.visible = not is_equal_approx(settings.brightness, 1.0)
	(brightness_rect.material as ShaderMaterial).set_shader_parameter(&"brightness", settings.brightness)


func _apply_volumes() -> void:
	var silent: bool = _in_background and settings.mute_in_background
	_set_bus_volume(SoundBank.BUS_MASTER, 0.0 if silent else settings.master_volume)
	_set_bus_volume(SoundBank.BUS_MUSIC, settings.music_volume)
	_set_bus_volume(SoundBank.BUS_SFX, settings.effects_volume)
	_set_bus_volume(SoundBank.BUS_AMBIENCE, settings.ambience_volume)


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
