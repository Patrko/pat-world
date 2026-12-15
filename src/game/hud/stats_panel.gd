class_name StatsPanel
extends PanelContainer
## HUD stats panel (SPEC 8, top left): health, hunger and stamina bars in the theme's
## HealthBar / HungerBar / StaminaBar styles, each labelled with its UI icon (heart,
## drumstick, lightning). Purely visual: callers pass values with set_values() (every
## frame is fine); the shown values ease towards them (SMOOTHING) so the 20 Hz state
## updates look continuous. set_starving(true) blinks the hunger icon in the health red
## (hard on/off every BLINK_SECONDS, starting on).

const ICON_HEALTH: Texture2D = preload("res://assets/placeholder/ui/icon_heart.png")
const ICON_HUNGER: Texture2D = preload("res://assets/placeholder/ui/icon_hunger.png")
const ICON_STAMINA: Texture2D = preload("res://assets/placeholder/ui/icon_stamina.png")

const BAR_WIDTH: int = 64
## Rate (1/s) of the exponential ease of a shown value towards its target: about one
## tick (50 ms) to close 63% of a gap.
const SMOOTHING: float = 20.0
## Gaps below this snap to the target.
const SNAP: float = 0.05
const BLINK_SECONDS: float = 0.4
## Health red (SPEC 8 palette).
const WARNING_COLOR: Color = Color("d9473f")

var health_bar: ProgressBar = null
var hunger_bar: ProgressBar = null
var stamina_bar: ProgressBar = null
var hunger_icon: TextureRect = null

var _bars: Array[ProgressBar] = []
var _targets: Array[float] = [0.0, 0.0, 0.0]
var _has_values: bool = false
var _starving: bool = false
var _blink_time: float = 0.0


func _init() -> void:
	name = "Stats"
	mouse_filter = MOUSE_FILTER_IGNORE
	var rows: VBoxContainer = VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override(&"separation", 2)
	add_child(rows)
	health_bar = _add_row(rows, "Health", ICON_HEALTH, &"HealthBar")
	hunger_bar = _add_row(rows, "Hunger", ICON_HUNGER, &"HungerBar")
	stamina_bar = _add_row(rows, "Stamina", ICON_STAMINA, &"StaminaBar")
	hunger_icon = rows.get_node(^"Hunger/Icon") as TextureRect
	_bars = [health_bar, hunger_bar, stamina_bar]


## Sets the values to show (clamped to 0..max). The first call shows them at once;
## later calls ease towards them.
func set_values(hp: float, max_hp: float, hunger: float, max_hunger: float, stamina: float,
		max_stamina: float) -> void:
	_set_target(0, hp, max_hp)
	_set_target(1, hunger, max_hunger)
	_set_target(2, stamina, max_stamina)
	if not _has_values:
		_has_values = true
		snap()


## Jumps the shown values to the last set_values() targets.
func snap() -> void:
	for i: int in _bars.size():
		_bars[i].value = _targets[i]


## Starving warning on/off: the hunger icon blinks in WARNING_COLOR while on.
func set_starving(on: bool) -> void:
	if on == _starving:
		return
	_starving = on
	_blink_time = 0.0
	_update_blink()


func is_starving() -> bool:
	return _starving


func _process(delta: float) -> void:
	var k: float = 1.0 - exp(-SMOOTHING * delta)
	for i: int in _bars.size():
		var bar: ProgressBar = _bars[i]
		var gap: float = _targets[i] - bar.value
		if gap != 0.0:
			bar.value = _targets[i] if absf(gap) < SNAP else bar.value + gap * k
	if _starving:
		_blink_time += delta
		_update_blink()


func _set_target(index: int, value: float, max_value: float) -> void:
	var top: float = maxf(max_value, 1.0)
	_bars[index].max_value = top
	_targets[index] = clampf(value, 0.0, top)


func _update_blink() -> void:
	var on: bool = _starving and posmod(floori(_blink_time / BLINK_SECONDS), 2) == 0
	hunger_icon.modulate = WARNING_COLOR if on else Color.WHITE


func _add_row(rows: VBoxContainer, row_name: String, icon: Texture2D, style: StringName) -> ProgressBar:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = row_name
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 2)
	rows.add_child(row)
	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.name = "Icon"
	icon_rect.texture = icon
	icon_rect.mouse_filter = MOUSE_FILTER_IGNORE
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(icon_rect)
	var bar: ProgressBar = ProgressBar.new()
	bar.name = "Bar"
	bar.theme_type_variation = style
	bar.show_percentage = false
	bar.step = 0.0
	bar.custom_minimum_size = Vector2(BAR_WIDTH, 0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(bar)
	return bar
