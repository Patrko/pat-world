class_name Structures
extends RefCounted
## What happens to things that were built (SPEC 11.5): placing, taking away, damage,
## destruction and repair. The functions change state and return the events, unless they say
## they are pure. Building has the rules for where something may be placed.
##
## Layers: a tile can hold a floor, an object and a roof. Taking away goes from the top: roof,
## then object, then floor (top_layer).
##
## Health: only objects can be damaged. A structure at full health has no KEY_HP; damage()
## writes it, repair() removes it again. A destroyed structure drops half of the materials
## of its recipe, rounded down for each; a container also drops all it holds.
##
## When a wall goes, what it held falls (fall_without_wall): hangings on its south side and
## roofs with no other wall in range. Each drops as an item, so nothing is lost.
##
## In normal times enemies leave buildings alone; damage() is for what breaks them on
## purpose (a blood moon).

## A repair with one repair_item gives back this part of max_hp (rounded up).
const REPAIR_FRACTION: float = 0.5

const _LAYERS_FROM_TOP: Array[StringName] = [StructureDef.LAYER_ROOF, StructureDef.LAYER_OBJECT, StructureDef.LAYER_FLOOR]


## Puts a new `def`, built by `player_id` (0 = nobody), on `tile`. Returns `structure_placed`
## {tile, id}. Call only when Building.tile_check() is "". Resource node remains on the tile
## are gone for good.
static func place(state: GameState, def: StructureDef, tile: Vector2i, player_id: int) -> GameEvent:
	var world: WorldState = state.world
	if not world.node_id_at(tile).is_empty():
		world.remove_node(tile)
	if def.is_floor():
		world.floors[tile] = def.id
	elif def.is_roof():
		world.roofs[tile] = def.id
	else:
		var entry: Dictionary = WorldState.make_structure_entry(def.id)
		if def.has_owner():
			entry[WorldState.KEY_OWNER] = player_id
		if def.work == StructureDef.WORK_TELEPORTER:
			entry[WorldState.KEY_LINK] = Teleporters.first_link(state.world)
		world.put_structure(tile, entry)
		Pets.on_placed(state, player_id, tile, def.id)
	return GameEvent.new(&"structure_placed", {"tile": tile, "id": def.id}, player_id)


## The layer the hammer takes from `tile`: the topmost one that holds something; &"" when
## there is nothing. Pure.
static func top_layer(world: WorldState, tile: Vector2i) -> StringName:
	for layer: StringName in _LAYERS_FROM_TOP:
		if not id_on_layer(world, tile, layer).is_empty():
			return layer
	return &""


## Id of the structure on layer `layer` of `tile`; &"" when none. Pure.
static func id_on_layer(world: WorldState, tile: Vector2i, layer: StringName) -> StringName:
	match layer:
		StructureDef.LAYER_ROOF:
			return world.roof_at(tile)
		StructureDef.LAYER_OBJECT:
			return world.structure_id_at(tile)
		StructureDef.LAYER_FLOOR:
			return world.floor_at(tile)
	return &""


## Takes the structure on layer `layer` of `tile` away, without giving it to anybody: what it
## held (a chest's contents, the honey in a hive) drops on the tile. Returns
## `structure_removed` {tile, id} with `player_id`, then what fell because of it.
static func take_away(state: GameState, tile: Vector2i, layer: StringName, player_id: int) -> Array[GameEvent]:
	var world: WorldState = state.world
	var id: StringName = id_on_layer(world, tile, layer)
	var def: StructureDef = ContentDB.structure(id)
	var at: Vector2 = WorldMap.tile_to_world(tile)
	match layer:
		StructureDef.LAYER_ROOF:
			world.roofs.erase(tile)
		StructureDef.LAYER_FLOOR:
			world.floors.erase(tile)
		_:
			var container: Inventory = world.container_at(tile)
			var stock: int = world.structure_int(tile, WorldState.KEY_STOCK)
			world.erase_structure(tile)
			if container != null:
				for stack: ItemStack in container.slots:
					if stack != null and stack.count > 0:
						GroundItems.spawn(state, stack.item_id, stack.count, at, 0, stack.data)
			if stock > 0 and def != null and not def.work_item.is_empty():
				GroundItems.spawn(state, def.work_item, stock, at)
	var events: Array[GameEvent] = [GameEvent.new(&"structure_removed", {"tile": tile, "id": id}, player_id)]
	if def != null and def.is_wall():
		events.append_array(fall_without_wall(state, tile))
	return events


