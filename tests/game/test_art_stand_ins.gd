extends TestCase
## ArtStandIns: all content shows something, whether its own art exists yet or not (a
## missing texture or sheet would log an error, which fails the test).


## A small snow map with every node, the Ranger's cabin and both lairs.
func _snow_map() -> WorldMap:
	var map: WorldMap = WorldMap.new(24, 16)
	map.terrain.fill(Terrain.SNOW)
	for i: int in 24:
		map.terrain[map.index_of(Vector2i(i, 15))] = Terrain.GRASS
	var x: int = 0
	for node_id: StringName in NodeTypes.ids():
		map.nodes[Vector2i(x, 1)] = node_id
		x += 1
	map.dwellings[WorldGen.NPC_RANGER] = Rect2i(2, 5, 3, 3)
	map.lairs[WorldGen.LAIR_TROLL] = Rect2i(8, 5, 2, 2)
	map.lairs[WorldGen.LAIR_ICE_CAVE] = Rect2i(12, 5, 2, 2)
	return map


func test_stand_ins_exist() -> void:
	for path: String in ArtStandIns.FILES:
		assert_true(ResourceLoader.exists(ArtStandIns.FILES[path]), "stand-in for %s" % path)
		assert_true(ResourceLoader.exists(ArtStandIns.file(path)), "file for %s" % path)
	for id: StringName in ArtStandIns.SHEETS:
		assert_eq(ArtStandIns.sheet(ArtStandIns.SHEETS[id]), ArtStandIns.SHEETS[id])
	for key: StringName in ArtStandIns.ITEM_ICONS:
		assert_true(UiAssets.has_item_icon(ArtStandIns.ITEM_ICONS[key]), "stand-in icon for %s" % key)
	for key: StringName in ArtStandIns.MARKERS:
		assert_true(UiAssets.has_map_marker(ArtStandIns.MARKERS[key]), "stand-in marker for %s" % key)
	assert_eq(ArtStandIns.file("res://nowhere.png"), "res://nowhere.png", "unknown files are left alone")


## The Frozen North has its own art since task 26b: every icon, marker, sheet and file is
## there without a stand-in.
func test_frozen_north_uses_its_own_art() -> void:
	for path: String in ["nodes/snowy_pine", "nodes/snowberry_bush", "nodes/snowberry_bush_picked", "nodes/frost_crystal_rock",
			"structures/ranger_cabin", "structures/ice_cave", "structures/lantern", "crops/pumpkin", "fx/ice_boulder"]:
		assert_true(ResourceLoader.exists("%s%s.png" % [ArtStandIns.ART, path]), path)
	for item_id: StringName in ContentDB.item_ids():
		assert_true(UiAssets.has_item_icon(ContentDB.item(item_id).icon), "icon of %s" % item_id)
	for enemy_id: StringName in ContentDB.enemy_ids():
		var id: StringName = ContentDB.enemy(enemy_id).sprite
		assert_true(ResourceLoader.exists("%schars/%s.png" % [ArtStandIns.ART, id]), "sheet of %s" % enemy_id)
	for npc_id: StringName in ContentDB.npc_ids():
		assert_true(ResourceLoader.exists("%schars/%s.png" % [ArtStandIns.ART, ContentDB.npc(npc_id).sheet]), "sheet of %s" % npc_id)
		assert_true(UiAssets.has_map_marker(npc_id), "marker of %s" % npc_id)
	assert_true(UiAssets.has_map_marker(&"ice_cave"), "marker of the ice cave")
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TerrainTiles.TERRAIN_JSON))
	assert_true((info["transitions"] as Dictionary).has("snow_over_grass") and (info["patterns"] as Dictionary).has("snow"), "snow ground")


func test_every_enemy_has_a_sheet() -> void:
	for id: StringName in ContentDB.enemy_ids():
		var def: EnemyDef = ContentDB.enemy(id)
		var sheet: AnimatedCharacter.Sheet = AnimatedCharacter.load_sheet(def.sprite)
		if assert_not_null(sheet, "%s sheet" % id) and def.lair_boss:
			assert_true(sheet.has_action(&"attack_a") and sheet.has_action(&"attack_b"), "%s has both attacks" % id)


func test_every_structure_and_crop_has_a_look() -> void:
	for id: StringName in ContentDB.structure_ids():
		assert_true(StructureLooks.has_look(id) or StructureLooks.floor_source(id) >= 0, "%s look" % id)
	for id: StringName in ContentDB.crop_ids():
		assert_true(WorldView.CROP_ART.has(id), "%s strip" % id)


func test_world_view_draws_the_frozen_north() -> void:
	var map: WorldMap = _snow_map()
	var view: WorldView = (load("res://src/game/world/world_view.tscn") as PackedScene).instantiate() as WorldView
	view.build(map)
	for tile: Vector2i in map.nodes:
		var sprite: Sprite2D = view.node_sprite(tile)
		if assert_not_null(sprite, "%s sprite" % map.nodes[tile]):
			assert_not_null(sprite.texture)
		if ContentDB.node(map.nodes[tile]).depleted_to == NodeDef.DEPLETED_PICKED:
			view.set_node_visual(tile, WorldView.NODE_PICKED)
			assert_not_null(sprite.texture, "picked %s" % map.nodes[tile])
	var snow: TileMapLayer = view.get_node("SnowEdge") as TileMapLayer
	assert_false(snow.get_used_cells().is_empty(), "the snow border is drawn")
	assert_true((view.get_node("Ground") as TileMapLayer).get_cell_source_id(Vector2i(10, 10)) >= 0, "snow ground")
	view.free()
