class_name SettingsTabs
extends RefCounted
## The tabs and rows of the settings screen (SPEC 11.9), and what a row does to a
## SettingsModel. A row's id is the name of its field there, so adding a setting is a field
## in SettingsModel and a line in ROWS. The Controls tab lists KeyBindings.GROUPS instead.
## Pure and static: SettingsPanel shows the rows and sends the changes.

const GAME: StringName = &"game"
const DISPLAY: StringName = &"display"
const SOUND: StringName = &"sound"
const CONTROLS: StringName = &"controls"
const ACCESS: StringName = &"access"
const TABS: Array[StringName] = [GAME, DISPLAY, SOUND, CONTROLS, ACCESS]
const TITLES: Dictionary[StringName, String] = {
	GAME: "Game",
	DISPLAY: "Display",
	SOUND: "Sound",
	CONTROLS: "Controls",
	ACCESS: "Access",
}

## On / Off.
const KIND_TOGGLE: StringName = &"toggle"
## One of a few values, with an arrow to each side.
const KIND_CHOICE: StringName = &"choice"
## A part of something, 0 % and up.
const KIND_SLIDER: StringName = &"slider"

## Per tab [field, label, kind, one plain line about it]. Hints name keys as {action}
## (KeyNames.fill()).
const ROWS: Dictionary[StringName, Array] = {
	GAME: [
		[&"camera_zoom", "Camera zoom", KIND_CHOICE, "How close the camera is. 1x shows the most of the island."],
		[&"screen_shake", "Screen shake", KIND_SLIDER, "How much the picture shakes when you get hit."],
		[&"damage_numbers", "Damage numbers", KIND_TOGGLE, "Shows how much every hit takes away."],
		[&"tutorial_hints", "Tutorial hints", KIND_TOGGLE, "Short tips while you find out how things work."],
		[&"autosave_minutes", "Autosave every", KIND_CHOICE,
				"Your world is also saved at dawn and when you sleep."],
		[&"text_speed", "Text speed", KIND_CHOICE, "How fast people talk to you."],
		[&"check_for_updates", "Check for updates", KIND_TOGGLE, "Looks for a new version when the game starts."],
	],
	DISPLAY: [
		[&"window_mode", "Window mode", KIND_CHOICE, "Fullscreen and Borderless fill the whole screen."],
		[&"window_size", "Window size", KIND_CHOICE, "For the Windowed mode. Bigger than your screen is not possible."],
		[&"integer_scale", "Sharp pixels", KIND_TOGGLE,
				"Every pixel gets the same size, with black borders where the picture does not fit."],
		[&"vsync", "V-Sync", KIND_TOGGLE, "Stops the picture from tearing. Off reacts a little faster."],
		[&"frame_limit", "Frame limit", KIND_CHOICE, "Fewer frames keep your computer cool and quiet."],
		[&"brightness", "Brightness", KIND_SLIDER, "Turn it up when the nights are too dark for you."],
		[&"show_fps", "Show FPS", KIND_TOGGLE, "Frames per second, in the bottom left corner."],
	],
	SOUND: [
		[&"master_volume", "Master volume", KIND_SLIDER, "Everything you hear."],
		[&"music_volume", "Music", KIND_SLIDER, "The music of the day, the night and the fights."],
		[&"effects_volume", "Effects", KIND_SLIDER, "Footsteps, tools, fights and buttons."],
		[&"ambience_volume", "Ambience", KIND_SLIDER, "Campfires, wind and weather."],
		[&"mute_in_background", "Mute in background", KIND_TOGGLE, "No sound while another window is in front."],
	],
	CONTROLS: [],
	ACCESS: [
		[&"colour_blind_markers", "Colour-blind markers", KIND_TOGGLE,
				"Friends, quest marks and building spots also get their own shapes."],
		[&"reduce_flashing", "Reduce flashing", KIND_TOGGLE, "No bright flashes from hits and lightning."],
		[&"big_messages", "Bigger messages", KIND_TOGGLE, "Messages on the screen are twice as big."],
		[&"sprint_toggle", "Sprint", KIND_CHOICE,
				"Hold: while {sprint_dodge} is down. Toggle: hold {sprint_dodge} a moment to start, again to stop."],
	],
}
## [lowest, highest, step] of a slider; the volumes use VOLUME_RANGE.
const RANGES: Dictionary[StringName, Array] = {
	&"screen_shake": [0.0, 1.0, SettingsModel.SHAKE_STEP],
	&"brightness": [SettingsModel.MIN_BRIGHTNESS, SettingsModel.MAX_BRIGHTNESS, SettingsModel.BRIGHTNESS_STEP],
}
const VOLUME_RANGE: Array[float] = [0.0, 1.0, SettingsModel.VOLUME_STEP]


