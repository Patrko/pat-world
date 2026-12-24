class_name StructureFrames
extends RefCounted
## Which frame of its sheet a structure shows for what the world says about it (SPEC 11.5):
## the pieces that work, hold something or hang on a wall. The other pieces follow
## StructureLooks.frame_for(). Pure and static; reads state, never changes it.
##
## - sprinkler: still, or its three spray frames after sprinkler_watered;
## - beehive: empty, or the bees' loop when honey waits in it;
## - feeding trough: empty or full;
## - spike trap: down, or up after trap_triggered;
## - ballista, cannon: turned to `aim` (0..7, east first, clockwise); the ballista without
##   arrows and any turret that just shot show the "just shot" frames;
## - alarm bell: still, or swinging after alarm_rang;
## - teleporter: its colour, resting without a partner, else its loop;
## - wall torch: the loop for the wall it hangs on;
## - campfire: its flames, or the cold logs when the rain put it out;
## - moon chest: a glint now and then while something is in it.

## What a structure does for a moment after an event (StructureLive keeps the time).
const ACT_NONE: int = 0
const ACT_SPRAY: int = 1
const ACT_TRAP: int = 2
const ACT_SHOT: int = 3
const ACT_RING: int = 4
const ACT_JUMP: int = 5

## Directions of the turret sheets, 45 degrees each from east, clockwise.
const DIRECTIONS: int = 8
## South: where a turret looks until it has seen something.
const AIM_REST: int = 2
## The bell's frames while it swings.
const RING_FRAMES: Array[int] = [1, 0, 2, 0]
## Their light: SKY, a leaf green, RED and STAR of the palette, in the order of the art.
const LINK_COLORS: Array[Color] = [Color("6fd0ff"), Color("5de05a"), Color("ff4d4d"), Color("a050ff")]
const TELEPORTER_COLORS: int = 4
const TELEPORTER_FRAMES: int = 5
const TORCH_LOOP: int = 3
const SIDE_NORTH: int = 0
const SIDE_WEST: int = 1
const SIDE_EAST: int = 2
const MOON_CHEST: StringName = &"moon_chest"
## Loop steps between two glints of a moon chest, and how many one lasts.
const GLINT_EVERY: int = 12
const GLINT_STEPS: int = 2


## True when the frame of a structure with work `def.work` can change without a structure
## event on its tile (StructureLive goes over these every loop step).
static func is_live(world: WorldState, tile: Vector2i, def: StructureDef) -> bool:
	if def == null:
		return false
	if def.work == StructureDef.WORK_HIVE:
		return stock(world, tile) > 0
	if def.work == StructureDef.WORK_TELEPORTER:
		return is_linked(world, tile)
	if def.work == StructureDef.WORK_FIRE:
		return not Campfires.is_out(world, tile)
	if def.id == MOON_CHEST:
		return not is_empty(world, tile)
	return StructureLooks.is_animated(def.id)


## Frame of the structure `def` on `tile`: autotile `mask`, loop `step`, turret `aim` and
## the ACT_* it is in.
static func frame_of(world: WorldState, tile: Vector2i, def: StructureDef, mask: int, step: int,
		aim: int = AIM_REST, act: int = ACT_NONE) -> int:
	match def.work:
		StructureDef.WORK_SPRINKLER:
			return 1 + posmod(step, 3) if act == ACT_SPRAY else 0
		StructureDef.WORK_HIVE:
			return 1 + posmod(step, 2) if stock(world, tile) > 0 else 0
		StructureDef.WORK_TROUGH:
			return 0 if is_empty(world, tile) else 1
		StructureDef.WORK_SPIKES:
			return 1 if act == ACT_TRAP else 0
		StructureDef.WORK_TURRET:
			return turret_frame(aim, act == ACT_SHOT or (def.work_item == &"arrow" and is_empty(world, tile)))
		StructureDef.WORK_ALARM:
			return RING_FRAMES[posmod(step, RING_FRAMES.size())] if act == ACT_RING else 0
		StructureDef.WORK_TELEPORTER:
			return teleporter_frame(Teleporters.link_of(world, tile), is_linked(world, tile), step)
	if def.work == StructureDef.WORK_FIRE and Campfires.is_out(world, tile):
		return 0
	if def.id == MOON_CHEST:
		return 1 if posmod(step, GLINT_EVERY) < GLINT_STEPS and not is_empty(world, tile) else 0
	if def.id == &"wall_torch":
		return torch_side(world, tile) * TORCH_LOOP + StructureLooks.loop_frame(def.id, step, tile)
	return StructureLooks.frame_for(def.id, mask, world.is_door_open(tile), step, tile)


