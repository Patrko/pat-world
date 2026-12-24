class_name WorldMap
extends RefCounted
## The generated base layer of a world: terrain, resource nodes, NPC dwellings, the boss
## lairs, the spawn tile and difficulty rings. Produced by WorldGen.generate().
##
## Not serialized: it is rebuilt from the world seed (WorldState.regenerate_map()).
## Treat it as read-only; changes made during play (removed nodes, tilled soil,
## structures) live in WorldState, not here. Tiles are Vector2i in tile units;
## tile (0, 0) is the top-left corner of the map.

const TILE_SIZE: int = 16
## Top rows of a dwelling footprint that are roof overhang: walkable, not solid.
const DWELLING_ROOF_ROWS: int = 1

## Size in tiles.
var width: int = 0
var height: int = 0
## Terrain id (Terrain.*) per tile, row-major: index = y * width + x.
var terrain: PackedByteArray = PackedByteArray()
## Tile -> resource node id (NodeTypes.*). Tiles without a node are absent.
var nodes: Dictionary[Vector2i, StringName] = {}
## Dwelling id (WorldGen.DWELLING_NPCS; version 1 maps have no ranger) -> footprint in tiles (3 x 3). The door is
## on the south side; see entrance_tile(). Only the bottom rows block (see
## dwelling_solid_rect()): the top DWELLING_ROOF_ROWS rows are roof overhang that bodies
## walk under (the view draws the dwelling over them).
var dwellings: Dictionary[StringName, Rect2i] = {}
## Lair id (WorldGen.LAIR_IDS; version 1 maps only have the troll's) -> footprint in
## tiles. A lair that could not be placed is absent. See lair_rect().
var lairs: Dictionary[StringName, Rect2i] = {}
## Tile the player spawns on.
var spawn_tile: Vector2i = Vector2i.ZERO
## Difficulty ring 0..3 per tile (distance from spawn), row-major like `terrain`.
var ring: PackedByteArray = PackedByteArray()

## Seed and world generation version (WorldGen.VERSION_*) the map was generated from.
var world_seed: int = 0
var gen_version: int = 0
## Generation attempts used (1 = the first try met every constraint).
var attempts: int = 0
## Constraints the map does not meet; empty for a valid map. Only non-empty when every
## attempt failed (WorldGen then logs an error and returns the best attempt).
var problems: PackedStringArray = PackedStringArray()

## The tiles of is_solid_footprint(): a cache of `dwellings` and `lairs`, made for this many of
## them. (A generated map never changes; hand-made test maps get more of them.)
var _solid: Dictionary[Vector2i, bool] = {}
var _solid_of: Vector2i = Vector2i(-1, -1)


func _init(p_width: int = 0, p_height: int = 0) -> void:
	width = maxi(p_width, 0)
	height = maxi(p_height, 0)
	terrain.resize(width * height) # zero-filled: Terrain.WATER_DEEP
	ring.resize(width * height)


