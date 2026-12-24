class_name FishingView
extends Node2D
## Fishing of every player (SPEC 11.3): the rod in the hand, the line, the bobber on the
## water, the bite and the catch. What shows follows PlayerState (fishing, fishing_tile,
## fishing_wait_ticks, fishing_bite_ticks), so it is right after loading and after a co-op
## resync; the events (on_event()) only add the throw, the splash and the fish in the air.
##
## - Throw: the bobber flies from the rod to the water (CAST_SECONDS).
## - Waiting: it floats; now and then, and just before a bite, something nibbles.
## - Bite: it goes under with a splash, the line is tight and a "!" stands over it and over
##   the fisher, for as long as it can be pulled in.
## - Catch: the fish flies to the player, then its name shows (the own one as "+1 <name>"
##   instead of WorldFeedback's line); a golden fish sparkles.
## - Pulled in without a fish, the bobber comes back; anything else that ends it takes the
##   line away.
## One node draws everything, in whole pixels, above the world's sprites. View only.

const BOBBER: Texture2D = preload("res://assets/placeholder/fx/bobber.png")
const BITE: Texture2D = preload("res://assets/placeholder/fx/bite.png")
const BOBBER_CELL: int = 12
## The pixel of the bobber's cell that is on the water's surface, and where the line starts.
const BOBBER_ANCHOR: Vector2 = Vector2(6, 7)
const BOBBER_LINE: Vector2 = Vector2(5, 1)
const FRAME_NIBBLE: int = 2
const FRAME_BITE: int = 3
const FLOAT_SECONDS: float = 0.5
const CAST_SECONDS: float = 0.35
const CAST_ARC_PX: float = 18.0
const REEL_SECONDS: float = 0.2
const FISH_SECONDS: float = 0.5
const FISH_ARC_PX: float = 26.0
const SPLASH_FX: StringName = &"water_splash"
const GOLDEN: StringName = &"golden_fish"
const NAME_SECONDS: float = 1.3
const NAME_RISE_PX: float = 12.0
## Height of a friend's name over its baseline, with the outline and a gap.
const NAME_HEIGHT_PX: float = 10.0
## Nibbles in these last waiting ticks before a bite.
const NIBBLE_TICKS: Array[Vector2i] = [Vector2i(5, 9), Vector2i(14, 19), Vector2i(48, 52)]
const Z_INDEX: int = 2
const LINE_POINTS: int = 9
const LINE_COLOR: Color = Color("fff6e0") # CREAM
const ROD_COLOR: Color = Color("b8703a") # WOOD
const ROD_DARK: Color = Color("5a2e1a") # UMBER
## Hand and rod tip per facing, relative to the feet.
const HANDS: Dictionary[Vector2i, Vector2] = {
	Vector2i.DOWN: Vector2(5, -5), Vector2i.UP: Vector2(5, -6), Vector2i.LEFT: Vector2(-4, -5), Vector2i.RIGHT: Vector2(4, -5),
}
const TIPS: Dictionary[Vector2i, Vector2] = {
	Vector2i.DOWN: Vector2(12, -13), Vector2i.UP: Vector2(11, -19), Vector2i.LEFT: Vector2(-15, -16), Vector2i.RIGHT: Vector2(15, -16),
}


## The line of one player.
class Line:
	var player_id: int = 0
	var water: Vector2 = Vector2.ZERO
	## Seconds since it was thrown; CAST_SECONDS and more = it floats.
	var age: float = CAST_SECONDS
	## Seconds left of pulling it in; < 0 = it is out.
	var reel_left: float = -1.0
	var waiting: int = 0
	var biting: bool = false
	var bite_age: float = 0.0


## A caught thing on its way to its player.
class Catch:
	var player_id: int = 0
	var item: StringName = &""
	var count: int = 1
	var icon: Texture2D = null
	var from: Vector2 = Vector2.ZERO
	var age: float = 0.0
	var sparkle_in: float = 0.0


var player_view: PlayerView = null
var others: RemotePlayersView = null
var numbers: DamageNumbers = null
var feedback: WorldFeedback = null
var player_id: int = GameServer.local_player_id

var _lines: Dictionary[int, Line] = {}
var _catches: Array[Catch] = []
## Players whose line was thrown in this frame / ended with "pulled_in".
var _thrown: Dictionary[int, bool] = {}
var _pulled: Dictionary[int, bool] = {}
var _curve: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	name = "Fishing"
	z_index = Z_INDEX
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_curve.resize(LINE_POINTS)


func _ready() -> void:
	GameServer.event.connect(on_event)


func _exit_tree() -> void:
	if GameServer.event.is_connected(on_event):
		GameServer.event.disconnect(on_event)


