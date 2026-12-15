class_name ItemTooltip
extends PanelContainer
## Item tooltip of the panels (task 10): ItemInfo.tooltip_lines() in the theme's
## TooltipPanel style, one Label per line (title in the highlight color, the category
## muted, stats in the normal text color). View only; the PanelManager shows and places
## it (ItemInfo.tooltip_position()).

const LINE_VARIATIONS: Dictionary[StringName, StringName] = {
	ItemInfo.STYLE_TITLE: &"LabelHighlight",
	ItemInfo.STYLE_MUTED: &"LabelMuted",
	ItemInfo.STYLE_NORMAL: &"",
}

var _rows: VBoxContainer = null
var _lines: Array[Dictionary] = []


func _init() -> void:
	name = "Tooltip"
	theme_type_variation = &"TooltipPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	_rows = VBoxContainer.new()
	_rows.name = "Lines"
	_rows.mouse_filter = MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override(&"separation", 0)
	add_child(_rows)


## Shows the lines for `stack` (null clears them) and sizes the panel to fit.
func show_stack(stack: ItemStack) -> void:
	var lines: Array[Dictionary] = ItemInfo.tooltip_lines(stack)
	if lines == _lines:
		return
	_lines = lines
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for line: Dictionary in lines:
		var label: Label = Label.new()
		label.text = str(line["text"])
		label.theme_type_variation = LINE_VARIATIONS.get(SerialUtil.to_string_name(line["style"]), &"")
		label.mouse_filter = MOUSE_FILTER_IGNORE
		_rows.add_child(label)
	reset_size()
	size = get_combined_minimum_size()


## The lines shown ([{text, style}]).
func lines() -> Array[Dictionary]:
	return _lines