func in_bounds(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < width and t.y < height


## Row-major index of an in-bounds tile.
func index_of(t: Vector2i) -> int:
	return t.y * width + t.x


## Terrain id at `t`; Terrain.WATER_DEEP outside the map.
func terrain_at(t: Vector2i) -> int:
	if not in_bounds(t):
		return Terrain.WATER_DEEP
	return terrain[t.y * width + t.x]


## Resource node id at `t`, or &"" when there is none.
func node_at(t: Vector2i) -> StringName:
	if nodes.has(t):
		return nodes[t]
	return &""


## Difficulty ring 0..3 at `t`; -1 outside the map.
func ring_at(t: Vector2i) -> int:
	if not in_bounds(t):
		return -1
	return ring[t.y * width + t.x]


## Footprint of lair `id`; an empty Rect2i when the map does not have it.
func lair_rect(id: StringName) -> Rect2i:
	return lairs.get(id, Rect2i())


## True when `t` is inside a lair footprint.
func is_lair(t: Vector2i) -> bool:
	for id: StringName in lairs:
		if lairs[id].has_point(t):
			return true
	return false


## True when `t` is inside a dwelling (roof row included) or a lair footprint. Nothing
## can be built there; for what blocks movement see is_solid_footprint().
func is_footprint(t: Vector2i) -> bool:
	if is_lair(t):
		return true
	for npc: StringName in dwellings:
		if dwellings[npc].has_point(t):
			return true
	return false


## True when `t` is in the solid part of a dwelling (dwelling_solid_rect()) or in a lair
## footprint: blocks bodies, sight and projectiles.
func is_solid_footprint(t: Vector2i) -> bool:
	return solid_footprints().has(t)


## Every tile of is_solid_footprint(), as a set. Read-only.
func solid_footprints() -> Dictionary[Vector2i, bool]:
	if _solid_of.x != dwellings.size() or _solid_of.y != lairs.size():
		_solid_of = Vector2i(dwellings.size(), lairs.size())
		_solid = {}
		var rects: Array[Rect2i] = []
		rects.assign(lairs.values())
		for npc: StringName in dwellings:
			rects.append(dwelling_solid_rect(dwellings[npc]))
		for rect: Rect2i in rects:
			for y: int in range(rect.position.y, rect.end.y):
				for x: int in range(rect.position.x, rect.end.x):
					_solid[Vector2i(x, y)] = true
	return _solid


## The part of dwelling `footprint` that blocks: all of it but the top DWELLING_ROOF_ROWS
## rows (3 x 3 -> the bottom 3 x 2).
static func dwelling_solid_rect(footprint: Rect2i) -> Rect2i:
	var roof: int = mini(DWELLING_ROOF_ROWS, footprint.size.y)
	return Rect2i(footprint.position + Vector2i(0, roof), footprint.size - Vector2i(0, roof))


## Land, no movement-blocking node, and not in a solid footprint (is_solid_footprint()).
## Base layer only: ignores WorldState tile overrides and structures.
func is_walkable(t: Vector2i) -> bool:
	if not Terrain.is_land(terrain_at(t)):
		return false
	if nodes.has(t) and NodeTypes.blocks_movement(nodes[t]):
		return false
	return not is_solid_footprint(t)


## is_walkable() for every tile as a row-major byte array (1 = walkable), for flood
## fills and other whole-map passes.
func walkable_mask() -> PackedByteArray:
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(width * height)
	for i: int in terrain.size():
		if terrain[i] >= Terrain.SAND and terrain[i] != Terrain.LAVA: # Terrain.is_land()
			mask[i] = 1
	var blocks: Dictionary[StringName, bool] = {}
	for t: Vector2i in nodes:
		var id: StringName = nodes[t]
		if not blocks.has(id):
			blocks[id] = NodeTypes.blocks_movement(id)
		if blocks[id] and in_bounds(t):
			mask[t.y * width + t.x] = 0
	var rects: Array[Rect2i] = []
	for npc: StringName in dwellings:
		rects.append(dwelling_solid_rect(dwellings[npc]))
	rects.append_array(lairs.values())
	for rect: Rect2i in rects:
		for y: int in range(maxi(rect.position.y, 0), mini(rect.end.y, height)):
			for x: int in range(maxi(rect.position.x, 0), mini(rect.end.x, width)):
				mask[y * width + x] = 0
	return mask


## The tile just south of the middle of a footprint's bottom edge: where the player
## stands to enter a dwelling or a lair.
static func entrance_tile(footprint: Rect2i) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(footprint.position.x + footprint.size.x / 2, footprint.end.y)


## Pixel position of the centre of tile `t`.
static func tile_to_world(t: Vector2i) -> Vector2:
	return Vector2(t * TILE_SIZE) + Vector2(TILE_SIZE, TILE_SIZE) * 0.5


## Tile containing pixel position `p`.
static func world_to_tile(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE_SIZE), floori(p.y / TILE_SIZE))
