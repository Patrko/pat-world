class_name SettingsModel
extends RefCounted
## Player settings (SPEC 4.13, 11.9). Plain data with ConfigFile (de)serialization, saved by
## the GameSettings autoload in user://settings.cfg:
##   [game]     camera_zoom (CAMERA_ZOOMS), screen_shake (0 .. 1), damage_numbers,
##              tutorial_hints, autosave_minutes (AUTOSAVE_MINUTES), text_speed
##              (TEXT_SPEEDS), check_for_updates
##   [display]  window_mode = "windowed" | "fullscreen" | "borderless", window_size (a
##              multiple of the picture, window_sizes()), integer_scale, vsync, frame_limit
##              (FRAME_LIMITS, 0 = none), brightness (MIN_BRIGHTNESS .. MAX_BRIGHTNESS),
##              show_fps
##   [audio]    master_volume, music_volume, effects_volume, ambience_volume = 0.0 .. 1.0,
##              mute_in_background
##   [access]   colour_blind_markers, reduce_flashing, big_messages, sprint_toggle
##   [controls] <action> = the KeyBindings codes of an action the player changed
##   [coop]     name, address = the last used name and address of a friend's world (task
##              27b; "" = none yet, or a value that cannot be one)
## Loading never fails: a missing file gives the defaults; a missing or malformed value
## keeps its default, so a file of an older version loads unchanged; a volume is clamped to
## 0..1 and snapped to VOLUME_STEP. GameSettings applies all of it. Static helpers give the
## texts the settings screen shows.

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
const TEXT_SLOW: StringName = &"slow"
const TEXT_NORMAL: StringName = &"normal"
const TEXT_FAST: StringName = &"fast"
const TEXT_INSTANT: StringName = &"instant"
const TEXT_SPEEDS: Array[StringName] = [TEXT_SLOW, TEXT_NORMAL, TEXT_FAST, TEXT_INSTANT]
const TEXT_SPEED_LABELS: Dictionary[StringName, String] = {
	TEXT_SLOW: "Slow",
	TEXT_NORMAL: "Normal",
	TEXT_FAST: "Fast",
	TEXT_INSTANT: "Instant",
}
## Characters per second of DialogueModel.revealed_count(); 0 = all at once.
const TEXT_SPEED_CHARS: Dictionary[StringName, float] = {
	TEXT_SLOW: DialogueModel.CHARS_PER_SECOND * 0.4,
	TEXT_NORMAL: DialogueModel.CHARS_PER_SECOND,
	TEXT_FAST: DialogueModel.CHARS_PER_SECOND * 2.5,
	TEXT_INSTANT: 0.0,
}
const CAMERA_ZOOMS: Array[float] = [1.0, 1.5, 2.0]
const AUTOSAVE_MINUTES: Array[int] = [5, 10, 20]
const DEFAULT_AUTOSAVE_MINUTES: int = 10
## 0 = no limit.
const FRAME_LIMITS: Array[int] = [30, 60, 120, 144, 0]
const SHAKE_STEP: float = 0.1
const BRIGHTNESS_STEP: float = 0.05
const MIN_BRIGHTNESS: float = 0.5
const MAX_BRIGHTNESS: float = 1.5
## The picture, and the window size of project.godot.
const PICTURE: Vector2i = Vector2i(480, 270)
const DEFAULT_WINDOW_SIZE: Vector2i = PICTURE * 4
const MIN_WINDOW_SCALE: int = 2
const MAX_WINDOW_SCALE: int = 16
const VOLUME_STEP: float = 0.05
const DEFAULT_MASTER_VOLUME: float = 1.0
const DEFAULT_MUSIC_VOLUME: float = 0.6
const DEFAULT_EFFECTS_VOLUME: float = 0.8
const DEFAULT_AMBIENCE_VOLUME: float = 0.7
const SECTION_GAME: String = "game"
const SECTION_DISPLAY: String = "display"
const SECTION_AUDIO: String = "audio"
const SECTION_ACCESS: String = "access"
const SECTION_CONTROLS: String = "controls"
const SECTION_COOP: String = "coop"
const ADDRESS_MAX_LENGTH: int = 80
## What an address may contain: a host name, IPv4, IPv6 in brackets, a port.
const ADDRESS_CHARACTERS: String = "abcdefghijklmnopqrstuvwxyz0123456789.-_:[]%"

