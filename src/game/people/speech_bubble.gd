class_name SpeechBubble
extends Control
## One remark of an NPC in a white bubble with a tail, drawn like the emote pictures (SPEC
## 11.8). View only: PeopleBubbles gives it the text and its place; the time it stays only
## runs while it shows.

const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const INK: Color = Color("1a1230")
const FILL: Color = Color("ffffff")
const SHADE: Color = Color("f2e2c0")
const MAX_WIDTH: int = 150
const BIG_MAX_WIDTH: int = 320
const PAD: Vector2i = Vector2i(6, 4)
const FADE_SECONDS: float = 0.15
## Given up when there was no room for it this long.
const WAIT_SECONDS: float = 3.0

var entity_id: int = 0
var lines: PackedStringArray = []
var left: float = 0.0
var waited: float = 0.0
## Its place relative to the anchor (BubbleLayout.place's `last`).
var last: Rect2i = Rect2i()

var _tail: int = -1
var _font_size: int = 8
var _line_height: int = 9
var _shown: float = 0.0


func _init(p_entity_id: int = 0, text: String = "") -> void:
	name = "Speech%d" % p_entity_id
	entity_id = p_entity_id
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_font_size = AccessOptions.message_font_size()
	_line_height = ceili(FONT.get_height(_font_size))
	lines = BubbleLayout.fit_text(text, FONT, _font_size, BIG_MAX_WIDTH if AccessOptions.big_messages else MAX_WIDTH)
	left = BubbleLayout.seconds_for(text.length())
	size = Vector2(box_size())


func box_size() -> Vector2i:
	return Vector2i(maxi(BubbleLayout.text_width(lines, FONT, _font_size), 8), lines.size() * _line_height - 1) + 2 * PAD


## Shows it at `rect` with its tail at `anchor` (both on the screen).
func show_at(rect: Rect2i, anchor: Vector2i) -> void:
	last = Rect2i(rect.position - anchor, rect.size)
	position = Vector2(rect.position)
	visible = true
	waited = 0.0
	var tail: int = BubbleLayout.tail_x(rect, anchor)
	if tail != _tail:
		_tail = tail
		queue_redraw()


## Counts its time; false when it is over.
func advance(delta: float) -> bool:
	if not visible:
		waited += delta
		return waited < WAIT_SECONDS
	left -= delta
	_shown += delta
	modulate.a = clampf(minf(_shown, left) / FADE_SECONDS, 0.0, 1.0)
	return left > 0.0


func _draw() -> void:
	var box: Vector2 = Vector2(box_size())
	draw_frame(self, box, _tail)
	var y: float = PAD.y + FONT.get_ascent(_font_size)
	for line: String in lines:
		var x: float = floorf((box.x - TextWrap.text_width(line, FONT, _font_size)) / 2.0)
		draw_string(FONT, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, INK)
		y += _line_height


## The white box with cut corners, its shaded lower right edge and the tail at `tail` px from
## its left (-1 = none).
static func draw_frame(on: CanvasItem, box: Vector2, tail: int) -> void:
	on.draw_rect(Rect2(1, 0, box.x - 2, box.y), INK)
	on.draw_rect(Rect2(0, 1, box.x, box.y - 2), INK)
	on.draw_rect(Rect2(1, 1, box.x - 2, box.y - 2), SHADE)
	on.draw_rect(Rect2(1, 1, box.x - 3, box.y - 3), FILL)
	if tail < 0:
		return
	var y: float = box.y - 2
	# Rows of the tail: [left edge, width] of its inside, one row lower each time.
	for row: Array in [[-2, 4], [-1, 3], [-1, 2], [-1, 1]]:
		var at: float = tail + int(row[0])
		var width: float = int(row[1])
		if y > box.y - 2:
			on.draw_rect(Rect2(at - 1, y, width + 2, 1), INK)
		on.draw_rect(Rect2(at, y, width, 1), FILL)
		on.draw_rect(Rect2(at + width - 1, y, 1, 1), SHADE)
		y += 1
	on.draw_rect(Rect2(tail - 1, y, 1, 1), INK)
