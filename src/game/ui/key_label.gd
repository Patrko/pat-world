class_name KeyLabel
extends Label
## A label whose text names keys (KeyNames.fill(): "{interact}" becomes "E"). It writes
## itself again whenever the settings change, so a rebound key shows at once.

## The text with its {action} marks.
var template: String = "":
	set(value):
		template = value
		refresh()
## Use the short key names (KeyNames.short()), for small places.
var short: bool = false:
	set(value):
		short = value
		refresh()


func _init(p_template: String = "", variation: StringName = &"", p_short: bool = false) -> void:
	theme_type_variation = variation
	mouse_filter = MOUSE_FILTER_IGNORE
	short = p_short
	template = p_template


func _enter_tree() -> void:
	refresh()
	GameSettings.changed.connect(_on_settings_changed)


func _exit_tree() -> void:
	GameSettings.changed.disconnect(_on_settings_changed)


func refresh() -> void:
	text = KeyNames.fill(template, short)


func _on_settings_changed(_settings: SettingsModel) -> void:
	refresh()
