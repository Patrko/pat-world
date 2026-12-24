class_name PingOverlay
extends Control
## The marked places over the world (SPEC 11.10): on the screen a pin that hops on its tile
## with rings running out of it, in the colour of the player who marked it; off the screen
## the pin at the edge with an arrow towards it. With friends in the world, theirs have their
## name. View only: show_pings() every frame, after the camera moved. Drawn on the screen,
## not in the world, so the night does not darken it.

const FONT: FontFile = preload("res://assets/placeholder/ui/font_5x7.fnt")
const FONT_SIZE: int = 8
const INK: Color = Color("1a1230")
const CREAM: Color = Color("fff6e0")
const RING_SECONDS: float = 1.0
const RING_FROM: float = 3.0
const RING_TO: float = 13.0
const HOP_SECONDS: float = 0.8
const FADE_SECONDS: float = 0.4
## Places this close to the edge still count as off the screen.
const EDGE: int = 12
## An arrow at the edge keeps clear of the hotbar.
const EDGE_BOTTOM: int = 40
const ARROW_REACH: float = 11.0

## [{at: Vector2, pin, color, name, left, off: bool, direction: Vector2}] as drawn.
var marks: Array[Dictionary] = []

var _time: float = 0.0


func _init() -> void:
	name = "Pings"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)


## `to_screen`: from the world to a screen of `screen` px; `taken`: what the HUD covers.
func show_pings(state: GameState, own_id: int, board: PingBoard, to_screen: Transform2D, screen: Vector2i,
		taken: Array[Rect2i], delta: float) -> void:
	_time += delta
	var had: bool = not marks.is_empty()
	marks.clear()
	for ping: Dictionary in board.pings:
		var id: int = ping["player_id"]
		var color: int = PlayerLook.color_index(state, id)
		var at: Vector2 = (to_screen * tile_center(ping["tile"])).round()
		var place: Dictionary = place_on_screen(at, screen, taken)
		var shown_name: String = ""
		if id != own_id and state.players.has(id):
			shown_name = PlayerNames.shown(state.players[id].name)
		marks.append({"at": place["at"], "off": place["off"], "direction": place["direction"], "pin": PingArt.pin(color),
				"color": PingArt.color(color), "name": shown_name, "left": ping["left"]})
	if had or not marks.is_empty():
		queue_redraw()


static func tile_center(tile: Vector2i) -> Vector2:
	return (Vector2(tile) + Vector2(0.5, 0.5)) * float(WorldMap.TILE_SIZE)


## Where the mark for a place at `at` goes: there, or, off the screen, at its edge on the
## line from the middle, moved down (or up) clear of `taken`. {at, off, direction}.
static func place_on_screen(at: Vector2, screen: Vector2i, taken: Array[Rect2i] = []) -> Dictionary:
	var inside: Rect2 = Rect2(Vector2.ZERO, Vector2(screen)).grow(-EDGE)
	if inside.has_point(at):
		return {"at": at, "off": false, "direction": Vector2.ZERO}
	var box: Rect2 = Rect2(inside.position + Vector2(4, 4), inside.size - Vector2(8, 8.0 + EDGE_BOTTOM - EDGE))
	var middle: Vector2 = Vector2(screen) / 2.0
	var direction: Vector2 = (at - middle).normalized()
	var reach: float = INF
	for axis: int in 2:
		if absf(direction[axis]) > 0.0001:
			var limit: float = (box.end[axis] if direction[axis] > 0.0 else box.position[axis]) - middle[axis]
			reach = minf(reach, limit / direction[axis])
	var spot: Vector2 = (middle + direction * reach).round()
	for i: int in taken.size():
		for rect: Rect2i in taken:
			if Rect2(rect).grow(EDGE).has_point(spot):
				spot.y = rect.end.y + EDGE + 1 if spot.y < middle.y else rect.position.y - EDGE - 1
	return {"at": spot, "off": true, "direction": (at - spot).normalized()}


func _draw() -> void:
	for mark: Dictionary in marks:
		var at: Vector2 = mark["at"]
		var color: Color = mark["color"]
		var fade: float = clampf(float(mark["left"]) / FADE_SECONDS, 0.0, 1.0)
		var pin_tip: Vector2 = at
		if mark["off"]:
			_draw_arrow(at, mark["direction"], color, fade)
			pin_tip = at + Vector2(0, PingArt.TIP.y / 2.0).round()
		else:
			_draw_rings(at, color, fade)
			if fposmod(_time, HOP_SECONDS) < HOP_SECONDS / 2.0:
				pin_tip.y -= 2
		if mark["pin"] != null:
			draw_texture(mark["pin"], pin_tip - Vector2(PingArt.TIP), Color(1, 1, 1, fade))
		var text: String = mark["name"]
		if text.is_empty():
			continue
		var width: int = TextWrap.text_width(text, FONT, FONT_SIZE)
		var left: float = clampf(roundf(at.x - width / 2.0), 3, size.x - width - 3) if size.x > 0.0 else at.x
		# At the edge the arrow may point up: the name goes to the other side of the pin.
		var below: bool = mark["off"] and (mark["direction"] as Vector2).y < 0.0
		var baseline: Vector2 = Vector2(left, pin_tip.y + 11 if below else pin_tip.y - PingArt.TIP.y - 4)
		draw_string_outline(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 1, Color(INK, fade))
		draw_string(FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(CREAM, fade))


## Two rings that run out of the place, half a round apart; flat, as they lie on the ground.
func _draw_rings(at: Vector2, color: Color, fade: float) -> void:
	for i: int in 2:
		var part: float = fposmod(_time / RING_SECONDS + i * 0.5, 1.0)
		var radius: float = lerpf(RING_FROM, RING_TO, part)
		var alpha: float = fade * minf(2.0 * (1.0 - part), 1.0)
		for pixel: Vector2i in ring_pixels(roundi(radius)):
			draw_rect(Rect2(at + Vector2(pixel) + Vector2(0, 1), Vector2.ONE), Color(INK, alpha * 0.6))
		for pixel: Vector2i in ring_pixels(roundi(radius)):
			draw_rect(Rect2(at + Vector2(pixel), Vector2.ONE), Color(color, alpha))


## The pixels of a flat ring (two thirds as high as wide) around (0, 0).
static func ring_pixels(radius: int) -> Array[Vector2i]:
	var seen: Dictionary[Vector2i, bool] = {}
	var steps: int = maxi(radius * 8, 8)
	for i: int in steps:
		var angle: float = TAU * i / steps
		seen[Vector2i(roundi(cos(angle) * radius), roundi(sin(angle) * radius * 0.66))] = true
	return seen.keys()


func _draw_arrow(at: Vector2, direction: Vector2, color: Color, fade: float) -> void:
	var tip: Vector2 = at + direction * ARROW_REACH
	var side: Vector2 = direction.orthogonal() * 4.0
	var back: Vector2 = tip - direction * 5.0
	draw_colored_polygon(PackedVector2Array([tip + direction * 2.0, back + side * 1.5 - direction, back - side * 1.5 - direction]),
			Color(INK, fade))
	draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), Color(color, fade))
