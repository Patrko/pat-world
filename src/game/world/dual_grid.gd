class_name DualGrid
extends RefCounted
## Dual-grid terrain layout: which tile goes in which display cell of each transition
## layer, and which world tiles can show their own base tile. Pure (no nodes); used by
## WorldView.
##
## A display cell (i, j) sits half a tile up-left of world tile (i, j): it covers the
## point where world tiles TL (i-1, j-1), TR (i, j-1), BL (i-1, j) and BR (i, j) meet,
## so display cells run 0..width x 0..height. Tiles outside the map count as deep water
## (the ocean around the island).
##
## Materials form a tree rooted at shallow water, drawn as one layer per edge in
## LAYER_* order:
##   shallow <- deep
##           <- sand <- grass <- dirt
##                            <- forest
##                            <- rocky
##                            <- snow
##                            <- ash <- basalt <- lava
## A layer's corner bit is set when that corner's material is the layer's upper
## material or a material above it in the tree, so a rocky corner sets the sand and
## grass bits but not the dirt, forest, snow or deep bits. Siblings (deep and sand; dirt,
## forest, rocky, snow and ash) never cover each other's corners: the later layer only overlaps
## the earlier one by its edge wobble, else the parent shows between them. Mask bits
## match terrain.json: TL = 1, TR = 2, BL = 4, BR = 8.
##
## The transition art only looks right drawn over the layer below it, so near any
## border the layers stack fully: an "edge" tile (one whose 3x3 neighbourhood is not all
## the same material) shows shallow water underneath, and every layer draws each display
## cell touching an edge tile whose mask is not 0 (mask 15 = the plain upper material).
## An "interior" tile shows its own base tile; no layer draws over it except plain cells
## of its own material.

## Transition layers in draw order (also the bit index in tile_code()).
const LAYER_DEEP: int = 0
const LAYER_SAND: int = 1
const LAYER_GRASS: int = 2
const LAYER_DIRT: int = 3
const LAYER_FOREST: int = 4
const LAYER_ROCKY: int = 5
const LAYER_SNOW: int = 6
const LAYER_ASH: int = 7
const LAYER_BASALT: int = 8
const LAYER_LAVA: int = 9
const LAYER_COUNT: int = 10

const TL: int = 1
const TR: int = 2
const BL: int = 4
const BR: int = 8
const FULL: int = 15


## What layout() computed for a map.
class Layout:
	extends RefCounted
	## Per layer (LAYER_*): packed [i, j, mask] triples of the display cells to draw,
	## mask 1..15, row-major.
	var layers: Array[PackedInt32Array] = []
	## Per world tile, row-major: 1 when the tile and its 8 neighbours have the same
	## tile code, so it can show its own base tile.
	var interior: PackedByteArray = PackedByteArray()


## Bit k set when a tile of `terrain` counts as the upper material of layer k.
static func tile_code(terrain: int) -> int:
	match terrain:
		Terrain.WATER_DEEP:
			return 0b0000000001
		Terrain.SAND:
			return 0b0000000010
		Terrain.GRASS:
			return 0b0000000110
		Terrain.DIRT:
			return 0b0000001110
		Terrain.FOREST:
			return 0b0000010110
		Terrain.ROCKY:
			return 0b0000100110
		Terrain.SNOW:
			return 0b0001000110
		Terrain.ASH:
			return 0b0010000110
		Terrain.BASALT:
			return 0b0110000110
		Terrain.LAVA:
			return 0b1110000110
	return 0


## Mask of `layer` for a display cell whose corners have these tile codes.
static func mask_of(tl: int, tr: int, bl: int, br: int, layer: int) -> int:
	return ((tl >> layer) & 1) | (((tr >> layer) & 1) << 1) | (((bl >> layer) & 1) << 2) \
			| (((br >> layer) & 1) << 3)


static func layout_of(map: WorldMap) -> Layout:
	return layout(map.terrain, map.width, map.height)


