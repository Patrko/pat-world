class_name DangerAreas
extends Node2D
## Draws the areas of DangerRules on the ground, under everything that stands: the place is
## darkened (so red also reads on glowing lava), a red pattern grows from the middle to the
## rim until the strike, and the rim pulses from red to cream, faster towards the end. At the
## strike the whole area lights up for a moment; one that was called off (the dragon died)
## just fades. Neither the night nor a light changes it. With "reduce flashing" the rim does
## not pulse and the strike is a faint light.
##
## One node for any number of areas. update() every frame. View only.

const FILL_ID: StringName = &"warning_fill"
const RED: Color = Color("ff4d4d")
const DEEP_RED: Color = Color("a8281c")
const CREAM: Color = Color("fff6e0")
const INK: Color = Color("1a1230")
const DARK_ALPHA: float = 0.42
const BASE_ALPHA: float = 0.32
const STRIKE_SECONDS: float = 0.18
const CANCEL_SECONDS: float = 0.12
const PULSE_HZ_START: float = 2.0
const PULSE_HZ_END: float = 6.0
const PULSE_STEPS: float = 3.0
## The pattern starts to grow at this size: a smaller one is no proper shape in whole pixels.
const MIN_REACH: float = 8.0
## An area that is gone with no more than this left was a strike.
const STRIKE_WITHIN: float = 0.12


class Shown:
	extends RefCounted
	var area: DangerRules.Area = null
	var points: PackedVector2Array = PackedVector2Array()
	var rim: PackedVector2Array = PackedVector2Array()
	var ink: PackedVector2Array = PackedVector2Array()
	var age: float = 0.0
	## Seconds of the light or fade after the end; < 0 while it is announced.
	var after: float = -1.0
	var is_strike: bool = false


static var _fills: Array[Texture2D] = []

var _shown: Dictionary[Vector3i, Shown] = {}
var _was_drawn: bool = false
var _time: float = 0.0


func _init() -> void:
	name = "DangerAreas"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var light: CanvasItemMaterial = CanvasItemMaterial.new()
	light.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = light


## One frame with all `areas` that are announced now.
func update(areas: Array[DangerRules.Area], delta: float) -> void:
	_time += delta
	if areas.is_empty() and _shown.is_empty():
		if _was_drawn:
			_was_drawn = false
			queue_redraw()
		return
	var seen: Dictionary[Vector3i, bool] = {}
	for area: DangerRules.Area in areas:
		seen[area.key] = true
		var shown: Shown = _shown.get(area.key, null)
		if shown == null or shown.after >= 0.0:
			shown = _make(area)
			_shown[area.key] = shown
		elif shown.area.direction != area.direction or shown.area.radius != area.radius or shown.area.arc_degrees != area.arc_degrees:
			# The same attack again without a pause, or it aims anew: never an old outline.
			var age: float = shown.age
			shown = _make(area)
			shown.age = age
			_shown[area.key] = shown
		shown.area = area
		shown.age += delta
	for key: Vector3i in _shown.keys():
		var shown: Shown = _shown[key]
		if seen.has(key):
			continue
		if shown.after < 0.0:
			shown.after = 0.0
			shown.is_strike = shown.area.seconds_left <= STRIKE_WITHIN
		else:
			shown.after += delta
		if shown.after >= (STRIKE_SECONDS if shown.is_strike else CANCEL_SECONDS):
			_shown.erase(key)
	_was_drawn = true
	queue_redraw()


## The state is another object: what is announced in it comes back with the next update().
func clear() -> void:
	_shown.clear()
	queue_redraw()


## Areas announced now (those that light up after the strike not counted).
func count() -> int:
	var out: int = 0
	for key: Vector3i in _shown:
		if _shown[key].after < 0.0:
			out += 1
	return out


## The drawn shape of area `key` in world pixels (tests); empty when it is not shown.
func shape_of(key: Vector3i) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if _shown.has(key):
		for point: Vector2 in _shown[key].points:
			out.append(point + _shown[key].area.center.round())
	return out


