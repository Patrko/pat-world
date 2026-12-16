class_name MapView
extends Control
## The world map image with its markers (task 19a): draws the terrain texture at 1 px
## per tile at its top-left, then every marker (MapModel.markers(), in order) centred
## on its tile, in whole pixels, kept inside the map. Purely visual: the map panel
## feeds it (set_terrain(), set_markers()).

var terrain: Texture2D = null
var _markers: Array[Dictionary] = []


## Shows `texture` (MapModel.terrain_image() of the map) and sizes the control to it.
func set_terrain(texture: Texture2D) -> void:
	terrain = texture
	custom_minimum_size = Vector2(texture.get_size()) if texture != null else Vector2.ZERO
	queue_redraw()


## Draws `marker_list` (MapModel.markers()) from the next frame on.
func set_markers(marker_list: Array[Dictionary]) -> void:
	if marker_list == _markers:
		return
	_markers = marker_list.duplicate(true)
	queue_redraw()


## The markers drawn.
func markers() -> Array[Dictionary]:
	return _markers


## Top-left pixel (in this control) where `marker` is drawn.
func marker_pixel(marker: Dictionary) -> Vector2i:
	var map_size: Vector2i = Vector2i(terrain.get_size()) if terrain != null else Vector2i(size)
	return MapModel.marker_position(marker["tile"], UiAssets.MARKERS_CELL, map_size)


func _draw() -> void:
	if terrain == null:
		return
	draw_texture(terrain, Vector2.ZERO)
	for marker: Dictionary in _markers:
		var icon: Texture2D = UiAssets.map_marker(marker["key"])
		if icon != null:
			draw_texture(icon, Vector2(marker_pixel(marker)))
