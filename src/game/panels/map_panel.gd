class_name MapPanel
extends GamePanel
## World map (SPEC 4.11, 4.14, 9.3; M): a screen of its own with the island (MapView: zoom with
## the wheel, drag to look around, it opens at the player), on it the player, home, found NPCs and
## (once reached) the boss lairs. View only: shows MapModel results.
##
## Right of the map are the title, the legend (one row per marker: its icon and label, the player
## first) and at the bottom muted hints. The ground is made once per WorldMap, woods and hills
## each time the map opens; bind() only moves the markers.

const TITLE: String = "Map"
const HINTS: String = "Wheel: zoom\nDrag: look around\n{map}: close"
## The same after a drag.
const HINTS_AWAY: String = "Wheel: zoom\nRight-click: you\n{map}: close"
## With more than ROWS_WITH_HINTS rows there is only room for this.
const HINT_CLOSE: String = "{map}: close"
const ROWS_WITH_HINTS: int = 17
## The whole screen (project.godot viewport size).
const SCREEN: Vector2 = Vector2(480, 270)
## Fits "Wandering Trader" with its marker.
const LEGEND_WIDTH: int = 108
const COLUMN_GAP: int = 6
const ROW_GAP: int = 1
## With more rows than this there is no gap between them: the panel has to fit the screen.
const ROWS_WITH_GAP: int = 14

var map_view: MapView = null
var legend_box: VBoxContainer = null

## The places players point at (set by PeopleOverlay; null = none).
var pings: PingBoard = null

## The world the woods on the map were made for since it opened.
var _world: WorldState = null
var _legend: Array[Dictionary] = []
var _hints: KeyLabel = null
## The markers were drawn with their colour-blind shapes.
var _shapes: bool = false


func _init() -> void:
	name = "MapPanel"
	mouse_filter = MOUSE_FILTER_STOP
	custom_minimum_size = SCREEN
	visibility_changed.connect(_on_visibility_changed)
	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override(&"separation", COLUMN_GAP)
	add_child(body)
	map_view = MapView.new()
	map_view.name = "MapView"
	map_view.size_flags_horizontal = SIZE_EXPAND_FILL
	map_view.view_changed.connect(_on_view_changed)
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
	_hints = KeyLabel.new(HINTS, &"LabelMuted")
	side.add_child(_hints)


func bind(state: GameState) -> void:
	if state == null or state.world.map == null:
		return
	if state.world != _world:
		_world = state.world
		map_view.show_world(_world)
	map_view.refresh_built()
	var marker_list: Array[Dictionary] = MapModel.markers(state, player_id, pings)
	map_view.set_markers(marker_list)
	var legend: Array[Dictionary] = MapModel.legend(marker_list)
	var changed: bool = _shapes != AccessOptions.colour_blind_markers
	if changed:
		_shapes = AccessOptions.colour_blind_markers
		map_view.redraw_markers()
	if legend != _legend or changed:
		_legend = legend
		_rebuild_legend()


## The legend rows shown (MapModel.legend()).
func legend() -> Array[Dictionary]:
	return _legend


## Opened: at the player, with the woods as they are now. Closed: it lets go of the world, which
## a co-op client may replace.
func _on_visibility_changed() -> void:
	_world = null
	if visible:
		map_view.follow_player()
	else:
		map_view.show_world(null)


func _on_view_changed() -> void:
	var hints: String = HINTS if map_view.following else HINTS_AWAY
	if _legend.size() > ROWS_WITH_HINTS:
		hints = HINT_CLOSE
	if _hints.template != hints:
		_hints.template = hints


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
	_on_view_changed()
