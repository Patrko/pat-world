class_name RoofsView
extends RefCounted
## The roofs (SPEC 11.5), drawn half a tile up over everything in the house. WorldView owns
## it: build() after loading, change() for a tile whose roof came or went, update() once a
## frame with the tile the local player stands on. View only.
##
## Connected roof tiles are one group. The group over the local player fades out in
## FADE_SECONDS, so he sees the room, and back in when he leaves; the others stay.
##
## A roof covers the people under it, not the ones who stand in front of the house: each
## column of a group sorts (y-sort of the entities) at the bottom of its southmost tile. The
## tiles that end at the same row are one node (Strip), drawn once and kept.
##
## A roof is a gable, not a flat lid: each column has a ridge in its middle, and the slope to
## the south, turned from the light, is a little darker.

const DRAW_OFFSET: Vector2 = Vector2(0, -8)
const FADE_SECONDS: float = 0.25
## The shadow under the eaves, on the wall below.
const EAVE_COLOR: Color = Color(Color("1a1230"), 0.32)
const EAVE_PX: int = 3
const FRONT_SHADE: Color = Color(0.92, 0.87, 0.92)
const RIDGE_LIGHT: Color = Color(Color("fff6e0"), 0.6)
const RIDGE_DARK: Color = Color(Color("1a1230"), 0.45)
const TILE: int = WorldMap.TILE_SIZE


## The tiles of one group whose columns end at the same row.
class Strip:
	extends Node2D
	## [texture, region, rect, shade] per tile, rects relative to this node.
	var parts: Array[Array] = []
	var eaves: Array[Rect2] = []
	## The lit edge of the ridge, 1 px high.
	var ridges: Array[Rect2] = []

	func _init() -> void:
		# The lamps in the house do not shine through its roof.
		light_mask = 0

	func _draw() -> void:
		for part: Array in parts:
			var texture: Texture2D = part[0]
			var region: Rect2 = part[1]
			var rect: Rect2 = part[2]
			var shade: Color = part[3]
			draw_texture_rect_region(texture, rect, region, shade)
		for ridge: Rect2 in ridges:
			draw_rect(ridge, RIDGE_LIGHT)
			draw_rect(Rect2(ridge.position + Vector2(0, 1), ridge.size), RIDGE_DARK)
		for eave: Rect2 in eaves:
			draw_rect(eave, EAVE_COLOR)


class Group:
	var tiles: Array[Vector2i] = []
	var strips: Array[Strip] = []
	var alpha: float = 1.0


var _root: Node2D = null
## What is drawn: tile -> roof id.
var _roofs: Dictionary[Vector2i, StringName] = {}
var _group_of: Dictionary[Vector2i, Group] = {}
var _groups: Array[Group] = []
## Tiles whose groups have to be made again.
var _dirty: Dictionary[Vector2i, bool] = {}
## The roof over the player never gets more transparent than this (raised while roofs are
## being built, so he sees where they are).
var least_alpha: float = 0.0


func _init(root: Node2D) -> void:
	_root = root


func clear() -> void:
	for group: Group in _groups:
		_free_strips(group)
	_groups.clear()
	_group_of.clear()
	_roofs.clear()
	_dirty.clear()


## Shows the roofs of `world`; only what differs from the ones shown is drawn again.
func build(world: WorldState) -> void:
	for tile: Vector2i in _roofs:
		if not world.roofs.has(tile):
			_dirty[tile] = true
	for tile: Vector2i in world.roofs:
		if _roofs.get(tile, &"") != world.roofs[tile]:
			_dirty[tile] = true
	flush(world)


## The roof on `tile` came or went; flush() draws it.
func change(tile: Vector2i) -> void:
	_dirty[tile] = true


func has_changes() -> bool:
	return not _dirty.is_empty()


## Draws the groups around the changed tiles again.
func flush(world: WorldState) -> void:
	if _dirty.is_empty():
		return
	# The groups that touch a changed tile, taken apart.
	var loose: Dictionary[Vector2i, float] = {}
	var old: Array[Group] = []
	for tile: Vector2i in _dirty:
		for at: Vector2i in [tile, tile + Vector2i.UP, tile + Vector2i.RIGHT, tile + Vector2i.DOWN,
				tile + Vector2i.LEFT]:
			var group: Group = _group_of.get(at, null)
			if group != null and group not in old:
				old.append(group)
	for group: Group in old:
		for tile: Vector2i in group.tiles:
			_group_of.erase(tile)
			loose[tile] = group.alpha
		_free_strips(group)
		_groups.erase(group)
	for tile: Vector2i in _dirty:
		if world.roofs.has(tile):
			_roofs[tile] = world.roofs[tile]
			if not loose.has(tile):
				loose[tile] = 1.0
		else:
			_roofs.erase(tile)
			loose.erase(tile)
	_dirty.clear()
	# New tiles take the look of the roof they join.
	while not loose.is_empty():
		var first: Vector2i = loose.keys()[0]
		_groups.append(_gather(first, loose))
	for group: Group in _groups:
		if group.strips.is_empty():
			_make_strips(group)


