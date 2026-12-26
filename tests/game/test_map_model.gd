extends TestCase
## World map (SPEC 9.3): the ground picture and its colours, woods and hills (MapGlyphs), the
## marker rules (player last with its facing, home Start/Bed, found NPCs only, the trader only
## while present, the lair once reached), where markers stand, the legend, that every marker key
## has art, and the view: following, dragging, zooming.

var _fx: NpcFixture


func before_each() -> void:
	_fx = NpcFixture.new()
	_fx.freeze_npcs()


func _keys(marker_list: Array[Dictionary]) -> Array[StringName]:
	var out: Array[StringName] = []
	for m: Dictionary in marker_list:
		out.append(m["key"])
	return out


func _marker(marker_list: Array[Dictionary], key: StringName) -> Dictionary:
	for m: Dictionary in marker_list:
		if m["key"] == key:
			return m
	return {}


func test_the_ground_has_a_texel_per_tile_and_a_colour_per_terrain() -> void:
	var map: WorldMap = _fx.state.world.map
	map.terrain[map.index_of(Vector2i(2, 2))] = Terrain.WATER_DEEP
	map.terrain[map.index_of(Vector2i(3, 2))] = Terrain.SAND
	map.terrain[map.index_of(Vector2i(4, 2))] = Terrain.LAVA
	var ground: Image = MapModel.ground_image(map)
	assert_eq(ground.get_size(), Vector2i(map.width, map.height))
	assert_eq(ground.get_pixel(2, 2).r8, Terrain.WATER_DEEP)
	assert_eq(ground.get_pixel(3, 2).r8, Terrain.SAND)
	assert_eq(ground.get_pixel(4, 2).r8, Terrain.LAVA)
	var colors: Image = MapModel.color_image()
	assert_true(Terrain.ALL_COUNT <= MapModel.COLORS, "the shader knows 16 terrains")
	for terrain: int in Terrain.ALL_COUNT:
		assert_true(MapModel.TERRAIN_COLORS.has(terrain), "colour for terrain %d" % terrain)
		assert_eq(colors.get_pixel(terrain, 0).to_html(false), MapModel.TERRAIN_COLORS[terrain].to_html(false))
		assert_eq(colors.get_pixel(terrain, 1).a > 0.5, MapModel.EDGE_COLORS.has(terrain), "edge of terrain %d" % terrain)


func _kinds_near(world: WorldState, zoom: int, tile: Vector2i, reach: int) -> Array[int]:
	var out: Array[int] = []
	for glyph: Vector3i in MapGlyphs.of(world, zoom):
		if (Vector2(glyph.x, glyph.y) / zoom).distance_to(Vector2(tile)) < reach:
			out.append(glyph.z)
	return out


func test_woods_are_a_few_trees_and_a_lone_tree_is_none() -> void:
	var map: WorldMap = _fx.state.world.map
	map.nodes.clear()
	map.nodes[Vector2i(40, 40)] = &"pine_tree"
	assert_eq(_kinds_near(_fx.state.world, 1, Vector2i(40, 40), 12), [] as Array[int], "a lone tree")
	for y: int in range(4, 20):
		for x: int in range(4, 20):
			map.nodes[Vector2i(x, y)] = &"oak_tree" if x < 12 else &"pine_tree"
	for zoom: int in MapView.ZOOMS:
		var kinds: Array[int] = _kinds_near(_fx.state.world, zoom, Vector2i(12, 12), 14)
		assert_true(kinds.has(MapGlyphs.Kind.OAK) and kinds.has(MapGlyphs.Kind.PINE), "both kinds at zoom %d" % zoom)
		assert_true(kinds.size() <= 9 * zoom * zoom, "a few at zoom %d, not one per tree: %d" % [zoom, kinds.size()])
	assert_eq(MapGlyphs.of(_fx.state.world, 2), MapGlyphs.of(_fx.state.world, 2), "the same every time")
	for y: int in range(4, 20):
		for x: int in range(4, 20):
			_fx.state.world.removed_nodes[Vector2i(x, y)] = true
	assert_eq(_kinds_near(_fx.state.world, 2, Vector2i(12, 12), 14), [] as Array[int], "cleared for good")