## Honey (or what else a collecting structure makes) waiting on `tile`.
static func stock(world: WorldState, tile: Vector2i) -> int:
	return world.structure_int(tile, WorldState.KEY_STOCK)


## True when the container on `tile` holds nothing (also when it is no container).
static func is_empty(world: WorldState, tile: Vector2i) -> bool:
	var inventory: Inventory = world.container_at(tile)
	if inventory == null:
		return true
	for slot: ItemStack in inventory.slots:
		if slot != null:
			return false
	return true


static func is_linked(world: WorldState, tile: Vector2i) -> bool:
	return Teleporters.partner_of(world, tile) != Structures.NOWHERE


static func turret_frame(aim: int, is_unloaded: bool) -> int:
	return posmod(aim, DIRECTIONS) + (DIRECTIONS if is_unloaded else 0)


## Direction 0..7 of the vector `to_target` (east first, clockwise on the screen).
static func aim_of(to_target: Vector2) -> int:
	if to_target == Vector2.ZERO:
		return AIM_REST
	return posmod(roundi(to_target.angle() / (TAU / float(DIRECTIONS))), DIRECTIONS)


## The pad of colour `link` (there are more links than colours: links 4 and up use the same
## four again, with a mark drawn beside the pad), resting or in its loop.
static func teleporter_frame(link: int, linked: bool, step: int) -> int:
	var color: int = teleporter_color(link)
	if not linked:
		return color * TELEPORTER_FRAMES
	return color * TELEPORTER_FRAMES + 1 + posmod(step, TELEPORTER_FRAMES - 1)


## The colour the pad on `tile` shines in (light, sparks), as its art has it.
static func link_color(world: WorldState, tile: Vector2i) -> Color:
	return LINK_COLORS[teleporter_color(Teleporters.link_of(world, tile))]


static func teleporter_color(link: int) -> int:
	return posmod(link, TELEPORTER_COLORS) if link >= 0 else 0


## The wall a wall torch on `tile` hangs on: the one behind it, else at a side. Also right
## for a tile that has no torch yet.
static func torch_side(world: WorldState, tile: Vector2i) -> int:
	if Building.is_wall_at(world, tile + Vector2i.UP):
		return SIDE_NORTH
	if Building.is_wall_at(world, tile + Vector2i.LEFT):
		return SIDE_WEST
	if Building.is_wall_at(world, tile + Vector2i.RIGHT):
		return SIDE_EAST
	return SIDE_NORTH


## Frame of structure `def` before it stands on `tile` (the ghost, the pop of a new piece,
## the pictures of the build menu).
static func new_frame(world: WorldState, tile: Vector2i, def: StructureDef, mask: int) -> int:
	match def.work:
		StructureDef.WORK_TURRET:
			return turret_frame(AIM_REST, false)
		StructureDef.WORK_TELEPORTER:
			return 0
	if def.id == &"wall_torch" and world != null:
		return torch_side(world, tile) * TORCH_LOOP
	return StructureLooks.frame_for(def.id, mask, false, 0, tile)


## The frame with the lid open, for the containers that have one (-1: the piece has none).
static func open_frame(id: StringName) -> int:
	if id == MOON_CHEST:
		return 2
	return 1 if id in OPENING else -1


## Containers whose second frame is the open lid.
const OPENING: Array[StringName] = [&"chest", &"big_chest", &"barrel"]