func on_event(e: GameEvent) -> void:
	match e.type:
		&"fishing_started":
			_thrown[e.player_id] = true
			_pulled.erase(e.player_id)
		&"fishing_ended":
			if str(e.data.get("reason", "")) == "pulled_in":
				_pulled[e.player_id] = true
		&"fish_bite", &"fish_escaped":
			_splash(e)
		&"fish_caught":
			_splash(e)
			_catch(e)


## One frame for `state`, after the players' views moved.
func update(state: GameState, delta: float) -> void:
	for id: int in state.players:
		_update_player(id, state.players[id], delta)
	for id: int in _lines.keys():
		if not state.players.has(id):
			_lines.erase(id)
	_thrown.clear()
	_pulled.clear()
	for i: int in range(_catches.size() - 1, -1, -1):
		_advance_catch(_catches[i], delta)
		if _catches[i].age >= FISH_SECONDS:
			_land(_catches[i])
			_catches.remove_at(i)
	var shown: bool = not _lines.is_empty() or not _catches.is_empty()
	if shown or visible:
		queue_redraw()
	visible = shown


## The line of player `id`, or null.
func line_of(id: int) -> Line:
	return _lines.get(id, null)


func catch_count() -> int:
	return _catches.size()


func _update_player(id: int, player: PlayerState, delta: float) -> void:
	var line: Line = _lines.get(id, null)
	if player.fishing and _view_of(id) != null:
		var water: Vector2 = Vector2(player.fishing_tile * WorldMap.TILE_SIZE) + Vector2(8, 8)
		if line == null or line.reel_left >= 0.0 or line.water != water:
			line = Line.new()
			line.player_id = id
			line.water = water
			_lines[id] = line
			if _thrown.has(id):
				line.age = 0.0
		var landed: bool = line.age >= CAST_SECONDS
		line.age += delta
		if not landed and line.age >= CAST_SECONDS:
			FxStrip.spawn(self, SPLASH_FX, water)
		line.waiting = player.fishing_wait_ticks
		var biting: bool = player.fishing_bite_ticks > 0
		line.bite_age = line.bite_age + delta if biting and line.biting else 0.0
		line.biting = biting
	elif line != null:
		if line.reel_left < 0.0:
			if not _pulled.has(id):
				_lines.erase(id)
				return
			line.reel_left = REEL_SECONDS
			line.biting = false
			return
		line.reel_left -= delta
		if line.reel_left <= 0.0:
			_lines.erase(id)


## Frame of the bobber (fx/bobber.png) `age` s after the throw with `waiting` ticks to go.
static func bobber_frame(age: float, waiting: int, biting: bool) -> int:
	if biting:
		return FRAME_BITE
	for span: Vector2i in NIBBLE_TICKS:
		if waiting >= span.x and waiting <= span.y:
			return FRAME_NIBBLE
	return int(age / FLOAT_SECONDS) % 2


## Point `u` (0..1) of a throw from `from` to `to` that rises `arc` px above the straight way.
static func arc_point(from: Vector2, to: Vector2, u: float, arc: float) -> Vector2:
	return (from.lerp(to, u) - Vector2(0, arc * 4.0 * u * (1.0 - u))).round()


## Rod tip of a player at `feet` who faces `facing`.
static func rod_tip(feet: Vector2, facing: Vector2i) -> Vector2:
	return feet + TIPS.get(facing, TIPS[Vector2i.DOWN])


## Where something stands clear over the head of `view` (world px): above the hair, for a
## friend above the name.
static func over_head(view: PlayerView) -> Vector2:
	var up: float = -float(view.head_height()) - 2.0
	var friend: RemotePlayerView = view as RemotePlayerView
	if friend != null and friend.label != null and friend.label.visible:
		up = minf(up, friend.label.position.y - NAME_HEIGHT_PX)
	return view.position + Vector2(0, up)


func _view_of(id: int) -> PlayerView:
	if id == player_id:
		return player_view
	return others.view_of(id) if others != null else null


func _splash(e: GameEvent) -> void:
	if e.data.get("tile") is Vector2i:
		var tile: Vector2i = e.data["tile"]
		FxStrip.spawn(self, SPLASH_FX, Vector2(tile * WorldMap.TILE_SIZE) + Vector2(8, 8))


func _catch(e: GameEvent) -> void:
	var tile: Vector2i = e.data.get("tile", Vector2i.ZERO)
	var caught: Catch = Catch.new()
	caught.player_id = e.player_id
	caught.item = SerialUtil.to_string_name(e.data.get("item"))
	caught.count = SerialUtil.to_int(e.data.get("count"), 1)
	caught.icon = AnimalBubble.icon_of(caught.item)
	caught.from = Vector2(tile * WorldMap.TILE_SIZE) + Vector2(8, 6)
	_catches.append(caught)
	visible = true
	if e.player_id == player_id and feedback != null:
		feedback.quiet_gather()


