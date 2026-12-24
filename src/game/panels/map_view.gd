class_name MapView
extends Control
## The world map image with its markers (task 19a): draws the terrain texture at 1 px
## per tile at its top-left, then every marker (MapModel.markers(), in order) centred
## on its tile, in whole pixels, kept inside the map; markers that would overlap are
## moved aside (MapModel.layout(), task 21). Purely visual: the map panel feeds it
## (set_terrain(), set_markers()).

var terrain: Texture2D = null
var _markers: Array[Dictionary] = []
var _pixels: Array[Vector2i] = []


## Shows `texture` (MapModel.terrain_image() of the map) and sizes the control to it.
func set_terrain(texture: Texture2D) -> void:
	terrain = texture
	custom_minimum_size = Vector2(texture.get_size()) if texture != null else Vector2.ZERO
	_pixels = MapModel.layout(_markers, UiAssets.MARKERS_CELL, _map_size())
	queue_redraw()


## Draws `marker_list` (MapModel.markers()) from the next frame on.
func set_markers(marker_list: Array[Dictionary]) -> void:
	if marker_list == _markers:
		return
	_markers = marker_list.duplicate(true)
	_pixels = MapModel.layout(_markers, UiAssets.MARKERS_CELL, _map_size())
	queue_redraw()


## The markers drawn.
func markers() -> Array[Dictionary]:
	return _markers


## Top-left pixel (in this control) where the drawn marker `index` sits.
func marker_pixel(index: int) -> Vector2i:
	return _pixels[index] if index >= 0 and index < _pixels.size() else Vector2i.ZERO


## The picture of a marker or a legend row: a marked place has its player's colour.
static func icon_of(marker: Dictionary) -> Texture2D:
	return PingArt.pin(marker["color"]) if marker.has("color") else UiAssets.map_marker(marker["key"])


func _map_size() -> Vector2i:
	return Vector2i(terrain.get_size()) if terrain != null else Vector2i(size)


func _draw() -> void:
	if terrain == null:
		return
	draw_texture(terrain, Vector2.ZERO)
	for i: int in _markers.size():
		var icon: Texture2D = icon_of(_markers[i])
		if icon != null:
			draw_texture(icon, Vector2(marker_pixel(i)))
