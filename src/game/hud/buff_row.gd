class_name BuffRow
extends Control
## The strong effects the player has now (Buffs.active): icon and time left, PER_ROW next to
## each other, in the order they end. The last LAST_SECONDS the text blinks (with "reduce
## flashing" it only turns orange). Purely visual: the HUD sets the list and the place.

const ICON_PX: int = 12
const CELL: Vector2i = Vector2i(38, 15)
const GAP: int = 2
const PER_ROW: int = 3
const LAST_SECONDS: float = 5.0
const BLINK_SECONDS: float = 0.25
const FONT_SIZE: int = 8
const BACK: Color = Color(Color("1a1230"), 0.7)
const EDGE: Color = Color("1a1230")
const TEXT: Color = Color("fff6e0")
const WARN: Color = Color("ffa62b")

var _buffs: Array[Dictionary] = []
var _time: float = 0.0
var _shown: String = ""


func _init() -> void:
	name = "BuffRow"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


## "2:05" from a minute on, else "42".
static func time_text(ticks: int) -> String:
	var seconds: int = ceili(float(maxi(ticks, 0)) / float(ClockState.TICKS_PER_SECOND))
	if seconds < 60:
		return str(seconds)
	@warning_ignore("integer_division")
	return "%d:%02d" % [seconds / 60, seconds % 60]


## Shows `buffs` (Buffs.active: {id, name, icon, ticks}).
func set_buffs(buffs: Array[Dictionary]) -> void:
	_buffs = buffs
	_buffs.sort_custom(_ends_first)
	visible = not _buffs.is_empty()
	var rows: int = ceili(float(_buffs.size()) / float(PER_ROW))
	custom_minimum_size = Vector2(mini(_buffs.size(), PER_ROW) * (CELL.x + GAP) - GAP, rows * (CELL.y + GAP) - GAP) \
			if visible else Vector2.ZERO
	size = custom_minimum_size
	_refresh()


func count() -> int:
	return _buffs.size()


## What entry `index` shows: [icon key, text, is warning].
func entry(index: int) -> Array:
	var ticks: int = SerialUtil.to_int(_buffs[index].get("ticks"), 0)
	return [_buffs[index].get("icon"), time_text(ticks), float(ticks) <= LAST_SECONDS * float(ClockState.TICKS_PER_SECOND)]


func _process(delta: float) -> void:
	if visible:
		_time += delta
		_refresh()


static func _ends_first(a: Dictionary, b: Dictionary) -> bool:
	var left: int = SerialUtil.to_int(a.get("ticks"), 0)
	var right: int = SerialUtil.to_int(b.get("ticks"), 0)
	return left < right if left != right else str(a.get("id")) < str(b.get("id"))


## Draws again only when a text or a blink changed.
func _refresh() -> void:
	var now: String = str(_blink_off())
	for i: int in _buffs.size():
		now += "%s%s%s" % entry(i)
	if now != _shown:
		_shown = now
		queue_redraw()


func _blink_off() -> bool:
	return AccessOptions.allows_flashing() and int(_time / BLINK_SECONDS) % 2 == 1


func _draw() -> void:
	var font: Font = get_theme_font(&"font", &"Label")
	for i: int in _buffs.size():
		@warning_ignore("integer_division")
		var at: Vector2 = Vector2(i % PER_ROW * (CELL.x + GAP), i / PER_ROW * (CELL.y + GAP))
		var shown: Array = entry(i)
		var warns: bool = shown[2]
		draw_rect(Rect2(at + Vector2(1, 0), Vector2(CELL.x - 2, CELL.y)), BACK)
		draw_rect(Rect2(at + Vector2(0, 1), Vector2(CELL.x, CELL.y - 2)), BACK)
		var icon: Texture2D = UiAssets.effect_icon(SerialUtil.to_string_name(shown[0]))
		if icon != null:
			draw_texture(icon, at + Vector2(2, 1))
		if warns and _blink_off():
			continue
		var base: Vector2 = at + Vector2(ICON_PX + 4, 11)
		draw_string_outline(font, base, str(shown[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 2, EDGE)
		draw_string(font, base, str(shown[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, WARN if warns else TEXT)
