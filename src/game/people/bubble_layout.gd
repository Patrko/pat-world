class_name BubbleLayout
extends RefCounted
## Where speech and emote bubbles go on the screen (SPEC 11.8): whole on the screen and never
## over another one or over the HUD. Static and pure; whole pixels.
##
## A bubble belongs above its anchor, the point its tail ends at (over an NPC's head). When
## it cannot be there, it moves sideways as far as the tail still reaches it, then up over
## what is in the way, then beside the NPC. The place it has is kept while it is still free,
## so a bubble does not jump while its NPC walks.

const MARGIN: int = 3
## Height of the tail below the bubble, and how far it stays from the bubble's corners.
const TAIL: int = 4
const TAIL_INSET: int = 6
const GAP: int = 1
## How far up over other things a bubble may go, and how far beside the NPC it stands.
const MAX_LIFT: int = 34
const BESIDE: int = 12

const MIN_SECONDS: float = 4.0
const MAX_SECONDS: float = 6.0
const MIN_LETTERS: int = 24
const SECONDS_PER_LETTER: float = 0.05
const MAX_LINES: int = 3


## How long a remark with `letters` letters stays: 4 to 6 seconds.
static func seconds_for(letters: int) -> float:
	return clampf(MIN_SECONDS + (letters - MIN_LETTERS) * SECONDS_PER_LETTER, MIN_SECONDS, MAX_SECONDS)


## `text` in as few lines as fit `max_width`, as narrow as that number of lines allows (so
## no line has a single word left).
static func fit_text(text: String, font: Font, font_size: int, max_width: int) -> PackedStringArray:
	var best: PackedStringArray = TextWrap.lines(text, font, font_size, max_width)
	var width: int = max_width
	while width > 20:
		width -= 4
		var narrower: PackedStringArray = TextWrap.lines(text, font, font_size, width)
		if narrower.size() > best.size() or text_width(narrower, font, font_size) > width:
			break
		best = narrower
	return best


static func text_width(lines: PackedStringArray, font: Font, font_size: int) -> int:
	var out: int = 0
	for line: String in lines:
		out = maxi(out, TextWrap.text_width(line, font, font_size))
	return out


## Place (without the tail) for a bubble of `size` with its tail at `anchor`, clear of
## `taken`; `last` = where it is relative to its anchor, or an empty rect. An empty rect when
## there is no room.
static func place(anchor: Vector2i, size: Vector2i, screen: Vector2i, taken: Array[Rect2i],
		last: Rect2i = Rect2i()) -> Rect2i:
	if anchor.x < 0 or anchor.y < 0 or anchor.x >= screen.x or anchor.y >= screen.y:
		return Rect2i()
	var options: Array[Rect2i] = []
	if last.has_area():
		options.append(_on_screen(Rect2i(last.position + anchor, size), screen))
	var top: int = anchor.y - TAIL - size.y
	var half: int = floori(size.x / 2.0)
	var above: Array[Rect2i] = []
	for left: int in [anchor.x - half, anchor.x - size.x + TAIL_INSET, anchor.x - TAIL_INSET]:
		above.append(_on_screen(Rect2i(Vector2i(left, top), size), screen, true))
	options.append_array(above)
	for option: Rect2i in above:
		options.append(_over(option, taken))
	for left: int in [anchor.x + BESIDE, anchor.x - BESIDE - size.x]:
		options.append(_on_screen(Rect2i(Vector2i(left, anchor.y - floori(size.y / 2.0)), size), screen, false, true))
	for option: Rect2i in options:
		if option.has_area() and _is_free(option, taken) and _reaches(option, anchor):
			return option
	return Rect2i()


## Where the tail of a bubble at `rect` goes, from its left edge; -1 = no tail (the bubble
## is beside its anchor or too far above it).
static func tail_x(rect: Rect2i, anchor: Vector2i) -> int:
	var x: int = anchor.x - rect.position.x
	if rect.end.y > anchor.y or x < 0 or x > rect.size.x:
		return -1
	return clampi(x, TAIL_INSET, rect.size.x - TAIL_INSET)


## `rect` moved on the screen sideways (unless `fixed_x`) and, unless `fixed_y`, up or
## down; empty when that does not help.
static func _on_screen(rect: Rect2i, screen: Vector2i, fixed_y: bool = false, fixed_x: bool = false) -> Rect2i:
	var pos: Vector2i = rect.position
	if not fixed_x:
		pos.x = clampi(pos.x, MARGIN, maxi(screen.x - MARGIN - rect.size.x, MARGIN))
	if not fixed_y:
		pos.y = clampi(pos.y, MARGIN, maxi(screen.y - MARGIN - rect.size.y, MARGIN))
	var out: Rect2i = Rect2i(pos, rect.size)
	return out if Rect2i(Vector2i.ZERO, screen).encloses(out) else Rect2i()


## `rect` lifted over everything of `taken` in its way; empty when that is too far.
static func _over(rect: Rect2i, taken: Array[Rect2i]) -> Rect2i:
	var out: Rect2i = rect
	for i: int in taken.size():
		for other: Rect2i in taken:
			if out.intersects(_grown(other)):
				out.position.y = other.position.y - GAP - TAIL - out.size.y
	return out if rect.has_area() and out.position.y >= MARGIN and rect.position.y - out.position.y <= MAX_LIFT else Rect2i()


static func _is_free(rect: Rect2i, taken: Array[Rect2i]) -> bool:
	for other: Rect2i in taken:
		if rect.intersects(_grown(other)):
			return false
	return true


static func _grown(rect: Rect2i) -> Rect2i:
	return rect.grow(GAP)


## True while a bubble at `rect` still clearly belongs to `anchor`.
static func _reaches(rect: Rect2i, anchor: Vector2i) -> bool:
	if rect.has_point(anchor):
		return false
	return anchor.x >= rect.position.x - BESIDE and anchor.x <= rect.end.x + BESIDE \
			and anchor.y - rect.end.y <= TAIL + MAX_LIFT
