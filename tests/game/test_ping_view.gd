extends TestCase
## Marked places on screen (SPEC 11.10): who marked what for how long, the pin on the screen
## and the arrow at its edge, and the map screen's markers for them, for treasures, the
## player's animals and teleporters.

const SCREEN: Vector2i = Vector2i(480, 270)

var _fx: NpcFixture


func before_each() -> void:
	AccessOptions.colour_blind_markers = false
	_fx = NpcFixture.new(1, true, true)
	_fx.freeze_npcs()


func _add_friend() -> PlayerState:
	var friend: PlayerState = MapFixture.add_player(_fx.state, NpcFixture.feet(Vector2i(20, 20)), 2, NpcFixture.feet(Vector2i(20, 20)))
	friend.name = "Robin"
	return friend


func _of_kind(markers: Array[Dictionary], kind: StringName) -> Array[Dictionary]:
	return markers.filter(func(m: Dictionary) -> bool: return m["kind"] == kind)


func test_one_place_per_player_for_five_seconds() -> void:
	var board: PingBoard = PingBoard.new()
	board.add(1, Vector2i(3, 3))
	board.add(2, Vector2i(4, 4))
	board.advance(3.0)
	board.add(1, Vector2i(5, 5))
	assert_eq(board.pings.size(), 2, "a new one replaces the old one")
	board.advance(2.1)
	assert_eq(board.pings.size(), 1)
	assert_eq(board.pings[0]["tile"], Vector2i(5, 5))
	board.advance(3.0)
	assert_true(board.pings.is_empty())


func test_pin_in_the_players_colour() -> void:
	var blue: Texture2D = PingArt.pin(0)
	assert_not_null(blue)
	assert_ne(blue, PingArt.pin(1))
	assert_eq(blue, PingArt.pin(4), "colours repeat")
	assert_eq(blue.get_size(), Vector2(11, 11))
	var image: Image = blue.get_image()
	assert_eq(image.get_pixel(3, 1).to_html(false), "5aa8ff")
	assert_eq(image.get_pixel(5, 10).to_html(false), "1a1230", "the outline stays")


func test_a_place_on_the_screen_is_where_it_is() -> void:
	var place: Dictionary = PingOverlay.place_on_screen(Vector2(200, 100), SCREEN)
	assert_eq(place["at"], Vector2(200, 100))
	assert_false(place["off"])


func test_an_arrow_at_the_edge_points_there() -> void:
	var hud: Array[Rect2i] = [Rect2i(4, 4, 70, 34), Rect2i(400, 4, 76, 60)]
	for degrees: int in range(0, 360, 7):
		var direction: Vector2 = Vector2.from_angle(deg_to_rad(degrees))
		var place: Dictionary = PingOverlay.place_on_screen(Vector2(240, 135) + direction * 600.0, SCREEN, hud)
		var at: Vector2 = place["at"]
		assert_true(place["off"])
		assert_true(Rect2(12, 12, 456, 222).has_point(at), "%d degrees: %s" % [degrees, at])
		assert_eq(at, at.round(), "whole pixels")
		assert_true((place["direction"] as Vector2).dot(direction) > 0.7, "%d degrees" % degrees)
		for rect: Rect2i in hud:
			assert_false(rect.has_point(Vector2i(at)), "%d degrees: under the HUD" % degrees)


func test_overlay_shows_names_of_friends_only() -> void:
	_add_friend()
	var board: PingBoard = PingBoard.new()
	board.add(1, Vector2i(10, 8))
	board.add(2, Vector2i(40, 40))
	var view: PingOverlay = PingOverlay.new()
	view.show_pings(_fx.state, 1, board, Transform2D.IDENTITY, SCREEN, [], 0.1)
	assert_eq(view.marks.size(), 2)
	assert_eq(view.marks[0]["at"], Vector2(168, 136), "the middle of the tile")
	assert_eq(view.marks[0]["name"], "")
	assert_eq(view.marks[1]["name"], "Robin")
	assert_true(view.marks[1]["off"])
	assert_ne(view.marks[0]["color"], view.marks[1]["color"])
	view.free()


