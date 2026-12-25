class_name ArenaShore
extends RefCounted
## How the map draws the dragon's arena (SPEC 11.6): in the world it is a block of basalt that
## may stand out into the sea; on the map its outer edge gets a shore like the rest of the
## island, and the basalt runs out into ash. Only a picture: the world stays as it is.
## Static and pure, the same for the same map.
##
## The coast is where land and sea around a tile are in balance, moved a little by noise, so
## corners become round and nothing ends in a straight line.

## The balance looks this many tiles to each side.
const REACH: int = 5
## Sea tiles this near to the arena can become land or shallow water.
const OUTSIDE: int = 5
const WOBBLE: float = 0.42
const WOBBLE_FREQUENCY: float = 0.11
## Balance at the coast, up to where the beach goes, and down to where the shallow water goes.
const COAST: float = 0.5
const BEACH: float = 0.62
const SHALLOWS: float = 0.27
## The ash is this many tiles wide, give or take ASH_WOBBLE times the noise.
const ASH_WIDTH: float = 3.0
const ASH_WOBBLE: float = 9.0


## `map`'s terrain as the map draws it, a tile per byte; the same as map.terrain without an arena.
static func terrain_of(map: WorldMap) -> PackedByteArray:
	var out: PackedByteArray = map.terrain.duplicate()
	var nest: Rect2i = map.lair_rect(WorldGen.LAIR_DRAGON_NEST)
	if not nest.has_area():
		return out
	var arena: Rect2i = EmberWastes.arena_rect(nest)
	var area: Rect2i = arena.grow(OUTSIDE).intersection(Rect2i(0, 0, map.width, map.height))
	var balance: PackedFloat32Array = _balance(map, area)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = nest.position.x * 256 + nest.position.y
	noise.frequency = WOBBLE_FREQUENCY
	noise.fractal_octaves = 2
	var i: int = -1
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			i += 1
			var at: int = y * map.width + x
			# Tiles outside the arena on each axis; 0 inside.
			var off: int = maxi(maxi(arena.position.x - x, x - arena.end.x + 1), maxi(arena.position.y - y, y - arena.end.y + 1))
			if off > 0 and not Terrain.is_water(out[at]):
				continue
			var wobble: float = noise.get_noise_2d(x, y)
			var land: float = balance[i] + wobble * WOBBLE * (1.0 - maxf(off, 0.0) / OUTSIDE)
			if land > COAST:
				out[at] = Terrain.SAND if land < BEACH else _ground(arena, x, y, wobble)
			elif land > SHALLOWS:
				out[at] = Terrain.WATER_SHALLOW
			elif off <= 0:
				out[at] = Terrain.WATER_DEEP
	return out


## Ash along the edge of the arena, basalt inside.
static func _ground(arena: Rect2i, x: int, y: int, wobble: float) -> int:
	var dx: int = mini(x - arena.position.x, arena.end.x - 1 - x)
	var dy: int = mini(y - arena.position.y, arena.end.y - 1 - y)
	var inside: float = minf(minf(dx, dy), (dx + dy) * 0.5 - 1.0)
	return Terrain.ASH if inside + wobble * ASH_WOBBLE < ASH_WIDTH else Terrain.BASALT


## Per tile of `area`, row by row: the part of the tiles up to REACH away that is land, 0..1.
static func _balance(map: WorldMap, area: Rect2i) -> PackedFloat32Array:
	# Sums over the rectangles from the top-left corner make every box four look-ups.
	var wide: Rect2i = area.grow(REACH)
	var row: int = wide.size.x + 1
	var sums: PackedInt32Array = PackedInt32Array()
	sums.resize(row * (wide.size.y + 1))
	for y: int in wide.size.y:
		var line: int = 0
		var from: int = (wide.position.y + y) * map.width + wide.position.x
		var is_inside: bool = wide.position.y + y >= 0 and wide.position.y + y < map.height
		for x: int in wide.size.x:
			var column: int = wide.position.x + x
			if is_inside and column >= 0 and column < map.width and map.terrain[from + x] > Terrain.WATER_SHALLOW:
				line += 1
			sums[(y + 1) * row + x + 1] = sums[y * row + x + 1] + line
	var out: PackedFloat32Array = PackedFloat32Array()
	var side: int = REACH * 2 + 1
	var share: float = 1.0 / float(side * side)
	for y: int in area.size.y:
		for x: int in area.size.x:
			var top: int = y * row + x
			var bottom: int = top + side * row
			out.append((sums[bottom + side] - sums[bottom] - sums[top + side] + sums[top]) * share)
	return out