func test_the_kind_of_a_tree_follows_the_ground() -> void:
	assert_eq(MapGlyphs.tree_kind(&"oak_tree", Terrain.GRASS), MapGlyphs.Kind.OAK)
	assert_eq(MapGlyphs.tree_kind(&"pine_tree", Terrain.FOREST), MapGlyphs.Kind.PINE)
	assert_eq(MapGlyphs.tree_kind(&"snowy_pine", Terrain.SNOW), MapGlyphs.Kind.SNOW_PINE)
	assert_eq(MapGlyphs.tree_kind(&"charred_tree", Terrain.ASH), MapGlyphs.Kind.BARE)
	assert_eq(MapGlyphs.tree_kind(&"rock", Terrain.ROCKY), -1, "no tree")
	assert_eq(Vector2i(MapGlyphs.SHEET.get_size()), Vector2i(MapGlyphs.CELL.x * MapGlyphs.Kind.size(), MapGlyphs.CELL.y))


func test_hills_stand_on_rocky_ground_only() -> void:
	var map: WorldMap = WorldGen.generate(42)
	var world: WorldState = WorldState.new()
	world.map = map
	for zoom: int in MapView.ZOOMS:
		var hills: int = 0
		for glyph: Vector3i in MapGlyphs.of(world, zoom):
			if glyph.z == MapGlyphs.Kind.HILL:
				hills += 1
				var tile: Vector2i = Vector2i((Vector2(glyph.x, glyph.y - 4) / zoom).floor())
				assert_eq(map.terrain_at(tile), Terrain.ROCKY, "hill at %s, zoom %d" % [tile, zoom])
		assert_true(hills > 5, "%d hills at zoom %d" % [hills, zoom])


func test_player_and_home_markers() -> void:
	var marker_list: Array[Dictionary] = MapModel.markers(_fx.state, 1)
	assert_eq(_keys(marker_list), [&"home", &"player_up"] as Array[StringName], "no NPC found yet")
	var player: Dictionary = marker_list[marker_list.size() - 1]
	assert_eq(player["kind"], MapModel.KIND_PLAYER, "the player is drawn last")
	assert_eq(player["tile"], NpcFixture.PLAYER_TILE)
	var home: Dictionary = _marker(marker_list, &"home")
	assert_eq(home["tile"], NpcFixture.SPAWN_TILE)
	assert_eq(home["label"], "Start", "never slept in a bed")
	_fx.player.spawn_point = NpcFixture.feet(Vector2i(30, 30))
	_fx.player.facing = Vector2i.LEFT
	marker_list = MapModel.markers(_fx.state, 1)
	assert_eq(_marker(marker_list, &"home")["label"], "Bed")
	assert_eq(_marker(marker_list, &"home")["tile"], Vector2i(30, 30))
	assert_false(_marker(marker_list, &"player_left").is_empty(), "arrow follows the facing")
	assert_eq(MapModel.markers(_fx.state, 4), [] as Array[Dictionary], "unknown player")


func test_only_found_npcs_and_dwelling_npcs_at_home() -> void:
	_fx.player.found_npcs[&"hermit"] = true
	_fx.player.found_npcs[&"smith"] = true
	var marker_list: Array[Dictionary] = MapModel.markers(_fx.state, 1)
	assert_eq(_marker(marker_list, &"hermit")["tile"], MapModel.rect_tile(NpcFixture.HERMIT_RECT), "at the dwelling")
	assert_eq(_marker(marker_list, &"hermit")["label"], "Hermit")
	assert_false(_marker(marker_list, &"smith").is_empty())
	assert_true(_marker(marker_list, &"farmer").is_empty(), "not found: not on the map")
	_fx.npc(&"hermit").position += Vector2(64, 0)
	assert_eq(_marker(MapModel.markers(_fx.state, 1), &"hermit")["tile"], MapModel.rect_tile(NpcFixture.HERMIT_RECT),
			"a dwelling NPC stays marked at home while it wanders")


func test_trader_only_while_present_and_found() -> void:
	var trader: EntityState = Npcs.spawn(_fx.state, Npcs.TRADER, Vector2i(20, 20))
	assert_true(_marker(MapModel.markers(_fx.state, 1), &"trader").is_empty(), "present but not found")
	_fx.player.found_npcs[&"trader"] = true
	var marker: Dictionary = _marker(MapModel.markers(_fx.state, 1), &"trader")
	assert_eq(marker["tile"], MapModel.feet_tile(trader.position), "at its feet")
	assert_eq(marker["label"], "Wandering Trader")
	Npcs.despawn(_fx.state, Npcs.TRADER)
	assert_true(_marker(MapModel.markers(_fx.state, 1), &"trader").is_empty(), "gone: not on the map")


