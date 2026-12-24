class_name BuffBar
extends Control
## The effects on the local player (SPEC 11.3, 11.7), in a row under the HUD's bars: an icon
## each, in a ring that shrinks clockwise as the time runs out, green for good ones and red
## for bad ones. The last ENDING_SECONDS the icon softly fades in and out (not with "reduce
## flashing"). Pointing at one tells its name, the time left and what it does. An effect that
## comes for the first time in this world tells it by itself, for ANNOUNCE_SECONDS, also when
## it is over sooner; never again after that (start(), HintStore), and not at all without
## tutorial hints.
##
## View only: show_effects() every frame with a list of {id, icon: Texture2D, name, text,
## fraction 0..1, seconds (-1 = no end), good} (EffectList). It takes no clicks: the mouse
## is asked where it is.

const CELL: int = 16
const GAP: int = 2
const PER_ROW: int = 6
const ICON: int = 12
const ENDING_SECONDS: int = 10
const PULSE_SECONDS: float = 1.0
const PULSE_ALPHA: float = 0.4
const ANNOUNCE_SECONDS: float = 4.0
const TIP_WIDTH: int = 130
## SPEC 9.3: panel fill and edge, and the bars' green and red.
const EDGE: Color = Color("0e0a1c")
const FILL: Color = Color("241a38")
const EMPTY_RING: Color = Color("4a3a6a")
const GOOD: Color = Color("6fe04a")
const BAD: Color = Color("ff5a5a")

var tip: PanelContainer = null
var tip_title: Label = null
var tip_text: Label = null

var _effects: Array[Dictionary] = []
var _time: float = 0.0
## Index of the effect the mouse is on, or -1.
var _hovered: int = -1
## The effects that still tell about themselves, the first one now, as they were last.
var _news: Array[Dictionary] = []
var _news_left: float = 0.0
## The effects this player knows in world `_world` (a HintStore key; "" = nothing is stored).
var _known: Dictionary[StringName, bool] = {}
var _world: String = ""
var _started: bool = false
var _drawn: Array = []

static var _ring: Array[Vector2i] = []


func _init() -> void:
	name = "BuffBar"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	tip = PanelContainer.new()
	tip.name = "Tip"
	tip.theme_type_variation = &"SmallPanel"
	tip.mouse_filter = MOUSE_FILTER_IGNORE
	tip.visible = false
	add_child(tip)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override(&"separation", 0)
	tip.add_child(rows)
	tip_title = GamePanel._label("", &"LabelHighlight")
	rows.add_child(tip_title)
	tip_text = GamePanel._label("", &"")
	rows.add_child(tip_text)


## Starts in world `world` (HintStore.world_key()) with the effects seen there.
func start(world: String) -> void:
	_world = world
	_known = HintStore.load_effects(world)


func show_effects(effects: Array[Dictionary]) -> void:
	for effect: Dictionary in effects:
		var id: StringName = effect["id"]
		if _known.has(id):
			continue
		_known[id] = true
		HintStore.save_effects(_world, _known)
		# The hint about the heat says the same.
		if id != EffectList.HOT and _started and GameSettings.settings.tutorial_hints:
			_news.append(effect)
			if _news.size() == 1:
				_news_left = ANNOUNCE_SECONDS
	_started = true
	_effects = effects
	for i: int in _news.size():
		var at: int = _index_of(_news[i]["id"])
		if at >= 0:
			_news[i] = _effects[at]
	visible = not effects.is_empty() or not _news.is_empty()
	custom_minimum_size = Vector2(bar_size(effects.size()))
	size = custom_minimum_size
	_update_tip()
	_redraw_if_changed()


## Whole bar for `count` effects.
static func bar_size(count: int) -> Vector2i:
	var columns: int = mini(count, PER_ROW)
	var rows: int = ceili(count / float(PER_ROW))
	return Vector2i(maxi(columns * (CELL + GAP) - GAP, 0), maxi(rows * (CELL + GAP) - GAP, 0))


static func cell_rect(index: int) -> Rect2i:
	@warning_ignore("integer_division")
	return Rect2i(Vector2i(index % PER_ROW, index / PER_ROW) * (CELL + GAP), Vector2i(CELL, CELL))


## Ring pixels of a cell that are lit for `fraction` of the time: the first is always lit
## while time is left.
static func ring_pixels(fraction: float) -> int:
	if fraction <= 0.0:
		return 0
	return clampi(ceili(fraction * ring().size()), 1, ring().size())


