class_name StatsPanel
extends PanelContainer
## HUD stats (SPEC 9.3, top left, no surrounding panel): one row each for health,
## hunger and stamina: an 11x11 icon badge (ui/badge_*.png: heart, drumstick,
## lightning in a small panel) and a BAR_WIDTH x 7 bar in the theme's HealthBar /
## HungerBar / StaminaBar styles (UI_EDGE outline, UI_TRACK track, ramp fill with a lo
## tick every 9 px). Purely visual: callers pass values with set_values() (every frame
## is fine); the shown values ease towards them (SMOOTHING) so the 20 Hz state updates
## look continuous. set_starving(true) blinks the hunger badge to its red version
## (badge_hunger_starving.png; hard on/off every BLINK_SECONDS, starting on).
## set_cold(true) shows a snowflake badge right after the hunger bar (SPEC 10.2: cold makes
## hunger drain faster); it fades in and out with the bars' ease, without blinking.

const BADGE_HEALTH: Texture2D = preload("res://assets/placeholder/ui/badge_health.png")
const BADGE_HUNGER: Texture2D = preload("res://assets/placeholder/ui/badge_hunger.png")
const BADGE_HUNGER_STARVING: Texture2D = preload("res://assets/placeholder/ui/badge_hunger_starving.png")
const BADGE_STAMINA: Texture2D = preload("res://assets/placeholder/ui/badge_stamina.png")
const BADGE_COLD: Texture2D = preload("res://assets/placeholder/ui/badge_cold.png")

const BAR_WIDTH: int = 56
## Gap between a badge and its bar, and between rows.
const BADGE_GAP: int = 2
const ROW_GAP: int = 2
## Rate (1/s) of the exponential ease of a shown value towards its target: about one
## tick (50 ms) to close 63% of a gap.
const SMOOTHING: float = 20.0
## Gaps below this snap to the target.
const SNAP: float = 0.05
## The same for the cold badge's alpha.
const FADE_SNAP: float = 0.02
const BLINK_SECONDS: float = 0.4

var health_bar: ProgressBar = null
var hunger_bar: ProgressBar = null
var stamina_bar: ProgressBar = null
## The hunger badge (swaps to BADGE_HUNGER_STARVING while blinking on).
var hunger_icon: TextureRect = null
## The snowflake after the hunger bar (hidden while warm).
var cold_icon: TextureRect = null

var _bars: Array[ProgressBar] = []
var _targets: Array[float] = [0.0, 0.0, 0.0]
var _has_values: bool = false
var _starving: bool = false
var _cold: bool = false
var _blink_time: float = 0.0


func _init() -> void:
	name = "Stats"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	var rows: VBoxContainer = VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override(&"separation", ROW_GAP)
	add_child(rows)
	health_bar = _add_row(rows, "Health", BADGE_HEALTH, &"HealthBar")
	hunger_bar = _add_row(rows, "Hunger", BADGE_HUNGER, &"HungerBar")
	stamina_bar = _add_row(rows, "Stamina", BADGE_STAMINA, &"StaminaBar")
	hunger_icon = rows.get_node(^"Hunger/Icon") as TextureRect
	cold_icon = _make_badge("Cold", BADGE_COLD)
	cold_icon.modulate.a = 0.0
	cold_icon.visible = false
	rows.get_node(^"Hunger").add_child(cold_icon)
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


## Starving warning on/off: the hunger badge blinks red while on.
func set_starving(on: bool) -> void:
	if on == _starving:
		return
	_starving = on
	_blink_time = 0.0
	_update_blink()


func is_starving() -> bool:
	return _starving


## Cold badge on/off (eased, see SMOOTHING).
func set_cold(on: bool) -> void:
	_cold = on


func is_cold() -> bool:
	return _cold


func _process(delta: float) -> void:
	var k: float = 1.0 - exp(-SMOOTHING * delta)
	for i: int in _bars.size():
		var bar: ProgressBar = _bars[i]
		var gap: float = _targets[i] - bar.value
		if gap != 0.0:
			bar.value = _targets[i] if absf(gap) < SNAP else bar.value + gap * k
	_ease_cold(k)
	if _starving:
		_blink_time += delta
		_update_blink()


func _ease_cold(k: float) -> void:
	var target: float = 1.0 if _cold else 0.0
	var gap: float = target - cold_icon.modulate.a
	if gap == 0.0:
		return
	cold_icon.modulate.a = target if absf(gap) < FADE_SNAP else cold_icon.modulate.a + gap * k
	cold_icon.visible = cold_icon.modulate.a > 0.0


func _set_target(index: int, value: float, max_value: float) -> void:
	var top: float = maxf(max_value, 1.0)
	_bars[index].max_value = top
	_targets[index] = clampf(value, 0.0, top)


func _update_blink() -> void:
	# Steadily red instead of blinking with "reduce flashing".
	var on: bool = _starving and (AccessOptions.reduce_flashing
			or posmod(floori(_blink_time / BLINK_SECONDS), 2) == 0)
	var tex: Texture2D = BADGE_HUNGER_STARVING if on else BADGE_HUNGER
	if hunger_icon.texture != tex:
		hunger_icon.texture = tex


func _add_row(rows: VBoxContainer, row_name: String, badge: Texture2D, style: StringName) -> ProgressBar:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = row_name
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", BADGE_GAP)
	rows.add_child(row)
	row.add_child(_make_badge("Icon", badge))
	var bar: ProgressBar = ProgressBar.new()
	bar.name = "Bar"
	bar.theme_type_variation = style
	bar.show_percentage = false
	bar.step = 0.0
	bar.custom_minimum_size = Vector2(BAR_WIDTH, 0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(bar)
	return bar


func _make_badge(badge_name: String, badge: Texture2D) -> TextureRect:
	var icon_rect: TextureRect = TextureRect.new()
	icon_rect.name = badge_name
	icon_rect.texture = badge
	icon_rect.mouse_filter = MOUSE_FILTER_IGNORE
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return icon_rect
