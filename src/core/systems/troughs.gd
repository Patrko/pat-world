class_name Troughs
extends RefCounted
## Feeding troughs (SPEC 11.5): a container players fill with food; tamed animals within its
## work_radius_tiles eat from it.


## Takes one piece of the first food of `foods` that a trough in reach of `position` (pixels)
## holds: troughs row by row, and in each the foods in the given order. Returns the item id,
## or &"" when there is none. Adds `container_changed` {tile} to `events`. Changes state.
static func take_food(state: GameState, position: Vector2, foods: Array[StringName], events: Array[GameEvent]) -> StringName:
	var world: WorldState = state.world
	for tile: Vector2i in world.working_structures(StructureDef.WORK_TROUGH):
		if not Structures.is_working_near(world, tile, StructureDef.WORK_TROUGH, position):
			continue
		var container: Inventory = world.container_at(tile)
		if container == null:
			continue
		for food: StringName in foods:
			if container.remove(food, 1):
				events.append(GameEvent.new(&"container_changed", {"tile": tile}))
				return food
	return &""


## True when take_food() would find something. Pure.
static func has_food(state: GameState, position: Vector2, foods: Array[StringName]) -> bool:
	for tile: Vector2i in state.world.working_structures(StructureDef.WORK_TROUGH):
		if not Structures.is_working_near(state.world, tile, StructureDef.WORK_TROUGH, position):
			continue
		var container: Inventory = state.world.container_at(tile)
		for food: StringName in foods:
			if container != null and container.has(food):
				return true
	return false
