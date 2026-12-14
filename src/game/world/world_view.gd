class_name WorldView
extends Node2D
## Draws a generated WorldMap. View only: reads the map, never changes game state.
## Instantiate world_view.tscn, add it to the tree, then call build(map).
##
## Layers, bottom to top (children of world_view.tscn):
## - Ground: base tiles on the normal grid: animated deep/shallow water, and for land
##   away from borders sand and grass/forest/rocky variants picked by a stable hash of
##   the tile. Land tiles at a border show water here (see DualGrid).
## - SandEdge, GrassEdge: dual-grid transition layers, offset by half a tile (DualGrid);
##   near borders they also draw the plain upper material (mask 15).
## - Dirt: plain dirt tiles on the normal grid (dirt counts as grass for transitions).
## - ForestEdge, RockyEdge: dual-grid transition layers.
## - GroundOverrides: tiles that replace the generated ground (tilled soil, later).
## - Entities: y-sorted. Resource nodes, NPC dwellings and the troll lair as sprites;
##   player, NPC and enemy views go here too (entities_root) so they sort with them.
##
## Every entity sorts by its position: the ground point where it meets the floor.
## Blocking nodes, dwellings and the lair sort at the bottom edge of their tile or
## footprint (where a character's feet would be when standing just in front); nodes
## you can walk over (fiber grass, clay, stumps) sort at the top edge of their tile, so a
## character standing on them is drawn in front. Sprites stand bottom-centre on that
## tile or footprint (the art's anchor convention), at integer positions.

## Node visuals for set_node_visual().
const NODE_NORMAL: StringName = &"normal"
const NODE_STUMP: StringName = &"stump"
const NODE_PICKED: StringName = &"picked"
const NODE_GONE: StringName = &"gone"

const ART: String = "res://assets/placeholder/"
## Resource node id -> sprite.
const NODE_ART: Dictionary = {
	&"oak_tree": ART + "nodes/oak_tree.png",
	&"pine_tree": ART + "nodes/pine_tree.png",
	&"rock": ART + "nodes/rock_small.png",
	&"copper_rock": ART + "nodes/ore_copper.png",
	&"iron_rock": ART + "nodes/ore_iron.png",
	&"berry_bush": ART + "nodes/berry_bush.png",
	&"fiber_grass": ART + "nodes/fiber_grass.png",
	&"clay": ART + "nodes/clay_patch.png",
}
## Depleted node visual -> sprite.
const DEPLETED_ART: Dictionary = {
	NODE_STUMP: ART + "nodes/stump.png",
	NODE_PICKED: ART + "nodes/berry_bush_picked.png",
}
## Depleted node visual -> whether a character can stand on it, which decides the sort
## point (matches depleted_blocks of the nodes in data/nodes/).
const DEPLETED_WALKABLE: Dictionary = {
	NODE_STUMP: true,
	NODE_PICKED: false,
}
## NPC id -> dwelling sprite (drawn over the whole footprint).
const DWELLING_ART: Dictionary = {
	&"hermit": ART + "structures/hermit_cabin.png",
	&"smith": ART + "structures/smith_camp.png",
	&"farmer": ART + "structures/farmer_homestead.png",
}
const LAIR_ART: String = ART + "structures/troll_lair.png"

const TILE: int = WorldMap.TILE_SIZE
const HALF_TILE: int = WorldMap.TILE_SIZE >> 1

## Parent for everything that y-sorts with characters. Add player/enemy views here.
var entities_root: Node2D = null
## The map last built, or null.
var map: WorldMap = null
## Wall time of the last build() in milliseconds (includes the first tile map update).
var build_msec: float = 0.0

