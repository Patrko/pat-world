class_name MapView
extends Control
## The map of the map screen (SPEC 9.3): a window onto the island at one of ZOOMS pixels per
## tile. Bottom to top: the ground (map_ground.gdshader), woods and hills (MapGlyphs), what
## players built, the markers (MapModel.markers()). Everything moves in whole pixels.
##
## It keeps the player in the middle until somebody drags the map; follow_player() goes back.
## The mouse wheel zooms, at the pointer when the map was dragged. Markers of things that move
## are always at their true place; those that stand still make room for each other
## (MapModel.layout()) and then point to their place with a line. Purely visual: MapPanel feeds
## it (show_world(), set_markers()).

signal view_changed

const GROUND_SHADER: Shader = preload("res://src/game/panels/map_ground.gdshader")
const ZOOMS: Array[int] = [1, 2, 4]
const FLOOR_COLOR: Color = Color("8a4a26")
const PIECE_COLOR: Color = Color("fff2be")
const ROOF_COLOR: Color = Color("c4543c")
const BUILT_EDGE: Color = Color("1a1230")
const LINE_COLOR: Color = Color("fff6e0")


class Layer:
	extends Control
	var paint: Callable = Callable()

	func _init(p_name: String, p_paint: Callable) -> void:
		name = p_name
		paint = p_paint
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		paint.call(self)


## One of ZOOMS.
var zoom: int = 2
## The player stays in the middle.
var following: bool = true

var _world: WorldState = null
var _map: WorldMap = null
var _ground: ColorRect = null
var _look: ShaderMaterial = null
## Moves with the map; in map pixels.
var _land: Layer = null
var _marks: Layer = null
var _glyphs: Array[Vector3i] = []
var _built: Vector3i = Vector3i.ZERO
var _markers: Array[Dictionary] = []
var _pixels: Array[Vector2i] = []
## The tile place in the middle.
var _centre: Vector2 = Vector2.ZERO
var _corner: Vector2i = Vector2i.ZERO
var _dragging: bool = false


func _init() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	_look = ShaderMaterial.new()
	_look.shader = GROUND_SHADER
	_look.set_shader_parameter(&"colors", ImageTexture.create_from_image(MapModel.color_image()))
	_ground = ColorRect.new()
	_ground.name = "Ground"
	_ground.material = _look
	_ground.mouse_filter = MOUSE_FILTER_IGNORE
	_ground.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_ground)
	_land = Layer.new("Land", _draw_land)
	add_child(_land)
	_marks = Layer.new("Marks", _draw_marks)
	add_child(_marks)
	resized.connect(_place)


## Shows `world`: its ground (made once per map) and its woods as they are now. Null: forgets it.
func show_world(world: WorldState) -> void:
	_world = world
	if world == null:
		return
	if world.map != _map:
		_map = world.map
		_look.set_shader_parameter(&"ground", ImageTexture.create_from_image(MapModel.ground_image(_map)))
	_grow()
	_place()


## Shows what was built since.
func refresh_built() -> void:
	if _world != null and _built != _count_built():
		_built = _count_built()
		_land.queue_redraw()


## Shows `marker_list` (MapModel.markers()) from the next frame on.
func set_markers(marker_list: Array[Dictionary]) -> void:
	if marker_list == _markers:
		return
	_markers = marker_list.duplicate(true)
	_lay_out()
	_place()


## Draws the markers again: their pictures changed.
func redraw_markers() -> void:
	_marks.queue_redraw()


## The markers drawn.
func markers() -> Array[Dictionary]:
	return _markers


## Top-left pixel (in this control) of the drawn marker `index`.
func marker_pixel(index: int) -> Vector2i:
	return _pixels[index] - _corner if index >= 0 and index < _pixels.size() else Vector2i.ZERO


## The place on the map (in tiles) under `point` of this control.
func tile_at(point: Vector2) -> Vector2:
	return (point + Vector2(_corner)) / zoom


func follow_player() -> void:
	following = true
	_dragging = false
	_place()


## One of ZOOMS further in (`steps` > 0) or out; `point` of this control keeps its place when the
## map does not follow the player.
func zoom_by(steps: int, point: Vector2) -> void:
	var next: int = ZOOMS[clampi(ZOOMS.find(zoom) + steps, 0, ZOOMS.size() - 1)]
	if next == zoom:
		return
	var held: Vector2 = tile_at(point)
	zoom = next
	if not following:
		_centre = held + (size / 2.0 - point) / zoom
	_grow()
	_lay_out()
	_place()


## Moves the map by `offset` pixels, as if it was pulled with the mouse.
func drag_by(offset: Vector2) -> void:
	following = false
	_centre -= offset / zoom
	_place()


