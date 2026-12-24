class_name WorldView
extends Node2D
## Draws a generated WorldMap. View only: reads the map, never changes game state.
## Instantiate world_view.tscn, add it to the tree, then call build(map).
##
## Layers, bottom to top (children of world_view.tscn):
## - Ground: base tiles on the normal grid, for tiles away from borders: animated
##   deep/shallow water, sand, dirt and grass/forest variants picked by a stable hash of
##   the tile, rocky ground from one large pattern by tile position (TerrainTiles). Tiles
##   at a border show shallow water here, the root of the material tree (see DualGrid).
## - Lava: the lava away from borders; it and LavaEdge glow (unshaded: no night on them).
## - DeepEdge, SandEdge, GrassEdge, DirtEdge, ForestEdge, RockyEdge,
##   SnowEdge, AshEdge, BasaltEdge, LavaEdge: the dual-grid
##   transition layers in DualGrid.LAYER_* order, offset by half a tile; near borders
##   they also draw the plain upper material (mask 15). Deep water animates with the
##   water base tiles.
## - GroundOverrides: tiles that replace the generated ground (tilled soil, dry or wet).
## - Floors: floor-layer structures (wood floor), above the ground, under everything
##   standing on it.
## - Entities: y-sorted. Resource nodes, NPC dwellings, the boss lairs, object-layer
##   structures (StructureLooks: autotiled walls and fences, doors, chests, stations, bed,
##   animated campfire/furnace/torch/lantern) and crops as sprites; player, NPC and enemy views
##   go here too (entities_root) so they sort with them.
##
## With a WorldState (build_world()), the view also draws what changed from the
## generated map: removed resource nodes are left out (WorldState.node_id_at()), and the
## floors, structures, ground overrides and crops of the state are drawn. apply_event()
## then redraws only the tiles an event changed (WorldChanges.redraw_for(): a tile and
## its 4 neighbours for autotiling); the terrain layers are never rebuilt for it.
##
## Roofs lie over the house and fade over the local player (RoofsView `roofs`). What placed
## structures do by themselves, and their cracks, come from StructureLive `live`.
##
## Trees planted by players (WorldState.planted) are drawn like generated ones; until they
## are grown, as one of the growth stages of nodes/sapling.png (PlantedTrees), looked at
## again every SAPLING_CHECK_SECONDS.
##
## Every entity sorts by its position: the ground point where it meets the floor.
## Blocking nodes, dwellings and lairs sort at the bottom edge of their tile or
## footprint (where a character's feet would be when standing just in front); nodes
## you can walk over (fiber grass, clay, stumps) sort at the top edge of their tile, so a
## character standing on them is drawn in front. Sprites stand bottom-centre on that
## tile or footprint (the art's anchor convention), at integer positions. Structures sort
## at the bottom edge of their tile (StructureLooks); crops, which are walked over, at the
## top edge, like the walkable nodes.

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
	&"snowy_pine": ART + "nodes/snowy_pine.png",
	&"snowberry_bush": ART + "nodes/snowberry_bush.png",
	&"frost_crystal_rock": ART + "nodes/frost_crystal_rock.png",
	&"charred_tree": ART + "nodes/charred_tree.png",
	&"obsidian_rock": ART + "nodes/obsidian_rock.png",
	&"sulfur_vent": ART + "nodes/sulfur_vent.png",
	&"fire_flower": ART + "nodes/fire_flower.png",
	&"cactus": ART + "nodes/cactus.png",
	&"meteor_rock": ART + "nodes/meteor_rock.png",
}
## Depleted node visual -> sprite.
const DEPLETED_ART: Dictionary = {
	NODE_STUMP: ART + "nodes/stump.png",
	NODE_PICKED: ART + "nodes/berry_bush_picked.png",
}
## Tree -> its own stump, used once the art exists; DEPLETED_ART's stump until then.
const STUMP_ART: Dictionary = {
	&"oak_tree": ART + "nodes/stump_oak.png",
	&"pine_tree": ART + "nodes/stump_pine.png",
	&"snowy_pine": ART + "nodes/stump_snowy_pine.png",
	&"charred_tree": ART + "nodes/stump_charred.png",
}
## Node id -> its own sprite once picked, instead of DEPLETED_ART's.
const PICKED_ART: Dictionary = {
	&"snowberry_bush": ART + "nodes/snowberry_bush_picked.png",
	&"fire_flower": ART + "nodes/fire_flower_picked.png",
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
	&"ranger": ART + "structures/ranger_cabin.png",
	&"alchemist": ART + "structures/alchemist_tower.png",
	&"fisher": ART + "structures/fisher_hut.png",
}
## Lair id -> sprite (drawn over the whole footprint).
const LAIR_ART: Dictionary = {
	&"lair": ART + "structures/troll_lair.png",
	&"ice_cave": ART + "structures/ice_cave.png",
	&"dragon_nest": ART + "structures/dragon_nest.png",
}
## Crop id -> growth strip (16x16 frames, stage 0 first, ripe last).
const CROP_ART: Dictionary = {
	&"wheat": ART + "crops/wheat.png",
	&"carrot": ART + "crops/carrot.png",
	&"berry_bush": ART + "crops/berry_bush.png",
	&"pumpkin": ART + "crops/pumpkin.png",
}

