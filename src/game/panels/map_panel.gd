class_name MapPanel
extends GamePanel
## World map (task 19a, SPEC 4.11, 4.14; M): the island at 1 px per tile with the
## player, home, found NPCs and (once reached) the boss lairs marked. View only: shows
## MapModel results; nothing to click.
##
## Layout: the MapView (256x256 for the default world; PanelManager centres this panel
## on the whole screen, over the HUD) and, right of it, the title, the legend (one row
## per marker shown: its icon and label, the player first) and a muted key hint at the
## bottom. The terrain texture is rendered once per WorldMap (MapModel.terrain_image());
## bind() only moves the markers.

const TITLE: String = "Map"
const HINT: String = "{map}: close"
## Fits "Wandering Trader" with its marker.
const LEGEND_WIDTH: int = 108
const COLUMN_GAP: int = 6
const ROW_GAP: int = 1
## With more rows than this there is no gap between them: the panel has to fit the screen.
const ROWS_WITH_GAP: int = 16

var map_view: MapView = null
var legend_box: VBoxContainer = null

## The places players point at (set by PeopleOverlay; null = none).
var pings: PingBoard = null

var _map: WorldMap = null
var _legend: Array[Dictionary] = []
## The markers were drawn with their colour-blind shapes.
var _shapes: bool = false


func _init() -> void:
	name = "MapPanel"
	mouse_filter = MOUSE_FILTER_STOP
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", COLUMN_GAP)
	add_child(body)
	map_view = MapView.new()
	map_view.name = "MapView"
	map_view.mouse_filter = MOUSE_FILTER_IGNORE
	map_view.size_flags_vertical = SIZE_SHRINK_BEGIN
	body.add_child(map_view)
	var side: VBoxContainer = VBoxContainer.new()
	side.name = "Side"
	side.custom_minimum_size = Vector2(LEGEND_WIDTH, 0)
	side.mouse_filter = MOUSE_FILTER_IGNORE
	side.add_theme_constant_override(&"separation", 2)
	body.add_child(side)
	side.add_child(_label(TITLE, &"LabelTitle"))
	legend_box = VBoxContainer.new()
	legend_box.name = "Legend"
	legend_box.mouse_filter = MOUSE_FILTER_IGNORE
	legend_box.add_theme_constant_override(&"separation", ROW_GAP)
	side.add_child(legend_box)
	var spacer: Control = Control.new()
	spacer.name = "Spacer"
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	side.add_child(spacer)
	side.add_child(KeyLabel.new(HINT, &"LabelMuted"))


func bind(state: GameState) -> void:
	if state == null or state.world.map == null:
		return
	if state.world.map != _map:
		_map = state.world.map
		map_view.set_terrain(ImageTexture.create_from_image(MapModel.terrain_image(_map)))
	var marker_list: Array[Dictionary] = MapModel.markers(state, player_id, pings)
	map_view.set_markers(marker_list)
	var legend: Array[Dictionary] = MapModel.legend(marker_list)
	var changed: bool = _shapes != AccessOptions.colour_blind_markers
	if changed:
		_shapes = AccessOptions.colour_blind_markers
		map_view.queue_redraw()
	if legend != _legend or changed:
		_legend = legend
		_rebuild_legend()


## The legend rows shown (MapModel.legend()).
func legend() -> Array[Dictionary]:
	return _legend


func _rebuild_legend() -> void:
	for child: Node in legend_box.get_children():
		legend_box.remove_child(child)
		child.queue_free()
	legend_box.add_theme_constant_override(&"separation", ROW_GAP if _legend.size() <= ROWS_WITH_GAP else 0)
	for row_data: Dictionary in _legend:
		var row: HBoxContainer = HBoxContainer.new()
		row.name = "Row_%s" % row_data["key"]
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", 3)
		var icon: TextureRect = TextureRect.new()
		icon.name = "Icon"
		icon.texture = MapView.icon_of(row_data)
		icon.custom_minimum_size = Vector2(UiAssets.MARKERS_CELL, UiAssets.MARKERS_CELL)
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var text: Label = _label(str(row_data["label"]), &"")
		text.size_flags_vertical = SIZE_SHRINK_CENTER
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
		text.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(text)
		legend_box.add_child(row)
