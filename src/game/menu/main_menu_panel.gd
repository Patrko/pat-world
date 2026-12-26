class_name MainMenuPanel
extends PanelContainer
## The main menu's item column (task 21, SPEC 4.13; task 23d look, SPEC 9.3): Continue
## (the most recent world, hidden when there is none; its name and day in a muted line
## under it), New World, Load World, Join Game, What's New, Settings, Quit, as
## TitleItemButtons (cream outlined text at the left edge, no box; the focused one gold on a
## fading strip).
## Reports presses with action_pressed(ACTION_*); the main menu acts on them. Purely
## visual.

signal action_pressed(action: StringName)

const ACTION_CONTINUE: StringName = &"continue"
const ACTION_NEW_WORLD: StringName = &"new_world"
const ACTION_LOAD: StringName = &"load"
const ACTION_JOIN: StringName = &"join"
const ACTION_NEWS: StringName = &"news"
const ACTION_SETTINGS: StringName = &"settings"
const ACTION_QUIT: StringName = &"quit"
const ACTIONS: Array[StringName] = [ACTION_CONTINUE, ACTION_NEW_WORLD, ACTION_LOAD, ACTION_JOIN, ACTION_NEWS,
		ACTION_SETTINGS, ACTION_QUIT]
const LABELS: Dictionary[StringName, String] = {
	ACTION_CONTINUE: "Continue",
	ACTION_NEW_WORLD: "New World",
	ACTION_LOAD: "Load World",
	ACTION_JOIN: "Join Game",
	ACTION_NEWS: "What's New",
	ACTION_SETTINGS: "Settings",
	ACTION_QUIT: "Quit",
}
## Every item this wide (the strip of the focused one).
const BUTTON_WIDTH: int = 116
## The column (and the Continue caption) this wide: room for long world names.
const COLUMN_WIDTH: int = 160
const SEPARATION: int = 2

var buttons: Dictionary[StringName, Button] = {}
## Muted "<name>, Day N" under Continue.
var continue_caption: Label = null


func _init() -> void:
	name = "MainMenuPanel"
	mouse_filter = MOUSE_FILTER_STOP
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	var column: VBoxContainer = MenuUi.vbox(SEPARATION)
	column.name = "Column"
	column.custom_minimum_size = Vector2(COLUMN_WIDTH, 0)
	add_child(column)
	for action: StringName in ACTIONS:
		var button: TitleItemButton = TitleItemButton.new(LABELS[action], BUTTON_WIDTH)
		button.pressed.connect(_on_pressed.bind(action))
		column.add_child(button)
		buttons[action] = button
		if action == ACTION_CONTINUE:
			continue_caption = MenuUi.label("", &"LabelOutlinedMuted")
			continue_caption.name = "ContinueCaption"
			continue_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
			continue_caption.custom_minimum_size = Vector2(COLUMN_WIDTH - TitleItemButton.INDENT, 0)
			continue_caption.size_flags_horizontal = SIZE_SHRINK_END
			column.add_child(continue_caption)


## Shows Continue with `caption` under it; an empty caption hides both (no world).
func set_continue(caption: String) -> void:
	var shown: bool = not caption.is_empty()
	buttons[ACTION_CONTINUE].visible = shown
	continue_caption.visible = shown
	continue_caption.text = caption
	reset_size()


## The first visible button (keyboard focus when the screen opens).
func first_button() -> Button:
	for action: StringName in ACTIONS:
		if buttons[action].visible:
			return buttons[action]
	return null


func _on_pressed(action: StringName) -> void:
	action_pressed.emit(action)