func test_map_marks_what_is_yours() -> void:
	var plain: int = MapModel.markers(_fx.state, 1).size()
	_add_friend()
	var stack: ItemStack = Treasure.make_map(_fx.state, _fx.player.position)
	_fx.player.inventory.set_slot(5, stack)
	var horse: EntityState = Animals.spawn(_fx.state, &"horse", Vector2(300, 300), 1)
	Animals.spawn(_fx.state, &"horse", Vector2(340, 300), 2)
	Animals.spawn(_fx.state, &"wolf", Vector2(380, 300), 1)
	Animals.spawn(_fx.state, &"chicken", Vector2(400, 300), 1)
	var markers: Array[Dictionary] = MapModel.markers(_fx.state, 1)
	assert_eq(_of_kind(markers, MapExtras.KIND_HORSE).size(), 1, "not a friend's")
	assert_eq(_of_kind(markers, MapExtras.KIND_HORSE)[0]["tile"], MapModel.feet_tile(horse.position))
	assert_eq(_of_kind(markers, MapExtras.KIND_PET).size(), 1, "companions, not chickens")
	var marks: Array[Vector2i] = Treasure.marks(_fx.player)
	assert_eq(marks.size(), 1)
	assert_eq(_of_kind(markers, MapExtras.KIND_TREASURE)[0]["tile"], marks[0])
	assert_eq(markers.size(), plain + 4, "and the friend")
	assert_eq(_of_kind(MapModel.markers(_fx.state, 2), MapExtras.KIND_TREASURE).size(), 0, "a friend has no map")


func test_map_marks_teleporters_and_the_new_people() -> void:
	for tile: Vector2i in [Vector2i(20, 20), Vector2i(24, 20)]:
		_fx.state.world.put_structure(tile, WorldState.make_structure_entry(&"teleporter"))
	for npc_id: StringName in [&"alchemist", &"fisher"]:
		_fx.player.found_npcs[npc_id] = true
	var markers: Array[Dictionary] = MapModel.markers(_fx.state, 1)
	assert_eq(_of_kind(markers, MapExtras.KIND_TELEPORTER).size(), 2)
	var labels: Array[String] = []
	for row: Dictionary in MapModel.legend(markers):
		labels.append(row["label"])
		assert_not_null(MapView.icon_of(row), row["label"])
	assert_eq(labels.count("Teleporter"), 1, "one row per kind")
	assert_true(labels.has("Alchemist") and labels.has("Fisher"))


func test_marked_places_on_the_map() -> void:
	_add_friend()
	var board: PingBoard = PingBoard.new()
	board.add(2, Vector2i(12, 12))
	var markers: Array[Dictionary] = MapModel.markers(_fx.state, 1, board)
	assert_eq(markers[-1]["kind"], MapModel.KIND_PLAYER, "the player stays on top")
	assert_eq(markers[-2]["kind"], MapExtras.KIND_PING)
	assert_eq(MapView.icon_of(markers[-2]), PingArt.pin(PlayerLook.color_index(_fx.state, 2)))
	assert_eq(MapModel.layout(markers, 11, 1, Vector2i(256, 256)).size(), markers.size())
	assert_true(MapModel.legend(markers).any(func(row: Dictionary) -> bool: return row["label"] == MapExtras.LABEL_PING))


func test_a_full_legend_fits_the_screen() -> void:
	var panel: MapPanel = MapPanel.new()
	var rows: Array[Dictionary] = []
	for i: int in 20:
		rows.append({"key": &"home", "label": "Wandering Trader"})
	panel._legend = rows
	panel._rebuild_legend()
	# Outside a running tree the box still has the default gap between its rows.
	var row_height: float = (panel.legend_box.get_child(0) as Control).get_combined_minimum_size().y
	var body: Control = panel.get_node("Body")
	var frame: float = panel.get_theme_stylebox(&"panel").get_minimum_size().y
	var height: float = frame + body.get_combined_minimum_size().y - panel.legend_box.get_combined_minimum_size().y \
			+ rows.size() * row_height
	assert_true(rows.size() > MapPanel.ROWS_WITH_GAP and height <= 270.0, "%d px" % int(height))
	panel.free()