func test_lair_only_once_reached() -> void:
	assert_false(MapModel.lair_known(_fx.state, _fx.player, WorldGen.LAIR_TROLL), "nothing yet")
	_fx.player.quests.active[&"hermit_lair"] = PackedInt32Array([0])
	assert_false(MapModel.lair_known(_fx.state, _fx.player, WorldGen.LAIR_TROLL), "the quest alone does not show it")
	assert_true(_marker(MapModel.markers(_fx.state, 1), &"lair").is_empty())
	_fx.player.quests.active[&"hermit_lair"] = PackedInt32Array([1])
	assert_true(MapModel.lair_known(_fx.state, _fx.player, WorldGen.LAIR_TROLL), "reached")
	var lair: Dictionary = _marker(MapModel.markers(_fx.state, 1), &"lair")
	assert_eq(lair["tile"], MapModel.rect_tile(NpcFixture.LAIR_RECT))
	assert_eq(MapModel.markers(_fx.state, 1)[0]["key"], &"lair", "drawn first (under the rest)")
	_fx.player.quests.active.erase(&"hermit_lair")
	_fx.player.quests.completed[&"hermit_lair"] = true
	assert_true(MapModel.lair_known(_fx.state, _fx.player, WorldGen.LAIR_TROLL), "quest done")
	_fx.player.quests.completed.clear()
	_fx.state.world.defeated_bosses[&"yeti"] = true
	assert_false(MapModel.lair_known(_fx.state, _fx.player, WorldGen.LAIR_TROLL), "another lair's boss")
	_fx.state.world.defeated_bosses[&"forest_troll"] = true
	assert_true(MapModel.lair_known(_fx.state, _fx.player, WorldGen.LAIR_TROLL), "the troll is dead")


func test_ice_cave_has_its_own_marker() -> void:
	var cave: Rect2i = Rect2i(40, 4, 2, 2)
	_fx.state.world.map.lairs[WorldGen.LAIR_ICE_CAVE] = cave
	assert_true(_marker(MapModel.markers(_fx.state, 1), &"ice_cave").is_empty(), "not reached")
	_fx.state.world.defeated_bosses[&"yeti"] = true
	var marker: Dictionary = _marker(MapModel.markers(_fx.state, 1), &"ice_cave")
	assert_eq(marker["tile"], MapModel.rect_tile(cave))
	assert_eq(marker["label"], "Ice cave")
	assert_true(_marker(MapModel.markers(_fx.state, 1), &"lair").is_empty(), "the troll's is still unknown")


func test_marker_position_and_legend() -> void:
	var size: Vector2i = Vector2i(256, 256)
	var cell: int = UiAssets.MARKERS_CELL
	assert_eq(MapModel.marker_position(Vector2i(100, 50), cell, size), Vector2i(100 - cell / 2, 50 - cell / 2))
	assert_eq(MapModel.marker_position(Vector2i(0, 0), cell, size), Vector2i.ZERO, "kept inside")
	assert_eq(MapModel.marker_position(Vector2i(255, 255), cell, size), size - Vector2i(cell, cell))
	_fx.player.found_npcs[&"hermit"] = true
	_fx.player.quests.completed[&"hermit_lair"] = true
	var legend: Array[Dictionary] = MapModel.legend(MapModel.markers(_fx.state, 1))
	var labels: Array[String] = []
	for row: Dictionary in legend:
		labels.append(str(row["label"]))
	assert_eq(labels, ["You", "Start", "Hermit", "Troll lair"] as Array[String], "player, home, NPCs, lair")
	assert_eq(MapModel.player_key(Vector2i.DOWN), &"player_down")
	assert_eq(MapModel.player_key(Vector2i.RIGHT), &"player_right")


