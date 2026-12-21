class_name MainMenuPanel
extends PanelContainer
## The main menu's button column (task 21, SPEC 4.13): Continue (the most recent world,
## hidden when there is none; its name and day in a muted line under it), New World,
## Load World, Settings, Quit. Reports presses with action_pressed(ACTION_*); the main
## menu acts on them. Purely visual.

signal action_pressed(action: StringName)

const ACTION_CONTINUE: StringName = &"continue"
const ACTION_NEW_WORLD: StringName = &"new_world"
const ACTION_LOAD: StringName = &"load"
const ACTION_SETTINGS: StringName = &"settings"
const ACTION_QUIT: StringName = &"quit"
const ACTIONS: Array[StringName] = [ACTION_CONTINUE, ACTION_NEW_WORLD, ACTION_LOAD, ACTION_SETTINGS, ACTION_QUIT]
const LABELS: Dictionary[StringName, String] = {
	ACTION_CONTINUE: "Continue",
	ACTION_NEW_WORLD: "New World",
	ACTION_LOAD: "Load World",
	ACTION_SETTINGS: "Settings",
	ACTION_QUIT: "Quit",
}
const BUTTON_WIDTH: int = 104
const SEPARATION: int = 3

var buttons: Dictionary[StringName, Button] = {}
## Muted "<name>, Day N" under Continue.
var continue_caption: Label = null


func _init() -> void:
	name = "MainMenuPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var column: VBoxContainer = MenuUi.vbox(SEPARATION)
	column.name = "Column"
	add_child(column)
	for action: StringName in ACTIONS:
		var button: Button = MenuUi.button(LABELS[action], BUTTON_WIDTH)
		button.pressed.connect(_on_pressed.bind(action))
		column.add_child(button)
		buttons[action] = button
		if action == ACTION_CONTINUE:
			continue_caption = MenuUi.label("", &"LabelMuted")
			continue_caption.name = "ContinueCaption"
			continue_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			continue_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
			continue_caption.custom_minimum_size = Vector2(BUTTON_WIDTH, 0)
			continue_caption.clip_text = true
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
