class_name SettingsModel
extends RefCounted
## Player settings (task 21, SPEC 4.13): window mode, integer scaling, the volumes and
## the FPS counter. Plain data with ConfigFile (de)serialization, saved by the
## GameSettings autoload in user://settings.cfg:
##   [display] window_mode = "windowed" | "fullscreen" | "borderless", integer_scale,
##             show_fps
##   [audio]   master_volume, music_volume, effects_volume = 0.0 .. 1.0
##   [coop]    name, address = the last used name and address of a friend's world (task
##             27b; "" = none yet, or a value that cannot be one)
##   [updates] check_for_updates (SPEC 11.2)
## Loading never fails: a missing file gives the defaults; a missing or malformed value
## keeps its default (so a file from before the music has the default music and effects
## volume), an unknown window mode is windowed, a volume is clamped to 0..1 and snapped
## to VOLUME_STEP. GameSettings applies the volumes to the audio buses. Static helpers give the texts the settings panel shows.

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
const DEFAULT_MASTER_VOLUME: float = 1.0
const DEFAULT_MUSIC_VOLUME: float = 0.6
const DEFAULT_EFFECTS_VOLUME: float = 0.8
const SECTION_DISPLAY: String = "display"
const SECTION_AUDIO: String = "audio"
const SECTION_COOP: String = "coop"
const SECTION_UPDATES: String = "updates"
const ADDRESS_MAX_LENGTH: int = 80
## What an address may contain: a host name, IPv4, IPv6 in brackets, a port.
const ADDRESS_CHARACTERS: String = "abcdefghijklmnopqrstuvwxyz0123456789.-_:[]%"

var window_mode: StringName = WINDOWED
## Scale the 480x270 picture by whole multiples only (sharp pixels, black borders);
## off: stretch to fill the window (fractional, uneven pixels).
var integer_scale: bool = true
var master_volume: float = DEFAULT_MASTER_VOLUME
var music_volume: float = DEFAULT_MUSIC_VOLUME
var effects_volume: float = DEFAULT_EFFECTS_VOLUME
var show_fps: bool = false
## Co-op: the own player name and the last address joined (class comment).
var coop_name: String = ""
var coop_address: String = ""
## Ask for a newer version of the game in the main menu.
var check_for_updates: bool = true


## The settings as a ConfigFile (class comment).
func to_config() -> ConfigFile:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(SECTION_DISPLAY, "window_mode", String(window_mode))
	cfg.set_value(SECTION_DISPLAY, "integer_scale", integer_scale)
	cfg.set_value(SECTION_DISPLAY, "show_fps", show_fps)
	cfg.set_value(SECTION_AUDIO, "master_volume", master_volume)
	cfg.set_value(SECTION_AUDIO, "music_volume", music_volume)
	cfg.set_value(SECTION_AUDIO, "effects_volume", effects_volume)
	cfg.set_value(SECTION_COOP, "name", coop_name)
	cfg.set_value(SECTION_COOP, "address", coop_address)
	cfg.set_value(SECTION_UPDATES, "check_for_updates", check_for_updates)
	return cfg


## Settings read from `cfg`; bad or missing values keep the defaults (class comment).
static func from_config(cfg: ConfigFile) -> SettingsModel:
	var out: SettingsModel = SettingsModel.new()
	var mode: Variant = cfg.get_value(SECTION_DISPLAY, "window_mode", String(WINDOWED))
	var mode_name: StringName = StringName(str(mode)) if mode is String else WINDOWED
	out.window_mode = mode_name if WINDOW_MODES.has(mode_name) else WINDOWED
	out.integer_scale = _bool(cfg.get_value(SECTION_DISPLAY, "integer_scale", true), true)
	out.show_fps = _bool(cfg.get_value(SECTION_DISPLAY, "show_fps", false), false)
	out.master_volume = _volume(cfg, "master_volume", DEFAULT_MASTER_VOLUME)
	out.music_volume = _volume(cfg, "music_volume", DEFAULT_MUSIC_VOLUME)
	out.effects_volume = _volume(cfg, "effects_volume", DEFAULT_EFFECTS_VOLUME)
	out.coop_name = valid_name(_text(cfg, "name"))
	out.coop_address = valid_address(_text(cfg, "address"))
	out.check_for_updates = _bool(cfg.get_value(SECTION_UPDATES, "check_for_updates", true), true)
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
	out.music_volume = music_volume
	out.effects_volume = effects_volume
	out.show_fps = show_fps
	out.coop_name = coop_name
	out.coop_address = coop_address
	out.check_for_updates = check_for_updates
	return out


func equals(other: SettingsModel) -> bool:
	return other != null and window_mode == other.window_mode and integer_scale == other.integer_scale \
			and is_equal_approx(master_volume, other.master_volume) \
			and is_equal_approx(music_volume, other.music_volume) \
			and is_equal_approx(effects_volume, other.effects_volume) and show_fps == other.show_fps \
			and coop_name == other.coop_name and coop_address == other.coop_address \
			and check_for_updates == other.check_for_updates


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


## `text` cleaned as a player name (Presence); "" when it cannot be one.
static func valid_name(text: String) -> String:
	var clean: String = Presence.clean_name(text)
	return clean if Presence.is_valid_name(clean) else ""


## `text` trimmed, when it can be an address (ADDRESS_CHARACTERS); else "".
static func valid_address(text: String) -> String:
	var trimmed: String = text.strip_edges()
	if trimmed.length() > ADDRESS_MAX_LENGTH:
		return ""
	for i: int in trimmed.length():
		if not ADDRESS_CHARACTERS.contains(trimmed[i].to_lower()):
			return ""
	return trimmed


static func _text(cfg: ConfigFile, key: String) -> String:
	var value: Variant = cfg.get_value(SECTION_COOP, key, "")
	return String(value) if value is String else ""


static func _volume(cfg: ConfigFile, key: String, fallback: float) -> float:
	var value: Variant = cfg.get_value(SECTION_AUDIO, key, fallback)
	return snap_volume(float(value)) if value is float or value is int else fallback


static func _bool(value: Variant, fallback: bool) -> bool:
	return bool(value) if value is bool else fallback