func test_only_markers_that_stand_still_make_room_for_each_other() -> void:
	var cell: int = UiAssets.MARKERS_CELL
	var size: Vector2i = Vector2i(512, 512)
	var home: Vector2i = Vector2i(100, 100)
	var marker_list: Array[Dictionary] = [
		{"kind": MapModel.KIND_NPC, "key": &"smith", "tile": home + Vector2i(2, 0), "label": "Smith"},
		{"kind": MapModel.KIND_HOME, "key": &"home", "tile": home, "label": "Bed"},
		{"kind": MapModel.KIND_PLAYER, "key": &"player_down", "tile": home, "at": Vector2(100.5, 100.5), "label": "You"},
	]
	var pixels: Array[Vector2i] = MapModel.layout(marker_list, cell, 2, size)
	assert_eq(pixels[2], MapModel.marker_position(Vector2i(201, 201), cell, size), "the player")
	assert_eq(pixels[1], pixels[2], "home stays where it is, below the player")
	assert_eq(pixels[0], MapModel.marker_position(Vector2i(205, 201), cell, size) + Vector2i(cell + 1, 0), "beside home")
	# Walking around home moves nothing but the player.
	for step: int in 40:
		marker_list[2]["at"] = Vector2(94.0 + step * 0.3, 100.0 + sin(step))
		var now: Array[Vector2i] = MapModel.layout(marker_list, cell, 2, size)
		assert_eq([now[0], now[1]], [pixels[0], pixels[1]], "step %d" % step)
	assert_eq(MapModel.layout(marker_list, cell, 4, size * 2)[0],
			MapModel.marker_position(Vector2i(410, 402), cell, size * 2) + Vector2i(cell + 1, 0), "8 px apart is too near too")
	marker_list[0]["tile"] = home + Vector2i(4, 0)
	assert_eq(MapModel.layout(marker_list, cell, 4, size * 2)[0],
			MapModel.marker_position(Vector2i(418, 402), cell, size * 2), "zoomed in there is room")
	# At the right edge the first free spot is to the left.
	var edge: Array[Dictionary] = [
		{"kind": MapModel.KIND_NPC, "key": &"smith", "tile": Vector2i(255, 128), "label": "Smith"},
		{"kind": MapModel.KIND_HOME, "key": &"home", "tile": Vector2i(255, 128), "label": "Bed"},
	]
	var edge_pixels: Array[Vector2i] = MapModel.layout(edge, cell, 1, Vector2i(256, 256))
	assert_eq(edge_pixels[1], Vector2i(256 - cell, 128 - cell / 2))
	assert_eq(edge_pixels[0], edge_pixels[1] - Vector2i(cell + 1, 0), "moved left instead")


func test_trader_draws_under_the_others() -> void:
	_fx.player.found_npcs[&"hermit"] = true
	_fx.player.found_npcs[&"trader"] = true
	Npcs.spawn(_fx.state, Npcs.TRADER, Vector2i(20, 20))
	var keys: Array[StringName] = _keys(MapModel.markers(_fx.state, 1))
	assert_true(keys.has(&"trader") and keys.find(&"trader") < keys.find(&"hermit"),
			"trader drawn before (under) the dwelling NPCs: %s" % [keys])
	assert_eq(keys[keys.size() - 1], MapModel.player_key(_fx.player.facing), "the player last (on top)")


func test_every_marker_key_and_item_icon_has_art() -> void:
	for key: StringName in [&"player_down", &"player_left", &"player_up", &"player_right", &"home", &"lair"]:
		assert_true(UiAssets.has_map_marker(key), "marker %s" % key)
	for npc_id: StringName in ContentDB.npc_ids():
		assert_true(UiAssets.has_map_marker(npc_id) or ArtStandIns.MARKERS.has(npc_id), "marker for NPC %s" % npc_id)
	for key: StringName in [&"ice_cave", &"ranger"]:
		assert_not_null(UiAssets.map_marker(key), "marker %s (or its stand-in)" % key)
	for item_id: StringName in ContentDB.item_ids():
		var def: ItemDef = ContentDB.item(item_id)
		var key: StringName = def.icon if not def.icon.is_empty() else item_id
		assert_true(UiAssets.has_item_icon(key) or ArtStandIns.ITEM_ICONS.has(key), "icon for item %s" % item_id)
		assert_not_null(UiAssets.item_icon(key), "icon texture for item %s" % item_id)
	assert_true(UiAssets.has_item_icon(&"coin"), "the trade currency")


func test_the_panel_moves_the_markers() -> void:
	_fx.player.found_npcs[&"hermit"] = true
	var panel: MapPanel = MapPanel.new()
	panel.bind(_fx.state)
	assert_eq(panel.map_view.markers(), MapModel.markers(_fx.state, 1))
	assert_eq(panel.legend().size(), 3, "You, Start, Hermit")
	_fx.player.position += Vector2(32, 0)
	panel.bind(_fx.state)
	assert_eq(_marker(panel.map_view.markers(), &"player_up")["tile"], NpcFixture.PLAYER_TILE + Vector2i(2, 0))
	panel.free()