## What the wall that stood on `tile` held up comes down (class comment): each piece is
## removed (`structure_removed` {tile, id}, global) and lies there as an item.
static func fall_without_wall(state: GameState, tile: Vector2i) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var world: WorldState = state.world
	var below: Vector2i = tile + Vector2i.DOWN
	var hanging: StructureDef = world.structure_def_at(below)
	if hanging != null and hanging.needs_wall:
		events.append_array(take_away(state, below, StructureDef.LAYER_OBJECT, 0))
		GroundItems.spawn(state, hanging.item_id, 1, WorldMap.tile_to_world(below))
	if world.roofs.is_empty():
		return events
	# Only walls this close can hold a roof the lost wall held.
	var span: int = Building.ROOF_SPAN_TILES
	var walls: Array[Vector2i] = []
	for y: int in range(tile.y - span * 2, tile.y + span * 2 + 1):
		for x: int in range(tile.x - span * 2, tile.x + span * 2 + 1):
			if Building.is_wall_at(world, Vector2i(x, y)):
				walls.append(Vector2i(x, y))
	for y: int in range(tile.y - span, tile.y + span + 1):
		for x: int in range(tile.x - span, tile.x + span + 1):
			var roof: Vector2i = Vector2i(x, y)
			if not world.roofs.has(roof) or _has_wall_in_span(walls, roof):
				continue
			var roof_def: StructureDef = ContentDB.structure(world.roof_at(roof))
			events.append_array(take_away(state, roof, StructureDef.LAYER_ROOF, 0))
			if roof_def != null:
				GroundItems.spawn(state, roof_def.item_id, 1, WorldMap.tile_to_world(roof))
	return events


## Health left of the structure on `tile` (0 when there is none), and what it has when new.
## Pure.
static func hp_of(world: WorldState, tile: Vector2i) -> int:
	return world.structure_int(tile, WorldState.KEY_HP, max_hp_of(world, tile))


static func max_hp_of(world: WorldState, tile: Vector2i) -> int:
	var def: StructureDef = world.structure_def_at(tile)
	return 0 if def == null else def.max_hp


static func is_damaged(world: WorldState, tile: Vector2i) -> bool:
	return world.structures.has(tile) and world.structures[tile].has(WorldState.KEY_HP)


## Hits the object on `tile` for `amount`. `source` says what did it, for views (an EnemyDef
## id, &"bomb"...). `structure_damaged` {tile, id, damage, hp_left, max_hp, source} (global);
## at 0 it is destroyed: `structure_destroyed` {tile, id, source} (global), then
## `structure_removed`. No events when nothing stands there or `amount` < 1.
static func damage(state: GameState, tile: Vector2i, amount: int, source: StringName) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var world: WorldState = state.world
	var def: StructureDef = world.structure_def_at(tile)
	if def == null or amount < 1:
		return events
	var hp: int = maxi(hp_of(world, tile) - amount, 0)
	events.append(GameEvent.new(&"structure_damaged", {"tile": tile, "id": def.id, "damage": amount,
			"hp_left": hp, "max_hp": def.max_hp, "source": source}))
	if hp > 0:
		world.structures[tile][WorldState.KEY_HP] = hp
		return events
	events.append(GameEvent.new(&"structure_destroyed", {"tile": tile, "id": def.id, "source": source}))
	events.append_array(take_away(state, tile, StructureDef.LAYER_OBJECT, 0))
	var recipe: RecipeDef = ContentDB.recipe(def.item_id)
	if recipe != null:
		for item_id: StringName in recipe.inputs:
			@warning_ignore("integer_division")
			var count: int = recipe.inputs[item_id] / (2 * recipe.output_count)
			if count > 0:
				GroundItems.spawn(state, item_id, count, WorldMap.tile_to_world(tile))
	return events


## Gives the object on `tile` REPAIR_FRACTION of its health back. `structure_repaired`
## {tile, id, hp_left, max_hp} with `player_id`. Paying is RepairStructureCommand's.
static func repair(state: GameState, tile: Vector2i, player_id: int) -> GameEvent:
	var world: WorldState = state.world
	var def: StructureDef = world.structure_def_at(tile)
	var hp: int = mini(hp_of(world, tile) + ceili(def.max_hp * REPAIR_FRACTION), def.max_hp)
	if hp < def.max_hp:
		world.structures[tile][WorldState.KEY_HP] = hp
	else:
		world.structures[tile].erase(WorldState.KEY_HP)
	return GameEvent.new(&"structure_repaired",
			{"tile": tile, "id": def.id, "hp_left": hp, "max_hp": def.max_hp}, player_id)


## The first tile, row by row, of a structure that does `work` and whose centre is within its
## own work_radius_tiles of `position` (pixels), or NOWHERE. Pure.
static func working_near(world: WorldState, work: StringName, position: Vector2) -> Vector2i:
	for tile: Vector2i in world.working_structures(work):
		if is_working_near(world, tile, work, position):
			return tile
	return NOWHERE


const NOWHERE: Vector2i = Vector2i(-1000000, -1000000)


## True when the structure on `tile` does `work` and reaches `position` (pixels). Pure.
static func is_working_near(world: WorldState, tile: Vector2i, work: StringName, position: Vector2) -> bool:
	var def: StructureDef = world.structure_def_at(tile)
	return def != null and def.work == work \
			and WorldState.tile_center(tile).distance_to(position) <= def.work_radius_tiles * WorldMap.TILE_SIZE


static func _has_wall_in_span(walls: Array[Vector2i], tile: Vector2i) -> bool:
	for wall: Vector2i in walls:
		if maxi(absi(wall.x - tile.x), absi(wall.y - tile.y)) <= Building.ROOF_SPAN_TILES:
			return true
	return false