const SAPLING_CHECK_SECONDS: float = 1.0

const TILE: int = WorldMap.TILE_SIZE
const HALF_TILE: int = WorldMap.TILE_SIZE >> 1

## Parent for everything that y-sorts with characters. Add player/enemy views here.
var entities_root: Node2D = null
## The map last built, or null.
var map: WorldMap = null
## The world state last built with build_world() (read only), or null after build(map).
var world: WorldState = null
## The animals, for the bounds of an animal target (TargetOutline.target_bounds()); set by the
## game scene, null elsewhere.
var animals_view: AnimalsView = null
## Wall time of the last build() in milliseconds (includes the first tile map update).
var build_msec: float = 0.0
## Number of build() calls so far (the terrain layers are rebuilt only there).
var build_count: int = 0
## The roof layer (the game scene calls roofs.update() with the player's tile).
var roofs: RoofsView = null
## Sprays, shots, cracks and the like of the placed structures.
var live: StructureLive = StructureLive.new()

var _ground: TileMapLayer = null
var _lava: TileMapLayer = null
var _overrides: TileMapLayer = null
var _floors: TileMapLayer = null
## DualGrid.LAYER_* order.
var _edges: Array[TileMapLayer] = []
var _tiles: TerrainTiles = null
var _node_sprites: Dictionary[Vector2i, Sprite2D] = {}
## Dwelling and lair sprites.
var _footprint_sprites: Array[Sprite2D] = []
## Object-layer structure sprites by tile.
var _structure_sprites: Dictionary[Vector2i, Sprite2D] = {}
## Tiles of the structures whose frame changes by itself (StructureLive.is_live()) -> id.
var _animated: Dictionary[Vector2i, StringName] = {}
var _crop_sprites: Dictionary[Vector2i, Sprite2D] = {}
var _textures: Dictionary[String, Texture2D] = {}
var _anim_time: float = 0.0
var _anim_step: int = 0
var _sapling_check_left: float = SAPLING_CHECK_SECONDS


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_bind()


func _ready() -> void:
	_bind()


func _process(delta: float) -> void:
	if world != null:
		roofs.flush(world)
		for tile: Vector2i in live.advance(delta):
			refresh_structure(tile)
	if world != null and not world.planted.is_empty():
		_sapling_check_left -= delta
		if _sapling_check_left <= 0.0:
			_sapling_check_left = SAPLING_CHECK_SECONDS
			_refresh_saplings()
	if _animated.is_empty():
		return
	_anim_time += delta
	var step: int = floori(_anim_time / StructureLooks.LOOP_FRAME_SECONDS)
	if step == _anim_step:
		return
	_anim_step = step
	if world == null:
		return
	live.turn_turrets(world, world.working_structures(StructureDef.WORK_TURRET))
	for tile: Vector2i in _animated:
		var def: StructureDef = ContentDB.structure(_animated[tile])
		_structure_sprites[tile].frame = live.frame_of(world, tile, def, 0, step)