var camera_zoom: float = 1.0
## Part of the full screen shake, 0 = none.
var screen_shake: float = 1.0
var damage_numbers: bool = true
var tutorial_hints: bool = true
## Minutes of play between two automatic saves (besides dawn and sleeping).
var autosave_minutes: int = DEFAULT_AUTOSAVE_MINUTES
var text_speed: StringName = TEXT_NORMAL
## Ask on start whether a newer version is out.
var check_for_updates: bool = true
var window_mode: StringName = WINDOWED
var window_size: Vector2i = DEFAULT_WINDOW_SIZE
## Scale the 480x270 picture by whole multiples only (sharp pixels, black borders);
## off: stretch to fill the window (fractional, uneven pixels).
var integer_scale: bool = true
var vsync: bool = true
var frame_limit: int = 0
var brightness: float = 1.0
var master_volume: float = DEFAULT_MASTER_VOLUME
var music_volume: float = DEFAULT_MUSIC_VOLUME
var effects_volume: float = DEFAULT_EFFECTS_VOLUME
var ambience_volume: float = DEFAULT_AMBIENCE_VOLUME
## Silence while another window is in front.
var mute_in_background: bool = false
var show_fps: bool = false
## Access tab (AccessOptions).
var colour_blind_markers: bool = false
var reduce_flashing: bool = false
var big_messages: bool = false
## Off: sprint while the key is held; on: holding it a moment starts sprinting until the
## player stops or holds it again. A tap dodges either way.
var sprint_toggle: bool = false
## KeyBindings `custom`: only the actions the player changed.
var key_bindings: Dictionary[StringName, PackedStringArray] = {}
## Co-op: the own player name and the last address joined (class comment).
var coop_name: String = ""
var coop_address: String = ""


## The settings as a ConfigFile (class comment).
func to_config() -> ConfigFile:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value(SECTION_GAME, "camera_zoom", camera_zoom)
	cfg.set_value(SECTION_GAME, "screen_shake", screen_shake)
	cfg.set_value(SECTION_GAME, "damage_numbers", damage_numbers)
	cfg.set_value(SECTION_GAME, "tutorial_hints", tutorial_hints)
	cfg.set_value(SECTION_GAME, "autosave_minutes", autosave_minutes)
	cfg.set_value(SECTION_GAME, "text_speed", String(text_speed))
	cfg.set_value(SECTION_GAME, "check_for_updates", check_for_updates)
	cfg.set_value(SECTION_DISPLAY, "window_mode", String(window_mode))
	cfg.set_value(SECTION_DISPLAY, "window_size", window_size)
	cfg.set_value(SECTION_DISPLAY, "integer_scale", integer_scale)
	cfg.set_value(SECTION_DISPLAY, "vsync", vsync)
	cfg.set_value(SECTION_DISPLAY, "frame_limit", frame_limit)
	cfg.set_value(SECTION_DISPLAY, "brightness", brightness)
	cfg.set_value(SECTION_DISPLAY, "show_fps", show_fps)
	cfg.set_value(SECTION_AUDIO, "master_volume", master_volume)
	cfg.set_value(SECTION_AUDIO, "music_volume", music_volume)
	cfg.set_value(SECTION_AUDIO, "effects_volume", effects_volume)
	cfg.set_value(SECTION_AUDIO, "ambience_volume", ambience_volume)
	cfg.set_value(SECTION_AUDIO, "mute_in_background", mute_in_background)
	cfg.set_value(SECTION_ACCESS, "colour_blind_markers", colour_blind_markers)
	cfg.set_value(SECTION_ACCESS, "reduce_flashing", reduce_flashing)
	cfg.set_value(SECTION_ACCESS, "big_messages", big_messages)
	cfg.set_value(SECTION_ACCESS, "sprint_toggle", sprint_toggle)
	for action: StringName in key_bindings:
		cfg.set_value(SECTION_CONTROLS, String(action), Array(key_bindings[action]))
	cfg.set_value(SECTION_COOP, "name", coop_name)
	cfg.set_value(SECTION_COOP, "address", coop_address)
	return cfg


