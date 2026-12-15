class_name QuestTracker
extends PanelContainer
## HUD quest tracker (SPEC 8, right, below the clock): the active quest's name in the
## highlight colour, then one row per objective: its text and, right-aligned, its
## count "count/need" (HudModel.objective_count(); none for one-step objectives).
## Done objectives are drawn in the muted colour. Purely visual; there is no quest
## system yet (task 18), so the HUD keeps it hidden and the UI gallery shows samples.
##
## set_quest({"title": String, "objectives": [{"text": String, "count": int,
## "need": int}, ...]}); an empty Dictionary (no active quest) hides the tracker.

## Minimum gap between an objective's text and its count.
const COUNT_GAP: int = 6

var _rows: VBoxContainer = null
var _quest: Dictionary = {}


func _init() -> void:
	name = "QuestTracker"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.mouse_filter = MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override(&"separation", 1)
	add_child(_rows)


## Shows `quest` (see the class description), or hides the tracker for {}.
func set_quest(quest: Dictionary) -> void:
	if quest == _quest:
		return
	_quest = quest.duplicate(true)
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	visible = not quest.is_empty()
	if not visible:
		return
	var title: Label = _label(str(quest.get("title", "")), &"LabelHighlight")
	title.name = "Title"
	_rows.add_child(title)
	var objectives: Array = SerialUtil.to_array(quest.get("objectives"))
	for i: int in objectives.size():
		var objective: Dictionary = SerialUtil.to_dict(objectives[i])
		var count: int = SerialUtil.to_int(objective.get("count"), 0)
		var need: int = SerialUtil.to_int(objective.get("need"), 1)
		var style: StringName = &"LabelMuted" if HudModel.objective_done(count, need) else &""
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "Objective%d" % i
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", COUNT_GAP)
		_rows.add_child(row)
		var text: Label = _label(str(objective.get("text", "")), style)
		text.name = "Text"
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var count_text: String = HudModel.objective_count(count, need)
		if not count_text.is_empty():
			var count_label: Label = _label(count_text, style)
			count_label.name = "Count"
			count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(count_label)
	reset_size()


## The quest shown (a copy), or {} when hidden.
func quest() -> Dictionary:
	return _quest.duplicate(true)


func _label(text: String, style: StringName) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = style
	label.mouse_filter = MOUSE_FILTER_IGNORE
	return label
