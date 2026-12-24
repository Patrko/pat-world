class_name Campfires
extends RefCounted
## Campfires that burn or are out (SPEC 11.7). Static; the functions that change state say so.
##
## A campfire (StructureDef.work WORK_FIRE) burns until rain falls on it: one that is not under
## shelter (Weather.is_rained_on) goes out, `campfire_out` {tile}, and its structure entry gets
## KEY_OUT. Then it gives no light, no warmth and cooks nothing. The interact key lights it
## again with one RELIGHT_ITEM, `campfire_lit` {tile} for that player, once the rain is over or
## a roof is above it. A brazier always burns.

const RELIGHT_ITEM: StringName = &"wood"
## What the interact key says on one that is out.
const VERB_RELIGHT: String = "Light (1 wood)"


## True when a campfire on `tile` is out. Pure.
static func is_out(world: WorldState, tile: Vector2i) -> bool:
	return world.structure_int(tile, WorldState.KEY_OUT) > 0


## Changes state.
static func put_out_in_rain(state: GameState) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	for tile: Vector2i in state.world.working_structures(StructureDef.WORK_FIRE):
		if not is_out(state.world, tile) and Weather.is_rained_on(state, tile):
			state.world.structures[tile][WorldState.KEY_OUT] = 1
			events.append(GameEvent.new(&"campfire_out", {"tile": tile}))
	return events


## "" when `player` can light the campfire on `tile` again, else the reason. Pure.
static func check_relight(state: GameState, player: PlayerState, tile: Vector2i) -> String:
	if Weather.is_rained_on(state, tile):
		return "too wet, it needs a roof"
	if not player.inventory.has(RELIGHT_ITEM):
		return "needs wood"
	return ""


## Changes state.
static func relight(state: GameState, player: PlayerState, tile: Vector2i) -> Array[GameEvent]:
	player.inventory.remove(RELIGHT_ITEM, 1)
	state.world.structures[tile].erase(WorldState.KEY_OUT)
	return [GameEvent.new(&"campfire_lit", {"tile": tile}, player.id),
			GameEvent.new(&"inventory_changed", {}, player.id)]