func _make(area: DangerRules.Area) -> Shown:
	var out: Shown = Shown.new()
	out.area = area
	out.points = DangerRules.outline(area.radius, area.direction, area.arc_degrees)
	out.rim = out.points.duplicate()
	out.rim.append(out.rim[0])
	if area.is_circle():
		out.ink = DangerRules.outline(area.radius + 1.0, area.direction, area.arc_degrees)
	else:
		# One pixel further out on all sides.
		var back: Vector2 = area.direction.normalized() * 1.5
		out.ink = DangerRules.outline(area.radius + 2.5, area.direction, area.arc_degrees)
		for i: int in out.ink.size():
			out.ink[i] = (out.ink[i] - back).round()
	out.ink.append(out.ink[0])
	return out


func _draw() -> void:
	var start: int = Time.get_ticks_usec()
	if _fills.is_empty():
		_make_fills()
	# First what lies lowest of all of them, so areas that overlap keep their rims.
	for key: Vector3i in _shown:
		_draw_ground(_shown[key])
	for key: Vector3i in _shown:
		_draw_rim(_shown[key])
	draw_set_transform(Vector2.ZERO)
	FxCanvas.draw_usec += Time.get_ticks_usec() - start


func _draw_ground(shown: Shown) -> void:
	draw_set_transform(shown.area.center.round())
	if shown.after >= 0.0:
		var left: float = 1.0 - shown.after / (STRIKE_SECONDS if shown.is_strike else CANCEL_SECONDS)
		left = ceilf(left * 3.0) / 3.0
		var strength: float = (0.75 if AccessOptions.allows_flashing() else 0.3) if shown.is_strike else BASE_ALPHA
		draw_colored_polygon(shown.points, Color(CREAM if shown.is_strike and left > 0.7 else RED, strength * left))
		return
	draw_colored_polygon(shown.points, Color(INK, DARK_ALPHA))
	draw_colored_polygon(shown.points, Color(DEEP_RED, BASE_ALPHA))
	var reach: float = roundf(shown.area.radius * shown.area.progress)
	if reach < MIN_REACH:
		return
	var grown: PackedVector2Array = DangerRules.outline(reach, shown.area.direction, shown.area.arc_degrees)
	var uvs: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in grown:
		uvs.append((point + shown.area.center.round()) / 16.0)
	draw_colored_polygon(grown, Color(RED, 0.3))
	draw_colored_polygon(grown, Color.WHITE, uvs, _fills[int(_time * 10.0) % _fills.size()])
	if reach < shown.area.radius - 1.0:
		if shown.area.is_circle():
			grown.append(grown[0])
			draw_polyline(grown, RED, 1.0, false)
		else:
			draw_polyline(grown.slice(1), RED, 1.0, false)


func _draw_rim(shown: Shown) -> void:
	draw_set_transform(shown.area.center.round())
	if shown.after >= 0.0:
		if shown.is_strike:
			draw_polyline(shown.rim, CREAM, 1.0, false)
		return
	draw_polyline(shown.ink, Color(INK, 0.85), 1.0, false)
	var color: Color = RED.lerp(CREAM, 0.35)
	if AccessOptions.allows_flashing():
		var hz: float = lerpf(PULSE_HZ_START, PULSE_HZ_END, shown.area.progress)
		var wave: float = 0.5 - 0.5 * cos(shown.age * hz * TAU)
		color = RED.lerp(CREAM, roundf(wave * PULSE_STEPS) / PULSE_STEPS)
	draw_polyline(shown.rim, color, 2.0, false)


static func _make_fills() -> void:
	var sheet: FxSheet = FxSheet.of(FILL_ID)
	var strip: Image = sheet.texture.get_image()
	if strip.is_compressed():
		strip.decompress()
	for i: int in sheet.frames:
		_fills.append(ImageTexture.create_from_image(strip.get_region(Rect2i(sheet.region(i)))))
