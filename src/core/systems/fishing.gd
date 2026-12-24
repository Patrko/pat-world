class_name Fishing
extends RefCounted
## Fishing (SPEC 11.3), used by FishCommand, FishingSystem and views. Static; the functions
## that change state say so.
##
## With a fishing rod in hand a FishCommand throws the line onto a water tile within
## RANGE_TILES (PlayerState.fishing, fishing_tile). After MIN..MAX_WAIT_TICKS (shorter in
## rain) a fish bites (`fish_bite`): a second FishCommand within BITE_TICKS lands it, one
## roll of the loot table TABLE. Too late: the fish is gone (`fish_escaped`) and the line
## waits for the next one. A FishCommand while nothing bites pulls the line in. Moving, a
## hit, another item in hand, riding, sleeping and fainting end it.

const TABLE: StringName = &"fishing"
const RNG_STREAM: StringName = &"fishing"
const ROD_KIND: StringName = &"fishing_rod"
const RANGE_TILES: int = 5
## 3 to 10 s.
const MIN_WAIT_TICKS: int = 60
const MAX_WAIT_TICKS: int = 200
const RAIN_FACTOR: float = 0.6
## 0.7 s, and a little more for the way from another computer.
const BITE_TICKS: int = 14
const GRACE_TICKS: int = 4
const CATCH_XP: int = 3

const _TILE: float = float(WorldMap.TILE_SIZE)


static func holds_rod(player: PlayerState) -> bool:
	var def: ItemDef = Gathering.held_item(player)
	return def != null and def.tool_kind == ROD_KIND


## True while it rains: fish bite sooner. There is no weather yet; this is the place to ask
## for it.
static func is_raining(_state: GameState) -> bool:
	return false


## The first water tile within RANGE_TILES of `player` in `direction` (zero = its facing)
## that a line can reach, or (-1, -1).
static func water_tile(state: GameState, player: PlayerState, direction: Vector2) -> Vector2i:
	var from: Vector2 = Interaction.feet_center(player.position)
	var step: Vector2 = Combat.direction_or_facing(direction, player.facing) * _TILE * 0.5
	for i: int in range(1, RANGE_TILES * 2 + 1):
		var tile: Vector2i = WorldMap.world_to_tile(from + step * float(i))
		if Collision.is_tile_blocked_flying(state, tile):
			break
		if Terrain.is_water(state.world.terrain_at(tile)) and tile_check(state, player, tile).is_empty():
			return tile
	return Vector2i(-1, -1)


## "" when `player` can throw a line onto `tile`, else the reason. Pure.
static func tile_check(state: GameState, player: PlayerState, tile: Vector2i) -> String:
	if not state.world.map.in_bounds(tile) or not Terrain.is_water(state.world.terrain_at(tile)) \
			or state.world.has_structure_or_floor(tile):
		return "no water there"
	var from: Vector2 = Interaction.feet_center(player.position)
	var center: Vector2 = WorldState.tile_center(tile)
	if from.distance_to(center) > (float(RANGE_TILES) + 0.5) * _TILE:
		return "too far away"
	if not EnemyAI.has_line_of_sight(state, from, center):
		return "something is in the way"
	return ""


## Throws the line: `fishing_started` {tile}. Changes state.
static func start(state: GameState, player: PlayerState, tile: Vector2i) -> GameEvent:
	player.fishing = true
	player.fishing_tile = tile
	player.fishing_bite_ticks = 0
	player.fishing_wait_ticks = roll_wait(state)
	var to: Vector2 = WorldState.tile_center(tile) - Interaction.feet_center(player.position)
	player.facing = Combat.cardinal(to)
	return GameEvent.new(&"fishing_started", {"tile": tile}, player.id)


static func roll_wait(state: GameState) -> int:
	var ticks: int = state.rng.stream(RNG_STREAM).randi_range(MIN_WAIT_TICKS, MAX_WAIT_TICKS)
	return roundi(float(ticks) * RAIN_FACTOR) if is_raining(state) else ticks


## Ends it when `player` is fishing: `fishing_ended` {tile, reason: "caught" / "pulled_in" /
## "moved" / "hit" / "stopped"}. Changes state.
static func stop(player: PlayerState, reason: String) -> Array[GameEvent]:
	if not player.fishing:
		return []
	player.fishing = false
	player.fishing_wait_ticks = 0
	player.fishing_bite_ticks = 0
	return [GameEvent.new(&"fishing_ended", {"tile": player.fishing_tile, "reason": reason}, player.id)]


## Pulls the line in: with a fish on it `fish_caught` {tile, item, count}, `fishing_ended`,
## `items_gained` (source "gather"), `inventory_changed` and XP. Changes state.
static func pull(state: GameState, player: PlayerState) -> Array[GameEvent]:
	if player.fishing_bite_ticks <= 0:
		return stop(player, "pulled_in")
	var events: Array[GameEvent] = []
	var tile: Vector2i = player.fishing_tile
	var ended: Array[GameEvent] = stop(player, "caught")
	var table: LootTableDef = ContentDB.loot_table(TABLE)
	var drops: Array = table.roll(state.rng.stream(RNG_STREAM), Buffs.is_lucky(player)) if table != null else []
	for drop: Array in drops:
		events.append(GameEvent.new(&"fish_caught", {"tile": tile, "item": drop[0], "count": drop[1]}, player.id))
	events.append_array(ended)
	for drop: Array in drops:
		var item_id: StringName = drop[0]
		if item_id != Treasure.MAP_ITEM:
			events.append_array(Stumps.give_all(state, player, [drop], player.position, "gather"))
		elif Treasure.give_map(state, player) > 0:
			events.append(GameEvent.new(&"items_gained", {"items": {String(item_id): 1}, "source": "gather"}, player.id))
			events.append(GameEvent.new(&"inventory_changed", {}, player.id))
	events.append_array(Progression.add_xp(state, player.id, CATCH_XP, Progression.SOURCE_GATHER))
	return events