## Settings read from `cfg`; bad or missing values keep the defaults (class comment).
static func from_config(cfg: ConfigFile) -> SettingsModel:
	var out: SettingsModel = SettingsModel.new()
	var mode: Variant = cfg.get_value(SECTION_DISPLAY, "window_mode", String(WINDOWED))
	var mode_name: StringName = StringName(str(mode)) if mode is String else WINDOWED
	out.window_mode = mode_name if WINDOW_MODES.has(mode_name) else WINDOWED
	out.camera_zoom = _choice_float(cfg, SECTION_GAME, "camera_zoom", CAMERA_ZOOMS, 1.0)
	out.screen_shake = _part(cfg, SECTION_GAME, "screen_shake", SHAKE_STEP, 0.0, 1.0, 1.0)
	out.damage_numbers = _flag(cfg, SECTION_GAME, "damage_numbers", true)
	out.tutorial_hints = _flag(cfg, SECTION_GAME, "tutorial_hints", true)
	out.autosave_minutes = _choice_int(cfg, SECTION_GAME, "autosave_minutes", AUTOSAVE_MINUTES,
			DEFAULT_AUTOSAVE_MINUTES)
	var speed: StringName = StringName(str(cfg.get_value(SECTION_GAME, "text_speed", "")))
	out.text_speed = speed if TEXT_SPEEDS.has(speed) else TEXT_NORMAL
	out.check_for_updates = _flag(cfg, SECTION_GAME, "check_for_updates", true)
	var wanted_size: Variant = cfg.get_value(SECTION_DISPLAY, "window_size", DEFAULT_WINDOW_SIZE)
	out.window_size = wanted_size if wanted_size is Vector2i and is_window_size(wanted_size) else DEFAULT_WINDOW_SIZE
	out.integer_scale = _flag(cfg, SECTION_DISPLAY, "integer_scale", true)
	out.vsync = _flag(cfg, SECTION_DISPLAY, "vsync", true)
	out.frame_limit = _choice_int(cfg, SECTION_DISPLAY, "frame_limit", FRAME_LIMITS, 0)
	out.brightness = _part(cfg, SECTION_DISPLAY, "brightness", BRIGHTNESS_STEP, MIN_BRIGHTNESS, MAX_BRIGHTNESS, 1.0)
	out.show_fps = _flag(cfg, SECTION_DISPLAY, "show_fps", false)
	out.ambience_volume = _volume(cfg, "ambience_volume", DEFAULT_AMBIENCE_VOLUME)
	out.mute_in_background = _flag(cfg, SECTION_AUDIO, "mute_in_background", false)
	out.colour_blind_markers = _flag(cfg, SECTION_ACCESS, "colour_blind_markers", false)
	out.reduce_flashing = _flag(cfg, SECTION_ACCESS, "reduce_flashing", false)
	out.big_messages = _flag(cfg, SECTION_ACCESS, "big_messages", false)
	out.sprint_toggle = _flag(cfg, SECTION_ACCESS, "sprint_toggle", false)
	out.key_bindings = _bindings(cfg)
	out.master_volume = _volume(cfg, "master_volume", DEFAULT_MASTER_VOLUME)
	out.music_volume = _volume(cfg, "music_volume", DEFAULT_MUSIC_VOLUME)
	out.effects_volume = _volume(cfg, "effects_volume", DEFAULT_EFFECTS_VOLUME)
	out.coop_name = valid_name(_text(cfg, "name"))
	out.coop_address = valid_address(_text(cfg, "address"))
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
	out.camera_zoom = camera_zoom
	out.screen_shake = screen_shake
	out.damage_numbers = damage_numbers
	out.tutorial_hints = tutorial_hints
	out.autosave_minutes = autosave_minutes
	out.text_speed = text_speed
	out.check_for_updates = check_for_updates
	out.window_mode = window_mode
	out.window_size = window_size
	out.integer_scale = integer_scale
	out.vsync = vsync
	out.frame_limit = frame_limit
	out.brightness = brightness
	out.master_volume = master_volume
	out.music_volume = music_volume
	out.effects_volume = effects_volume
	out.ambience_volume = ambience_volume
	out.mute_in_background = mute_in_background
	out.show_fps = show_fps
	out.colour_blind_markers = colour_blind_markers
	out.reduce_flashing = reduce_flashing
	out.big_messages = big_messages
	out.sprint_toggle = sprint_toggle
	out.key_bindings = key_bindings.duplicate(true)
	out.coop_name = coop_name
	out.coop_address = coop_address
	return out