## The picture of a marker or a legend row: a marked place has its player's colour.
static func icon_of(marker: Dictionary) -> Texture2D:
	return PingArt.pin(marker["color"]) if marker.has("color") else UiAssets.map_marker(marker["key"])


func _gui_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null:
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = button.pressed
			MOUSE_BUTTON_RIGHT:
				if button.pressed:
					follow_player()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					zoom_by(1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1, button.position)
		accept_event()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _dragging:
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			drag_by(motion.relative)
		else:
			_dragging = false
		accept_event()


## Puts everything where the middle, the zoom and the size want it. The map never leaves the
## window; a direction in which it is smaller has it in the middle.
func _place() -> void:
	if _map == null:
		return
	if following and not _markers.is_empty() and _markers[-1]["kind"] == MapModel.KIND_PLAYER:
		_centre = MapModel.place_of(_markers[-1])
	var window: Vector2i = Vector2i(size)
	var whole: Vector2i = Vector2i(_map.width, _map.height) * zoom
	var corner: Vector2i = Vector2i((_centre * zoom).floor()) - window / 2
	for axis: int in 2:
		var room: int = whole[axis] - window[axis]
		corner[axis] = clampi(corner[axis], 0, room) if room > 0 else floori(room / 2.0)
	_centre = _centre.clamp(Vector2(corner + window / 2) / zoom, Vector2(corner + window / 2 + Vector2i.ONE) / zoom)
	_corner = corner
	_look.set_shader_parameter(&"view_size", Vector2(window))
	_look.set_shader_parameter(&"corner", Vector2(corner))
	_look.set_shader_parameter(&"zoom", float(zoom))
	# As big as the map: a layer without a size is not drawn once its corner is outside.
	for layer: Layer in [_land, _marks]:
		layer.position = Vector2(-corner)
		layer.size = Vector2(whole)
	view_changed.emit()


func _grow() -> void:
	if _world == null:
		return
	_glyphs = MapGlyphs.of(_world, zoom)
	_built = _count_built()
	_land.queue_redraw()


func _lay_out() -> void:
	if _map != null:
		_pixels = MapModel.layout(_markers, UiAssets.MARKERS_CELL, zoom, Vector2i(_map.width, _map.height) * zoom)
		_marks.queue_redraw()


func _count_built() -> Vector3i:
	return Vector3i(_world.structures.size(), _world.floors.size(), _world.roofs.size())


func _draw_land(on: Control) -> void:
	for glyph: Vector3i in _glyphs:
		on.draw_texture_rect_region(MapGlyphs.SHEET, Rect2(Vector2(glyph.x, glyph.y + 1) - Vector2(MapGlyphs.FOOT), MapGlyphs.CELL),
				Rect2(Vector2(glyph.z * MapGlyphs.CELL.x, 0), MapGlyphs.CELL))
	if _world == null:
		return
	# A dark edge under all of it, then every tile in the colour of what lies on top.
	var tiles: Dictionary[Vector2i, Color] = {}
	for tile: Vector2i in _world.floors:
		tiles[tile] = FLOOR_COLOR
	for tile: Vector2i in _world.structures:
		tiles[tile] = PIECE_COLOR
	for tile: Vector2i in _world.roofs:
		tiles[tile] = ROOF_COLOR
	for tile: Vector2i in tiles:
		on.draw_rect(Rect2(Vector2(tile * zoom) - Vector2.ONE, Vector2(zoom + 2, zoom + 2)), BUILT_EDGE)
	for tile: Vector2i in tiles:
		on.draw_rect(Rect2(Vector2(tile * zoom), Vector2(zoom, zoom)), tiles[tile])


func _draw_marks(on: Control) -> void:
	var half: Vector2i = Vector2i.ONE * floori(UiAssets.MARKERS_CELL / 2.0)
	for i: int in _markers.size():
		var place: Vector2i = Vector2i((MapModel.place_of(_markers[i]) * zoom).floor())
		var middle: Vector2i = _pixels[i] + half
		if not _markers[i].has("at") and (middle - place).length() > UiAssets.MARKERS_CELL / 2.0:
			on.draw_line(Vector2(middle) + Vector2(0.5, 0.5), Vector2(place) + Vector2(0.5, 0.5), BUILT_EDGE, 3.0)
			on.draw_rect(Rect2(Vector2(place) - Vector2(2, 2), Vector2(5, 5)), BUILT_EDGE)
			on.draw_line(Vector2(middle) + Vector2(0.5, 0.5), Vector2(place) + Vector2(0.5, 0.5), LINE_COLOR, 1.0)
			on.draw_rect(Rect2(Vector2(place) - Vector2.ONE, Vector2(3, 3)), LINE_COLOR)
	for i: int in _markers.size():
		var icon: Texture2D = icon_of(_markers[i])
		if icon != null:
			on.draw_texture(icon, Vector2(_pixels[i]))
