class_name PointsHint
extends PanelContainer
## Unspent stat points hint (task 17b): "[K] N stat points" in a small panel (theme
## SmallPanel) under the HUD stats panel, the key in the highlight colour like the
## interaction prompt and the text muted; hidden with no points. Kept quiet: when the
## points go up it blinks PULSES times (the text in the normal text colour for
## PULSE_SECONDS, then muted for PULSE_SECONDS), then stays still. Purely visual: the
## HUD calls set_points() every frame.

const KEY_TEXT: String = "[%s]" % HudModel.CHARACTER_KEY
const PULSES: int = 3
const PULSE_SECONDS: float = 0.4

var key_label: Label = null
var text_label: Label = null

var _points: int = 0
## Pulse time left (0 = still).
var _pulse_left: float = 0.0


func _init() -> void:
	name = "PointsHint"
	theme_type_variation = &"SmallPanel"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 3)
	add_child(row)
	key_label = Label.new()
	key_label.name = "Key"
	key_label.text = KEY_TEXT
	key_label.theme_type_variation = &"LabelHighlight"
	key_label.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(key_label)
	text_label = Label.new()
	text_label.name = "Text"
	text_label.theme_type_variation = &"LabelMuted"
	text_label.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(text_label)


## Shows `points` unspent points (hidden at 0); more points than before start a pulse.
func set_points(points: int) -> void:
	if points == _points:
		return
	if points > _points:
		_pulse_left = PULSES * 2 * PULSE_SECONDS
	_points = points
	text_label.text = HudModel.points_hint_text(points)
	visible = points > 0
	if not visible:
		_pulse_left = 0.0
	reset_size()
	_update_pulse()


func points() -> int:
	return _points


## True while the text shows in the pulse colour.
func is_lit() -> bool:
	return text_label.theme_type_variation == &""


func _process(delta: float) -> void:
	if _pulse_left <= 0.0:
		return
	_pulse_left = maxf(_pulse_left - delta, 0.0)
	_update_pulse()


func _update_pulse() -> void:
	var elapsed: float = PULSES * 2 * PULSE_SECONDS - _pulse_left
	var lit: bool = _pulse_left > 0.0 and posmod(floori(elapsed / PULSE_SECONDS), 2) == 0
	var variation: StringName = &"" if lit else &"LabelMuted"
	if text_label.theme_type_variation != variation:
		text_label.theme_type_variation = variation
