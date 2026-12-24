class_name StructureSystem
extends System
## Structures that work once a day, at dawn (SPEC 11.5; StructureDef.work). Goes only over
## the working ones (WorldState.working_structures()), row by row. The day start is detected
## like FarmingSystem's: WorldState.structure_day follows ClockState.day. Runs after
## FarmingSystem, which dries the soil of the day before.
##
## - sprinkler: tilled soil and crops within work_radius_tiles (a square) are watered.
##   `sprinkler_watered` {tile, tiles: Array[Vector2i]} (global) when there were any;
## - hive: one day more; every work_ticks another work_item waits in it (KEY_STOCK), up to
##   work_power. `hive_filled` {tile, stock} (global).


func tick(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var world: WorldState = state.world
	var today: int = state.clock.day
	if world.structure_day == today:
		return events
	var days: int = today - world.structure_day
	var is_first: bool = world.structure_day < 0 or days < 0
	world.structure_day = today
	if is_first:
		return events
	for tile: Vector2i in world.working_structures(StructureDef.WORK_SPRINKLER):
		var watered: Array[Vector2i] = _sprinkle(world, tile)
		if not watered.is_empty():
			events.append(GameEvent.new(&"sprinkler_watered", {"tile": tile, "tiles": watered}))
	for tile: Vector2i in world.working_structures(StructureDef.WORK_HIVE):
		if _fill_hive(world, tile, days):
			events.append(GameEvent.new(&"hive_filled",
					{"tile": tile, "stock": world.structure_int(tile, WorldState.KEY_STOCK)}))
	return events


## Waters what is around the sprinkler on `tile` and returns the tiles.
static func _sprinkle(world: WorldState, tile: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var def: StructureDef = world.structure_def_at(tile)
	if def == null:
		return out
	var radius: int = floori(def.work_radius_tiles)
	for y: int in range(tile.y - radius, tile.y + radius + 1):
		for x: int in range(tile.x - radius, tile.x + radius + 1):
			var at: Vector2i = Vector2i(x, y)
			if not world.is_tilled(at):
				continue
			world.tile_overrides[at] = Terrain.TILLED_WET
			if world.crops.has(at):
				world.crops[at]["watered"] = true
			out.append(at)
	return out


## Adds `days` to the hive on `tile`; true when it holds more than before.
static func _fill_hive(world: WorldState, tile: Vector2i, days: int) -> bool:
	var def: StructureDef = world.structure_def_at(tile)
	if def == null:
		return false
	var stock: int = world.structure_int(tile, WorldState.KEY_STOCK)
	if stock >= def.work_power:
		return false
	@warning_ignore("integer_division")
	var days_each: int = maxi(def.work_ticks / ClockState.TICKS_PER_DAY, 1)
	var worked: int = world.structure_int(tile, WorldState.KEY_DAYS) + days
	@warning_ignore("integer_division")
	var made: int = mini(worked / days_each, def.work_power - stock)
	var entry: Dictionary = world.structures[tile]
	entry[WorldState.KEY_DAYS] = 0 if stock + made >= def.work_power else worked - made * days_each
	entry[WorldState.KEY_STOCK] = stock + made
	return made > 0