## Draws `p_map`, replacing what was drawn before. Characters added to entities_root
## by others stay. With `p_world` (whose map is `p_map`), also draws the world's
## changes: see build_world().
func build(p_map: WorldMap, p_world: WorldState = null) -> void:
	var start: int = Time.get_ticks_usec()
	_bind()
	clear()
	map = p_map
	world = p_world
	build_count += 1
	_tiles = TerrainTiles.shared()
	for layer: TileMapLayer in _all_layers():
		layer.tile_set = _tiles.tile_set
	_floors.tile_set = StructureLooks.floor_tile_set()
	var layout: DualGrid.Layout = DualGrid.layout_of(map)
	_build_ground(layout.interior)
	_build_edges(layout.layers)
	_build_entities()
	if world != null:
		_build_world_changes()
	if is_inside_tree():
		for layer: TileMapLayer in _all_layers():
			layer.update_internals()
		_floors.update_internals()
	build_msec = float(Time.get_ticks_usec() - start) / 1000.0


## Draws `p_world`: its generated map without the resource nodes removed for good
## (WorldState.node_id_at()), plus its floors, structures, ground overrides (tilled
## soil) and crops, so a loaded save draws as it was. Depleted-node looks are set by the
## caller (set_node_visual()). Keep `p_world` current (the running game's state) and
## call apply_event() for its events.
func build_world(p_world: WorldState) -> void:
	build(p_world.map, p_world)


## The running game's world is another object now (a co-op resync): draws `p_world` instead.
## With the same map only what play changes is compared and redrawn (resource nodes,
## structures, floors, tilled soil, crops), in a few milliseconds and without a frame in
## between; sprites of tiles that stay the same keep their node. Depleted-node looks are
## set by the caller again, as after build_world().
func rebind(p_world: WorldState) -> void:
	if p_world.map != map or world == null:
		build_world(p_world)
		return
	world = p_world
	for tile: Vector2i in map.nodes:
		var id: StringName = world.node_id_at(tile)
		if id.is_empty():
			_free_sprite(_node_sprites, tile)
		elif not _node_sprites.has(tile):
			_add_node(tile, id)
		elif not _node_sprites[tile].visible or _node_sprites[tile].texture != _texture(NODE_ART[id]):
			set_node_visual(tile, NODE_NORMAL)
	for tile: Vector2i in _node_sprites.keys():
		if world.node_id_at(tile).is_empty():
			_free_sprite(_node_sprites, tile)
	for tile: Vector2i in world.planted:
		refresh_node(tile)
	for tile: Vector2i in _floors.get_used_cells():
		refresh_floor(tile)
	for tile: Vector2i in _overrides.get_used_cells():
		refresh_ground(tile)
	for tile: Vector2i in _structure_sprites.keys():
		refresh_structure(tile)
	for tile: Vector2i in _crop_sprites.keys():
		refresh_crop(tile)
	_build_world_changes()


## Removes everything build() drew.
func clear() -> void:
	_bind()
	for layer: TileMapLayer in _all_layers():
		layer.clear()
	_floors.clear()
	for sprite: Sprite2D in _node_sprites.values():
		sprite.free()
	for sprite: Sprite2D in _footprint_sprites:
		sprite.free()
	for sprite: Sprite2D in _structure_sprites.values():
		sprite.free()
	for sprite: Sprite2D in _crop_sprites.values():
		sprite.free()
	_node_sprites.clear()
	_footprint_sprites.clear()
	_structure_sprites.clear()
	_animated.clear()
	_crop_sprites.clear()
	roofs.clear()
	live.clear()
	map = null
	world = null


## Redraws what GameServer event `e` changed in `world` (already applied): only the
## tiles WorldChanges.redraw_for() lists. Connect it to GameServer.event. Does nothing
## without a world (build(map) only).
func apply_event(e: GameEvent) -> void:
	if world == null:
		return
	for tile: Vector2i in live.apply_event(world, e):
		refresh_structure(tile)
	if e.type in PlantedTrees.EVENTS and e.data.get("tile") is Vector2i:
		refresh_node(e.data["tile"])
		return
	var redraw: WorldChanges.Redraw = WorldChanges.redraw_for(world, e)
	if redraw.is_empty():
		return
	if e.type == &"structure_placed":
		_drop_removed_node(redraw)
	for tile: Vector2i in redraw.floors:
		refresh_floor(tile)
	for tile: Vector2i in redraw.structures:
		refresh_structure(tile)
	for tile: Vector2i in redraw.roofs:
		roofs.change(tile)
	for tile: Vector2i in redraw.ground:
		refresh_ground(tile)
	for tile: Vector2i in redraw.crops:
		refresh_crop(tile)