func equals(other: SettingsModel) -> bool:
	return other != null and window_mode == other.window_mode and integer_scale == other.integer_scale \
			and is_equal_approx(master_volume, other.master_volume) \
			and is_equal_approx(music_volume, other.music_volume) \
			and is_equal_approx(effects_volume, other.effects_volume) and show_fps == other.show_fps \
			and coop_name == other.coop_name and coop_address == other.coop_address \
			and is_equal_approx(camera_zoom, other.camera_zoom) and is_equal_approx(screen_shake, other.screen_shake) \
			and damage_numbers == other.damage_numbers and tutorial_hints == other.tutorial_hints \
			and autosave_minutes == other.autosave_minutes and text_speed == other.text_speed \
			and check_for_updates == other.check_for_updates and window_size == other.window_size \
			and vsync == other.vsync and frame_limit == other.frame_limit \
			and is_equal_approx(brightness, other.brightness) \
			and is_equal_approx(ambience_volume, other.ambience_volume) \
			and mute_in_background == other.mute_in_background \
			and colour_blind_markers == other.colour_blind_markers and reduce_flashing == other.reduce_flashing \
			and big_messages == other.big_messages and sprint_toggle == other.sprint_toggle \
			and key_bindings == other.key_bindings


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


## Characters per second for DialogueModel.revealed_count() (0 = all at once).
func text_chars_per_second() -> float:
	return TEXT_SPEED_CHARS.get(text_speed, DialogueModel.CHARS_PER_SECOND)


static func text_speed_label(speed: StringName) -> String:
	return TEXT_SPEED_LABELS.get(speed, TEXT_SPEED_LABELS[TEXT_NORMAL])


## "1x", "1.5x".
static func zoom_text(zoom: float) -> String:
	return "%dx" % roundi(zoom) if is_equal_approx(zoom, roundf(zoom)) else "%.1fx" % zoom


static func autosave_text(minutes: int) -> String:
	return "%d minutes" % minutes


static func frame_limit_text(limit: int) -> String:
	return "None" if limit <= 0 else "%d FPS" % limit


## "1920x1080".
static func size_text(size: Vector2i) -> String:
	return "%dx%d" % [size.x, size.y]


## A window size the game can have: a whole multiple of the picture, so it stays sharp and
## has no borders.
static func is_window_size(size: Vector2i) -> bool:
	@warning_ignore("integer_division")
	var scale: int = size.x / PICTURE.x
	return size == PICTURE * scale and scale >= MIN_WINDOW_SCALE and scale <= MAX_WINDOW_SCALE


## The window sizes that fit into `screen` px (GameSettings.screen_size()), smallest first;
## at least the smallest.
static func window_sizes(screen: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = [PICTURE * MIN_WINDOW_SCALE]
	for scale: int in range(MIN_WINDOW_SCALE + 1, MAX_WINDOW_SCALE + 1):
		var size: Vector2i = PICTURE * scale
		if size.x <= screen.x and size.y <= screen.y:
			out.append(size)
	return out


## `wanted`, or the largest of window_sizes(screen) when there is no room for it.
static func fitting_size(wanted: Vector2i, screen: Vector2i) -> Vector2i:
	var sizes: Array[Vector2i] = window_sizes(screen)
	return wanted if sizes.has(wanted) else sizes[-1]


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


static func _flag(cfg: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var value: Variant = cfg.get_value(section, key, fallback)
	return bool(value) if value is bool else fallback


## A number clamped to `low`..`high` and snapped to `step`.
static func _part(cfg: ConfigFile, section: String, key: String, step: float, low: float, high: float,
		fallback: float) -> float:
	var value: Variant = cfg.get_value(section, key, fallback)
	return clampf(snappedf(float(value), step), low, high) if value is float or value is int else fallback


static func _choice_int(cfg: ConfigFile, section: String, key: String, choices: Array[int], fallback: int) -> int:
	var value: Variant = cfg.get_value(section, key, fallback)
	return int(value) if value is int and choices.has(int(value)) else fallback


static func _choice_float(cfg: ConfigFile, section: String, key: String, choices: Array[float],
		fallback: float) -> float:
	var value: Variant = cfg.get_value(section, key, fallback)
	if value is float or value is int:
		for choice: float in choices:
			if is_equal_approx(choice, float(value)):
				return choice
	return fallback


## The changed keys; unknown and fixed actions and bad codes are left out.
static func _bindings(cfg: ConfigFile) -> Dictionary[StringName, PackedStringArray]:
	var out: Dictionary[StringName, PackedStringArray] = {}
	if not cfg.has_section(SECTION_CONTROLS):
		return out
	for action: StringName in KeyBindings.actions():
		if not cfg.has_section_key(SECTION_CONTROLS, String(action)):
			continue
		var codes: PackedStringArray = KeyBindings.parse(cfg.get_value(SECTION_CONTROLS, String(action)))
		if not codes.is_empty() and codes != KeyBindings.default_codes(action):
			out[action] = codes
	return out
