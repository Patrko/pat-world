class_name Warmth
extends RefCounted
## Cold on snow (SPEC 10.2). Static and pure: reads GameState, never changes it.
##
## A player is cold while its feet are on snow (Terrain.SNOW) and nothing keeps it warm:
## - clothing: the ItemDef.warmth of its equipped items adds up to WARMTH_NEEDED or more;
## - fire: a campfire (a structure whose station is &"campfire") or a brazier (warms) whose tile centre is
##   within CAMPFIRE_RADIUS_TILES tiles of its feet centre. A campfire that rain
##   put out (Campfires) warms nobody.
## While cold, SurvivalSystem drains hunger COLD_HUNGER_MULTIPLIER times as fast (on top of
## the sprint multiplier) and regenerates stamina at COLD_STAMINA_REGEN_FACTOR (on top of
## the low-hunger factor). A fainted player is never cold.
##
## Views call is_cold() for the HUD's cold badge.

const WARMTH_NEEDED: int = 1
const CAMPFIRE_RADIUS_TILES: float = 4.0
const COLD_HUNGER_MULTIPLIER: float = 2.0
const COLD_STAMINA_REGEN_FACTOR: float = 0.75


## True when player `player_id` is cold now (false when there is no such player).
static func is_cold(state: GameState, player_id: int) -> bool:
	var player: PlayerState = state.players.get(player_id, null)
	if player == null or player.fainted:
		return false
	var feet: Vector2 = Interaction.feet_center(player.position)
	if state.world.terrain_at(WorldMap.world_to_tile(feet)) != Terrain.SNOW:
		return false
	return warmth_of(player) < WARMTH_NEEDED and not is_near_campfire(state, feet)


## Summed warmth of `player`'s equipped items.
static func warmth_of(player: PlayerState) -> int:
	var total: int = 0
	for slot: StringName in player.equipment:
		var def: ItemDef = ContentDB.item(player.equipment[slot])
		if def != null and def.equip_slot == slot:
			total += def.warmth
	return total


## True when a campfire is within CAMPFIRE_RADIUS_TILES tiles of `pos` (pixels). Looks at
## the tiles around `pos`, so the cost does not grow with the size of the bases.
static func is_near_campfire(state: GameState, pos: Vector2) -> bool:
	var radius: float = CAMPFIRE_RADIUS_TILES * WorldMap.TILE_SIZE
	var reach: Vector2 = Vector2(radius, radius)
	var first: Vector2i = WorldMap.world_to_tile(pos - reach)
	var last: Vector2i = WorldMap.world_to_tile(pos + reach)
	for y: int in range(first.y, last.y + 1):
		for x: int in range(first.x, last.x + 1):
			var tile: Vector2i = Vector2i(x, y)
			if not state.world.structures.has(tile):
				continue
			var def: StructureDef = state.world.structure_def_at(tile)
			if def != null and (def.warms or def.station == RecipeDef.STATION_CAMPFIRE) \
					and not Campfires.is_out(state.world, tile) \
					and WorldState.tile_center(tile).distance_to(pos) <= radius:
				return true
	return false