var _ground: TileMapLayer = null
var _dirt: TileMapLayer = null
var _overrides: TileMapLayer = null
## DualGrid.LAYER_* order.
var _edges: Array[TileMapLayer] = []
var _tiles: TerrainTiles = null
var _node_sprites: Dictionary[Vector2i, Sprite2D] = {}
var _structure_sprites: Array[Sprite2D] = []
var _textures: Dictionary[String, Texture2D] = {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_bind()


func _ready() -> void:
	_bind()


## Draws `p_map`, replacing what was drawn before. Characters added to entities_root
## by others stay.
func build(p_map: WorldMap) -> void:
	var start: int = Time.get_ticks_usec()
	_bind()
	clear()
	map = p_map
	_tiles = TerrainTiles.shared()
	for layer: TileMapLayer in _all_layers():
		layer.tile_set = _tiles.tile_set
	var layout: DualGrid.Layout = DualGrid.layout_of(map)
	_build_ground(layout.interior)
	_build_edges(layout.layers)
	_build_entities()
	if is_inside_tree():
		for layer: TileMapLayer in _all_layers():
			layer.update_internals()
	build_msec = float(Time.get_ticks_usec() - start) / 1000.0


## Removes everything build() drew.
func clear() -> void:
	_bind()
	for layer: TileMapLayer in _all_layers():
		layer.clear()
	for sprite: Sprite2D in _node_sprites.values():
		sprite.free()
	for sprite: Sprite2D in _structure_sprites:
		sprite.free()
	_node_sprites.clear()
	_structure_sprites.clear()
	map = null


## Shows the resource node on `tile` as NODE_NORMAL, NODE_STUMP (chopped tree),
## NODE_PICKED (picked berry bush) or NODE_GONE (nothing left).
func set_node_visual(tile: Vector2i, state: StringName) -> void:
	if not _node_sprites.has(tile):
		push_error("WorldView.set_node_visual: no resource node on %s" % tile)
		return
	var sprite: Sprite2D = _node_sprites[tile]
	if state == NODE_GONE:
		sprite.visible = false
		return
	var path: String = ""
	var walkable: bool = false
	if state == NODE_NORMAL:
		var id: StringName = map.node_at(tile)
		path = NODE_ART.get(id, "")
		walkable = not NodeTypes.blocks_movement(id)
	elif DEPLETED_ART.has(state):
		path = DEPLETED_ART[state]
		walkable = DEPLETED_WALKABLE[state]
	else:
		push_error("WorldView.set_node_visual: unknown state %s" % state)
		return
	sprite.visible = true
	_place_on_tile(sprite, _texture(path), tile, walkable)


## Replaces the ground drawn on `tile` with the terrain.json tile `kind` (e.g.
## &"tilled_dry", &"tilled_wet"); &"" restores the generated ground.
func set_ground_tile(tile: Vector2i, kind: StringName) -> void:
	_bind()
	if kind.is_empty():
		_overrides.erase_cell(tile)
		return
	if _tiles == null or not _tiles.coords.has(kind):
		push_error("WorldView.set_ground_tile: unknown tile kind %s" % kind)
		return
	_overrides.set_cell(tile, TerrainTiles.SOURCE_ID, _tiles.coords[kind])


## The sprite of the resource node on `tile` (null when there is none), for effects.
func node_sprite(tile: Vector2i) -> Sprite2D:
	return _node_sprites.get(tile, null)


func _bind() -> void:
	if _ground != null:
		return
	_ground = $Ground as TileMapLayer
	_dirt = $Dirt as TileMapLayer
	_overrides = $GroundOverrides as TileMapLayer
	_edges = [$SandEdge as TileMapLayer, $GrassEdge as TileMapLayer, $ForestEdge as TileMapLayer,
			$RockyEdge as TileMapLayer]
	entities_root = $Entities as Node2D


func _all_layers() -> Array[TileMapLayer]:
	var layers: Array[TileMapLayer] = [_ground, _dirt, _overrides]
	layers.append_array(_edges)
	return layers


## Base tiles: water tiles and interior land tiles show their own (variant) tile; land
## tiles at a border show water, which the transition layers then cover.
func _build_ground(interior: PackedByteArray) -> void:
	var w: int = map.width
	var terrain: PackedByteArray = map.terrain
	var source: int = TerrainTiles.SOURCE_ID
	var dirt_coords: Vector2i = _tiles.dirt
	var edge_ground: Vector2i = _tiles.edge_ground
	for y: int in map.height:
		var row: int = y * w
		for x: int in w:
			var t: int = terrain[row + x]
			var tile: Vector2i = Vector2i(x, y)
			if interior[row + x] == 1 or Terrain.is_water(t):
				_ground.set_cell(tile, source, _tiles.ground_coords(t, tile))
			else:
				_ground.set_cell(tile, source, edge_ground)
			if t == Terrain.DIRT:
				_dirt.set_cell(tile, source, dirt_coords)


func _build_edges(cells: Array[PackedInt32Array]) -> void:
	var source: int = TerrainTiles.SOURCE_ID
	for k: int in DualGrid.LAYER_COUNT:
		var layer: TileMapLayer = _edges[k]
		var list: PackedInt32Array = cells[k]
		for n: int in range(0, list.size(), 3):
			var cell: Vector2i = Vector2i(list[n], list[n + 1])
			layer.set_cell(cell, source, _tiles.edge_coords(k, cell, list[n + 2]))


func _build_entities() -> void:
	for tile: Vector2i in map.nodes:
		var id: StringName = map.nodes[tile]
		if not NODE_ART.has(id):
			push_error("WorldView: no sprite for resource node %s" % id)
			continue
		var sprite: Sprite2D = _new_sprite()
		_place_on_tile(sprite, _texture(NODE_ART[id]), tile, not NodeTypes.blocks_movement(id))
		_node_sprites[tile] = sprite
	for npc: StringName in map.dwellings:
		if not DWELLING_ART.has(npc):
			push_error("WorldView: no sprite for the %s dwelling" % npc)
			continue
		_add_footprint_sprite(_texture(DWELLING_ART[npc]), map.dwellings[npc])
	if map.lair.has_area():
		_add_footprint_sprite(_texture(LAIR_ART), map.lair)


func _new_sprite() -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.centered = false
	entities_root.add_child(sprite)
	return sprite


## Stands `texture` bottom-centre on `tile`; sorts at the tile's top edge when
## `walkable`, else at its bottom edge.
func _place_on_tile(sprite: Sprite2D, texture: Texture2D, tile: Vector2i, walkable: bool) -> void:
	sprite.texture = texture
	var size: Vector2i = Vector2i(texture.get_size())
	var center_x: int = tile.x * TILE + HALF_TILE
	var top_left: Vector2i = Vector2i(center_x - (size.x >> 1), (tile.y + 1) * TILE - size.y)
	var sort_point: Vector2i = Vector2i(center_x, (tile.y if walkable else tile.y + 1) * TILE)
	sprite.position = Vector2(sort_point)
	sprite.offset = Vector2(top_left - sort_point)


## Stands `texture` bottom-centre on `footprint` (tiles), sorting at its bottom edge.
func _add_footprint_sprite(texture: Texture2D, footprint: Rect2i) -> void:
	var sprite: Sprite2D = _new_sprite()
	sprite.texture = texture
	var size: Vector2i = Vector2i(texture.get_size())
	var center_x: int = footprint.position.x * TILE + ((footprint.size.x * TILE) >> 1)
	var top_left: Vector2i = Vector2i(center_x - (size.x >> 1), footprint.end.y * TILE - size.y)
	var sort_point: Vector2i = Vector2i(center_x, footprint.end.y * TILE)
	sprite.position = Vector2(sort_point)
	sprite.offset = Vector2(top_left - sort_point)
	_structure_sprites.append(sprite)


func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		var texture: Texture2D = load(path) as Texture2D
		if texture == null:
			push_error("WorldView: cannot load %s" % path)
			texture = PlaceholderTexture2D.new()
		_textures[path] = texture
	return _textures[path]
