class_name Farming
extends RefCounted
## Rules for farming (SPEC 4.8), shared by the farming commands (Till, Plant, Water,
## Harvest), FarmingSystem and views. Static and pure unless a function says it
## changes something.
##
## Every farming action targets a tile within Gathering.REACH_PX of the feet centre,
## uses the action cooldown (COOLDOWN_TICKS) and spends STAMINA_COST.
##
## Watering can: item CAN_EMPTY, or CAN_FULL with ItemStack.data "uses" (waterings
## left, 1..CAN_USES; a full can without data counts as CAN_USES). Watering with the
## last use turns it into CAN_EMPTY. A can that is empty or partly used is refilled to
## CAN_USES at water: a water tile, or a tile next to (4 directions) water.

## Stamina per farming action.
const STAMINA_COST: float = 1.0
## Ticks between farming actions (same as gathering).
const COOLDOWN_TICKS: int = Gathering.COOLDOWN_TICKS
## Waterings per filled can.
const CAN_USES: int = 5
const CAN_EMPTY: StringName = &"watering_can"
const CAN_FULL: StringName = &"watering_can_full"
const KEY_USES: String = "uses"
## Tilled soil without a crop reverts to its generated terrain after this many day
## starts.
const TILLED_REVERT_DAYS: int = 3
const RNG_STREAM: StringName = &"farm"
const SCARECROW_EXTRA_EVERY: int = 4

const _NEIGHBOURS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]


## Shared checks of every farming action: "" or the rejection reason.
static func check_action(state: GameState, player_id: int, tile: Vector2i) -> String:
	if not state.players.has(player_id):
		return "unknown player"
	var player: PlayerState = state.players[player_id]
	if player.fainted or player.hp <= 0:
		return "player fainted"
	if not Gathering.in_reach(player.position, tile):
		return "out of reach"
	if player.action_cooldown_ticks > 0:
		return "action on cooldown"
	if player.stamina < STAMINA_COST:
		return "not enough stamina"
	return ""


## Spends the stamina and starts the cooldown of one farming action. Changes `player`.
static func spend_action(player: PlayerState) -> void:
	SurvivalSystem.spend_stamina(player, STAMINA_COST)
	player.action_cooldown_ticks = COOLDOWN_TICKS


## The stack in the player's selected hotbar slot, or null.
static func held_stack(player: PlayerState) -> ItemStack:
	return player.inventory.get_slot(player.hotbar_index)


## True when the generated terrain `terrain` can be tilled (grass or dirt).
static func is_tillable_terrain(terrain: int) -> bool:
	return terrain == Terrain.GRASS or terrain == Terrain.DIRT


## True when `stack` is a watering can (empty or full).
static func is_can(stack: ItemStack) -> bool:
	return stack != null and (stack.item_id == CAN_EMPTY or stack.item_id == CAN_FULL)


## Waterings left in a watering can stack (0 for an empty can or anything else).
static func can_uses(stack: ItemStack) -> int:
	if stack == null or stack.item_id != CAN_FULL:
		return 0
	return clampi(SerialUtil.to_int(stack.data.get(KEY_USES), CAN_USES), 0, CAN_USES)


## A watering can stack with `uses` waterings left (an empty can for 0).
static func make_can(uses: int) -> ItemStack:
	if uses <= 0:
		return ItemStack.new(CAN_EMPTY, 1)
	return ItemStack.new(CAN_FULL, 1, {KEY_USES: float(mini(uses, CAN_USES))})


## True when `tile` is water, next to water (4 directions), or holds a well
## (StructureDef.gives_water).
static func is_at_water(state: GameState, tile: Vector2i) -> bool:
	if Terrain.is_water(state.world.terrain_at(tile)) or is_well(state, tile):
		return true
	for offset: Vector2i in _NEIGHBOURS:
		if Terrain.is_water(state.world.terrain_at(tile + offset)):
			return true
	return false


static func is_well(state: GameState, tile: Vector2i) -> bool:
	if not state.world.structures.has(tile):
		return false
	var def: StructureDef = state.world.structure_def_at(tile)
	return def != null and def.gives_water


## True when a scarecrow is close enough to `tile` to keep animals and crows away from it.
static func is_scared_off(state: GameState, tile: Vector2i) -> bool:
	return Structures.working_near(state.world, StructureDef.WORK_SCARECROW, WorldState.tile_center(tile)) \
			!= Structures.NOWHERE


## Days a watered crop on `tile` grows in the day starting now: 1, and near a scarecrow 2
## every SCARECROW_EXTRA_EVERY days (25 % faster).
static func growth_days(state: GameState, tile: Vector2i) -> int:
	if state.clock.day % SCARECROW_EXTRA_EVERY == 0 and is_scared_off(state, tile):
		return 2
	return 1


## Definition of the crop on `tile`, or null when there is none (or it is unknown).
static func crop_def_at(state: GameState, tile: Vector2i) -> CropDef:
	if not state.world.crops.has(tile):
		return null
	return ContentDB.crop(SerialUtil.to_string_name(state.world.crops[tile].get("crop_id")))


## Growth stage of the crop on `tile` (-1 when there is none).
static func crop_stage(state: GameState, tile: Vector2i) -> int:
	if not state.world.crops.has(tile):
		return -1
	return SerialUtil.to_int(state.world.crops[tile].get("stage"), 0)


## True when the crop on `tile` is at its final stage (can be harvested).
static func is_mature(state: GameState, tile: Vector2i) -> bool:
	var def: CropDef = crop_def_at(state, tile)
	return def != null and crop_stage(state, tile) >= def.final_stage()


## Rolls a harvest of `crop` with `rng`: each harvest entry in order (one randf()
## against its chance when below 1, then randi_range(min, max)), then one randf()
## against seed_return_chance when it is above 0 (1 seed_item on success). Returns
## [[item_id, count], ...] with zero counts left out.
static func roll_harvest(crop: CropDef, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	for entry: Dictionary in crop.harvest:
		var chance: float = NodeDef.drop_chance(entry)
		if chance < 1.0 and rng.randf() >= chance:
			continue
		var count: int = rng.randi_range(NodeDef.drop_min(entry), NodeDef.drop_max(entry))
		if count > 0:
			out.append([NodeDef.drop_item_id(entry), count])
	if crop.seed_return_chance > 0.0 and rng.randf() < crop.seed_return_chance:
		out.append([crop.seed_item, 1])
	return out
