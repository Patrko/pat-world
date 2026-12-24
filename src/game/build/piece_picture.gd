class_name PiecePicture
extends Control
## The large picture of a piece in the build menu: its own art at twice the size on a bit of
## grass, as it will stand in the world. Walls, floors and roofs show three joined pieces, a
## door stands in its wall, and what hangs has a wall behind it. Pieces that move, move.

const SCALE: int = 2
const TILE: int = WorldMap.TILE_SIZE
## Grass around the three tiles, in world pixels.
const RIM: Vector2i = Vector2i(3, 1)
## What the picture shows, in world pixels.
const STAGE: Vector2i = Vector2i(3 * TILE + 2 * RIM.x, 2 * TILE + 2 * RIM.y)
const GRASS: Color = Color("58b848")
const GRASS_LO: Color = Color("46a040")
const GRASS_HI: Color = Color("96e650")
## Small tufts, so the ground is no flat colour: [x, y].
const TUFTS: Array[Vector2i] = [Vector2i(5, 7), Vector2i(14, 29), Vector2i(25, 4), Vector2i(35, 31), Vector2i(46, 12),
		Vector2i(48, 26), Vector2i(8, 20)]
## The wall a door of this id stands in.
const DOOR_WALLS: Dictionary[StringName, StringName] = {
	&"fence_gate": &"fence",
	&"stone_door": &"stone_wall",
	&"iron_door": &"iron_wall",
}

var structure_id: StringName = &""
var _time: float = 0.0
var _step: int = 0


func _init() -> void:
	name = "Picture"
	custom_minimum_size = Vector2(STAGE * SCALE)
	size = custom_minimum_size
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true


func show_piece(id: StringName) -> void:
	if id != structure_id:
		structure_id = id
		queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not _moves(structure_id):
		return
	_time += delta
	var step: int = floori(_time / StructureLooks.LOOP_FRAME_SECONDS)
	if step != _step:
		_step = step
		queue_redraw()


static func _moves(id: StringName) -> bool:
	return StructureLooks.is_animated(id) or id == &"sprinkler"


## What is drawn for piece `id`: [structure id, frame, column 0..2, row 0..1, lift in px],
## back to front.
static func parts_of(id: StringName, step: int = 0) -> Array[Array]:
	var out: Array[Array] = []
	var def: StructureDef = ContentDB.structure(id)
	if def == null:
		return out
	var row: Array[int] = [WorldChanges.E, WorldChanges.E | WorldChanges.W, WorldChanges.W]
	if def.is_roof():
		for x: int in 3:
			out.append([&"wall" if id == &"thatch_roof" else &"brick_wall", row[x], x, 1, 0])
		for x: int in 3:
			out.append([id, row[x] | WorldChanges.S, x, 0, TILE >> 1])
			out.append([id, row[x] | WorldChanges.N, x, 1, TILE >> 1])
	elif def.is_floor():
		var joined: bool = StructureLooks.is_joined_floor(id)
		for y: int in 2:
			for x: int in 3:
				out.append([id, row[x] | (WorldChanges.S if y == 0 else WorldChanges.N) if joined else 0, x, y, 0])
	elif StructureLooks.kind_of(id) == StructureLooks.KIND_AUTOTILE:
		for x: int in 3:
			out.append([id, row[x], x, 1, 0])
	elif StructureLooks.kind_of(id) == StructureLooks.KIND_DOOR:
		var wall: StringName = DOOR_WALLS.get(id, &"wall")
		out.append([wall, WorldChanges.E, 0, 1, 0])
		out.append([id, 0, 1, 1, 0])
		out.append([wall, WorldChanges.W, 2, 1, 0])
	else:
		if def.needs_wall:
			for x: int in 3:
				out.append([&"stone_wall", row[x], x, 0, 0])
		out.append([id, _frame(def, step), 1, 1, 0])
	return out


static func _frame(def: StructureDef, step: int) -> int:
	if def.id == &"sprinkler":
		return 1 + posmod(step, 3)
	if def.work == StructureDef.WORK_TELEPORTER:
		return StructureFrames.teleporter_frame(0, true, step)
	if StructureLooks.is_animated(def.id):
		return StructureLooks.loop_frame(def.id, step, Vector2i.ZERO)
	return StructureFrames.new_frame(null, Vector2i.ZERO, def, 0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(STAGE * SCALE)), GRASS)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(SCALE, SCALE))
	for i: int in TUFTS.size():
		var at: Vector2 = Vector2(TUFTS[i])
		draw_rect(Rect2(at, Vector2(1, 2)), GRASS_LO)
		draw_rect(Rect2(at + Vector2(1, -1), Vector2(1, 2)), GRASS_HI if i % 2 == 0 else GRASS_LO)
	for part: Array in parts_of(structure_id, _step):
		_draw_part(part)


func _draw_part(part: Array) -> void:
	var id: StringName = part[0]
	var frame: int = part[1]
	var column: int = part[2]
	var row: int = part[3]
	var lift: int = part[4]
	var texture: Texture2D = null
	var frames: int = 1
	if StructureLooks.has_look(id):
		texture = StructureLooks.texture_at(str(StructureLooks.LOOKS[id]["path"]))
		frames = maxi(int(StructureLooks.LOOKS[id]["frames"]), 1)
	else:
		texture = StructureLooks.texture_at(str(StructureLooks.FLOOR_ART[id]))
		frames = StructureLooks.floor_columns(id)
	@warning_ignore("integer_division")
	var cell: Vector2i = Vector2i(texture.get_width() / frames, texture.get_height())
	var feet: Vector2i = RIM + Vector2i(column * TILE + (TILE >> 1), (row + 1) * TILE - lift)
	draw_texture_rect_region(texture, Rect2(Vector2(feet - Vector2i(cell.x >> 1, cell.y)), Vector2(cell)),
			Rect2(Vector2(frame * cell.x, 0), Vector2(cell)))
