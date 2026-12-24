class_name StructureLive
extends RefCounted
## What placed structures do on the screen between two events (SPEC 11.5): the sprinkler's
## spray after dawn, a trap that shot up, turrets that turn to the nearest enemy and show
## their shot, the swinging bell, the teleporter's glow and colour, and the cracks of
## damaged pieces. WorldView asks it for every frame it draws; the rules of the frames are
## in StructureFrames. View only.
##
## Times are the view's own (seconds); nothing here is saved or sent.

## How long each StructureFrames.ACT_* shows.
const ACT_SECONDS: Dictionary = {
	StructureFrames.ACT_SPRAY: 6.0,
	StructureFrames.ACT_TRAP: 0.6,
	StructureFrames.ACT_SHOT: 0.35,
	StructureFrames.ACT_RING: 3.0,
	StructureFrames.ACT_JUMP: 0.5,
}
## A teleporter without a partner.
const RESTING_TINT: Color = Color(0.72, 0.72, 0.78)
## Mark beside the pad of the links that share a colour with an earlier one.
const MARK_NAME: String = "LinkMark"
const MARK_COLOR: Color = Color("ffd23f")
const MARK_INK: Color = Color("1a1230")

## Seconds left of what the structure on a tile does, and what it is.
var _act_left: Dictionary[Vector2i, float] = {}
var _act_kind: Dictionary[Vector2i, int] = {}
## Where each turret looks (StructureFrames.DIRECTIONS).
var _aims: Dictionary[Vector2i, int] = {}
## Enemies of the running world, or none (the menu backdrop, tests); replace it in tests.
var enemy_positions: Callable = _enemies_now

static var _mark: Texture2D = null


func clear() -> void:
	_act_left.clear()
	_act_kind.clear()
	_aims.clear()


## The ACT_* the structure on `tile` is in.
func act_on(tile: Vector2i) -> int:
	return _act_kind.get(tile, StructureFrames.ACT_NONE)


func aim_on(tile: Vector2i) -> int:
	return _aims.get(tile, StructureFrames.AIM_REST)


func start(tile: Vector2i, act: int) -> void:
	_act_kind[tile] = act
	_act_left[tile] = float(ACT_SECONDS.get(act, 0.0))


## The structures whose look event `e` (already applied to `world`) changed, beyond the ones
## WorldChanges.redraw_for() lists.
func apply_event(world: WorldState, e: GameEvent) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var value: Variant = e.data.get("tile")
	if not value is Vector2i:
		return out
	var tile: Vector2i = value
	match e.type:
		&"sprinkler_watered":
			start(tile, StructureFrames.ACT_SPRAY)
			out.append(tile)
		&"trap_triggered":
			start(tile, StructureFrames.ACT_TRAP)
			out.append(tile)
		&"turret_fired":
			var target: Variant = e.data.get("position")
			if target is Vector2:
				var at: Vector2 = target
				_aims[tile] = StructureFrames.aim_of(at - WorldState.tile_center(tile))
			start(tile, StructureFrames.ACT_SHOT)
			out.append(tile)
		&"alarm_rang":
			start(tile, StructureFrames.ACT_RING)
			out.append(tile)
		&"hive_filled", &"structure_collected", &"container_changed", &"structure_damaged", &"structure_repaired":
			out.append(tile)
		&"teleporter_linked":
			out.append_array(world.working_structures(StructureDef.WORK_TELEPORTER))
		&"structure_placed", &"structure_removed":
			if e.type == &"structure_removed" and not world.structures.has(tile):
				_act_left.erase(tile)
				_act_kind.erase(tile)
				_aims.erase(tile)
			var def: StructureDef = ContentDB.structure(SerialUtil.to_string_name(e.data.get("id")))
			if def != null and def.work == StructureDef.WORK_TELEPORTER:
				out.append_array(world.working_structures(StructureDef.WORK_TELEPORTER))
	return out


## Runs the times on; returns the tiles where something just ended.
func advance(delta: float) -> Array[Vector2i]:
	var ended: Array[Vector2i] = []
	for tile: Vector2i in _act_left:
		_act_left[tile] -= delta
		if _act_left[tile] <= 0.0:
			ended.append(tile)
	for tile: Vector2i in ended:
		_act_left.erase(tile)
		_act_kind.erase(tile)
	return ended


## True when the structure on `tile` has to be looked at every loop step.
func is_live(world: WorldState, tile: Vector2i, def: StructureDef) -> bool:
	return def != null and (_act_kind.has(tile) or def.work == StructureDef.WORK_TURRET \
			or StructureFrames.is_live(world, tile, def))


func frame_of(world: WorldState, tile: Vector2i, def: StructureDef, mask: int, step: int) -> int:
	return StructureFrames.frame_of(world, tile, def, mask, step, aim_on(tile), act_on(tile))


## Turns the turrets of `tiles` to the nearest living enemy in their range.
func turn_turrets(world: WorldState, tiles: Array[Vector2i]) -> void:
	if tiles.is_empty():
		return
	var enemies: PackedVector2Array = enemy_positions.call(world)
	if enemies.is_empty():
		return
	for tile: Vector2i in tiles:
		var def: StructureDef = world.structure_def_at(tile)
		if def == null:
			continue
		var center: Vector2 = WorldState.tile_center(tile)
		var best: float = def.work_radius_tiles * float(WorldMap.TILE_SIZE)
		for at: Vector2 in enemies:
			var distance: float = center.distance_to(at)
			if distance <= best:
				best = distance
				_aims[tile] = StructureFrames.aim_of(at - center)


## What hangs on the structure's sprite besides its frame: cracks, a dimmed teleporter and
## the mark of the links that share a colour.
func dress(sprite: Sprite2D, world: WorldState, tile: Vector2i, def: StructureDef, mask: int) -> void:
	StructureCracks.dress(sprite, def.id, mask,
			StructureCracks.level(Structures.hp_of(world, tile), Structures.max_hp_of(world, tile)))
	var is_pad: bool = def.work == StructureDef.WORK_TELEPORTER
	sprite.self_modulate = RESTING_TINT if is_pad and not StructureFrames.is_linked(world, tile) else Color.WHITE
	_mark_link(sprite, Teleporters.link_of(world, tile) if is_pad else Teleporters.NO_LINK)


## The small star beside the pad for links 4 and up.
func _mark_link(sprite: Sprite2D, link: int) -> void:
	var mark: Sprite2D = sprite.get_node_or_null(MARK_NAME) as Sprite2D
	if link < StructureFrames.TELEPORTER_COLORS:
		if mark != null:
			mark.free()
		return
	if mark == null:
		mark = Sprite2D.new()
		mark.name = MARK_NAME
		mark.centered = false
		mark.texture = mark_texture()
		mark.position = Vector2(3, -6)
		sprite.add_child(mark)


## A 5x5 gold diamond with an ink rim.
static func mark_texture() -> Texture2D:
	if _mark == null:
		var image: Image = Image.create_empty(5, 5, false, Image.FORMAT_RGBA8)
		for y: int in 5:
			for x: int in 5:
				var from_center: int = absi(x - 2) + absi(y - 2)
				if from_center <= 2:
					image.set_pixel(x, y, MARK_COLOR if from_center <= 1 else MARK_INK)
		_mark = ImageTexture.create_from_image(image)
	return _mark


static func _enemies_now(world: WorldState) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var state: GameState = GameServer.state
	if state == null or state.world != world:
		return out
	for enemy: EntityState in Enemies.living(state):
		out.append(Enemies.body_center(enemy))
	return out
