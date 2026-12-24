class_name QuestToast
extends PanelContainer
## "Quest complete!" toast (task 19a): a small panel (theme SmallPanel) with
## QuestLogModel.completed_lines(): the heading in the highlight colour, the quest's
## title, "+N XP" muted, the reward items and "New recipe: <name>" in the text colour,
## one line each, centred. Shown for SECONDS; a quest completed while it shows
## replaces it (the newest news wins). Purely visual: the HUD feeds it (show_quest()),
## calls advance() every frame and places it (stacked with the level-up toast).

const SECONDS: float = 3.5
const LINE_VARIATIONS: Dictionary[StringName, StringName] = {
	HudModel.STYLE_HIGHLIGHT: &"LabelHighlight",
	HudModel.STYLE_MUTED: &"LabelMuted",
	HudModel.STYLE_NORMAL: &"",
}

var _rows: VBoxContainer = null
var _lines: Array[Dictionary] = []
var _left: float = 0.0


func _init() -> void:
	name = "QuestToast"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_rows = VBoxContainer.new()
	_rows.name = "Lines"
	_rows.mouse_filter = MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override(&"separation", 0)
	add_child(_rows)


## Shows the toast for quest `quest_id` completed with these rewards (quest_completed).
func show_quest(quest_id: StringName, xp: int, items: Dictionary, recipes: Array) -> void:
	_lines = QuestLogModel.completed_lines(quest_id, xp, items, recipes)
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for line: Dictionary in _lines:
		var label: Label = Label.new()
		AccessOptions.show_message(label, str(line["text"]))
		label.theme_type_variation = LINE_VARIATIONS.get(SerialUtil.to_string_name(line["style"]), &"")
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = MOUSE_FILTER_IGNORE
		_rows.add_child(label)
	reset_size()
	_left = SECONDS
	visible = true


## Counts the display time down; hides the toast when it runs out.
func advance(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false


## The lines shown ([{text, style}]).
func lines() -> Array[Dictionary]:
	return _lines.duplicate(true)
