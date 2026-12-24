class_name CoopMessage
extends PanelContainer
## The HUD's co-op line (task 27b), a small panel at the top centre: the news of CoopNews
## one below the other, "2/3 in bed", and a muted hint. Hidden while there is nothing to
## say, so single player never sees it. Purely visual: show_lines(); the HUD places it.
## Names in it are other people's text: plain labels cut to MAX_WIDTH.

const MAX_WIDTH: int = 150

var _column: VBoxContainer = null
var _labels: Array[Label] = []
var _shown: Array[String] = []
var _big: bool = false


func _init() -> void:
	name = "CoopMessage"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_column = MenuUi.vbox(1)
	add_child(_column)
	for i: int in CoopNews.MAX_NEWS + 2:
		var label: Label = MenuUi.label("", &"LabelMuted" if i == CoopNews.MAX_NEWS + 1 else &"")
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.visible = false
		_column.add_child(label)
		_labels.append(label)


## Shows `news` (oldest first), `sleep_line` and `hint`; "" and [] are left out.
func show_lines(news: Array[String], sleep_line: String, hint: String) -> void:
	var texts: Array[String] = []
	for i: int in CoopNews.MAX_NEWS:
		texts.append(news[i] if i < news.size() else "")
	texts.append(sleep_line)
	texts.append(hint)
	if texts == _shown and _big == AccessOptions.big_messages:
		return
	_shown = texts
	_big = AccessOptions.big_messages
	var font_size: int = AccessOptions.message_font_size()
	var most: int = MAX_WIDTH * (2 if _big else 1)
	var any: bool = false
	for i: int in texts.size():
		var label: Label = _labels[i]
		label.visible = not texts[i].is_empty()
		any = any or label.visible
		var width: int = TextWrap.text_width(texts[i], TextWrap.theme_font(), font_size)
		label.clip_text = width > most
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR if width > most else TextServer.OVERRUN_NO_TRIMMING
		label.custom_minimum_size = Vector2(mini(width, most), 0)
		AccessOptions.show_message(label, texts[i], width)
	visible = any
	reset_size()


## The lines shown now, top to bottom.
func lines() -> Array[String]:
	var out: Array[String] = []
	for text: String in _shown:
		if not text.is_empty():
			out.append(text)
	return out
