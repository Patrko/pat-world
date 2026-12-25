class_name NoticePanel
extends PanelContainer
## The notice of EventNotices on the screen: an icon, a title (red for something bad, gold
## for something good) and a line or two under it. Twice as big with "Bigger messages".
## View only: show_notice() every frame; EventHud places it.

const ICON_SCALE: float = 2.0
## It comes down this many pixels while it fades in.
const DROP: int = 4

var icon: TextureRect = null
var title_label: Label = null
var text_label: Label = null
var _shown: EventNotices.Notice = null
var _big: bool = false


func _init() -> void:
	name = "EventNotice"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	var row: HBoxContainer = MenuUi.hbox(5)
	add_child(row)
	icon = TextureRect.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(icon)
	var column: VBoxContainer = MenuUi.vbox(1)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(column)
	title_label = MenuUi.label("", &"LabelHighlight")
	column.add_child(title_label)
	text_label = MenuUi.label("")
	column.add_child(text_label)


## Shows `notice` (null = nothing) at `alpha`; true while it shows.
func show_notice(notice: EventNotices.Notice, alpha: float) -> bool:
	visible = notice != null
	if notice == null:
		_shown = null
		return false
	modulate.a = alpha
	if notice != _shown or _big != AccessOptions.big_messages:
		_shown = notice
		_big = AccessOptions.big_messages
		icon.texture = UiAssets.map_marker(notice.icon) if notice.is_marker else EventArt.weather_icon(notice.icon)
		icon.custom_minimum_size = icon.texture.get_size() * ICON_SCALE if icon.texture != null else Vector2.ZERO
		title_label.theme_type_variation = &"LabelWarning" if notice.is_alarm else &"LabelHighlight"
		AccessOptions.show_message(title_label, notice.title)
		AccessOptions.show_message(text_label, notice.text)
		text_label.visible = not notice.text.is_empty()
		reset_size()
	return true


## Pixels it still has to come down.
func rise() -> int:
	return roundi((1.0 - modulate.a) * float(DROP)) if _shown != null and _shown.age < 1.0 else 0
