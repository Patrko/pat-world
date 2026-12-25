extends TestCase
## World map (task 19a): MapModel's terrain image (1 px per tile, palette colours, tree
## and rock dots) and its marker rules (player last with its facing, home Start/Bed,
## found NPCs only, the trader only while present, the lair once reached), marker
## placement and (task 21) the overlap layout, the legend, and that every marker key
## has art.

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


func test_terrain_image_is_one_pixel_per_tile_in_terrain_colours() -> void:
	var map: WorldMap = _fx.state.world.map
	map.terrain[map.index_of(Vector2i(2, 2))] = Terrain.WATER_DEEP
	map.terrain[map.index_of(Vector2i(3, 2))] = Terrain.SAND
	map.terrain[map.index_of(Vector2i(4, 2))] = Terrain.ROCKY
	var image: Image = MapModel.terrain_image(map)
	assert_eq(image.get_size(), Vector2i(map.width, map.height))
	assert_eq(image.get_pixel(2, 2).to_html(false), MapModel.TERRAIN_COLORS[Terrain.WATER_DEEP].to_html(false))
	assert_eq(image.get_pixel(3, 2).to_html(false), MapModel.TERRAIN_COLORS[Terrain.SAND].to_html(false))
	assert_eq(image.get_pixel(4, 2).to_html(false), MapModel.TERRAIN_COLORS[Terrain.ROCKY].to_html(false))
	assert_eq(image.get_pixel(20, 20).to_html(false), MapModel.TERRAIN_COLORS[Terrain.GRASS].to_html(false))
	for terrain: int in [Terrain.WATER_DEEP, Terrain.WATER_SHALLOW, Terrain.SAND, Terrain.GRASS, Terrain.FOREST,
			Terrain.DIRT, Terrain.ROCKY]:
		assert_true(MapModel.TERRAIN_COLORS.has(terrain), "colour for terrain %d" % terrain)


func test_trees_and_rocks_are_dots() -> void:
	var tree: StringName = &""
	var rock: StringName = &""
	for node_id: StringName in ContentDB.node_ids():
		var def: NodeDef = ContentDB.node(node_id)
		if def.tool_kind == &"axe" and tree.is_empty():
			tree = node_id
		elif def.tool_kind == &"pickaxe" and rock.is_empty():
			rock = node_id
	var map: WorldMap = _fx.state.world.map
	map.nodes[Vector2i(5, 5)] = tree
	map.nodes[Vector2i(6, 5)] = rock
	var image: Image = MapModel.terrain_image(map)
	assert_eq(image.get_pixel(5, 5).to_html(false), MapModel.TREE_COLOR.to_html(false), "tree %s" % tree)
	assert_eq(image.get_pixel(6, 5).to_html(false), MapModel.ROCK_COLOR.to_html(false), "rock %s" % rock)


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


func test_layout_moves_overlapping_markers_aside() -> void:
	var cell: int = UiAssets.MARKERS_CELL
	var size: Vector2i = Vector2i(256, 256)
	var at: Vector2i = Vector2i(100, 100)
	var marker_list: Array[Dictionary] = [
		{"kind": MapModel.KIND_NPC, "key": &"trader", "tile": at + Vector2i(1, 0), "label": "Wandering Trader"},
		{"kind": MapModel.KIND_HOME, "key": &"home", "tile": at + Vector2i(0, 2), "label": "Bed"},
		{"kind": MapModel.KIND_PLAYER, "key": &"player_down", "tile": at, "label": "You"},
		{"kind": MapModel.KIND_NPC, "key": &"smith", "tile": Vector2i(30, 200), "label": "Smith"},
	]
	var pixels: Array[Vector2i] = MapModel.layout(marker_list, cell, size)
	assert_eq(pixels.size(), marker_list.size())
	assert_eq(pixels[2], MapModel.marker_position(at, cell, size), "the player keeps its exact place")
	assert_eq(pixels[3], MapModel.marker_position(Vector2i(30, 200), cell, size), "a lone marker stays")
	assert_eq(pixels[1], MapModel.marker_position(at + Vector2i(0, 2), cell, size) + Vector2i(cell + 1, 0),
			"home moves one cell + 1 px to the right of the player")
	for i: int in pixels.size():
		for j: int in range(i + 1, pixels.size()):
			var a: Rect2i = Rect2i(pixels[i], Vector2i(cell, cell))
			var b: Rect2i = Rect2i(pixels[j], Vector2i(cell, cell))
			assert_false(a.intersects(b), "markers %d and %d do not overlap" % [i, j])
	# At the right edge the first nudge (right) is clamped back onto the others: the
	# next free spot is used.
	var edge: Array[Dictionary] = [
		{"kind": MapModel.KIND_HOME, "key": &"home", "tile": Vector2i(255, 128), "label": "Bed"},
		{"kind": MapModel.KIND_PLAYER, "key": &"player_down", "tile": Vector2i(255, 128), "label": "You"},
	]
	var edge_pixels: Array[Vector2i] = MapModel.layout(edge, cell, size)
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


func test_panel_renders_the_map_once_and_moves_markers() -> void:
	_fx.player.found_npcs[&"hermit"] = true
	var panel: MapPanel = MapPanel.new()
	panel.bind(_fx.state)
	var texture: Texture2D = panel.map_view.terrain
	if not assert_not_null(texture):
		panel.free()
		return
	assert_eq(Vector2i(texture.get_size()), Vector2i(48, 48), "1 px per tile")
	assert_eq(panel.map_view.markers(), MapModel.markers(_fx.state, 1))
	assert_eq(panel.legend().size(), 3, "You, Start, Hermit")
	_fx.player.position += Vector2(32, 0)
	panel.bind(_fx.state)
	assert_eq(panel.map_view.terrain, texture, "rendered once per map")
	assert_eq(_marker(panel.map_view.markers(), &"player_up")["tile"], NpcFixture.PLAYER_TILE + Vector2i(2, 0))
	panel.free()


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
