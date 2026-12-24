class_name LevelToast
extends PanelContainer
## Level-up toast (task 17b): a small panel (theme SmallPanel) with HudModel.level_up_lines():
## "Level N!" in the highlight colour, "+3 stat points (K)" muted, "New skill: <name>"
## in the text colour, one line each, centred. Shown for SECONDS after the last news;
## news arriving while it shows is merged (the newest level, the points added up, the
## skills appended), so one big XP gain that crosses two levels shows one toast.
## Purely visual: the HUD feeds it (add_level_up(), add_skill()), calls advance() every
## frame and places it.

const SECONDS: float = 3.0
const LINE_VARIATIONS: Dictionary[StringName, StringName] = {
	HudModel.STYLE_HIGHLIGHT: &"LabelHighlight",
	HudModel.STYLE_MUTED: &"LabelMuted",
	HudModel.STYLE_NORMAL: &"",
}

var _rows: VBoxContainer = null
var _level: int = 0
var _points: int = 0
var _skills: Array[String] = []
var _left: float = 0.0


func _init() -> void:
	name = "LevelToast"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_rows = VBoxContainer.new()
	_rows.name = "Lines"
	_rows.mouse_filter = MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override(&"separation", 0)
	add_child(_rows)


## A level-up to `level` that granted `points` stat points.
func add_level_up(level: int, points: int) -> void:
	_level = maxi(_level, level)
	_points += maxi(points, 0)
	_refresh()


## A newly unlocked skill named `skill_name`.
func add_skill(skill_name: String) -> void:
	if not _skills.has(skill_name):
		_skills.append(skill_name)
	_refresh()


## Counts the display time down; hides and forgets the news when it runs out.
func advance(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false
		_level = 0
		_points = 0
		_skills.clear()


## The lines shown ([{text, style}]).
func lines() -> Array[Dictionary]:
	return HudModel.level_up_lines(_level, _points, _skills)


func _refresh() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for line: Dictionary in lines():
		var label: Label = Label.new()
		AccessOptions.show_message(label, str(line["text"]))
		label.theme_type_variation = LINE_VARIATIONS.get(SerialUtil.to_string_name(line["style"]), &"")
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = MOUSE_FILTER_IGNORE
		_rows.add_child(label)
	reset_size()
	_left = SECONDS
	visible = true
