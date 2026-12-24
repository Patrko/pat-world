class_name BoltShape
extends RefCounted
## The pixels of a lightning bolt that jumps from place to place: FRAMES pictures, each bent
## anew and the last ones broken, thicker towards wet targets. Made once, then only drawn.

const FRAMES: int = 4
const INK: Color = Color("5a2ca0") # STAR_LO
const RIM: Color = Color("ffd23f") # GOLD
const CORE: Color = Color("ffffff")
const WET_RIM: Color = Color("6fd0ff") # SKY
## Pixels between two bends, and how far a bend goes aside at most.
const BEND_EVERY: float = 9.0
const BEND_PX: float = 5.0

## Per frame: the pixels of the way, and per pixel whether it belongs to a wet jump.
var _cells: Array[PackedVector2Array] = []
var _wet: Array[PackedByteArray] = []


## A bolt through `points` (at least two); `wet[i]` = the jump to points[i + 1] hits a wet one.
static func through(points: PackedVector2Array, wet: Array[bool], rng: RandomNumberGenerator) -> BoltShape:
	var out: BoltShape = BoltShape.new()
	for frame: int in FRAMES:
		var cells: PackedVector2Array = PackedVector2Array()
		var marks: PackedByteArray = PackedByteArray()
		for i: int in range(1, points.size()):
			var is_wet: bool = i - 1 < wet.size() and wet[i - 1]
			for p: Vector2i in bent(points[i - 1], points[i], rng):
				# The bolt dies in pieces.
				if frame == FRAMES - 1 and (p.x + p.y * 3) % 7 < 3:
					continue
				cells.append(Vector2(p))
				marks.append(1 if is_wet else 0)
			# A short side branch from the middle of a long jump.
			var way: Vector2 = points[i] - points[i - 1]
			if frame < FRAMES - 1 and way.length() > 28.0:
				var start: Vector2 = points[i - 1] + way * rng.randf_range(0.35, 0.65)
				var side: Vector2 = way.normalized().rotated(0.9 if rng.randf() < 0.5 else -0.9) * rng.randf_range(7.0, 13.0)
				for p: Vector2i in bent(start, start + side, rng):
					cells.append(Vector2(p))
					marks.append(2)
		out._cells.append(cells)
		out._wet.append(marks)
	return out


## Pixels of a line from `from` to `to` with bends of up to `bend_px`.
static func bent(from: Vector2, to: Vector2, rng: RandomNumberGenerator, bend_px: float = BEND_PX) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var way: Vector2 = to - from
	var bends: int = maxi(int(way.length() / BEND_EVERY), 1)
	var side: Vector2 = way.normalized().orthogonal()
	var last: Vector2i = Vector2i(from.round())
	var sign_now: float = 1.0 if rng.randf() < 0.5 else -1.0
	for i: int in range(1, bends + 1):
		var p: Vector2 = from + way * (float(i) / float(bends))
		if i < bends:
			p += side * sign_now * rng.randf_range(1.0, bend_px)
			sign_now = -sign_now
		var next: Vector2i = Vector2i(p.round())
		out.append_array(Telegraph.pixel_line(last, next))
		last = next
	return out


## Pixels in frame `frame` (tests).
func size_of(frame: int) -> int:
	return _cells[frame].size()


## Draws the picture for `done` (0..1): a dark rim, the colour, a white core.
func draw_on(canvas: CanvasItem, done: float) -> void:
	var frame: int = clampi(int(done * float(FRAMES)), 0, FRAMES - 1)
	var cells: PackedVector2Array = _cells[frame]
	var marks: PackedByteArray = _wet[frame]
	var is_thin: bool = frame == FRAMES - 1
	for i: int in range(0, cells.size(), 2):
		var grow: float = 1.0 if marks[i] == 1 else 0.0
		if marks[i] != 2 and not is_thin:
			canvas.draw_rect(Rect2(cells[i] - Vector2.ONE * (2.0 + grow), Vector2.ONE * (5.0 + grow * 2.0)), Color(INK, 0.55))
	for i: int in cells.size():
		var rim: Color = WET_RIM if marks[i] == 1 else RIM
		if marks[i] == 2 or is_thin:
			canvas.draw_rect(Rect2(cells[i], Vector2.ONE), rim)
		else:
			var grow: float = float(marks[i])
			canvas.draw_rect(Rect2(cells[i] - Vector2.ONE * (1.0 + grow), Vector2.ONE * (3.0 + grow * 2.0)), rim)
	if is_thin:
		return
	for i: int in cells.size():
		if marks[i] != 2:
			var grow: float = float(marks[i])
			canvas.draw_rect(Rect2(cells[i] - Vector2(grow, grow), Vector2.ONE * (1.0 + grow)), CORE)