## The pixels of the ring, clockwise from the top middle; the corners are cut. What is left
## of the time ends at the top, so the ring empties clockwise too.
static func ring() -> Array[Vector2i]:
	if _ring.is_empty():
		var last: int = CELL - 1
		for x: int in range(CELL / 2, last):
			_ring.append(Vector2i(x, 0))
		for y: int in range(1, last):
			_ring.append(Vector2i(last, y))
		for x: int in range(last - 1, 0, -1):
			_ring.append(Vector2i(x, last))
		for y: int in range(last - 1, 0, -1):
			_ring.append(Vector2i(0, y))
		for x: int in range(1, CELL / 2):
			_ring.append(Vector2i(x, 0))
	return _ring


## Opacity of an icon with `seconds` left at `time`.
static func icon_alpha(seconds: int, time: float) -> float:
	if seconds < 0 or seconds > ENDING_SECONDS or not AccessOptions.allows_flashing():
		return 1.0
	var wave: float = 0.5 + 0.5 * cos(TAU * time / PULSE_SECONDS)
	return snappedf(lerpf(PULSE_ALPHA, 1.0, wave), 0.1)


## "3:05", "12 s", or "" without an end.
static func time_text(seconds: int) -> String:
	if seconds < 0:
		return ""
	@warning_ignore("integer_division")
	return "%d s" % seconds if seconds < 60 else "%d:%02d" % [seconds / 60, seconds % 60]


## Index of the effect at `at` (in this control), or -1.
func effect_at(at: Vector2) -> int:
	for i: int in _effects.size():
		if cell_rect(i).has_point(Vector2i(at.floor())):
			return i
	return -1


## Shows the tip of effect `index` (-1 = none), as the mouse does.
func hover(index: int) -> void:
	_hovered = index
	_update_tip()


func _process(delta: float) -> void:
	_time += delta
	if not _news.is_empty():
		_news_left -= delta
		if _news_left <= 0.0:
			_news.pop_front()
			_news_left = ANNOUNCE_SECONDS
	if not visible or not is_inside_tree():
		return
	var at: int = effect_at(get_local_mouse_position()) if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else -1
	if at != _hovered:
		hover(at)
	_redraw_if_changed()


func _update_tip() -> void:
	var effect: Dictionary = {}
	var seconds: int = -1
	if _hovered >= 0 and _hovered < _effects.size():
		effect = _effects[_hovered]
		seconds = effect["seconds"]
	elif not _news.is_empty():
		effect = _news[0]
		seconds = effect["seconds"] if _index_of(effect["id"]) >= 0 else -1
	tip.visible = not effect.is_empty()
	if effect.is_empty():
		return
	tip_title.text = ("%s  %s" % [effect["name"], time_text(seconds)]).strip_edges()
	tip_text.text = TextWrap.wrap(str(effect["text"]), TextWrap.theme_font(), TextWrap.theme_font_size(), TIP_WIDTH)
	tip.reset_size()
	tip.position = Vector2(0, maxf(size.y, CELL) + GAP)


func _index_of(id: StringName) -> int:
	for i: int in _effects.size():
		if _effects[i]["id"] == id:
			return i
	return -1


func _redraw_if_changed() -> void:
	var now: Array = []
	for effect: Dictionary in _effects:
		now.append([effect["id"], ring_pixels(effect["fraction"]), icon_alpha(effect["seconds"], _time)])
	if now != _drawn:
		_drawn = now
		queue_redraw()


func _draw() -> void:
	for i: int in _effects.size():
		var effect: Dictionary = _effects[i]
		var at: Vector2 = Vector2(cell_rect(i).position)
		draw_rect(Rect2(at + Vector2(1, 0), Vector2(CELL - 2, CELL)), EDGE)
		draw_rect(Rect2(at + Vector2(0, 1), Vector2(CELL, CELL - 2)), EDGE)
		draw_rect(Rect2(at + Vector2(1, 1), Vector2(CELL - 2, CELL - 2)), FILL)
		var lit: int = ring_pixels(effect["fraction"])
		var color: Color = GOOD if effect["good"] else BAD
		var pixels: Array[Vector2i] = ring()
		for p: int in pixels.size():
			draw_rect(Rect2(at + Vector2(pixels[p]), Vector2.ONE), color if p >= pixels.size() - lit else EMPTY_RING)
		var icon: Texture2D = effect["icon"]
		if icon != null:
			var inset: Vector2 = ((Vector2(CELL, CELL) - icon.get_size()) / 2.0).floor()
			draw_texture(icon, at + inset, Color(1, 1, 1, icon_alpha(effect["seconds"], _time)))