func _view(world: WorldState, at: Vector2) -> MapView:
	var view: MapView = MapView.new()
	view.size = Vector2(120, 80)
	view.show_world(world)
	view.set_markers([{"kind": MapModel.KIND_PLAYER, "key": &"player_down", "tile": Vector2i(at), "at": at, "label": "You"}] as Array[Dictionary])
	return view


func test_the_view_follows_the_player_until_it_is_dragged() -> void:
	var world: WorldState = WorldState.new()
	world.map = WorldGen.generate(42)
	var half: Vector2i = Vector2i.ONE * floori(UiAssets.MARKERS_CELL / 2.0)
	var view: MapView = _view(world, Vector2(128.0, 128.0))
	assert_eq(view.marker_pixel(0) + half, Vector2i(60, 40), "in the middle")
	view.set_markers([{"kind": MapModel.KIND_PLAYER, "key": &"player_down", "tile": Vector2i(131, 128),
			"at": Vector2(131.3, 128.7), "label": "You"}] as Array[Dictionary])
	assert_eq(view.marker_pixel(0) + half, Vector2i(60, 40), "still, after some steps")
	view.drag_by(Vector2(20, -10))
	assert_false(view.following)
	assert_eq(view.marker_pixel(0) + half, Vector2i(80, 30), "the map went along with the mouse")
	view.follow_player()
	assert_eq(view.marker_pixel(0) + half, Vector2i(60, 40), "back")
	view.drag_by(Vector2(9000, 9000))
	assert_eq(view.tile_at(Vector2.ZERO), Vector2.ZERO, "not past the edge")
	view.drag_by(Vector2(-3, 0))
	assert_eq(view.tile_at(Vector2.ZERO), Vector2(1.5, 0.0), "and at once back from there")
	view.free()


func test_zoom_keeps_the_place_under_the_pointer() -> void:
	var world: WorldState = WorldState.new()
	world.map = WorldGen.generate(42)
	var view: MapView = _view(world, Vector2(128.0, 128.0))
	view.zoom_by(1, Vector2(10, 10))
	assert_eq(view.zoom, 4)
	assert_eq(view.marker_pixel(0) + Vector2i(5, 5), Vector2i(60, 40), "following: the player stays in the middle")
	view.zoom_by(1, Vector2.ZERO)
	assert_eq(view.zoom, 4, "no further")
	view.drag_by(Vector2(12, 8))
	var pointer: Vector2 = Vector2(90, 20)
	var held: Vector2 = view.tile_at(pointer)
	view.zoom_by(-1, pointer)
	assert_eq(view.zoom, 2)
	assert_true(view.tile_at(pointer).distance_to(held) <= 0.75, "%s, was %s" % [view.tile_at(pointer), held])
	view.zoom_by(-1, pointer)
	assert_eq(view.zoom, 1)
	view.size = Vector2(300, 80)
	view.follow_player()
	assert_eq(view.tile_at(Vector2.ZERO).x, -22.0, "wider than the island: in the middle")
	view.free()


func test_the_arena_is_drawn_with_a_shore() -> void:
	var map: WorldMap = WorldGen.generate(42)
	var before: PackedByteArray = map.terrain.duplicate()
	var drawn: PackedByteArray = ArenaShore.terrain_of(map)
	assert_eq(map.terrain, before, "the world stays as it is")
	assert_eq(ArenaShore.terrain_of(map), drawn, "the same every time")
	var arena: Rect2i = EmberWastes.arena_rect(map.lair_rect(WorldGen.LAIR_DRAGON_NEST))
	var near: Rect2i = arena.grow(ArenaShore.OUTSIDE)
	var at_sea: int = 0
	for i: int in drawn.size():
		var tile: Vector2i = Vector2i(i % map.width, floori(float(i) / map.width))
		if drawn[i] != before[i]:
			assert_true(arena.has_point(tile) or (near.has_point(tile) and Terrain.is_water(before[i])), "only there: %s" % tile)
		if not arena.has_point(tile) or drawn[i] != Terrain.BASALT:
			continue
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			at_sea += int(drawn[i + way.x + way.y * map.width] == Terrain.WATER_DEEP)
	assert_eq(at_sea, 0, "no bare rock beside the deep sea")
	var middle: Vector2i = arena.get_center()
	assert_eq(drawn[middle.y * map.width + middle.x], Terrain.BASALT, "still the dark ground of the dragon")
	map.lairs.erase(WorldGen.LAIR_DRAGON_NEST)
	assert_eq(ArenaShore.terrain_of(map), before, "no arena: nothing to do")
