class_name QuestPing
extends PanelContainer
## Quiet quest progress note (task 19a): one muted line in a small panel (theme
## SmallPanel), e.g. "Gather Wood 3/5" (QuestLogModel.progress_ping()) or "A Hand for
## the Hermit: return to Hermit" (ready_ping()), shown for SECONDS and replaced by the
## next one. Purely visual: the HUD feeds it (ping()), calls advance() every frame and
## places it under the quest tracker.

const SECONDS: float = 1.5
## With "Bigger messages": it sits at the right edge, under the tracker.
const BIG_LINE_WIDTH: int = 220

var label: Label = null
var _text: String = ""
var _left: float = 0.0


func _init() -> void:
	name = "QuestPing"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	label = Label.new()
	label.name = "Text"
	label.theme_type_variation = &"LabelMuted"
	label.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(label)


## Shows `text` for SECONDS ("" = nothing).
func ping(text: String) -> void:
	if text.is_empty():
		return
	_text = text
	AccessOptions.show_message(label, text, BIG_LINE_WIDTH)
	reset_size()
	_left = SECONDS
	visible = true


## Counts the display time down; hides the note when it runs out.
func advance(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false


## The text shown ("" when hidden).
func text() -> String:
	return _text if visible else ""