## Redraws the object-layer structure on `tile` from `world` (autotile mask from its
## neighbours, door state, animation); removes its sprite when there is none.
func refresh_structure(tile: Vector2i) -> void:
	if world == null:
		return
	var id: StringName = world.structure_id_at(tile)
	if id.is_empty() or not StructureLooks.has_look(id):
		if not id.is_empty():
			push_error("WorldView: no sprite for structure %s" % id)
		_free_sprite(_structure_sprites, tile)
		_animated.erase(tile)
		return
	var def: StructureDef = ContentDB.structure(id)
	var group: StringName = &"" if def == null else def.connect_group
	var mask: int = WorldChanges.connect_mask(world, tile, group)
	var sprite: Sprite2D = _structure_sprites.get(tile, null)
	if sprite == null:
		sprite = _new_sprite()
		_structure_sprites[tile] = sprite
	if def == null:
		StructureLooks.apply(sprite, id, tile, StructureLooks.frame_for(id, mask, false, _anim_step, tile))
		return
	StructureLooks.apply(sprite, id, tile, live.frame_of(world, tile, def, mask, _anim_step))
	live.dress(sprite, world, tile, def, mask)
	if live.is_live(world, tile, def):
		_animated[tile] = id
	else:
		_animated.erase(tile)


## Redraws the floor on `tile` from `world` (erases it when there is none), with its edges
## where it ends.
func refresh_floor(tile: Vector2i) -> void:
	if world == null:
		return
	var id: StringName = world.floor_at(tile)
	var source: int = -1 if id.is_empty() else StructureLooks.floor_source(id)
	if source < 0:
		if not id.is_empty():
			push_error("WorldView: no tile for floor %s" % id)
		_floors.erase_cell(tile)
		return
	_floors.set_cell(tile, source, Vector2i(WorldChanges.floor_mask(world, tile, id), 0))


## Redraws the ground override on `tile` from `world` (tilled soil, dry or wet), or the
## generated ground when it has none.
func refresh_ground(tile: Vector2i) -> void:
	if world == null:
		return
	if world.tile_overrides.has(tile):
		set_ground_tile(tile, Terrain.name_of(world.tile_overrides[tile]))
	else:
		set_ground_tile(tile, &"")


## Redraws the crop on `tile` from `world` at its growth stage; removes its sprite when
## there is none.
func refresh_crop(tile: Vector2i) -> void:
	if world == null:
		return
	if not world.crops.has(tile):
		_free_sprite(_crop_sprites, tile)
		return
	var entry: Dictionary = world.crops[tile]
	var crop_id: StringName = SerialUtil.to_string_name(entry.get("crop_id"))
	var def: CropDef = ContentDB.crop(crop_id)
	if def == null or not CROP_ART.has(crop_id):
		push_error("WorldView: no sprite for crop %s" % crop_id)
		_free_sprite(_crop_sprites, tile)
		return
	var sprite: Sprite2D = _crop_sprites.get(tile, null)
	if sprite == null:
		sprite = _new_sprite()
		_crop_sprites[tile] = sprite
	var texture: Texture2D = _texture(CROP_ART[crop_id])
	@warning_ignore("integer_division")
	var frames: int = maxi(texture.get_width() / TILE, 1)
	sprite.hframes = frames
	sprite.frame = WorldChanges.crop_frame(SerialUtil.to_int(entry.get("stage"), 0), def.stages, frames)
	_place_on_tile(sprite, texture, tile, true, Vector2i(TILE, texture.get_height()))


## Redraws the resource node on `tile` from `world`: planted or removed for good since it was
## drawn (a sapling at its growth stage; a depleted one gets its look from the caller).
func refresh_node(tile: Vector2i) -> void:
	if world == null:
		return
	var id: StringName = world.node_id_at(tile)
	if id.is_empty():
		_free_sprite(_node_sprites, tile)
	elif not _node_sprites.has(tile):
		_add_node(tile, id)
	elif world.is_sapling(tile) or not world.is_node_depleted(tile):
		set_node_visual(tile, NODE_NORMAL)


