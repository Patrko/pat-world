class_name SettingsModel
extends RefCounted
## Player settings (task 21, SPEC 4.13): window mode, integer scaling, master volume and
## the FPS counter. Plain data with ConfigFile (de)serialization, saved by the
## GameSettings autoload in user://settings.cfg:
##   [display] window_mode = "windowed" | "fullscreen" | "borderless", integer_scale,
##             show_fps
##   [audio]   master_volume = 0.0 .. 1.0
## Loading never fails: a missing file gives the defaults; a missing or malformed value
## keeps its default, an unknown window mode is windowed, the volume is clamped to 0..1
## and snapped to VOLUME_STEP. The volume is a placeholder (there is no audio yet); it
## is applied to the Master bus. Static helpers give the texts the settings panel shows.

const WINDOWED: StringName = &"windowed"
## Exclusive fullscreen.
const FULLSCREEN: StringName = &"fullscreen"
## A borderless window covering the screen (Godot's non-exclusive fullscreen).
const BORDERLESS: StringName = &"borderless"
## In the order the settings panel cycles through them.
const WINDOW_MODES: Array[StringName] = [WINDOWED, FULLSCREEN, BORDERLESS]
const WINDOW_MODE_LABELS: Dictionary[StringName, String] = {
	WINDOWED: "Windowed",
	FULLSCREEN: "Fullscreen",
	BORDERLESS: "Borderless",
}
const VOLUME_STEP: float = 0.05
const SECTION_DISPLAY: String = "display"
const SECTION_AUDIO: String = "audio"

var window_mode: StringName = WINDOWED
## Scale the 480x270 picture by whole multiples only (sharp pixels, black borders);
## off: stretch to fill the window (fractional, uneven pixels).
var integer_scale: bool = true
var master_volume: float = 1.0
var show_fps: bool = false


## The settings as a ConfigFile (class comment).
func to_config() -> ConfigFile:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(SECTION_DISPLAY, "window_mode", String(window_mode))
	cfg.set_value(SECTION_DISPLAY, "integer_scale", integer_scale)
	cfg.set_value(SECTION_DISPLAY, "show_fps", show_fps)
	cfg.set_value(SECTION_AUDIO, "master_volume", master_volume)
	return cfg


## Settings read from `cfg`; bad or missing values keep the defaults (class comment).
static func from_config(cfg: ConfigFile) -> SettingsModel:
	var out: SettingsModel = SettingsModel.new()
	var mode: Variant = cfg.get_value(SECTION_DISPLAY, "window_mode", String(WINDOWED))
	var mode_name: StringName = StringName(str(mode)) if mode is String else WINDOWED
	out.window_mode = mode_name if WINDOW_MODES.has(mode_name) else WINDOWED
	out.integer_scale = _bool(cfg.get_value(SECTION_DISPLAY, "integer_scale", true), true)
	out.show_fps = _bool(cfg.get_value(SECTION_DISPLAY, "show_fps", false), false)
	var volume: Variant = cfg.get_value(SECTION_AUDIO, "master_volume", 1.0)
	out.master_volume = snap_volume(float(volume)) if volume is float or volume is int else 1.0
	return out


## Writes the settings to `path` (ConfigFile text). Returns the error (OK on success).
func save(path: String) -> Error:
	return to_config().save(path)


## Settings stored at `path`; the defaults when the file is missing or unreadable.
static func load_from(path: String) -> SettingsModel:
	var cfg: ConfigFile = ConfigFile.new()
	if not FileAccess.file_exists(path) or cfg.load(path) != OK:
		return SettingsModel.new()
	return from_config(cfg)


func copy() -> SettingsModel:
	var out: SettingsModel = SettingsModel.new()
	out.window_mode = window_mode
	out.integer_scale = integer_scale
	out.master_volume = master_volume
	out.show_fps = show_fps
	return out


func equals(other: SettingsModel) -> bool:
	return other != null and window_mode == other.window_mode and integer_scale == other.integer_scale \
			and is_equal_approx(master_volume, other.master_volume) and show_fps == other.show_fps


## The window mode after `mode` in WINDOW_MODES (wrapping); WINDOWED for an unknown one.
static func next_window_mode(mode: StringName) -> StringName:
	var i: int = WINDOW_MODES.find(mode)
	return WINDOW_MODES[(i + 1) % WINDOW_MODES.size()] if i >= 0 else WINDOWED


static func window_mode_label(mode: StringName) -> String:
	return WINDOW_MODE_LABELS.get(mode, WINDOW_MODE_LABELS[WINDOWED])


## `volume` clamped to 0..1 and snapped to VOLUME_STEP.
static func snap_volume(volume: float) -> float:
	return clampf(snappedf(volume, VOLUME_STEP), 0.0, 1.0)


## "80%".
static func volume_text(volume: float) -> String:
	return "%d%%" % roundi(clampf(volume, 0.0, 1.0) * 100.0)


static func on_off_text(on: bool) -> String:
	return "On" if on else "Off"


static func _bool(value: Variant, fallback: bool) -> bool:
	return bool(value) if value is bool else fallback