func _advance_catch(caught: Catch, delta: float) -> void:
	caught.age += delta
	if caught.item != GOLDEN or feedback == null:
		return
	caught.sparkle_in -= delta
	if caught.sparkle_in <= 0.0:
		caught.sparkle_in = 0.05
		feedback.sparkles(FeedbackRules.CHIP_SPARK, _catch_point(caught), 2)


func _catch_point(caught: Catch) -> Vector2:
	var view: PlayerView = _view_of(caught.player_id)
	var to: Vector2 = view.position - Vector2(0, 9) if view != null else caught.from
	return arc_point(caught.from, to, clampf(caught.age / FISH_SECONDS, 0.0, 1.0), FISH_ARC_PX)


## It is in the player's hands: its name.
func _land(caught: Catch) -> void:
	var view: PlayerView = _view_of(caught.player_id)
	if view == null or numbers == null:
		return
	var def: ItemDef = ContentDB.item(caught.item)
	var text: String = def.display_name if def != null else String(caught.item)
	var golden: bool = caught.item == GOLDEN
	if caught.player_id == player_id:
		text = "+%d %s" % [caught.count, text]
	if golden:
		text += "!"
		FxStrip.spawn(self, &"pickup_sparkle", view.position - Vector2(0, view.head_height() + 4))
		if feedback != null:
			feedback.sparkles(FeedbackRules.CHIP_EMBER, view.position - Vector2(0, 10), 10)
	numbers.add_text(text, DamageNumbers.HIGHLIGHT if golden else DamageNumbers.WHITE,
			over_head(view), NAME_SECONDS, NAME_RISE_PX)


func _draw() -> void:
	for id: int in _lines:
		_draw_line(_lines[id])
	for caught: Catch in _catches:
		if caught.icon != null:
			draw_texture(caught.icon, _catch_point(caught) - Vector2(8, 8))


func _draw_line(line: Line) -> void:
	var view: PlayerView = _view_of(line.player_id)
	if view == null:
		return
	var facing: Vector2i = view.visual.get_facing()
	var tip: Vector2 = rod_tip(view.position, facing)
	var hand: Vector2 = view.position + HANDS.get(facing, HANDS[Vector2i.DOWN])
	if line.biting:
		tip.y += 2.0 + float(int(line.bite_age / 0.08) % 2)
	_draw_rod(hand, tip)
	var at: Vector2 = line.water
	var frame: int = bobber_frame(line.age, line.waiting, line.biting)
	if line.reel_left >= 0.0:
		at = arc_point(tip, line.water, clampf(line.reel_left / REEL_SECONDS, 0.0, 1.0), CAST_ARC_PX * 0.5)
		frame = 0
	elif line.age < CAST_SECONDS:
		at = arc_point(tip, line.water, line.age / CAST_SECONDS, CAST_ARC_PX)
		frame = 0
	var corner: Vector2 = at - BOBBER_ANCHOR
	var end: Vector2 = corner + BOBBER_LINE
	# A tight line while something pulls, else it hangs a little.
	var sag: float = 0.0 if line.biting else clampf(tip.distance_to(end) * 0.12, 0.0, 8.0)
	for i: int in LINE_POINTS:
		var u: float = float(i) / float(LINE_POINTS - 1)
		_curve[i] = (tip.lerp(end, u) + Vector2(0, sag * 4.0 * u * (1.0 - u))).round() + Vector2(0.5, 0.5)
	draw_polyline(_curve, LINE_COLOR, 1.0)
	draw_texture_rect_region(BOBBER, Rect2(corner, Vector2(BOBBER_CELL, BOBBER_CELL)),
			Rect2(frame * BOBBER_CELL, 0, BOBBER_CELL, BOBBER_CELL))
	if line.biting:
		var up: int = EnemyMarker.pop_offset(line.bite_age)
		_draw_bite(at + Vector2(0, -9 + up), line.bite_age)
		_draw_bite(over_head(view) + Vector2(0, up - 1), line.bite_age)


## The rod: 2 px thick at the hand, 1 px at the tip.
func _draw_rod(hand: Vector2, tip: Vector2) -> void:
	var half: Vector2 = Vector2(0.5, 0.5)
	draw_line(hand + half + Vector2(0, 1), hand.lerp(tip, 0.6).round() + half + Vector2(0, 1), ROD_DARK, 1.0)
	draw_line(hand + half, tip + half, ROD_COLOR, 1.0)


## "!" with its bottom centre at `at`.
func _draw_bite(at: Vector2, age: float) -> void:
	var frames: int = 2
	var size: Vector2 = Vector2(floorf(float(BITE.get_width()) / float(frames)), BITE.get_height())
	var frame: int = int(age / 0.14) % frames if AccessOptions.allows_flashing() else 0
	draw_texture_rect_region(BITE, Rect2((at - Vector2(size.x * 0.5, size.y)).round(), size),
			Rect2(Vector2(frame * size.x, 0), size))