func _refresh_saplings() -> void:
	for tile: Vector2i in world.planted:
		if world.is_sapling(tile) and _node_sprites.has(tile):
			_node_sprites[tile].frame = PlantedTrees.stage_of(world, tile, _clock_ticks())


## Total ticks of the running game's clock (0 without one: previews).
func _clock_ticks() -> int:
	var state: GameState = GameServer.state
	return state.clock.total_ticks() if state != null else 0


## Id of the resource node on `tile`, planted trees included.
func _node_id(tile: Vector2i) -> StringName:
	return world.node_id_at(tile) if world != null else map.node_at(tile)


## The sprite of the stump of tree `node_id`.
static func stump_art(node_id: StringName) -> String:
	var own: String = STUMP_ART.get(node_id, "")
	return own if not own.is_empty() and ResourceLoader.exists(own) else str(DEPLETED_ART[NODE_STUMP])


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
	sprite.hframes = 1
	if world != null and world.is_sapling(tile):
		_show_sapling(sprite, tile)
		return
	if state == NODE_NORMAL:
		var id: StringName = _node_id(tile)
		path = NODE_ART.get(id, "")
		walkable = not NodeTypes.blocks_movement(id)
	elif DEPLETED_ART.has(state):
		path = DEPLETED_ART[state]
		if state == NODE_PICKED:
			path = PICKED_ART.get(_node_id(tile), path)
		elif state == NODE_STUMP:
			path = stump_art(_node_id(tile))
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


## The sprite of the object-layer structure on `tile` (null when there is none), for
## effects.
func structure_sprite(tile: Vector2i) -> Sprite2D:
	return _structure_sprites.get(tile, null)


## The sprite of the crop on `tile` (null when there is none), for effects.
func crop_sprite(tile: Vector2i) -> Sprite2D:
	return _crop_sprites.get(tile, null)


func _bind() -> void:
	if _ground != null:
		return
	_ground = $Ground as TileMapLayer
	_lava = $Lava as TileMapLayer
	_overrides = $GroundOverrides as TileMapLayer
	_floors = $Floors as TileMapLayer
	_edges = [$DeepEdge as TileMapLayer, $SandEdge as TileMapLayer, $GrassEdge as TileMapLayer,
			$DirtEdge as TileMapLayer, $ForestEdge as TileMapLayer, $RockyEdge as TileMapLayer,
			$SnowEdge as TileMapLayer, $AshEdge as TileMapLayer, $BasaltEdge as TileMapLayer,
			$LavaEdge as TileMapLayer]
	entities_root = $Entities as Node2D
	roofs = RoofsView.new(entities_root)


func _all_layers() -> Array[TileMapLayer]:
	var layers: Array[TileMapLayer] = [_ground, _lava, _overrides]
	layers.append_array(_edges)
	return layers


## Base tiles: interior tiles show their own (variant) tile; tiles at a border show
## shallow water, which the transition layers then cover.
func _build_ground(interior: PackedByteArray) -> void:
	var w: int = map.width
	var terrain: PackedByteArray = map.terrain
	var source: int = TerrainTiles.SOURCE_ID
	var edge_ground: Vector2i = _tiles.edge_ground
	for y: int in map.height:
		var row: int = y * w
		for x: int in w:
			var tile: Vector2i = Vector2i(x, y)
			if interior[row + x] == 1:
				var layer: TileMapLayer = _lava if terrain[row + x] == Terrain.LAVA else _ground
				layer.set_cell(tile, source, _tiles.ground_coords(terrain[row + x], tile))
			else:
				_ground.set_cell(tile, source, edge_ground)


func _build_edges(cells: Array[PackedInt32Array]) -> void:
	var source: int = TerrainTiles.SOURCE_ID
	for k: int in DualGrid.LAYER_COUNT:
		var layer: TileMapLayer = _edges[k]
		var list: PackedInt32Array = cells[k]
		for n: int in range(0, list.size(), 3):
			var cell: Vector2i = Vector2i(list[n], list[n + 1])
			layer.set_cell(cell, source, _tiles.edge_coords(k, cell, list[n + 2]))


