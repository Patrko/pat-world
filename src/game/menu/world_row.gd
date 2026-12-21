class_name WorldRow
extends Button
## One saved world in the Load World list (task 21): a toggle button in the theme's
## ListRow style (selected: the list selection fill) showing a WorldListModel row: the
## name (left) and "Day N  h:mm" (muted, right) on the first line, "Saved <date>"
## (muted) on the second. A broken save shows its name muted and its error (warning
## colour, wrapped to the row) instead; it can still be selected (to delete it) but not
## loaded. Purely visual: LoadWorldPanel builds and reads it.

const PADDING: Vector2i = Vector2i(3, 2)
const LINE_GAP: int = 1

## The WorldListModel row shown.
var row: Dictionary = {}
var name_label: Label = null
var info_label: Label = null
var detail_label: Label = null


func _init() -> void:
	toggle_mode = true
	theme_type_variation = &"ListRow"
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	var column: VBoxContainer = MenuUi.vbox(LINE_GAP)
	column.name = "Column"
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_left = PADDING.x
	column.offset_top = PADDING.y
	column.offset_right = -PADDING.x
	column.offset_bottom = -PADDING.y
	add_child(column)
	var line: HBoxContainer = MenuUi.hbox(6)
	line.name = "Line"
	column.add_child(line)
	name_label = MenuUi.label("")
	name_label.name = "Name"
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
	line.add_child(name_label)
	info_label = MenuUi.label("", &"LabelMuted")
	info_label.name = "Info"
	line.add_child(info_label)
	detail_label = MenuUi.label("", &"LabelMuted")
	detail_label.name = "Detail"
	column.add_child(detail_label)


## Shows `p_row` (WorldListModel.rows() entry) in a row `width` px wide.
func set_row(p_row: Dictionary, width: int) -> void:
	row = p_row
	name = "Row_%s" % str(row["slug"])
	var broken: bool = row["broken"]
	name_label.text = str(row["name"])
	name_label.theme_type_variation = &"LabelMuted" if broken else &""
	info_label.text = "" if broken else "%s  %s" % [row["day"], row["played"]]
	var inner: int = width - 2 * PADDING.x
	if broken:
		detail_label.theme_type_variation = &"LabelWarning"
		detail_label.text = TextWrap.wrap(str(row["error"]), TextWrap.theme_font(), TextWrap.theme_font_size(), inner)
	else:
		detail_label.theme_type_variation = &"LabelMuted"
		detail_label.text = str(row["saved"])
	var lines: int = maxi(detail_label.text.count("\n") + 1, 1)
	var line_height: int = 9
	custom_minimum_size = Vector2(width, 2 * PADDING.y + line_height * (lines + 1) + LINE_GAP)


func slug() -> String:
	return str(row.get("slug", ""))


func is_broken() -> bool:
	return bool(row.get("broken", false))
