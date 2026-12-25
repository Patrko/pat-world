class_name Heat
extends RefCounted
## The heat of the Ember Wastes (SPEC 11.6), the counterpart of Warmth. Static and pure.
##
## A player is hot by day (ClockState.PHASE_DAY) and at any time during ash fall (Weather) while its feet are on ash or basalt and
## nothing cools it: the ItemDef.cooling of what it wears, and of things without an equipment
## slot (the cooling charm) that it carries, adds up to COOLING_NEEDED or more. While hot,
## SurvivalSystem drains hunger HOT_HUNGER_MULTIPLIER times as fast. Views call is_hot() for
## the HUD's heat badge.

const COOLING_NEEDED: int = 1
const HOT_HUNGER_MULTIPLIER: float = 2.0


## True when player `player_id` is hot now (false when there is no such player).
static func is_hot(state: GameState, player_id: int) -> bool:
	var player: PlayerState = state.players.get(player_id, null)
	if player == null or player.fainted:
		return false
	var feet: Vector2 = Interaction.feet_center(player.position)
	if not Terrain.is_wastes(state.world.terrain_at(WorldMap.world_to_tile(feet))) or Buffs.is_fire_proof(player):
		return false
	if state.clock.phase() != ClockState.PHASE_DAY and Weather.at(state, feet) != Weather.ASH:
		return false
	return cooling_of(player) < COOLING_NEEDED


static func cooling_of(player: PlayerState) -> int:
	var total: int = 0
	for slot: StringName in player.equipment:
		var def: ItemDef = ContentDB.item(player.equipment[slot])
		if def != null and def.equip_slot == slot:
			total += def.cooling
	for i: int in player.inventory.slot_count():
		var stack: ItemStack = player.inventory.get_slot(i)
		if stack == null or stack.count <= 0:
			continue
		var def: ItemDef = ContentDB.item(stack.item_id)
		if def != null and def.equip_slot.is_empty():
			total += def.cooling
	return total