func _build_entities() -> void:
	var removed: bool = world != null and not world.removed_nodes.is_empty()
	for tile: Vector2i in map.nodes:
		var id: StringName = world.node_id_at(tile) if removed else map.nodes[tile]
		if id.is_empty():
			continue
		_add_node(tile, id)
	if world != null:
		for tile: Vector2i in world.planted:
			refresh_node(tile)
	for npc: StringName in map.dwellings:
		if not DWELLING_ART.has(npc):
			push_error("WorldView: no sprite for the %s dwelling" % npc)
			continue
		_add_footprint_sprite(_texture(DWELLING_ART[npc]), map.dwellings[npc])
	for lair_id: StringName in map.lairs:
		if not LAIR_ART.has(lair_id):
			push_error("WorldView: no sprite for lair %s" % lair_id)
			continue
		_add_footprint_sprite(_texture(LAIR_ART[lair_id]), map.lairs[lair_id])


## The sprite of resource node `id` on `tile`, in its normal look.
func _add_node(tile: Vector2i, id: StringName) -> void:
	if not NODE_ART.has(id):
		push_error("WorldView: no sprite for resource node %s" % id)
		return
	var sprite: Sprite2D = _new_sprite()
	_node_sprites[tile] = sprite
	if world != null and world.is_sapling(tile):
		_show_sapling(sprite, tile)
		return
	_place_on_tile(sprite, _texture(NODE_ART[id]), tile, not NodeTypes.blocks_movement(id))


## A planted tree that still grows. It can be walked over, so it sorts like the walkable
## nodes.
func _show_sapling(sprite: Sprite2D, tile: Vector2i) -> void:
	var texture: Texture2D = _texture(PlantedTrees.ART)
	sprite.visible = true
	sprite.hframes = PlantedTrees.STAGES
	sprite.frame = PlantedTrees.stage_of(world, tile, _clock_ticks())
	@warning_ignore("integer_division")
	_place_on_tile(sprite, texture, tile, true, Vector2i(texture.get_width() / PlantedTrees.STAGES, texture.get_height()))


## Floors, structures, ground overrides and crops of `world`.
func _build_world_changes() -> void:
	for tile: Vector2i in world.floors:
		refresh_floor(tile)
	for tile: Vector2i in world.structures:
		refresh_structure(tile)
	roofs.build(world)
	for tile: Vector2i in world.tile_overrides:
		refresh_ground(tile)
	for tile: Vector2i in world.crops:
		refresh_crop(tile)


## Frees the sprite of a resource node removed for good (a structure placed on its
## cleared tile) on the tiles of `redraw`.
func _drop_removed_node(redraw: WorldChanges.Redraw) -> void:
	for tile: Vector2i in redraw.floors + redraw.structures + redraw.roofs:
		if _node_sprites.has(tile) and world.node_id_at(tile).is_empty():
			_free_sprite(_node_sprites, tile)


## Frees and forgets the sprite on `tile` in `sprites`, if any.
func _free_sprite(sprites: Dictionary[Vector2i, Sprite2D], tile: Vector2i) -> void:
	var sprite: Sprite2D = sprites.get(tile, null)
	if sprite != null:
		sprite.free()
		sprites.erase(tile)


func _new_sprite() -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.centered = false
	entities_root.add_child(sprite)
	return sprite


## Stands `texture` (or one `cell` of it, for sheets; zero = the whole texture)
## bottom-centre on `tile`; sorts at the tile's top edge when `walkable`, else at its
## bottom edge.
func _place_on_tile(sprite: Sprite2D, texture: Texture2D, tile: Vector2i, walkable: bool,
		cell: Vector2i = Vector2i.ZERO) -> void:
	sprite.scale = Vector2.ONE
	sprite.texture = texture
	var size: Vector2i = cell if cell != Vector2i.ZERO else Vector2i(texture.get_size())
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
	_footprint_sprites.append(sprite)


func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		var texture: Texture2D = load(ArtStandIns.file(path)) as Texture2D
		if texture == null:
			push_error("WorldView: cannot load %s" % path)
			texture = PlaceholderTexture2D.new()
		_textures[path] = texture
	return _textures[path]