## One frame: fades the group over `player_tile` out and the others in.
func update(player_tile: Vector2i, delta: float) -> void:
	var over: Group = _group_of.get(player_tile, null)
	for group: Group in _groups:
		var target: float = least_alpha if group == over else 1.0
		if group.alpha == target:
			continue
		group.alpha = move_toward(group.alpha, target, delta / FADE_SECONDS)
		_show(group)


## Alpha of the roof on `tile` (1 when there is none).
func alpha_at(tile: Vector2i) -> float:
	var group: Group = _group_of.get(tile, null)
	return 1.0 if group == null else group.alpha


## Whether a roof is drawn on `tile`.
func has_roof(tile: Vector2i) -> bool:
	return _group_of.has(tile)


func group_count() -> int:
	return _groups.size()


## The nodes of the group on `tile` (tests).
func strips_at(tile: Vector2i) -> Array[Strip]:
	var group: Group = _group_of.get(tile, null)
	var none: Array[Strip] = []
	return none if group == null else group.strips


## Connection mask of a roof `id` on `tile` among `roofs`: the same roof on the neighbours.
static func mask_of(roofs: Dictionary[Vector2i, StringName], tile: Vector2i, id: StringName) -> int:
	var mask: int = 0
	for i: int in WorldChanges.DIRS.size():
		if roofs.get(tile + WorldChanges.DIRS[i], &"") == id:
			mask |= 1 << i
	return mask


## First row of the slope to the south in the column of roof tiles that `tile` is in.
static func ridge_row(roofs: Dictionary[Vector2i, StringName], tile: Vector2i) -> int:
	var top: int = tile.y
	while roofs.has(Vector2i(tile.x, top - 1)):
		top -= 1
	var end: int = tile.y
	while roofs.has(Vector2i(tile.x, end + 1)):
		end += 1
	return top + ((end - top + 1) >> 1)


## The group of `first` out of `loose` (which loses its tiles).
func _gather(first: Vector2i, loose: Dictionary[Vector2i, float]) -> Group:
	var group: Group = Group.new()
	group.alpha = loose[first]
	loose.erase(first)
	var open: Array[Vector2i] = [first]
	while not open.is_empty():
		var tile: Vector2i = open.pop_back()
		group.tiles.append(tile)
		_group_of[tile] = group
		for d: Vector2i in WorldChanges.DIRS:
			var next: Vector2i = tile + d
			if loose.has(next):
				group.alpha = minf(group.alpha, loose[next])
				loose.erase(next)
				open.append(next)
	return group


func _make_strips(group: Group) -> void:
	var by_end: Dictionary[int, Strip] = {}
	for tile: Vector2i in group.tiles:
		var end: int = tile.y
		while _roofs.has(Vector2i(tile.x, end + 1)):
			end += 1
		var strip: Strip = by_end.get(end, null)
		if strip == null:
			strip = Strip.new()
			strip.name = "Roof"
			# One pixel past the wall of that row, so the roof lies over it.
			strip.position = Vector2(0, (end + 1) * TILE + 1)
			by_end[end] = strip
			group.strips.append(strip)
		var id: StringName = _roofs[tile]
		var mask: int = mask_of(_roofs, tile, id)
		var at: Vector2 = Vector2(tile * TILE) + DRAW_OFFSET - strip.position
		var region: Rect2 = Rect2(mask * TILE, 0, TILE, TILE)
		var ridge: int = ridge_row(_roofs, tile)
		strip.parts.append([StructureLooks.texture_at(str(StructureLooks.LOOKS[id]["path"])), region,
				Rect2(at, Vector2(TILE, TILE)), FRONT_SHADE if tile.y >= ridge else Color.WHITE])
		if tile.y == ridge and _roofs.has(tile + Vector2i.UP):
			var left: int = 0 if mask & WorldChanges.W != 0 else 1
			var right: int = 0 if mask & WorldChanges.E != 0 else 1
			strip.ridges.append(Rect2(at + Vector2(left, 0), Vector2(TILE - left - right, 1)))
		if mask & WorldChanges.S == 0:
			strip.eaves.append(Rect2(at + Vector2(0, TILE), Vector2(TILE, EAVE_PX)))
	for strip: Strip in group.strips:
		_root.add_child(strip)
	_show(group)


func _show(group: Group) -> void:
	for strip: Strip in group.strips:
		strip.modulate.a = group.alpha
		strip.visible = group.alpha > 0.0


func _free_strips(group: Group) -> void:
	for strip: Strip in group.strips:
		if is_instance_valid(strip):
			strip.free()
	group.strips.clear()