## The layout for a row-major terrain byte array of `width` x `height`.
static func layout(terrain: PackedByteArray, width: int, height: int) -> Layout:
	var out: Layout = Layout.new()
	# Packed arrays are copy-on-write: fill locals and store them at the end, never write
	# through out.layers[k] or out.interior[i] (each write would copy the whole array).
	var deep: PackedInt32Array = PackedInt32Array()
	var sand: PackedInt32Array = PackedInt32Array()
	var grass: PackedInt32Array = PackedInt32Array()
	var dirt: PackedInt32Array = PackedInt32Array()
	var forest: PackedInt32Array = PackedInt32Array()
	var rocky: PackedInt32Array = PackedInt32Array()
	var snow: PackedInt32Array = PackedInt32Array()
	var ash: PackedInt32Array = PackedInt32Array()
	var basalt: PackedInt32Array = PackedInt32Array()
	var lava: PackedInt32Array = PackedInt32Array()
	if width <= 0 or height <= 0 or terrain.size() < width * height:
		out.layers = [deep, sand, grass, dirt, forest, rocky, snow, ash, basalt, lava]
		return out
	# Tile codes and edge flags with a one-tile border (deep water), so every display
	# cell reads its 4 corners without bounds checks: tile (x, y) is at
	# (y + 1) * pw + x + 1, and display cell (i, j) has its TL corner at j * pw + i.
	var codes: PackedInt32Array = PackedInt32Array()
	for t: int in Terrain.ALL_COUNT:
		codes.append(tile_code(t))
	var outside: int = tile_code(Terrain.WATER_DEEP)
	var pw: int = width + 2
	var padded: PackedInt32Array = PackedInt32Array()
	padded.resize(pw * (height + 2))
	padded.fill(outside)
	for y: int in height:
		var src: int = y * width
		var dst: int = (y + 1) * pw + 1
		for x: int in width:
			var t: int = terrain[src + x]
			padded[dst + x] = codes[t] if t < Terrain.ALL_COUNT else 0
	# Pass 1: a display cell with mixed corners makes all 4 corners edge tiles.
	var edge: PackedByteArray = PackedByteArray()
	edge.resize(padded.size())
	for j: int in height + 1:
		var top: int = j * pw
		var bottom: int = top + pw
		for i: int in width + 1:
			var tl: int = padded[top + i]
			if tl != padded[top + i + 1] or tl != padded[bottom + i] or tl != padded[bottom + i + 1]:
				edge[top + i] = 1
				edge[top + i + 1] = 1
				edge[bottom + i] = 1
				edge[bottom + i + 1] = 1
	# Pass 2: every display cell touching an edge tile, every layer with a mask.
	for j: int in height + 1:
		var top: int = j * pw
		var bottom: int = top + pw
		for i: int in width + 1:
			if edge[top + i] == 0 and edge[top + i + 1] == 0 and edge[bottom + i] == 0 \
					and edge[bottom + i + 1] == 0:
				continue
			var tl: int = padded[top + i]
			var tr: int = padded[top + i + 1]
			var bl: int = padded[bottom + i]
			var br: int = padded[bottom + i + 1]
			var any: int = tl | tr | bl | br
			if any & 1:
				deep.append(i)
				deep.append(j)
				deep.append(mask_of(tl, tr, bl, br, LAYER_DEEP))
			if any & 2:
				sand.append(i)
				sand.append(j)
				sand.append(mask_of(tl, tr, bl, br, LAYER_SAND))
			if any & 4:
				grass.append(i)
				grass.append(j)
				grass.append(mask_of(tl, tr, bl, br, LAYER_GRASS))
			if any & 8:
				dirt.append(i)
				dirt.append(j)
				dirt.append(mask_of(tl, tr, bl, br, LAYER_DIRT))
			if any & 16:
				forest.append(i)
				forest.append(j)
				forest.append(mask_of(tl, tr, bl, br, LAYER_FOREST))
			if any & 32:
				rocky.append(i)
				rocky.append(j)
				rocky.append(mask_of(tl, tr, bl, br, LAYER_ROCKY))
			if any & 64:
				snow.append(i)
				snow.append(j)
				snow.append(mask_of(tl, tr, bl, br, LAYER_SNOW))
			if any < 128:
				continue
			ash.append(i)
			ash.append(j)
			ash.append(mask_of(tl, tr, bl, br, LAYER_ASH))
			if any & 256:
				basalt.append(i)
				basalt.append(j)
				basalt.append(mask_of(tl, tr, bl, br, LAYER_BASALT))
			if any & 512:
				lava.append(i)
				lava.append(j)
				lava.append(mask_of(tl, tr, bl, br, LAYER_LAVA))
	out.layers = [deep, sand, grass, dirt, forest, rocky, snow, ash, basalt, lava]
	var interior: PackedByteArray = PackedByteArray()
	interior.resize(width * height)
	for y: int in height:
		var row: int = (y + 1) * pw + 1
		var dst: int = y * width
		for x: int in width:
			interior[dst + x] = 1 - edge[row + x]
	out.interior = interior
	return out
