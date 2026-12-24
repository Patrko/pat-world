class_name MoonBadge
extends Control
## The red moon left of the clock during a blood moon and in the dusk before it, with the
## number of the wave beside it (MoonLook.badge_text). It beats slowly, and faster for a moment
## when a wave comes. View only: show_text() every frame; EventHud places it.

const MOON_SIZE: Vector2 = Vector2(24, 24)
const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
const INK: Color = Color("0e0a1c")
const TEXT: Color = Color("ffb0a8")
const BEAT_FPS: float = 5.0
const FAST_FPS: float = 12.0
## Pulses in the order they show: swell and go back.
const BEATS: Array[int] = [0, 1, 2, 3, 2, 1]

var text: String = ""
var _beat: float = 0.0
var _drawn: Array = []


func _init() -> void:
	name = "MoonBadge"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


func show_text(p_text: String, is_fast: bool, delta: float) -> void:
	text = p_text
	visible = not text.is_empty()
	if not visible:
		return
	_beat += delta * (FAST_FPS if is_fast and AccessOptions.allows_flashing() else BEAT_FPS)
	var now: Array = [text, frame()]
	if now != _drawn:
		_drawn = now
		size = Vector2(_text_width() + 3.0 + MOON_SIZE.x, MOON_SIZE.y)
		queue_redraw()


## A long rest, then one beat.
func frame() -> int:
	var place: int = int(_beat) % 14
	return BEATS[place] if place < BEATS.size() else 0


func _text_width() -> float:
	return float(TextWrap.text_width(text, FONT, FONT_SIZE))


func _draw() -> void:
	var baseline: Vector2 = Vector2(1.0, 16.0)
	draw_string_outline(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, INK)
	draw_string(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
	draw_texture(EventArt.moon(frame()), Vector2(_text_width() + 3.0, 0.0))