## The tab `step` places after `tab`, going round.
static func next_tab(tab: StringName, step: int) -> StringName:
	return TABS[posmod(TABS.find(tab) + step, TABS.size())]


## [lowest, highest, step] of the slider `id`.
static func slider_range(id: StringName) -> Array[float]:
	var out: Array[float] = VOLUME_RANGE.duplicate()
	if RANGES.has(id):
		out.assign(RANGES[id])
	return out


## The values of the choice `id`, in the order of its arrows. `screen` = the monitor.
static func choices(id: StringName, screen: Vector2i) -> Array:
	match id:
		&"camera_zoom":
			return SettingsModel.CAMERA_ZOOMS
		&"autosave_minutes":
			return SettingsModel.AUTOSAVE_MINUTES
		&"text_speed":
			return SettingsModel.TEXT_SPEEDS
		&"window_mode":
			return SettingsModel.WINDOW_MODES
		&"window_size":
			return SettingsModel.window_sizes(screen)
		&"frame_limit":
			return SettingsModel.FRAME_LIMITS
		&"sprint_toggle":
			return [false, true]
	return []


## Place of the current value in choices(); a window size bigger than the monitor counts
## as the biggest one.
static func choice_index(settings: SettingsModel, id: StringName, screen: Vector2i) -> int:
	var value: Variant = settings.get(id)
	if id == &"window_size":
		value = SettingsModel.fitting_size(settings.window_size, screen)
	return maxi(choices(id, screen).find(value), 0)


## What the row `id` shows: "On", "1.5x", "80%", "1920x1080".
static func value_text(settings: SettingsModel, id: StringName, screen: Vector2i) -> String:
	match id:
		&"camera_zoom":
			return SettingsModel.zoom_text(settings.camera_zoom)
		&"autosave_minutes":
			return SettingsModel.autosave_text(settings.autosave_minutes)
		&"text_speed":
			return SettingsModel.text_speed_label(settings.text_speed)
		&"window_mode":
			return SettingsModel.window_mode_label(settings.window_mode)
		&"window_size":
			return SettingsModel.size_text(SettingsModel.fitting_size(settings.window_size, screen))
		&"frame_limit":
			return SettingsModel.frame_limit_text(settings.frame_limit)
		&"sprint_toggle":
			return "Toggle" if settings.sprint_toggle else "Hold"
	var value: Variant = settings.get(id)
	if value is bool:
		return SettingsModel.on_off_text(value)
	return "%d%%" % roundi(float(value) * 100.0) if value is float else ""


## A copy of `settings` with the choice `id` `step` places on (it stops at the ends; with
## `wrap` it goes round), or a toggle flipped.
static func stepped(settings: SettingsModel, id: StringName, step: int, screen: Vector2i,
		wrap: bool = false) -> SettingsModel:
	var out: SettingsModel = settings.copy()
	var values: Array = choices(id, screen)
	if values.is_empty():
		out.set(id, not bool(settings.get(id)))
		return out
	var i: int = choice_index(settings, id, screen) + step
	out.set(id, values[posmod(i, values.size()) if wrap else clampi(i, 0, values.size() - 1)])
	return out


## A copy of `settings` with the slider `id` at `value`.
static func slid(settings: SettingsModel, id: StringName, value: float) -> SettingsModel:
	var out: SettingsModel = settings.copy()
	var bounds: Array[float] = slider_range(id)
	out.set(id, clampf(snappedf(value, bounds[2]), bounds[0], bounds[1]))
	return out


## A copy of `settings` with every row of `tab` back at its default.
static func reset(settings: SettingsModel, tab: StringName) -> SettingsModel:
	var out: SettingsModel = settings.copy()
	var defaults: SettingsModel = SettingsModel.new()
	for row: Array in ROWS.get(tab, []):
		var id: StringName = row[0]
		out.set(id, defaults.get(id))
	if tab == CONTROLS:
		out.key_bindings = {}
	return out
